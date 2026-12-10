import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

// Run with: monkeyc --unit-test ... then monkeydo <prg> <device> -t

(:test)
function testSuggestNext(logger as Logger) as Boolean {
    Stations.setTicked(Stations.DEFAULT_ON);
    var rec = new Recorder();
    rec.station = Stations.RUN;
    rec.lastStation = 6; // Row
    var next = rec.suggestNext();
    logger.debug("after Row then Run, suggest " + Stations.name(next));
    Test.assertEqualMessage(next, 7, "expected Farmers after Row in the default list");
    rec.station = 7;
    Test.assertEqualMessage(rec.suggestNext(), Stations.RUN, "after a station, suggest Run");
    return true;
}

(:test)
function testTickedAlwaysHasRun(logger as Logger) as Boolean {
    Stations.setTicked([6, 9]);
    var t = Stations.ticked();
    Test.assertEqualMessage(t[0], Stations.RUN, "Run must be first");
    Test.assertEqualMessage(t.size(), 3, "Run + Row + Wall Balls");
    Stations.setTicked(Stations.DEFAULT_ON);
    return true;
}

(:test)
function testNewExercisesHaveNamesAndColours(logger as Logger) as Boolean {
    Test.assertEqualMessage(Stations.NAMES.size(), Stations.COLORS.size(), "one colour per name");
    for (var i = 0; i < Stations.ALL.size(); i++) {
        var c = Stations.ALL[i] as Number;
        Test.assertMessage(!Stations.name(c).equals("?"), "named: " + c);
    }
    Test.assertEqualMessage(Stations.name(12), "Squats", "code 12 = Squats");
    Test.assertEqualMessage(Stations.name(23), "Rest", "code 23 = Rest");
    // old codes must keep their meaning (they are inside saved FIT files)
    Test.assertEqualMessage(Stations.name(5), "Burpee BJ", "code 5 unchanged");
    Test.assertEqualMessage(Stations.name(11), "Other", "code 11 unchanged");
    return true;
}

(:test)
function testTrainingSessionRecordsLabels(logger as Logger) as Boolean {
    var rec = new Recorder();
    rec.mode = Stations.MODE_TRAINING;
    rec.begin(Stations.RUN);
    logger.debug("raw motion logging: " + rec.hasRawMotion + ", live motion: " + rec.liveMotion);
    rec.switchTo(9);   // Wall Balls
    rec.relabel(12);   // actually Squats
    rec.switchTo(Stations.RUN);
    Test.assertEqualMessage(rec.segId, 3, "three segments");
    Test.assertEqualMessage(rec.station, Stations.RUN, "back on Run");
    Test.assertEqualMessage(rec.lastStation, 12, "fixed label remembered");
    rec.save();
    Test.assertMessage(!rec.isActive(), "session closed after save");
    return true;
}

(:test)
function testRaceRunsInOrderAndFinishes(logger as Logger) as Boolean {
    var rec = new Recorder();
    rec.mode = Stations.MODE_RACE;
    rec.doubles = false;
    rec.begin(Stations.OTHER); // ignored in race mode
    Test.assertEqualMessage(rec.station, Stations.RUN, "race starts with Run 1");
    Test.assertEqualMessage(rec.raceNext(), Stations.SKI, "then Ski");
    var seen = [rec.station] as Array<Number>;
    for (var i = 0; i < 15; i++) {
        rec.raceAdvance();
        seen.add(rec.station);
    }
    logger.debug("race order: " + seen);
    Test.assertEqualMessage(rec.station, Stations.WALL_BALLS, "last step is Wall Balls");
    Test.assertEqualMessage(rec.raceNumber(), 8, "station 8 of 8");
    Test.assertEqualMessage(rec.raceNext(), 0, "after Wall Balls comes the finish");
    Test.assertMessage(!rec.finished, "not finished until BACK after Wall Balls");
    rec.raceAdvance();
    Test.assertMessage(rec.finished, "finished");
    Test.assertMessage(!rec.isRecording(), "timer stopped at the finish");
    Test.assertEqualMessage(rec.segId, 16, "16 segments: 8 runs + 8 stations");
    rec.save();
    return true;
}

(:test)
function testRaceBackOneStep(logger as Logger) as Boolean {
    var rec = new Recorder();
    rec.mode = Stations.MODE_RACE;
    rec.begin(Stations.RUN);
    rec.raceAdvance(); // Ski
    rec.raceAdvance(); // Run 2
    rec.raceAdvance(); // Sled Push (pressed by mistake)
    rec.raceBackOne();
    Test.assertEqualMessage(rec.station, Stations.RUN, "back on Run 2");
    Test.assertEqualMessage(rec.raceNumber(), 2, "run 2");
    Test.assertEqualMessage(rec.raceNext(), Stations.SLED_PUSH, "Sled Push still next");
    rec.discard();
    return true;
}

(:test)
function testDoublesPartnerToggle(logger as Logger) as Boolean {
    var rec = new Recorder();
    rec.mode = Stations.MODE_RACE;
    rec.doubles = true;
    rec.begin(Stations.RUN);
    Test.assertMessage(!rec.togglePartner(), "no partner toggle during a run");
    rec.raceAdvance(); // Ski
    Test.assertMessage(rec.togglePartner(), "toggle works at a station");
    Test.assertMessage(rec.partner, "partner working");
    Test.assertMessage(rec.counter.hold, "my reps paused while partner works");
    rec.togglePartner();
    Test.assertMessage(!rec.partner, "me again");
    rec.raceAdvance(); // Run 2
    Test.assertMessage(!rec.partner, "partner flag resets on a new step");
    rec.discard();
    // singles: no toggle
    var solo = new Recorder();
    solo.mode = Stations.MODE_RACE;
    solo.doubles = false;
    solo.begin(Stations.RUN);
    solo.raceAdvance();
    Test.assertMessage(!solo.togglePartner(), "no partner in singles");
    solo.discard();
    return true;
}

// Feed a clean wave at a known rate and check the counter finds the right number of reps.
function feedWave(c as RepCounter, perMin as Float, ampG as Float, seconds as Number) as Void {
    var n = seconds * 25;
    for (var i = 0; i < n; i++) {
        var t = i / 25.0;
        c.feed((1.0 + ampG * Math.sin(2 * Math.PI * perMin / 60.0 * t)).toFloat());
    }
}

(:test)
function testCounterRunningSteps(logger as Logger) as Boolean {
    var c = new RepCounter();
    c.configure(Stations.counterParams(Stations.RUN));
    feedWave(c, 157.0, 0.8, 60);
    logger.debug("run steps in 60 s at 157/min: " + c.count);
    Test.assertMessage(c.count >= 150 && c.count <= 160, "about 157 steps, got " + c.count);
    return true;
}

(:test)
function testCounterRowStrokes(logger as Logger) as Boolean {
    var c = new RepCounter();
    c.configure(Stations.counterParams(Stations.ROW));
    feedWave(c, 36.0, 0.5, 60);
    logger.debug("row strokes in 60 s at 36/min: " + c.count);
    Test.assertMessage(c.count >= 33 && c.count <= 37, "about 36 strokes, got " + c.count);
    return true;
}

(:test)
function testCounterBurpeesAndStillness(logger as Logger) as Boolean {
    var c = new RepCounter();
    c.configure(Stations.counterParams(Stations.BURPEE));
    feedWave(c, 0.0, 0.0, 30); // standing still
    Test.assertEqualMessage(c.count, 0, "no reps while still");
    feedWave(c, 10.0, 1.5, 60); // one burpee every 6 s
    logger.debug("burpees in 60 s at 10/min: " + c.count);
    Test.assertMessage(c.count >= 9 && c.count <= 11, "about 10 burpees, got " + c.count);
    c.hold = true;
    var before = c.count;
    feedWave(c, 10.0, 1.5, 30);
    Test.assertEqualMessage(c.count, before, "no counting while on hold (partner working)");
    return true;
}

(:test)
function testRaceDoneEstimate(logger as Logger) as Boolean {
    var rec = new Recorder();
    rec.mode = Stations.MODE_RACE;
    rec.doubles = false;
    rec.begin(Stations.RUN);
    var stride = rec.stepLength(true);
    rec.counter.count = (1000.0 / stride).toNumber() + 1;
    logger.debug("step length " + stride + " m, progress " + rec.progress());
    Test.assertMessage(rec.progress() >= 1.0, "1 km reached after enough steps");
    rec.raceAdvance(); // Ski: machine shows distance, watch doesn't guess
    Test.assertMessage(rec.progress() < 0, "no done estimate on Ski");
    rec.discard();
    return true;
}

(:test)
function testBreaksAreTimedAndSummarised(logger as Logger) as Boolean {
    Stations.setTicked(Stations.DEFAULT_ON);
    var rec = new Recorder();
    rec.mode = Stations.MODE_TRAINING;
    rec.clockOverrideMs = 0;
    rec.begin(Stations.RUN);
    rec.clockOverrideMs = 360000;          // 6 min run
    rec.startBreak();
    Test.assertMessage(rec.onBreak(), "START during an exercise starts a break");
    Test.assertEqualMessage(rec.station, Stations.REST, "break is saved as a Rest lap");
    Test.assertEqualMessage(rec.segId, 2, "the run closed as its own lap");
    Test.assertEqualMessage(rec.suggestNext(), Stations.BURPEE, "after a run, suggest the next ticked station");
    Test.assertMessage(rec.isActive(), "still one workout");
    rec.clockOverrideMs = 450000;          // 90 s break
    Test.assertEqualMessage(rec.breakSeconds(), 90, "break clock");
    rec.switchTo(Stations.BURPEE);
    Test.assertMessage(!rec.onBreak(), "picking the next exercise ends the break");
    Test.assertEqualMessage(rec.breakMs, 90000, "90 s banked");
    rec.clockOverrideMs = 570000;          // 2 min burpees
    rec.startBreak();
    rec.startBreak();                      // a second press must not start a new lap
    Test.assertEqualMessage(rec.segId, 4, "run, break, burpees, break");
    Test.assertEqualMessage(rec.lastStation, Stations.BURPEE, "a break never counts as the last station");
    Test.assertEqualMessage(rec.suggestNext(), Stations.RUN, "after burpees + break, suggest Run");
    rec.clockOverrideMs = 600000;          // 30 s break, then finish
    rec.save();
    Test.assertMessage(!rec.isActive(), "saved");
    Test.assertMessage(rec.showSummary, "summary shows after saving");
    Test.assertEqualMessage(rec.sumTotal, 600, "total 10:00");
    Test.assertEqualMessage(rec.sumBreak, 120, "breaks 90 s + 30 s");
    Test.assertMessage(rec.sumTraining, "training summary");
    logger.debug("summary: total " + rec.sumTotal + " s, breaks " + rec.sumBreak + " s");
    return true;
}

(:test)
function testBreakRelabelledIsNotABreak(logger as Logger) as Boolean {
    var rec = new Recorder();
    rec.mode = Stations.MODE_TRAINING;
    rec.clockOverrideMs = 0;
    rec.begin(Stations.ROW);
    rec.clockOverrideMs = 120000;
    rec.startBreak();                      // START pressed by mistake mid-row
    rec.relabel(Stations.ROW);             // hold UP: it was still the row
    rec.clockOverrideMs = 200000;
    rec.switchTo(Stations.RUN);
    Test.assertEqualMessage(rec.breakMs, 0, "relabelled break is not counted");
    rec.discard();
    Test.assertMessage(!rec.showSummary, "no summary after discarding");
    return true;
}

(:test)
function testRaceSummaryHasNoBreaks(logger as Logger) as Boolean {
    var rec = new Recorder();
    rec.mode = Stations.MODE_RACE;
    rec.doubles = true;
    rec.clockOverrideMs = 0;
    rec.begin(Stations.RUN);
    rec.clockOverrideMs = 5400000;
    for (var i = 0; i < 16; i++) {
        rec.raceAdvance();
    }
    Test.assertMessage(rec.finished, "race finished");
    rec.save();
    Test.assertMessage(rec.showSummary && !rec.sumTraining, "race summary");
    Test.assertEqualMessage(rec.sumBreak, 0, "no breaks in race mode");
    Test.assertEqualMessage(rec.sumTotal, 5400, "1:30:00");
    return true;
}
