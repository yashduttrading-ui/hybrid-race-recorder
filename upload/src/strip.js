// Turns a decoded Hybrid Race Recorder FIT file into the ONLY things that are ever uploaded.
//
// This is a whitelist: we build a fresh object from named fields. Anything not copied here
// (your Garmin profile, weight, height, age, serial numbers, the real date and time, calories,
// altitude, temperature, location) never leaves your device.
//
// Runs in the browser (see client.js). The server re-checks the result against the same shape (validateMeta).

export const FORMAT_VERSION = 1;
export const CONSENT_VERSION = "2026-12-01";
export const MAX_SECONDS = 6 * 3600;

const RECORD_FIELDS = { station: "station", segment: "segment", partner: "partner", reps: "reps", est_m: "est_m" };
const LAP_FIELDS = { lap_station: "station", lap_reps: "reps", lap_est_m: "est_m" };

const sec = (date, start) => Math.round((date.getTime() - start) / 100) / 10;
const int = (v) => (Number.isFinite(v) ? Math.round(v) : null);
const hrOrNull = (v) => (Number.isFinite(v) && v >= 20 && v <= 250 ? Math.round(v) : null);

export function stripFit(messages) {
  const session = (messages.sessionMesgs || [])[0];
  const descs = messages.fieldDescriptionMesgs || [];
  const keyOf = {};
  for (const d of descs) keyOf[d.fieldName] = String(d.key);
  if (!session || keyOf.station === undefined || keyOf.segment === undefined) {
    throw new Error("This file was not recorded with Hybrid Race Recorder.");
  }
  const accelMesgs = messages.accelerometerDataMesgs || [];
  if (accelMesgs.length === 0) {
    throw new Error("This recording has no wrist-motion data in it.");
  }
  const start = session.startTime.getTime();
  const dev = (m, name) => {
    const k = keyOf[name];
    const v = k === undefined || !m.developerFields ? undefined : m.developerFields[k];
    return v === undefined ? null : int(v);
  };

  // per-second rows, as columns
  const records = { t_s: [], hr: [] };
  for (const out of Object.values(RECORD_FIELDS)) records[out] = [];
  for (const r of messages.recordMesgs || []) {
    if (!r.timestamp) continue;
    records.t_s.push(sec(r.timestamp, start));
    records.hr.push(hrOrNull(r.heartRate));
    for (const [name, out] of Object.entries(RECORD_FIELDS)) records[out].push(dev(r, name));
  }

  const laps = (messages.lapMesgs || []).map((l) => {
    const lap = {
      t_start_s: l.startTime ? sec(l.startTime, start) : null,
      timer_s: Number.isFinite(l.totalTimerTime) ? Math.round(l.totalTimerTime * 10) / 10 : null,
      avg_hr: hrOrNull(l.avgHeartRate),
      max_hr: hrOrNull(l.maxHeartRate),
    };
    for (const [name, out] of Object.entries(LAP_FIELDS)) lap[out] = dev(l, name);
    return lap;
  });

  // wrist motion: x, y, z in milli-g as 16-bit numbers, plus each sample's time in ms from the start
  let n = 0;
  for (const a of accelMesgs) n += (a.sampleTimeOffset || []).length;
  const xyz = new Int16Array(n * 3);
  const tms = new Int32Array(n);
  const clamp = (v) => Math.max(-32768, Math.min(32767, Math.round(v)));
  let i = 0;
  for (const a of accelMesgs) {
    const base = a.timestamp.getTime() + (a.timestampMs || 0) - start;
    const offs = a.sampleTimeOffset || [];
    for (let j = 0; j < offs.length; j++) {
      tms[i] = base + offs[j];
      xyz[i * 3] = clamp(a.calibratedAccelX[j]);
      xyz[i * 3 + 1] = clamp(a.calibratedAccelY[j]);
      xyz[i * 3 + 2] = clamp(a.calibratedAccelZ[j]);
      i++;
    }
  }

  const fileId = (messages.fileIdMesgs || [])[0] || {};
  const creator = (messages.deviceInfoMesgs || []).find((d) => d.deviceIndex === "creator") || {};
  const modeKey = keyOf.mode;
  const meta = {
    v: FORMAT_VERSION,
    app: "hybrid-race-recorder",
    watch: String(fileId.garminProduct ?? fileId.product ?? "unknown").slice(0, 40),
    watch_sw: Number.isFinite(creator.softwareVersion) ? creator.softwareVersion : null,
    mode: modeKey !== undefined && session.developerFields ? int(session.developerFields[modeKey]) : null,
    duration_s: Math.round(session.totalTimerTime || 0),
    accel_n: n,
    records,
    laps,
  };
  return { meta, xyz, tms };
}

// ---- shape check, used by the browser before sending and by the server before storing ----

const isNum = (v) => typeof v === "number" && Number.isFinite(v);
const numOrNull = (v, lo, hi) => v === null || (isNum(v) && v >= lo && v <= hi);

function column(arr, n, lo, hi) {
  return Array.isArray(arr) && arr.length === n && arr.every((v) => numOrNull(v, lo, hi));
}

// Returns a clean copy holding only known fields, or throws.
export function validateMeta(m) {
  const fail = (why) => {
    throw new Error("Not a valid recording: " + why);
  };
  if (!m || typeof m !== "object") fail("empty");
  if (m.v !== FORMAT_VERSION || m.app !== "hybrid-race-recorder") fail("wrong format");
  if (typeof m.watch !== "string" || m.watch.length > 40 || !/^[A-Za-z0-9_ .-]*$/.test(m.watch)) fail("watch");
  if (!numOrNull(m.watch_sw, 0, 1000)) fail("watch_sw");
  if (!numOrNull(m.mode, 0, 10)) fail("mode");
  if (!isNum(m.duration_s) || m.duration_s < 20 || m.duration_s > MAX_SECONDS) fail("duration (20 s to 6 h)");
  if (!Number.isInteger(m.accel_n) || m.accel_n < 500 || m.accel_n > MAX_SECONDS * 110) fail("accel_n");
  const r = m.records;
  if (!r || !Array.isArray(r.t_s)) fail("records");
  const n = r.t_s.length;
  if (n < 1 || n > MAX_SECONDS + 60) fail("record count");
  if (!r.t_s.every((v) => isNum(v) && v >= -5 && v <= MAX_SECONDS + 60)) fail("record times");
  if (!column(r.hr, n, 20, 250)) fail("heart rate");
  if (!column(r.station, n, 0, 255)) fail("station");
  if (!column(r.segment, n, 0, 65535)) fail("segment");
  if (!column(r.partner, n, 0, 1)) fail("partner");
  if (!column(r.reps, n, 0, 65535)) fail("reps");
  if (!column(r.est_m, n, 0, 65535)) fail("est_m");
  if (!Array.isArray(m.laps) || m.laps.length < 1 || m.laps.length > 500) fail("laps");
  const laps = m.laps.map((l) => {
    if (!l || typeof l !== "object") fail("lap");
    if (!numOrNull(l.t_start_s, -5, MAX_SECONDS + 60) || !numOrNull(l.timer_s, 0, MAX_SECONDS)) fail("lap times");
    if (!numOrNull(l.avg_hr, 20, 250) || !numOrNull(l.max_hr, 20, 250)) fail("lap heart rate");
    if (!numOrNull(l.station, 0, 255) || !numOrNull(l.reps, 0, 65535) || !numOrNull(l.est_m, 0, 65535)) fail("lap fields");
    return { t_start_s: l.t_start_s, timer_s: l.timer_s, avg_hr: l.avg_hr, max_hr: l.max_hr, station: l.station, reps: l.reps, est_m: l.est_m };
  });
  return {
    v: m.v,
    app: m.app,
    watch: m.watch,
    watch_sw: m.watch_sw,
    mode: m.mode,
    duration_s: m.duration_s,
    accel_n: m.accel_n,
    records: { t_s: r.t_s, hr: r.hr, station: r.station, segment: r.segment, partner: r.partner, reps: r.reps, est_m: r.est_m },
    laps,
  };
}

export const HEIGHT_BANDS = ["", "under 160 cm", "160-169 cm", "170-179 cm", "180-189 cm", "190 cm or over"];
export const WRISTS = ["", "left", "right"];
export const CHOICES = ["private", "open"];

// What the person ticked. Returns a clean copy or throws.
export function validateAbout(a) {
  if (!a || typeof a !== "object") throw new Error("Missing consent.");
  if (a.adult !== true || a.agree !== true) throw new Error("Both boxes must be ticked.");
  if (!CHOICES.includes(a.choice)) throw new Error("Pick how your recording may be used.");
  if (a.consent_version !== CONSENT_VERSION) throw new Error("This page is out of date. Please reload it.");
  const height = HEIGHT_BANDS.includes(a.height) ? a.height : "";
  const wrist = WRISTS.includes(a.wrist) ? a.wrist : "";
  return { adult: true, agree: true, choice: a.choice, consent_version: a.consent_version, height, wrist };
}

export const STATION_NAMES = ["?", "Run", "Ski", "Sled Push", "Sled Pull", "Burpee BJ", "Row", "Farmers", "Lunges", "Wall Balls", "Partner", "Other",
  "Squats", "Deadlift", "Thrusters", "KB Swings", "Box Jumps", "Push-ups", "Pull-ups", "Core", "Bike", "Stairs", "Jump Rope", "Rest"];
