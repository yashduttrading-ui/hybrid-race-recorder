"""Garmin Sync: pull your own Garmin data with the official Personal API key.

Usage (from ~/garmin-training-hub):
  .venv/bin/python sync/garmin_sync.py test              # check the key, show last 5 activities
  .venv/bin/python sync/garmin_sync.py pull --days 7     # store activities, FIT files, daily health
  .venv/bin/python sync/garmin_sync.py pull --days 365 --max-files 400

Resumable: activities already stored and FIT files already on disk are skipped.
Rate-limited: one request per second by default.
"""

from __future__ import annotations

import argparse
import io
import json
import sqlite3
import sys
import time
import zipfile
from datetime import date, timedelta
from pathlib import Path

from garmin_personal_api import GarminPersonalApiClient, PersonalApiAuthenticator, resolve_api_key

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
FIT_DIR = DATA / "fit"
DB_PATH = DATA / "training.db"
SECRETS = Path.home() / ".config" / "garmin-hub"
KEY_FILE = SECRETS / "garmin-key.txt"
TOKEN_CACHE = SECRETS / "bearer-token.json"
PAUSE_S = 1.0
CHUNK_DAYS = 7  # daily health is requested a week at a time


def connect_db() -> sqlite3.Connection:
    DATA.mkdir(exist_ok=True)
    FIT_DIR.mkdir(exist_ok=True)
    db = sqlite3.connect(DB_PATH)
    db.executescript(
        """
        CREATE TABLE IF NOT EXISTS activities (
            id INTEGER PRIMARY KEY, start_local TEXT, type TEXT, name TEXT,
            duration_s REAL, distance_m REAL, fit_path TEXT, json TEXT, fetched_at TEXT);
        CREATE TABLE IF NOT EXISTS daily (
            kind TEXT, start_date TEXT, end_date TEXT, json TEXT, fetched_at TEXT,
            PRIMARY KEY (kind, start_date, end_date));
        """
    )
    return db


def client() -> GarminPersonalApiClient:
    if not KEY_FILE.exists() or not KEY_FILE.read_text().strip():
        sys.exit(f"No key yet. Paste your Garmin Personal API key into {KEY_FILE}, save, and rerun.")
    api_key = resolve_api_key(key_file=KEY_FILE)
    with PersonalApiAuthenticator(bearer_token_cache_file=TOKEN_CACHE) as auth:
        token = auth.obtain_token(api_key)
    return GarminPersonalApiClient(token.access_token)


def summarize(a: dict) -> dict:
    return {
        "id": a.get("activityId"),
        "start_local": a.get("startTimeLocal"),
        "type": (a.get("activityType") or {}).get("typeKey"),
        "name": a.get("activityName"),
        "duration_s": a.get("duration"),
        "distance_m": a.get("distance"),
    }


def cmd_test() -> None:
    with client() as c:
        print("Token OK.")
        profile = c.get_user_profile_settings()
        print("Profile settings fields:", len(profile) if isinstance(profile, dict) else type(profile).__name__)
        acts = c.search_activities(start=0, limit=5) or []
        print(f"Last {len(acts)} activities:")
        for a in acts:
            s = summarize(a)
            km = (s["distance_m"] or 0) / 1000
            mins = (s["duration_s"] or 0) / 60
            print(f"  {s['start_local']}  {s['type']:<22} {mins:6.1f} min  {km:6.2f} km  id={s['id']}")


def pull_activities(c: GarminPersonalApiClient, db: sqlite3.Connection, start: date, end: date, max_files: int) -> None:
    offset, page, new, files = 0, 50, 0, 0
    while True:
        acts = c.search_activities(start=offset, limit=page, start_date=start, end_date=end) or []
        time.sleep(PAUSE_S)
        for a in acts:
            s = summarize(a)
            if s["id"] is None:
                continue
            row = db.execute("SELECT fit_path FROM activities WHERE id=?", (s["id"],)).fetchone()
            if row is None:
                db.execute(
                    "INSERT INTO activities VALUES (?,?,?,?,?,?,?,?,datetime('now'))",
                    (s["id"], s["start_local"], s["type"], s["name"], s["duration_s"], s["distance_m"], None, json.dumps(a)),
                )
                new += 1
            fit_path = row[0] if row else None
            if not fit_path and files < max_files:
                fit_path = download_fit(c, s["id"])
                db.execute("UPDATE activities SET fit_path=? WHERE id=?", (fit_path, s["id"]))
                files += 1
                time.sleep(PAUSE_S)
        db.commit()
        if len(acts) < page:
            break
        offset += page
    print(f"Activities: {new} new, {files} FIT files downloaded.")


def download_fit(c: GarminPersonalApiClient, activity_id: int) -> str | None:
    try:
        blob = c.download_activity(activity_id)
    except Exception as exc:  # keep going; the cable is the fallback
        print(f"  FIT download failed for {activity_id}: {exc}")
        return None
    out = FIT_DIR / str(activity_id)
    out.mkdir(exist_ok=True)
    with zipfile.ZipFile(io.BytesIO(blob)) as z:
        z.extractall(out)
    fits = sorted(out.glob("*.fit"))
    return str(fits[0].relative_to(ROOT)) if fits else str(out.relative_to(ROOT))


DAILY = {
    "sleep_summaries": lambda c, a, b: c.get_daily_sleep_summaries(a, b),
    "hrv_summaries": lambda c, a, b: c.get_daily_hrv_summaries(a, b),
    "daily_summaries": lambda c, a, b: c.get_daily_summaries(a, b),
    "body_battery": lambda c, a, b: c.get_daily_body_battery(a, b),
    # library 1.0.0 has no wrapper yet; same path as Garmin's README
    "vo2_max": lambda c, a, b: c.get(f"/metrics-service/metrics/maxmet/daily/{a.isoformat()}/{b.isoformat()}"),
    "stress": lambda c, a, b: c.get_daily_stress(a, b),
}


def pull_daily(c: GarminPersonalApiClient, db: sqlite3.Connection, start: date, end: date) -> None:
    done = 0
    cur = start
    while cur <= end:
        chunk_end = min(cur + timedelta(days=CHUNK_DAYS - 1), end)
        is_recent = chunk_end >= date.today() - timedelta(days=2)  # refresh recent days every run
        for kind, fn in DAILY.items():
            key = (kind, cur.isoformat(), chunk_end.isoformat())
            if not is_recent and db.execute("SELECT 1 FROM daily WHERE kind=? AND start_date=? AND end_date=?", key).fetchone():
                continue
            try:
                payload = fn(c, cur, chunk_end)
            except Exception as exc:
                print(f"  {kind} {cur}..{chunk_end} failed: {exc}")
                payload = None
            if payload is not None:
                db.execute("INSERT OR REPLACE INTO daily VALUES (?,?,?,?,datetime('now'))", (*key, json.dumps(payload)))
                done += 1
            time.sleep(PAUSE_S)
        db.commit()
        cur = chunk_end + timedelta(days=1)
    print(f"Daily health: {done} chunks stored.")


def cmd_pull(days: int, max_files: int) -> None:
    end = date.today()
    start = end - timedelta(days=days - 1)
    db = connect_db()
    with client() as c:
        pull_activities(c, db, start, end, max_files)
        pull_daily(c, db, start, end)
    n = db.execute("SELECT COUNT(*), MIN(start_local), MAX(start_local) FROM activities").fetchone()
    print(f"Database: {n[0]} activities from {n[1]} to {n[2]} ({DB_PATH.relative_to(ROOT)})")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("test")
    pp = sub.add_parser("pull")
    pp.add_argument("--days", type=int, default=7)
    pp.add_argument("--max-files", type=int, default=20)
    args = p.parse_args()
    cmd_test() if args.cmd == "test" else cmd_pull(args.days, args.max_files)
