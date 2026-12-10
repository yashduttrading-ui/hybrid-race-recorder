import Toybox.Application;
import Toybox.Lang;

// Station codes are written into the FIT file. Never renumber them; only add new codes at the end.
module Stations {
    const RUN = 1;
    const SKI = 2;
    const SLED_PUSH = 3;
    const SLED_PULL = 4;
    const BURPEE = 5;
    const ROW = 6;
    const FARMERS = 7;
    const LUNGES = 8;
    const WALL_BALLS = 9;
    const PARTNER = 10;
    const OTHER = 11;
    // 12+ = gym exercises, added 2026-12-01
    const SQUATS = 12;
    const THRUSTERS = 14;
    const REST = 23;

    const NAMES = ["?", "Run", "Ski", "Sled Push", "Sled Pull", "Burpee BJ", "Row", "Farmers", "Lunges", "Wall Balls", "Partner", "Other",
        "Squats", "Deadlift", "Thrusters", "KB Swings", "Box Jumps", "Push-ups", "Pull-ups", "Core", "Bike", "Stairs", "Jump Rope", "Rest"];
    // Short names for small screens
    const SHORT = ["?", "Run", "Ski", "Push", "Pull", "BBJ", "Row", "Carry", "Lunge", "WB", "Partner", "Other",
        "Squat", "Deadlift", "Thruster", "KB", "Box", "Push-up", "Pull-up", "Core", "Bike", "Stairs", "Rope", "Rest"];
    // One colour per station. The MARQ screen shows 64 colours: each channel is 00, 55, AA or FF.
    const COLORS = [0xAAAAAA, 0x00AAFF, 0x55FFFF, 0xFF5555, 0xFFAA55, 0xFF5500, 0x00FFAA, 0xFFAA00, 0xAA55FF, 0xFF0055, 0x555555, 0xFFFFFF,
        0xAA5500, 0xAA0000, 0xFF00AA, 0xFFFF00, 0x55FF00, 0x5555FF, 0x00AAAA, 0xAAAA00, 0x00FF55, 0xAA00FF, 0xFFFF55, 0x0055AA];
    // Order in the "Today's exercises" list: Run, the 8 race stations in race order, gym exercises, then Rest/Partner/Other.
    const ALL = [1, 2, 3, 4, 5, 6, 7, 8, 9, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 10, 11];
    // Default ticks suit a gym without a ski machine or sleds
    const DEFAULT_ON = [1, 5, 6, 7, 8, 9, 10, 11];

    // Race format: 8 x (1 km run + station), same order and distances for Singles and Doubles.
    const RACE = [1, 2, 1, 3, 1, 4, 1, 5, 1, 6, 1, 7, 1, 8, 1, 9];

    // How the watch measures progress for each exercise
    const P_NONE = 0;     // time only
    const P_RUN = 1;      // steps x running step length
    const P_CARRY = 2;    // steps x walking step length (rough: arms barely move)
    const P_REPS = 3;     // reps
    const P_STROKES = 4;  // strokes (the machine shows the real distance)
    const P_REPS_M = 5;   // reps x metres per rep

    const MODE_TRAINING = 1;
    const MODE_RACE = 2;

    function name(code as Number) as String {
        if (code < 0 || code >= NAMES.size()) {
            return "?";
        }
        return NAMES[code] as String;
    }

    function shortName(code as Number) as String {
        if (code < 0 || code >= SHORT.size()) {
            return "?";
        }
        return SHORT[code] as String;
    }

    function color(code as Number) as Number {
        if (code < 0 || code >= COLORS.size()) {
            return 0xFFFFFF;
        }
        return COLORS[code] as Number;
    }

    function kind(code as Number) as Number {
        if (code == RUN) { return P_RUN; }
        if (code == FARMERS) { return P_CARRY; }
        if (code == BURPEE || code == LUNGES) { return P_REPS_M; }
        if (code == WALL_BALLS || code == SQUATS || code == THRUSTERS) { return P_REPS; }
        if (code == ROW || code == SKI) { return P_STROKES; }
        return P_NONE;
    }

    // Rep counter settings, tuned on one real session (1 Dec 2026) at 25 Hz:
    // [fast smoothing s, slow smoothing s, trigger g, re-arm g, min seconds between reps]
    // Wall balls and Ski are NOT tuned yet (no recordings).
    function counterParams(code as Number) as Array<Float>? {
        if (code == RUN) { return [0.04, 0.8, 0.25, -0.1, 0.25] as Array<Float>; }
        if (code == FARMERS) { return [0.05, 0.8, 0.08, -0.05, 0.4] as Array<Float>; }
        if (code == BURPEE) { return [0.25, 3.0, 0.6, -0.1, 3.0] as Array<Float>; }
        if (code == ROW) { return [0.3, 4.0, 0.12, -0.08, 1.2] as Array<Float>; }
        if (code == SKI) { return [0.3, 4.0, 0.12, -0.08, 1.0] as Array<Float>; }
        // Lunges retuned 10 Dec 2026 on two walks of known length (40 m, 80 m): the old setting counted the
        // way down and the way up of most lunges. These give 38 and 83, about one per metre.
        if (code == LUNGES) { return [0.55, 4.0, 0.09, -0.06, 2.0] as Array<Float>; }
        if (code == SQUATS || code == THRUSTERS) { return [0.4, 4.0, 0.08, -0.06, 1.2] as Array<Float>; }
        if (code == WALL_BALLS) { return [0.25, 3.0, 0.35, -0.1, 1.5] as Array<Float>; }
        return null;
    }

    // Race target in metres (or reps for wall balls); 0 = none
    function raceTarget(code as Number) as Number {
        if (code == RUN || code == SKI || code == ROW) { return 1000; }
        if (code == SLED_PUSH || code == SLED_PULL) { return 50; }
        if (code == BURPEE) { return 80; }
        if (code == FARMERS) { return 200; }
        if (code == LUNGES || code == WALL_BALLS) { return 100; }
        return 0;
    }

    function targetText(code as Number) as String {
        if (code == RUN) { return "1 KM"; }
        if (code == WALL_BALLS) { return "100 REPS"; }
        var t = raceTarget(code);
        return t > 0 ? t.format("%d") + " M" : "";
    }

    // Can the watch tell when this one is done? Machines show their own distance; sleds can't be measured.
    function watchKnowsDone(code as Number) as Boolean {
        return code == RUN || code == BURPEE || code == FARMERS || code == LUNGES || code == WALL_BALLS;
    }

    // Burpee: starting guess. Lunges: calibrated 10 Dec 2026 (40 m and 80 m walks, about one lunge per metre).
    function metresPerRep(code as Number) as Float {
        if (code == BURPEE) { return 1.75; }
        if (code == LUNGES) { return 1.0; }
        return 0.0;
    }

    // Ticked stations, Run always first and always included.
    function ticked() as Array<Number> {
        var saved = Application.Storage.getValue("ticked");
        var src = (saved == null) ? DEFAULT_ON : saved as Array<Number>;
        var out = [RUN] as Array<Number>;
        for (var i = 0; i < src.size(); i++) {
            if (src[i] != RUN) {
                out.add(src[i]);
            }
        }
        return out;
    }

    function setTicked(t as Array<Number>) as Void {
        Application.Storage.setValue("ticked", t);
    }

    function savedMode() as Number {
        return Application.Storage.getValue("mode") == MODE_RACE ? MODE_RACE : MODE_TRAINING;
    }

    function saveMode(m as Number) as Void {
        Application.Storage.setValue("mode", m);
    }

    function savedDoubles() as Boolean {
        return Application.Storage.getValue("doubles") == true;
    }

    function saveDoubles(on as Boolean) as Void {
        Application.Storage.setValue("doubles", on);
    }
}
