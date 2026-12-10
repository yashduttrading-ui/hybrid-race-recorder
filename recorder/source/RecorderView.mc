import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.UserProfile;
import Toybox.WatchUi;

// "Sweep" look. Works on every supported watch: each line picks the biggest font that fits its band.
//   ring    = station colour, sweeps once a minute like a stopwatch (a bar on square screens)
//   top     = station name in its colour, big segment timer
//   middle  = live count / estimate (race: against the target), DONE when the watch thinks it's done
//   bottom  = heart rate, total time, and what BACK switches to
//   switch  = whole screen flashes the new station's colour for a moment
//   break   = (training) BREAK with the break clock, all breaks so far, START = NEXT
//   summary = after saving: total, exercise time, break time and its share
class RecorderView extends WatchUi.View {
    hidden var _rec as Recorder;
    hidden var _zones = null;
    var antiAlias as Boolean = true;   // layout tests draw into a 2-colour buffer, which can't anti-alias
    const ZONE_COLORS = [0x555555, 0xAAAAAA, 0x00AAFF, 0x00FF00, 0xFFAA00, 0xFF0000];
    const BIG = [Graphics.FONT_NUMBER_HOT, Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_NUMBER_MILD, Graphics.FONT_LARGE, Graphics.FONT_MEDIUM];
    const MID = [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY];
    const SMALL = [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY];
    const TINY = [Graphics.FONT_TINY, Graphics.FONT_XTINY];
    const BREAK_COLOR = 0x55AAFF;

    function initialize(rec as Recorder) {
        View.initialize();
        _rec = rec;
        try {
            _zones = UserProfile.getHeartRateZones(UserProfile.HR_ZONE_SPORT_GENERIC);
        } catch (e) {
            _zones = null;
        }
    }

    function onUpdate(dc as Dc) as Void {
        if (antiAlias && dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (!_rec.isActive()) {
            if (_rec.showSummary) {
                drawSummary(dc);
            } else {
                drawReady(dc);
            }
        } else if (_rec.finished) {
            drawFinished(dc);
        } else if (System.getTimer() < _rec.flashUntil) {
            drawFlash(dc);
        } else {
            drawActive(dc);
        }
    }

    // Ring on round screens, a bar along the top on square ones. frac < 0 = full ring.
    hidden function drawRing(dc as Dc, color as Number, frac as Float) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var rw = UiKit.ringWidth(w);
        if (UiKit.isRound()) {
            var r = w / 2 - rw / 2 - 1;
            dc.setPenWidth(rw);
            dc.setColor(UiKit.dim(), Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(w / 2, h / 2, r);
            dc.setColor(UiKit.col(color), Graphics.COLOR_TRANSPARENT);
            if (frac < 0) {
                dc.drawCircle(w / 2, h / 2, r);
            } else if (frac > 0.01) {
                dc.drawArc(w / 2, h / 2, r, Graphics.ARC_CLOCKWISE, 90, 90 - (360 * frac).toNumber());
            }
            dc.setPenWidth(1);
        } else {
            var bh = rw / 2 + 2;
            dc.setColor(UiKit.dim(), Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(0, 0, w, bh);
            dc.setColor(UiKit.col(color), Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(0, 0, frac < 0 ? w : (w * frac).toNumber(), bh);
        }
    }

    // Training breaks show as BREAK (the lap is saved as Rest)
    hidden function isBreak() as Boolean {
        return !_rec.isRace() && _rec.station == Stations.REST;
    }

    hidden function labels() as Array<String> {
        if (isBreak()) {
            return ["BREAK", "BREAK"] as Array<String>;
        }
        return [Stations.name(_rec.station).toUpper(), Stations.shortName(_rec.station).toUpper()] as Array<String>;
    }

    hidden function drawActive(dc as Dc) as Void {
        var brk = isBreak();
        var color = brk ? BREAK_COLOR : Stations.color(_rec.station);
        var paused = !_rec.isRecording();
        var secs = _rec.segSeconds();
        var done = _rec.doneAlerted;

        if (paused) {
            drawRing(dc, Graphics.COLOR_RED, -1.0);
        } else if (done) {
            drawRing(dc, Graphics.COLOR_GREEN, -1.0);
        } else {
            drawRing(dc, color, (secs % 60) / 60.0);
        }

        var top;
        if (paused) {
            top = "PAUSED";
        } else if (_rec.isRace()) {
            top = (_rec.station == Stations.RUN ? "RUN " : "STATION ") + _rec.raceNumber() + "/8";
        } else {
            top = "SEG " + _rec.segId;
        }
        var topShort = _rec.isRace() && !paused ? _rec.raceNumber() + "/8" : top;
        UiKit.bandAlt(dc, [top, topShort] as Array<String>, TINY, 0.11, 0.18, paused ? Graphics.COLOR_RED : 0xAAAAAA);
        UiKit.bandAlt(dc, labels(), MID, 0.18, 0.30, color);
        UiKit.band(dc, clock(secs), BIG, 0.30, 0.53, Graphics.COLOR_WHITE);

        var line = progressLine();
        var lineColor = 0x55FFFF;
        if (brk) {
            line = "ALL BREAKS " + clock(_rec.breakSeconds());
            lineColor = BREAK_COLOR;
        } else if (_rec.partner) {
            line = "PARTNER WORKING";
            lineColor = 0xFFAA00;
        } else if (done) {
            line = "DONE  " + UiKit.backName() + " = NEXT";
            lineColor = Graphics.COLOR_GREEN;
        }
        if (!line.equals("")) {
            UiKit.bandAlt(dc, [line, shortLine()] as Array<String>, SMALL, 0.535, 0.625, lineColor);
        }

        drawHrAndTotal(dc, 0.625, 0.725);

        var next = _rec.isRace() ? _rec.raceNext() : _rec.suggestNext();
        var texts;
        if (brk && !paused) {
            texts = [UiKit.startName() + " = NEXT", UiKit.startName() + " NEXT", "NEXT"];
            next = -1;
        } else if (next == 0) {
            texts = [UiKit.backName() + " = FINISH", "FINISH"];
        } else {
            texts = ["NEXT " + Stations.name(next).toUpper(), Stations.name(next).toUpper(), Stations.shortName(next).toUpper()];
        }
        UiKit.bandAlt(dc, texts as Array<String>, TINY, 0.73, 0.82, next <= 0 ? Graphics.COLOR_WHITE : Stations.color(next));
    }

    // heart rate on the left (with a zone-coloured dot), total time on the right
    hidden function drawHrAndTotal(dc as Dc, y0f as Float, y1f as Float) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var y0 = (h * y0f).toNumber();
        var y1 = (h * y1f).toNumber();
        var cx = w / 2;
        var cyb = (y0 + y1) / 2;
        var half = UiKit.widthAt(w, h, y0, y1) / 2 - 8;
        var hr = _rec.heartRate();
        var hrText = hr != null ? hr.toString() : "--";
        var tot = clock(_rec.totalSeconds());
        var f = UiKit.fit(dc, tot, SMALL, y0, y1, half - 4);
        dc.setColor(UiKit.dim(), Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx, y0, cx, y1);
        var dotR = dc.getFontHeight(f) / 5;
        var hrW = dc.getTextWidthInPixels(hrText, f);
        dc.setColor(UiKit.col(zoneColor(hr)), Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx - 10 - hrW - dotR - 6, cyb, dotR < 3 ? 3 : dotR);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx - 10, cyb, f, hrText, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(cx + 10, cyb, f, tot, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // e.g. "0.62 / 1 KM", "34 / 100", "~42 / 80 M", "120 STROKES"
    hidden function progressLine() as String {
        var code = _rec.station;
        var k = Stations.kind(code);
        var race = _rec.isRace();
        var reps = _rec.counter.count;
        if (k == Stations.P_NONE || !_rec.liveMotion) {
            return (race && Stations.raceTarget(code) > 0) ? Stations.targetText(code) : "";
        }
        if (k == Stations.P_RUN) {
            var km = (_rec.metres() / 1000.0).format("%.2f");
            return race ? km + " / 1 KM" : km + " KM";
        }
        if (k == Stations.P_STROKES) {
            return reps + " STROKES";
        }
        if (k == Stations.P_REPS) {
            return (race && code == Stations.WALL_BALLS) ? reps + " / 100" : reps + " REPS";
        }
        var m = "~" + _rec.metres();
        if (race) {
            return m + " / " + Stations.targetText(code);
        }
        return (k == Stations.P_REPS_M) ? reps + " REPS  " + m + " M" : m + " M";
    }

    // Fallback wording for the progress line on small screens
    hidden function shortLine() as String {
        if (isBreak()) {
            return clock(_rec.breakSeconds());
        }
        if (_rec.partner) {
            return "PARTNER";
        }
        if (_rec.doneAlerted) {
            return "DONE";
        }
        var k = Stations.kind(_rec.station);
        var reps = _rec.counter.count;
        if (k == Stations.P_RUN) {
            return (_rec.metres() / 1000.0).format("%.2f") + " KM";
        }
        if (k == Stations.P_STROKES || k == Stations.P_REPS || k == Stations.P_REPS_M) {
            return reps.toString();
        }
        if (k == Stations.P_CARRY) {
            return "~" + _rec.metres() + " M";
        }
        return Stations.targetText(_rec.station);
    }

    hidden function drawReady(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var race = _rec.isRace();
        drawRing(dc, race ? 0xFF5500 : 0x00AAFF, 0.0);
        // one dot per exercise in its colour around the top of the ring (race: the 8 stations)
        var t = race ? [2, 3, 4, 5, 6, 7, 8, 9] : Stations.ticked();
        if (UiKit.isRound() && !UiKit.isMono()) {
            var rw = UiKit.ringWidth(w);
            var r = w / 2 - rw / 2 - 1;
            var n = t.size() > 12 ? 12 : t.size();
            for (var i = 0; i < n; i++) {
                var a = Math.toRadians(90 + (n - 1) * 7 - i * 14);
                dc.setColor(Stations.color(t[i] as Number), Graphics.COLOR_TRANSPARENT);
                dc.fillCircle((w / 2 + r * Math.cos(a)).toNumber(), (h / 2 - r * Math.sin(a)).toNumber(), rw * 2 / 3);
            }
        }
        var sub = race ? (_rec.doubles ? "DOUBLES" : "SINGLES") : (t.size() - 1) + " EXERCISES";
        UiKit.bandAlt(dc, [sub, race ? (_rec.doubles ? "DOUBLES" : "SINGLES") : (t.size() - 1) + ""] as Array<String>, TINY, 0.16, 0.25, 0xAAAAAA);
        UiKit.band(dc, "HYBRID", MID, 0.26, 0.37, Graphics.COLOR_WHITE);
        UiKit.band(dc, race ? "RACE" : "TRAINING", MID, 0.37, 0.52, race ? 0xFF5500 : 0x00AAFF);
        UiKit.band(dc, UiKit.startName() + " TO GO", SMALL, 0.52, 0.61, Graphics.COLOR_WHITE);
        var up = UiKit.upName();
        var down = UiKit.downName();
        UiKit.bandAlt(dc, (race ? [up + "  SINGLES / DOUBLES", up + "  SINGLES/DOUBLES", up + "  SET UP"] : [up + "  EXERCISES", up + "  SET UP"]) as Array<String>,
            TINY, 0.63, 0.715, 0xAAAAAA);
        UiKit.bandAlt(dc, (race ? [down + "  TRAINING", down + "  TRAIN"] : [down + "  RACE MODE", down + "  RACE"]) as Array<String>,
            TINY, 0.715, 0.80, 0xAAAAAA);
    }

    hidden function drawFinished(dc as Dc) as Void {
        drawRing(dc, Graphics.COLOR_GREEN, -1.0);
        UiKit.band(dc, "FINISHED", MID, 0.20, 0.33, Graphics.COLOR_GREEN);
        UiKit.band(dc, clock(_rec.totalSeconds()), BIG, 0.34, 0.62, Graphics.COLOR_WHITE);
        UiKit.band(dc, UiKit.startName() + "  SAVE", TINY, 0.66, 0.76, 0xAAAAAA);
    }

    // After saving: total big, then exercise time and break time (training) so wasted time is visible.
    hidden function drawSummary(dc as Dc) as Void {
        drawRing(dc, Graphics.COLOR_GREEN, -1.0);
        UiKit.band(dc, "SAVED", MID, 0.18, 0.30, Graphics.COLOR_GREEN);
        UiKit.band(dc, clock(_rec.sumTotal), BIG, 0.30, 0.52, Graphics.COLOR_WHITE);
        if (_rec.sumTraining) {
            var work = _rec.sumTotal - _rec.sumBreak;
            work = work < 0 ? 0 : work;
            var pct = _rec.sumTotal > 0 ? (_rec.sumBreak * 100 + _rec.sumTotal / 2) / _rec.sumTotal : 0;
            UiKit.bandAlt(dc, ["EXERCISE " + clock(work), "WORK " + clock(work), clock(work)] as Array<String>, SMALL, 0.53, 0.62, Graphics.COLOR_WHITE);
            UiKit.bandAlt(dc, ["BREAKS " + clock(_rec.sumBreak) + " (" + pct + "%)", "BREAKS " + clock(_rec.sumBreak), "BRK " + clock(_rec.sumBreak)] as Array<String>,
                SMALL, 0.62, 0.71, BREAK_COLOR);
        }
        UiKit.band(dc, UiKit.startName() + "  OK", TINY, 0.73, 0.82, 0xAAAAAA);
    }

    // full-screen colour card for a moment after each switch
    hidden function drawFlash(dc as Dc) as Void {
        var color = UiKit.col(isBreak() ? BREAK_COLOR : Stations.color(_rec.station));
        dc.setColor(color, color);
        dc.clear();
        var top = "SEG " + _rec.segId;
        if (_rec.isRace()) {
            top = (_rec.station == Stations.RUN ? "RUN " : "STATION ") + _rec.raceNumber() + "/8";
        }
        UiKit.bandAlt(dc, [top, _rec.isRace() ? _rec.raceNumber() + "/8" : _rec.segId.toString()] as Array<String>, TINY, 0.25, 0.36, Graphics.COLOR_BLACK);
        UiKit.bandAlt(dc, labels(), MID, 0.38, 0.58, Graphics.COLOR_BLACK);
        if (_rec.isRace()) {
            UiKit.band(dc, Stations.targetText(_rec.station), SMALL, 0.60, 0.72, Graphics.COLOR_BLACK);
        }
    }

    hidden function zoneColor(hr) as Number {
        if (hr == null || _zones == null) {
            return 0x555555;
        }
        var z = _zones as Array<Number>;
        for (var i = 0; i < z.size(); i++) {
            if (hr < z[i]) {
                return ZONE_COLORS[i] as Number;
            }
        }
        return ZONE_COLORS[ZONE_COLORS.size() - 1] as Number;
    }

    hidden function clock(s as Number) as String {
        var m = s / 60;
        var r = s % 60;
        return m.format("%d") + ":" + r.format("%02d");
    }
}
