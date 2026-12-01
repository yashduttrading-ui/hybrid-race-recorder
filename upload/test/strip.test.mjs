// Checks the stripping step on real recordings: node test/strip.test.mjs file1.fit [file2.fit ...]
// Fails if anything personal survives, or if the result does not pass the server's shape check.
import fs from "fs";
import assert from "assert";
import { Decoder, Stream } from "@garmin/fitsdk";
import { stripFit, validateMeta, validateAbout, CONSENT_VERSION } from "../src/strip.js";

const files = process.argv.slice(2);
if (files.length === 0) {
  console.log("usage: node test/strip.test.mjs recording.fit [...]");
  process.exit(1);
}
for (const f of files) {
  const { messages } = new Decoder(Stream.fromBuffer(fs.readFileSync(f))).read({ convertDateTimesToDates: true, mergeHeartRates: false });
  const { meta, xyz, tms } = stripFit(messages);
  const clean = validateMeta(JSON.parse(JSON.stringify(meta)));
  assert.deepStrictEqual(clean, JSON.parse(JSON.stringify(meta)), "validateMeta must not need to drop anything");
  const text = JSON.stringify(clean);

  // nothing personal may survive
  const profile = (messages.userProfileMesgs || [])[0] || {};
  const serial = String((messages.fileIdMesgs || [])[0]?.serialNumber ?? "no-serial");
  const year = String(messages.sessionMesgs[0].startTime.getUTCFullYear());
  assert(!text.includes(serial), "serial number leaked");
  assert(!text.includes(year + "-"), "a date leaked");
  for (const k of ["weight", "height", "gender", "age", "serial", "birth", "calories", "altitude", "temperature", "position", "name"]) {
    assert(!text.toLowerCase().includes('"' + k), "field leaked: " + k);
  }
  assert.strictEqual(xyz.length, meta.accel_n * 3);
  assert.strictEqual(tms.length, meta.accel_n);
  assert(tms[tms.length - 1] <= (meta.duration_s + 30) * 1000, "motion times are relative to the start");
  const hz = meta.accel_n / meta.duration_s;
  console.log(`ok  ${f.split("/").pop()}  ${meta.duration_s}s  ${meta.records.t_s.length} rows  ${meta.laps.length} laps  ${meta.accel_n} samples (${hz.toFixed(0)}/s)  watch=${meta.watch}  weight in profile=${profile.weight ?? "-"} (not sent)  meta=${(text.length / 1024).toFixed(0)}KB`);
}
// consent rules
assert.throws(() => validateAbout({ adult: false, agree: true, choice: "open", consent_version: CONSENT_VERSION }));
assert.throws(() => validateAbout({ adult: true, agree: true, choice: "everything", consent_version: CONSENT_VERSION }));
assert.throws(() => validateMeta({ v: 1, app: "hybrid-race-recorder", watch: "x", extra: 1 }));
assert.strictEqual(validateAbout({ adult: true, agree: true, choice: "private", consent_version: CONSENT_VERSION, height: "nonsense", wrist: "left", email: "x" }).height, "");
assert(!("email" in validateAbout({ adult: true, agree: true, choice: "private", consent_version: CONSENT_VERSION, email: "x" })));
console.log("consent and shape checks ok");
