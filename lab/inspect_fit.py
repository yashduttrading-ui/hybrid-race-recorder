"""Summarise HYROX Recorder FIT files: session, laps (with station labels), record streams, raw accel."""
import sys
from collections import Counter
from pathlib import Path

from garmin_fit_sdk import Decoder, Stream

NAMES = ["?", "Run", "SkiErg", "Sled Push", "Sled Pull", "Burpee BJ", "Row", "Farmers", "Lunges", "Wall Balls", "Partner", "Other"]


def decode(path):
    stream = Stream.from_file(str(path))
    dec = Decoder(stream)
    msgs, errs = dec.read(convert_datetimes_to_dates=True, expand_sub_fields=True, merge_heart_rates=True)
    return msgs, errs


def dev(m, num):
    d = m.get("developer_fields") or {}
    return d.get(num)


def main(paths):
    for p in paths:
        msgs, errs = decode(p)
        print("=" * 100)
        print(p.name, "errors:", errs[:2] if errs else "none")
        print("message types:", {k: len(v) for k, v in msgs.items()})
        for s in msgs.get("session_mesgs", []):
            print("SESSION sport=%s sub=%s start=%s timer=%.0fs elapsed=%.0fs dist=%s avgHR=%s maxHR=%s cal=%s" % (
                s.get("sport"), s.get("sub_sport"), s.get("start_time"), s.get("total_timer_time") or 0,
                s.get("total_elapsed_time") or 0, s.get("total_distance"), s.get("avg_heart_rate"),
                s.get("max_heart_rate"), s.get("total_calories")))
        for a in msgs.get("activity_mesgs", []):
            pass
        laps = msgs.get("lap_mesgs", [])
        for i, l in enumerate(laps):
            ls = dev(l, 2)
            print("  LAP %d station=%s timer=%.0fs dist=%s avgHR=%s maxHR=%s cad=%s" % (
                i + 1, NAMES[ls] if isinstance(ls, int) and 0 <= ls < len(NAMES) else ls,
                l.get("total_timer_time") or 0, l.get("total_distance"), l.get("avg_heart_rate"),
                l.get("max_heart_rate"), l.get("avg_cadence")))
        recs = msgs.get("record_mesgs", [])
        st = Counter()
        segs = []
        for r in recs:
            s = dev(r, 0)
            g = dev(r, 1)
            st[s] += 1
            if not segs or segs[-1][0] != g or segs[-1][1] != s:
                segs.append([g, s, r.get("timestamp"), r.get("timestamp"), 0])
            segs[-1][3] = r.get("timestamp")
            segs[-1][4] += 1
        print("  records:", len(recs), "station counts:", {NAMES[k] if isinstance(k, int) else k: v for k, v in st.items()})
        for g, s, t0, t1, n in segs:
            print("    seg %s %-10s %s -> %s  (%d recs)" % (g, NAMES[s] if isinstance(s, int) else s, t0.strftime("%H:%M:%S") if t0 else t0, t1.strftime("%H:%M:%S") if t1 else t1, n))
        keys = Counter()
        for r in recs:
            for k, v in r.items():
                if v is not None:
                    keys[k] += 1
        print("  record fields:", dict(keys))
        acc = msgs.get("accelerometer_data_mesgs", [])
        print("  accel msgs:", len(acc), ("sample keys: " + str(list(acc[0].keys()))) if acc else "")
        for k in ("events_mesgs", "device_info_mesgs"):
            pass
        ev = msgs.get("event_mesgs", [])
        print("  events:", [(e.get("timestamp").strftime("%H:%M:%S") if e.get("timestamp") else None, e.get("event"), e.get("event_type")) for e in ev][:30])


if __name__ == "__main__":
    main([Path(x) for x in sys.argv[1:]])
