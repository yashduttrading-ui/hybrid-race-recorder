"""Per-window motion + HR breakdown for HYROX Recorder FIT files.

For each window: HR, movement intensity (std of accel magnitude, in g), dominant rhythm
(reps per minute from autocorrelation of the magnitude), peak count, and mean wrist
orientation (gravity direction), which separates e.g. lying on the floor from standing.
"""
import sys
from datetime import timedelta, timezone
from pathlib import Path

import numpy as np
from garmin_fit_sdk import Decoder, Stream

NAMES = ["?", "Run", "SkiErg", "Sled Push", "Sled Pull", "Burpee BJ", "Row", "Farmers", "Lunges", "Wall Balls", "Partner", "Other"]
HKT = timezone(timedelta(hours=8))


def load(p):
    m, _ = Decoder(Stream.from_file(str(p))).read(convert_datetimes_to_dates=True)
    t, x, y, z = [], [], [], []
    for a in m.get("accelerometer_data_mesgs", []):
        base = a["timestamp"].timestamp() + (a.get("timestamp_ms") or 0) / 1000.0
        offs = a["sample_time_offset"]
        for i, o in enumerate(offs):
            t.append(base + o / 1000.0)
            x.append(a["calibrated_accel_x"][i])
            y.append(a["calibrated_accel_y"][i])
            z.append(a["calibrated_accel_z"][i])
    t = np.array(t); order = np.argsort(t)
    acc = np.c_[np.array(x), np.array(y), np.array(z)][order] / 1000.0  # g
    t = t[order]
    recs = m["record_mesgs"]
    ht = np.array([r["timestamp"].timestamp() for r in recs if r.get("heart_rate")])
    hv = np.array([r["heart_rate"] for r in recs if r.get("heart_rate")])
    st = recs[0]["developer_fields"][0]
    s = m["session_mesgs"][0]
    return dict(t=t, acc=acc, ht=ht, hv=hv, station=NAMES[st], start=s["start_time"].timestamp(),
                dur=s["total_timer_time"])


def rhythm(mag, fs):
    """Dominant repetition rate (per minute) from autocorrelation, 0.15-3.5 Hz."""
    v = mag - mag.mean()
    if v.std() < 0.03:
        return 0.0, 0.0
    ac = np.correlate(v, v, mode="full")[len(v) - 1:]
    ac /= ac[0]
    lo, hi = int(fs / 3.5), int(fs / 0.15)
    hi = min(hi, len(ac) - 1)
    if hi <= lo:
        return 0.0, 0.0
    k = lo + int(np.argmax(ac[lo:hi]))
    return 60.0 * fs / k, float(ac[k])


def analyse(p, win=15.0):
    d = load(p)
    t, acc = d["t"], d["acc"]
    fs = 1.0 / np.median(np.diff(t))
    mag = np.linalg.norm(acc, axis=1)
    print("=" * 96)
    print(f"{p.name}  label={d['station']}  {timedelta(seconds=round(d['dur']))}  fs={fs:.0f}Hz  "
          f"start {Path(p.name).stem[11:].replace('-', ':')} HKT")
    print(" t(min)  HR   move(g)  rhythm/min (strength)   peaks>1.8g   wrist gravity x/y/z")
    t0 = d["start"]
    n = int(np.ceil((t[-1] - t0) / win))
    for i in range(n):
        a, b = t0 + i * win, t0 + (i + 1) * win
        sel = (t >= a) & (t < b)
        if sel.sum() < fs * 3:
            continue
        mm = mag[sel]
        hsel = (d["ht"] >= a - 5) & (d["ht"] < b + 5)
        hr = d["hv"][hsel].mean() if hsel.any() else np.interp((a + b) / 2, d["ht"], d["hv"])
        r, rs = rhythm(mm, fs)
        peaks = int(((mm[1:-1] > 1.8) & (mm[1:-1] >= mm[:-2]) & (mm[1:-1] > mm[2:])).sum())
        g = acc[sel].mean(axis=0)
        bar = "#" * int(min(mm.std(), 1.5) * 30)
        print(f" {i*win/60:5.2f}  {hr:4.0f}  {mm.std():6.2f}   {r:5.0f} ({rs:4.2f})        {peaks:4d}     "
              f"{g[0]:+.2f} {g[1]:+.2f} {g[2]:+.2f}  {bar}")


if __name__ == "__main__":
    win = 15.0
    args = sys.argv[1:]
    if args and args[0].startswith("--win="):
        win = float(args[0].split("=")[1]); args = args[1:]
    for a in args:
        analyse(Path(a), win)
