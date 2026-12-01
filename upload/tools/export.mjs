// Maintainer tool: download shared recordings from Cloudflare KV into a local folder.
//   node tools/export.mjs out_dir            (remote, needs `wrangler login`)
//   node tools/export.mjs out_dir --local    (the local dev store, for testing)
// Writes out_dir/private/<id>/ and out_dir/open/<id>/ with meta.json, xyz.i16 (x,y,z milli-g) and tms.i32 (ms from start).
// Only out_dir/open may ever be published. Recordings deleted by their owners are simply no longer on the server,
// so always export fresh before a dataset release.
import { execFileSync } from "child_process";
import fs from "fs";
import path from "path";
import zlib from "zlib";
import { validateMeta, validateAbout } from "../src/strip.js";

const out = process.argv[2];
const where = process.argv.includes("--local") ? "--local" : "--remote";
if (!out) {
  console.log("usage: node tools/export.mjs out_dir [--local]");
  process.exit(1);
}
const kv = (...a) => execFileSync("npx", ["wrangler", "kv", ...a, "--binding", "DATA", where], { maxBuffer: 256 * 1024 * 1024 });
fs.mkdirSync(out, { recursive: true });
const get = (key) => kv("key", "get", key);

const keys = JSON.parse(kv("key", "list", "--prefix", "rec:").toString()).map((k) => k.name).filter((k) => k.endsWith(":meta"));
let ok = 0, bad = 0;
const counts = { private: 0, open: 0 };
for (const key of keys) {
  const id = key.split(":")[1];
  try {
    const rec = JSON.parse(get(key).toString());
    const meta = validateMeta(rec.meta);
    const about = validateAbout(rec.about);
    const xyz = zlib.gunzipSync(get(`rec:${id}:xyz`));
    const tms = zlib.gunzipSync(get(`rec:${id}:tms`));
    if (xyz.length !== meta.accel_n * 6 || tms.length !== meta.accel_n * 4) throw new Error("motion data length does not match");
    const dir = path.join(out, about.choice, id);
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, "meta.json"), JSON.stringify({ id, uploaded: rec.uploaded, height: about.height, wrist: about.wrist, ...meta }));
    fs.writeFileSync(path.join(dir, "xyz.i16"), xyz);
    fs.writeFileSync(path.join(dir, "tms.i32"), tms);
    counts[about.choice]++;
    ok++;
  } catch (e) {
    bad++;
    console.log(`skipped ${id}: ${e.message}`);
  }
}
console.log(`exported ${ok} recordings (${counts.private} private, ${counts.open} open), skipped ${bad}`);
