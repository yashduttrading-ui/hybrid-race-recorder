"""Run the watch's live rep counter on a recorded FIT file, exactly as the watch does it (25 Hz, streaming).

Use it to check or tune counter settings before changing recorder/source/Stations.mc:

  python lab/counter_sim.py my_session.fit --station burpee
  python lab/counter_sim.py my_session.fit --station row --start 40 --end 283
  python lab/counter_sim.py my_session.fit --station burpee --params 0.25,3.0,0.6,-0.1,3.0

Maths (same as recorder/source/RepCounter.mc):
  m     = total acceleration in g
  band  = fast smoothed m - slow smoothed m
  count a rep when band rises above the trigger after dropping below the re-arm level,
  and at least the minimum gap has passed since the last rep.

PARAMS must match Stations.counterParams() in recorder/source/Stations.mc.
"""
import argparse
from pathlib import Path

import numpy as np

FS = 25.0
# (fast smoothing s, slow smoothing s, trigger g, re-arm g, min seconds between reps)
PARAMS = {
    "run": (0.04, 0.8, 0.25, -0.10, 0.25),
    "farmers": (0.05, 0.8, 0.08, -0.05, 0.4),
    "burpee": (0.25, 3.0, 0.60, -0.10, 3.0),
    "row": (0.30, 4.0, 0.12, -0.08, 1.2),
    "ski": (0.30, 4.0, 0.12, -0.08, 1.0),
    "lunges": (0.55, 4.0, 0.09, -0.06, 2.0),  # retuned 10 Dec 2026 on 40 m + 80 m walks
    "squats": (0.40, 4.0, 0.08, -0.06, 1.2),
    "wallballs": (0.25, 3.0, 0.35, -0.10, 1.5),
}


def load_fit(path):
    """Raw accelerometer from a Hybrid Race Recorder FIT file: (seconds from start, Nx3 array in g)."""
    from garmin_fit_sdk import Decoder, Stream

    msgs, _ = Decoder(Stream.from_file(str(path))).read(convert_datetimes_to_dates=True)
    start = msgs["session_mesgs"][0]["start_time"].timestamp()
    t, xyz = [], []
    for a in msgs.get("accelerometer_data_mesgs", []):
        base = a["timestamp"].timestamp() + (a.get("timestamp_ms") or 0) / 1000.0
        for i, o in enumerate(a["sample_time_offset"]):
            t.append(base + o / 1000.0 - start)
            xyz.append((a["calibrated_accel_x"][i], a["calibrated_accel_y"][i], a["calibrated_accel_z"][i]))
    t = np.array(t)
    order = np.argsort(t)
    return t[order], np.array(xyz)[order] / 1000.0


def to25(t, acc):
    """The file holds ~100 Hz; the watch's live feed is 25 Hz. Average blocks of 4."""
    n = len(t) // 4 * 4
    return t[:n:4], acc[:n].reshape(-1, 4, 3).mean(axis=1)


def count(t, acc, p, start=None, end=None):
    """Return the times (s) of each counted rep."""
    ft, st, hi, lo, gap = p
    af = 1.0 - np.exp(-1.0 / (FS * ft))
    as_ = 1.0 - np.exp(-1.0 / (FS * st))
    fast = slow = 1.0
    armed = True
    last = -1e9
    reps = []
    for ti, a in zip(t, acc):
        m = float(np.sqrt((a ** 2).sum()))
        fast += af * (m - fast)
        slow += as_ * (m - slow)
        b = fast - slow
        if start is not None and (ti < start or ti > end):
            continue
        if armed and b > hi and ti - last >= gap:
            reps.append(ti)
            last = ti
            armed = False
        elif not armed and b < lo:
            armed = True
    return reps


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("fit", type=Path)
    ap.add_argument("--station", choices=sorted(PARAMS), required=True)
    ap.add_argument("--start", type=float, help="seconds from start")
    ap.add_argument("--end", type=float, help="seconds from start")
    ap.add_argument("--params", help="override: fast,slow,trigger,rearm,gap")
    a = ap.parse_args()
    p = tuple(float(x) for x in a.params.split(",")) if a.params else PARAMS[a.station]
    t, acc = to25(*load_fit(a.fit))
    s, e = (a.start or 0.0), (a.end if a.end is not None else float(t[-1]))
    reps = count(t, acc, p, s, e)
    mins = (e - s) / 60.0
    print(f"{a.station}: {len(reps)} counted between {s:.0f}s and {e:.0f}s ({len(reps) / mins:.1f} per minute)")
    print("at:", [round(x) for x in reps])


if __name__ == "__main__":
    main()
