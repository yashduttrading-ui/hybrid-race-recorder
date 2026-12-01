// Upload server for Hybrid Race Recorder (Cloudflare Pages, free plan, KV storage).
//
//   POST /api/upload   form: meta (JSON), about (JSON), xyz (gzip), tms (gzip), optional code
//   POST /api/delete   json: { code }
//   everything else    the static page
//
// The browser strips the file before sending (src/strip.js). The server re-checks the shape,
// rebuilds the record from known fields only, and stores nothing else: no IP address, no
// browser details, no file name, no workout date.

import { validateMeta, validateAbout } from "./strip.js";

const MAX_BLOB = 12 * 1024 * 1024;       // per gzip blob
const MAX_META = 1.5 * 1024 * 1024;
const DAILY_LIMIT = 40;                   // uploads per network address per day
const CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });

async function sha256(text) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function randomFrom(alphabet, n) {
  const bytes = crypto.getRandomValues(new Uint8Array(n));
  return [...bytes].map((b) => alphabet[b % alphabet.length]).join("");
}

const cleanCode = (c) => String(c || "").toUpperCase().replace(/[^A-Z0-9]/g, "");

// A daily counter under a one-way hash of the address. It expires after a day and is never linked to recordings.
async function overLimit(env, request, day) {
  const ip = request.headers.get("cf-connecting-ip") || "local";
  const key = "rl:" + (await sha256(ip + "|" + day + "|hrr"));
  const n = parseInt((await env.DATA.get(key)) || "0", 10);
  if (n >= DAILY_LIMIT) return true;
  await env.DATA.put(key, String(n + 1), { expirationTtl: 86400 });
  return false;
}

async function upload(request, env) {
  const day = new Date().toISOString().slice(0, 10);
  let form;
  try {
    form = await request.formData();
  } catch (e) {
    return json({ error: "Could not read the upload." }, 400);
  }
  const metaText = form.get("meta");
  const aboutText = form.get("about");
  const xyz = form.get("xyz");
  const tms = form.get("tms");
  if (typeof metaText !== "string" || typeof aboutText !== "string" || !xyz || !tms || typeof xyz === "string" || typeof tms === "string") {
    return json({ error: "Upload is missing parts." }, 400);
  }
  if (metaText.length > MAX_META || xyz.size > MAX_BLOB || tms.size > MAX_BLOB) {
    return json({ error: "That recording is too large." }, 413);
  }
  let meta, about;
  try {
    meta = validateMeta(JSON.parse(metaText));
    about = validateAbout(JSON.parse(aboutText));
  } catch (e) {
    return json({ error: e.message }, 400);
  }
  const xyzBuf = await xyz.arrayBuffer();
  const tmsBuf = await tms.arrayBuffer();
  const gz = (b) => b.byteLength > 20 && new Uint8Array(b)[0] === 0x1f && new Uint8Array(b)[1] === 0x8b;
  if (!gz(xyzBuf) || !gz(tmsBuf)) return json({ error: "Motion data is not in the expected format." }, 400);

  if (await overLimit(env, request, day)) return json({ error: "Daily upload limit reached. Please try again tomorrow." }, 429);

  // one delete code covers every file sent in the same visit
  let code = cleanCode(form.get("code"));
  let codeHash, ids;
  if (code) {
    codeHash = await sha256(code);
    const existing = await env.DATA.get("del:" + codeHash);
    if (!existing) return json({ error: "Unknown delete code." }, 400);
    ids = JSON.parse(existing);
    if (ids.length >= 60) return json({ error: "Too many files under one code. Reload the page to start a new batch." }, 400);
  } else {
    code = randomFrom(CODE_ALPHABET, 12);
    codeHash = await sha256(code);
    ids = [];
  }

  const id = randomFrom("abcdefghijklmnopqrstuvwxyz0123456789", 16);
  const record = { id, uploaded: day, about, meta };
  const summary = { choice: about.choice, watch: meta.watch, s: meta.duration_s, day };
  await env.DATA.put("rec:" + id + ":meta", JSON.stringify(record), { metadata: summary });
  await env.DATA.put("rec:" + id + ":xyz", xyzBuf);
  await env.DATA.put("rec:" + id + ":tms", tmsBuf);
  ids.push(id);
  await env.DATA.put("del:" + codeHash, JSON.stringify(ids));
  return json({ ok: true, code: code.replace(/(.{4})(?=.)/g, "$1-"), files: ids.length });
}

async function remove(request, env) {
  let body;
  try {
    body = await request.json();
  } catch (e) {
    return json({ error: "Could not read the request." }, 400);
  }
  const code = cleanCode(body.code);
  if (code.length !== 12) return json({ error: "That does not look like a delete code." }, 400);
  const key = "del:" + (await sha256(code));
  const existing = await env.DATA.get(key);
  if (!existing) return json({ error: "No recordings found for that code. They may already be deleted." }, 404);
  const ids = JSON.parse(existing);
  for (const id of ids) {
    await env.DATA.delete("rec:" + id + ":meta");
    await env.DATA.delete("rec:" + id + ":xyz");
    await env.DATA.delete("rec:" + id + ":tms");
  }
  await env.DATA.delete(key);
  return json({ ok: true, deleted: ids.length });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/api/upload" && request.method === "POST") return upload(request, env);
    if (url.pathname === "/api/delete" && request.method === "POST") return remove(request, env);
    if (url.pathname.startsWith("/api/")) return json({ error: "Not found." }, 404);
    return env.ASSETS.fetch(request);
  },
};
