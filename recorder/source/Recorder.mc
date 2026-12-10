import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Attention;
import Toybox.FitContributor;
import Toybox.Lang;
import Toybox.Sensor;
import Toybox.SensorLogging;
import Toybox.System;
import Toybox.Timer;
import Toybox.UserProfile;
import Toybox.WatchUi;

// Records one session in either mode.
//   Training: you pick the exercises. START ends an exercise and starts a timed break (a Rest lap);
//             picking the next exercise ends the break. BACK switches straight away (no break).
//             The workout is only saved through "Finish workout", so it is always ONE activity.
//   Race: fixed race order (Run 1, Ski, Run 2 ... Wall Balls). BACK goes straight to the next one.
// FIT output per second: station, segment, partner flag, live reps, estimated metres.
// Per lap: the lap's final station, reps, estimated metres. Per session: mode, break seconds, work seconds.
// Raw accelerometer is logged into the same file so the Mac can learn each station's movement.
class Recorder {
    var session = null;
    var logger = null;
    var mode as Number = Stations.MODE_TRAINING;
    var doubles as Boolean = false;
    var station as Number = 0;
    var segId as Number = 0;
    var raceIdx as Number = 0;
    var lastStation as Number = 0;
    var partner as Boolean = false;
    var finished as Boolean = false;
    var hasRawMotion as Boolean = false;
    var liveMotion as Boolean = false;
    var flashUntil as Number = 0;
    var doneUntil as Number = 0;
    var doneAlerted as Boolean = false;
    var counter as RepCounter;
    // breaks (Rest segments): time of the ones already closed, and the exercise before the current break
    var breakMs as Number = 0;
    var beforeBreak as Number = Stations.RUN;
    // shown once after saving: total, break and work seconds
    var showSummary as Boolean = false;
    var sumTotal as Number = 0;
    var sumBreak as Number = 0;
    var sumTraining as Boolean = true;
    // tests only: fixed timer value in ms instead of the activity timer
    var clockOverrideMs = null;
    hidden var _stationField = null;
    hidden var _segField = null;
    hidden var _lapStationField = null;
    hidden var _partnerField = null;
    hidden var _repsField = null;
    hidden var _metresField = null;
    hidden var _lapRepsField = null;
    hidden var _lapMetresField = null;
    hidden var _modeField = null;
    hidden var _breakField = null;
    hidden var _workField = null;
    hidden var _segStartTimerMs as Number = 0;
    hidden var _timer = null;
    // kept so "Back one step" in race mode can restore the previous segment
    hidden var _prevSegStartMs as Number = 0;
    hidden var _prevCount as Number = 0;
    hidden var _prevDoneAlerted as Boolean = false;

    function initialize() {
        counter = new RepCounter();
        mode = Stations.savedMode();
        doubles = Stations.savedDoubles();
    }

    function isActive() as Boolean {
        return session != null;
    }

    function isRecording() as Boolean {
        return session != null && session.isRecording();
    }

    function isRace() as Boolean {
        return mode == Stations.MODE_RACE;
    }

    // Race mode ignores firstStation and starts with Run 1.
    function begin(firstStation as Number) as Void {
        finished = false;
        showSummary = false;
        breakMs = 0;
        beforeBreak = Stations.RUN;
        if (Toybox has :SensorLogging) {
            try {
                logger = new SensorLogging.SensorLogger({:accelerometer => {:enabled => true}});
                hasRawMotion = true;
            } catch (e) {
                logger = null;
                hasRawMotion = false;
            }
        }
        // FIT sport 10 = training, sub-sport 26 = cardio training (numbers work on every API level)
        var opts = {:name => isRace() ? "Hybrid Race" : "Hybrid Training", :sport => 10 as Activity.Sport, :subSport => 26 as Activity.SubSport};
        if (logger != null) {
            opts[:sensorLogger] = logger;
        }
        session = ActivityRecording.createSession(opts);
        _stationField = session.createField("station", 0, FitContributor.DATA_TYPE_UINT8, {:mesgType => FitContributor.MESG_TYPE_RECORD});
        _segField = session.createField("segment", 1, FitContributor.DATA_TYPE_UINT16, {:mesgType => FitContributor.MESG_TYPE_RECORD});
        _lapStationField = session.createField("lap_station", 2, FitContributor.DATA_TYPE_UINT8, {:mesgType => FitContributor.MESG_TYPE_LAP});
        _partnerField = session.createField("partner", 3, FitContributor.DATA_TYPE_UINT8, {:mesgType => FitContributor.MESG_TYPE_RECORD});
        _repsField = session.createField("reps", 4, FitContributor.DATA_TYPE_UINT16, {:mesgType => FitContributor.MESG_TYPE_RECORD});
        _metresField = session.createField("est_m", 5, FitContributor.DATA_TYPE_UINT16, {:mesgType => FitContributor.MESG_TYPE_RECORD, :units => "m"});
        _lapRepsField = session.createField("lap_reps", 6, FitContributor.DATA_TYPE_UINT16, {:mesgType => FitContributor.MESG_TYPE_LAP});
        _lapMetresField = session.createField("lap_est_m", 7, FitContributor.DATA_TYPE_UINT16, {:mesgType => FitContributor.MESG_TYPE_LAP, :units => "m"});
        // 1 = training, 2 = race singles, 3 = race doubles
        _modeField = session.createField("mode", 8, FitContributor.DATA_TYPE_UINT8, {:mesgType => FitContributor.MESG_TYPE_SESSION});
        _modeField.setData(isRace() ? (doubles ? 3 : 2) : 1);
        // added 10 Dec 2026: seconds spent in breaks (Rest laps) and the rest of the timer time
        _breakField = session.createField("break_s", 9, FitContributor.DATA_TYPE_UINT16, {:mesgType => FitContributor.MESG_TYPE_SESSION, :units => "s"});
        _workField = session.createField("work_s", 10, FitContributor.DATA_TYPE_UINT16, {:mesgType => FitContributor.MESG_TYPE_SESSION, :units => "s"});
        Sensor.setEnabledSensors([Sensor.SENSOR_HEARTRATE]);
        startLiveMotion();
        segId = 1;
        raceIdx = 0;
        partner = false;
        setStation(isRace() ? Stations.RACE[0] as Number : firstStation);
        session.start();
        _segStartTimerMs = 0;
        _timer = new Timer.Timer();
        _timer.start(method(:onTick), 1000, true);
        buzz();
    }

    hidden function startLiveMotion() as Void {
        if (!(Sensor has :registerSensorDataListener)) {
            liveMotion = false;
            return;
        }
        try {
            Sensor.registerSensorDataListener(method(:onAccel), {:period => 1, :accelerometer => {:enabled => true, :sampleRate => 25}});
            liveMotion = true;
        } catch (e) {
            liveMotion = false;
        }
    }

    function onAccel(data as Sensor.SensorData) as Void {
        var a = data.accelerometerData;
        if (a != null) {
            counter.feedXYZ(a.x, a.y, a.z);
        }
    }

    function onTick() as Void {
        if (session != null) {
            _repsField.setData(counter.count);
            _metresField.setData(metres());
            checkDone();
        }
        WatchUi.requestUpdate();
    }

    hidden function setStation(code as Number) as Void {
        station = code;
        if (code != Stations.RUN && code != Stations.PARTNER && code != Stations.REST) {
            lastStation = code;
        }
        counter.configure(Stations.counterParams(code));
        counter.hold = !isRecording() && session != null && segId > 1;
        doneAlerted = false;
        partner = false;
        _stationField.setData(code);
        _segField.setData(segId);
        _lapStationField.setData(code);
        _partnerField.setData(0);
    }

    hidden function closeLap() as Void {
        _lapStationField.setData(station);
        _lapRepsField.setData(counter.count);
        _lapMetresField.setData(metres());
    }

    // New segment: closes the current lap with its final label, then starts the next.
    function switchTo(code as Number) as Void {
        if (session == null) {
            return;
        }
        _prevSegStartMs = _segStartTimerMs;
        _prevCount = counter.count;
        _prevDoneAlerted = doneAlerted;
        if (station == Stations.REST) {
            breakMs += timerMs() - _segStartTimerMs;
        } else if (code == Stations.REST) {
            beforeBreak = station;
        }
        closeLap();
        session.addLap();
        segId += 1;
        _segStartTimerMs = timerMs();
        setStation(code);
        buzz();
    }

    // ---- breaks (training) ----

    function onBreak() as Boolean {
        return session != null && station == Stations.REST;
    }

    // START during an exercise: close it and time the break until the next exercise is picked.
    function startBreak() as Void {
        if (session != null && !finished && station != Stations.REST) {
            switchTo(Stations.REST);
        }
    }

    // All break time so far, including the break running now
    function breakSeconds() as Number {
        var ms = breakMs;
        if (onBreak()) {
            ms += timerMs() - _segStartTimerMs;
        }
        return ms < 0 ? 0 : ms / 1000;
    }

    // Wrong label: fix the current segment without starting a new lap.
    function relabel(code as Number) as Void {
        if (session != null) {
            var keep = counter.count;
            setStation(code);
            counter.count = keep;
        }
    }

    // ---- race mode ----

    function raceTotal() as Number {
        return Stations.RACE.size();
    }

    function isLastRaceStep() as Boolean {
        return raceIdx >= Stations.RACE.size() - 1;
    }

    // Code of the next race step, or 0 after Wall Balls (finish line)
    function raceNext() as Number {
        if (isLastRaceStep()) {
            return 0;
        }
        return Stations.RACE[raceIdx + 1] as Number;
    }

    // BACK in race mode: straight to the next step, or finish after Wall Balls.
    function raceAdvance() as Void {
        if (session == null || finished) {
            return;
        }
        if (isLastRaceStep()) {
            finish();
            return;
        }
        raceIdx += 1;
        switchTo(Stations.RACE[raceIdx] as Number);
    }

    // Pressed BACK by mistake: go back to the previous step and carry on timing it.
    function raceBackOne() as Void {
        if (session == null || raceIdx == 0) {
            return;
        }
        raceIdx -= 1;
        setStation(Stations.RACE[raceIdx] as Number);
        _segStartTimerMs = _prevSegStartMs;
        counter.count = _prevCount;
        doneAlerted = _prevDoneAlerted;
        buzz();
    }

    // Run number (1-8) for a run step, station number (1-8) for a station step
    function raceNumber() as Number {
        return raceIdx / 2 + 1;
    }

    // Doubles: DOWN during a station marks who is working. Runs are done together.
    function togglePartner() as Boolean {
        if (session == null || !isRace() || !doubles || station == Stations.RUN || finished) {
            return false;
        }
        partner = !partner;
        counter.hold = partner || !isRecording();
        _partnerField.setData(partner ? 1 : 0);
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(60, 120)]);
        }
        return true;
    }

    function finish() as Void {
        if (session == null) {
            return;
        }
        closeLap();
        if (session.isRecording()) {
            session.stop();
        }
        finished = true;
        counter.hold = true;
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(100, 400), new Attention.VibeProfile(0, 150), new Attention.VibeProfile(100, 400)]);
        }
    }

    // ---- progress ----

    // Estimated metres for the current segment (0 when the watch can't estimate it)
    function metres() as Number {
        var k = Stations.kind(station);
        if (k == Stations.P_RUN) {
            return (counter.count * stepLength(true)).toNumber();
        }
        if (k == Stations.P_CARRY) {
            return (counter.count * stepLength(false)).toNumber();
        }
        if (k == Stations.P_REPS_M) {
            return (counter.count * Stations.metresPerRep(station)).toNumber();
        }
        return 0;
    }

    // Running/walking step length from the watch's own profile, else a starting guess
    function stepLength(running as Boolean) as Float {
        var v = null;
        try {
            var p = UserProfile.getProfile();
            v = running ? p.runningStepLength : p.walkingStepLength;
        } catch (e) {
            v = null;
        }
        if (v != null && v >= 300 && v <= 2500) {
            return v / 1000.0;
        }
        return running ? 1.05 : 0.75;
    }

    // 0..1 towards the race target, or -1 when there is nothing to measure
    function progress() as Float {
        var t = Stations.raceTarget(station);
        if (t <= 0 || !Stations.watchKnowsDone(station)) {
            return -1.0;
        }
        var v = (station == Stations.WALL_BALLS) ? counter.count : metres();
        return v.toFloat() / t;
    }

    // Race only: buzz once when the estimate says this step is done.
    // Doubles stations are shared with the partner, so only runs get the alert there.
    hidden function checkDone() as Void {
        if (!isRace() || finished || doneAlerted || !isRecording()) {
            return;
        }
        if (doubles && station != Stations.RUN) {
            return;
        }
        if (progress() >= 1.0) {
            doneAlerted = true;
            doneUntil = System.getTimer() + 4000;
            if (Attention has :vibrate) {
                Attention.vibrate([new Attention.VibeProfile(100, 200), new Attention.VibeProfile(0, 120),
                    new Attention.VibeProfile(100, 200), new Attention.VibeProfile(0, 120), new Attention.VibeProfile(100, 200)]);
            }
            WatchUi.requestUpdate();
        }
    }

    // ---- pause / save ----

    function pause() as Void {
        if (isRecording()) {
            session.stop();
        }
        counter.hold = true;
    }

    function resume() as Void {
        if (session != null && !session.isRecording()) {
            session.start();
        }
        finished = false;
        counter.hold = partner;
    }

    function save() as Void {
        if (session == null) {
            return;
        }
        if (!finished) {
            closeLap();
        }
        sumTotal = totalSeconds();
        sumBreak = breakSeconds();
        sumTraining = !isRace();
        _breakField.setData(sumBreak);
        _workField.setData(sumTotal - sumBreak);
        if (session.isRecording()) {
            session.stop();
        }
        session.save();
        cleanup();
        showSummary = true;
    }

    function discard() as Void {
        if (session == null) {
            return;
        }
        if (session.isRecording()) {
            session.stop();
        }
        session.discard();
        cleanup();
    }

    hidden function cleanup() as Void {
        session = null;
        logger = null;
        finished = false;
        if (liveMotion) {
            Sensor.unregisterSensorDataListener();
            liveMotion = false;
        }
        counter.configure(null);
        if (_timer != null) {
            _timer.stop();
            _timer = null;
        }
    }

    // Never lose a workout if the app is closed while recording.
    function shutdown() as Void {
        if (session != null) {
            save();
        }
    }

    function buzz() as Void {
        flashUntil = System.getTimer() + 1500;
        WatchUi.requestUpdate();
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(80, 250)]);
        }
    }

    function timerMs() as Number {
        if (clockOverrideMs != null) {
            return clockOverrideMs as Number;
        }
        var info = Activity.getActivityInfo();
        if (info != null && info.timerTime != null) {
            return info.timerTime as Number;
        }
        return 0;
    }

    function segSeconds() as Number {
        var s = (timerMs() - _segStartTimerMs) / 1000;
        return s < 0 ? 0 : s;
    }

    function totalSeconds() as Number {
        return timerMs() / 1000;
    }

    function heartRate() {
        var info = Activity.getActivityInfo();
        return (info != null) ? info.currentHeartRate : null;
    }

    // Training mode: after a station the next thing is usually a run. After a run, offer the next ticked station.
    // During a break, suggest what comes after the exercise before the break.
    function suggestNext() as Number {
        var cur = (station == Stations.REST) ? beforeBreak : station;
        if (cur != Stations.RUN) {
            return Stations.RUN;
        }
        var t = Stations.ticked();
        var i = t.indexOf(lastStation);
        for (var k = 1; k <= t.size(); k++) {
            var c = t[(i + k) % t.size()];
            if (c != Stations.RUN && c != Stations.PARTNER && c != Stations.REST) {
                return c;
            }
        }
        return Stations.RUN;
    }
}
