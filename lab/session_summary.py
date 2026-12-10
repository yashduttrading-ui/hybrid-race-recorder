"""One-screen summary of a Hybrid Race Recorder FIT file: every lap (exercise or break) with time, reps,
estimated metres and heart rate, then exercise time vs break time.

  python lab/session_summary.py my_session.fit [more.fit ...]

Developer fields are looked up by name: the FIT decoder numbers them in the order their descriptions
appear in the file, not by the app's field numbers.
"""
import sys
from pathlib import Path

from garmin_fit_sdk import Decoder, Stream

NAMES = ["?", "Run", "Ski", "Sled Push", "Sled Pull", "Burpee BJ", "Row", "Farmers", "Lunges", "Wall Balls",
         "Partner", "Other", "Squats", "Deadlift", "Thrusters", "KB Swings", "Box Jumps", "Push-ups", "Pull-ups",
         "Core", "Bike", "Stairs", "Jump Rope", "Rest"]
REST = 23


def clock(s):
    s = int(round(s or 0))
    return f"{s // 60}:{s % 60:02d}"


def named(msg, descs):
    out = {}
    for k, v in (msg.get("developer_fields") or {}).items():
        if isinstance(k, int) and 0 <= k < len(descs):
            out[descs[k]] = v
    return out


def summarise(path):
    msgs, errs = Decoder(Stream.from_file(str(path))).read(convert_datetimes_to_dates=True)
    descs = [d.get("field_name") for d in msgs.get("field_description_mesgs", [])]
    s = (msgs.get("session_mesgs") or [{}])[0]
    sd = named(s, descs)
    mode = {1: "Training", 2: "Race singles", 3: "Race doubles"}.get(sd.get("mode"), "?")
    print(f"{path.name}  {s.get('start_time')}  {mode}  total {clock(s.get('total_timer_time'))}"
          f"  HR avg {s.get('avg_heart_rate')} max {s.get('max_heart_rate')}" + (f"  errors: {errs[:1]}" if errs else ""))
    work = brk = 0.0
    for i, lap in enumerate(msgs.get("lap_mesgs", []), 1):
        ld = named(lap, descs)
        code = ld.get("lap_station")
        name = NAMES[code] if isinstance(code, int) and 0 <= code < len(NAMES) else str(code)
        t = lap.get("total_timer_time") or 0
        if code == REST:
            name, brk = "Break", brk + t
        else:
            work += t
        extra = ""
        if code != REST:
            extra = f"  count {ld.get('lap_reps')}  ~{ld.get('lap_est_m')} m"
        print(f"  {i:>2} {name:<10} {clock(t):>6}{extra}  HR {lap.get('avg_heart_rate')}/{lap.get('max_heart_rate')}")
    total = work + brk
    if total:
        print(f"  exercise {clock(work)}  breaks {clock(brk)} ({100 * brk / total:.0f}%)"
              + (f"  [watch said breaks {clock(sd['break_s'])}, work {clock(sd['work_s'])}]" if "break_s" in sd else ""))


if __name__ == "__main__":
    for p in sys.argv[1:]:
        summarise(Path(p))
