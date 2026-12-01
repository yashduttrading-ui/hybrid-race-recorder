// Browser side of the upload page. Files are read and stripped here, on your own device.
// Only the result of stripFit() is sent.

import { Decoder, Stream } from "@garmin/fitsdk";
import { unzipSync } from "fflate";
import { stripFit, validateMeta, CONSENT_VERSION, STATION_NAMES } from "./strip.js";

const $ = (id) => document.getElementById(id);
const ready = []; // { name, meta, xyz, tms }

export function readFit(bytes) {
  const decoder = new Decoder(Stream.fromByteArray(bytes));
  if (!decoder.isFIT()) throw new Error("Not a Garmin .fit file.");
  const { messages } = decoder.read({ convertDateTimesToDates: true, mergeHeartRates: false });
  const out = stripFit(messages);
  out.meta = validateMeta(out.meta);
  return out;
}

async function filesFrom(file) {
  const bytes = new Uint8Array(await file.arrayBuffer());
  if (/\.zip$/i.test(file.name)) {
    const entries = unzipSync(bytes, { filter: (f) => /\.fit$/i.test(f.name) });
    return Object.entries(entries).map(([name, data]) => ({ name, bytes: data }));
  }
  return [{ name: file.name, bytes }];
}

function describe(meta) {
  const seen = [];
  for (const l of meta.laps) {
    const n = STATION_NAMES[l.station] || "?";
    if (seen[seen.length - 1] !== n) seen.push(n);
  }
  const mins = Math.floor(meta.duration_s / 60);
  const secs = String(meta.duration_s % 60).padStart(2, "0");
  return `${mins}:${secs} · ${seen.slice(0, 18).join(", ")}${seen.length > 18 ? ", ..." : ""} · ${meta.accel_n.toLocaleString()} motion samples · watch: ${meta.watch}`;
}

function render() {
  const list = $("files");
  list.innerHTML = "";
  for (const f of ready) {
    const li = document.createElement("li");
    li.className = f.error ? "bad" : "good";
    const b = document.createElement("strong");
    b.textContent = f.error ? "Skipped" : "Ready";
    li.append(b, " ", f.error ? f.error : describe(f.meta));
    list.append(li);
  }
  const good = ready.filter((f) => !f.error).length;
  $("send").disabled = !(good > 0 && $("adult").checked && $("agree").checked && document.querySelector("input[name=choice]:checked"));
  $("send").textContent = good > 1 ? `Share ${good} recordings` : "Share recording";
}

async function addFiles(fileList) {
  $("status").textContent = "Reading...";
  for (const file of fileList) {
    let parts;
    try {
      parts = await filesFrom(file);
      if (parts.length === 0) throw new Error("No .fit file inside that zip.");
    } catch (e) {
      ready.push({ error: e.message });
      continue;
    }
    for (const p of parts) {
      try {
        ready.push({ name: p.name, ...readFit(p.bytes) });
      } catch (e) {
        ready.push({ error: e.message });
      }
    }
  }
  $("status").textContent = "";
  render();
}

async function gzip(typedArray) {
  const stream = new Blob([typedArray.buffer]).stream().pipeThrough(new CompressionStream("gzip"));
  return new Blob([await new Response(stream).arrayBuffer()]);
}

async function send() {
  const about = {
    adult: $("adult").checked,
    agree: $("agree").checked,
    choice: document.querySelector("input[name=choice]:checked").value,
    consent_version: CONSENT_VERSION,
    height: $("height").value,
    wrist: $("wrist").value,
  };
  const good = ready.filter((f) => !f.error);
  $("send").disabled = true;
  let code = "";
  let done = 0;
  for (const f of good) {
    $("status").textContent = `Sending ${done + 1} of ${good.length}...`;
    const form = new FormData();
    form.append("meta", JSON.stringify(f.meta));
    form.append("about", JSON.stringify(about));
    form.append("xyz", await gzip(f.xyz), "xyz.gz");
    form.append("tms", await gzip(f.tms), "tms.gz");
    if (code) form.append("code", code);
    let res, body;
    try {
      res = await fetch("/api/upload", { method: "POST", body: form });
      body = await res.json();
    } catch (e) {
      body = { error: "Could not reach the server. Check your connection and try again." };
    }
    if (!body.ok) {
      $("status").textContent = `Stopped after ${done} of ${good.length}: ${body.error}`;
      if (code) showCode(code, done);
      $("send").disabled = false;
      return;
    }
    code = body.code;
    done++;
  }
  $("status").textContent = "";
  showCode(code, done);
}

function showCode(code, count) {
  $("share").hidden = true;
  $("thanks").hidden = false;
  $("code").textContent = code;
  $("count").textContent = count === 1 ? "1 recording" : `${count} recordings`;
}

async function removeByCode() {
  $("delstatus").textContent = "Deleting...";
  let body;
  try {
    const res = await fetch("/api/delete", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ code: $("delcode").value }) });
    body = await res.json();
  } catch (e) {
    body = { error: "Could not reach the server." };
  }
  $("delstatus").textContent = body.ok ? `Deleted ${body.deleted} recording${body.deleted === 1 ? "" : "s"}. Nothing of yours is stored any more.` : body.error;
}

if (typeof document !== "undefined") {
  const drop = $("drop");
  $("pick").addEventListener("change", (e) => addFiles(e.target.files));
  drop.addEventListener("dragover", (e) => {
    e.preventDefault();
    drop.classList.add("over");
  });
  drop.addEventListener("dragleave", () => drop.classList.remove("over"));
  drop.addEventListener("drop", (e) => {
    e.preventDefault();
    drop.classList.remove("over");
    addFiles(e.dataTransfer.files);
  });
  for (const el of document.querySelectorAll("#adult, #agree, input[name=choice]")) el.addEventListener("change", render);
  $("send").addEventListener("click", send);
  $("delete").addEventListener("click", removeByCode);
  $("copy").addEventListener("click", () => navigator.clipboard.writeText($("code").textContent));
}
