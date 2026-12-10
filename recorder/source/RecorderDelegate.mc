import Toybox.Lang;
import Toybox.WatchUi;

// Buttons (touch-only watches: UP = swipe down, DOWN = swipe up, BACK = swipe right).
// Before starting:
//   START = go         UP = set up this mode (Training: today's exercises, Race: Singles/Doubles)
//   DOWN  = switch between Training and Race mode
// Training mode, while recording:
//   START during an exercise = done, start a timed break
//   START or BACK during a break = "Next up": pick the next exercise, or Finish workout / Pause clock / Discard
//   BACK during an exercise = switch straight to another exercise (no break)   hold UP = fix the current label
//   Saving always asks "Save whole workout?", so one gym session = one activity.
// Race mode, while recording:
//   BACK = next step in race order (no picker); after Wall Balls it finishes
//   DOWN = Doubles only, during a station: partner working / me working
//   hold UP = fix: back one step / skip ahead       START = pause menu (Resume / Finish workout / Discard)
// After saving, a summary (total, exercise and break time) shows until any button is pressed.
class RecorderDelegate extends WatchUi.BehaviorDelegate {
    hidden var _rec as Recorder;

    function initialize(rec as Recorder) {
        BehaviorDelegate.initialize();
        _rec = rec;
    }

    // The summary after saving goes away with any button.
    hidden function closeSummary() as Boolean {
        if (!_rec.isActive() && _rec.showSummary) {
            _rec.showSummary = false;
            WatchUi.requestUpdate();
            return true;
        }
        return false;
    }

    function onSelect() as Boolean {
        if (closeSummary()) {
            return true;
        }
        if (!_rec.isActive()) {
            if (_rec.isRace()) {
                _rec.begin(Stations.RUN);
                WatchUi.requestUpdate();
            } else {
                pushPicker(_rec, :start, Stations.RUN, "First up");
            }
            return true;
        }
        if (!_rec.isRace() && _rec.isRecording()) {
            if (_rec.onBreak()) {
                pushNextUp(_rec);
            } else {
                _rec.startBreak();
                WatchUi.requestUpdate();
            }
            return true;
        }
        pushPauseMenu(_rec);
        return true;
    }

    function onBack() as Boolean {
        if (closeSummary()) {
            return true;
        }
        if (!_rec.isActive()) {
            return false; // leave the app
        }
        if (_rec.finished) {
            pushPauseMenu(_rec);
            return true;
        }
        if (_rec.isRecording()) {
            if (_rec.isRace()) {
                _rec.raceAdvance();
                if (_rec.finished) {
                    pushPauseMenu(_rec);
                }
                WatchUi.requestUpdate();
            } else if (_rec.onBreak()) {
                pushNextUp(_rec);
            } else {
                pushPicker(_rec, :switchTo, _rec.suggestNext(), "Switch to");
            }
        }
        return true;
    }

    function onMenu() as Boolean {
        if (closeSummary()) {
            return true;
        }
        if (!_rec.isActive()) {
            setUp();
        } else if (_rec.isRace()) {
            if (!_rec.finished) {
                var m = new WatchUi.Menu2({:title => "Fix"});
                m.addItem(new WatchUi.MenuItem("Back one step", null, :back, null));
                m.addItem(new WatchUi.MenuItem("Skip ahead one", null, :skip, null));
                WatchUi.pushView(m, new RaceFixDelegate(_rec), WatchUi.SLIDE_UP);
            }
        } else {
            pushPicker(_rec, :relabel, _rec.station, "Fix label");
        }
        return true;
    }

    function onPreviousPage() as Boolean {
        if (closeSummary()) {
            return true;
        }
        if (!_rec.isActive()) {
            setUp();
            return true;
        }
        return false;
    }

    function onNextPage() as Boolean {
        if (closeSummary()) {
            return true;
        }
        if (!_rec.isActive()) {
            _rec.mode = _rec.isRace() ? Stations.MODE_TRAINING : Stations.MODE_RACE;
            Stations.saveMode(_rec.mode);
            WatchUi.requestUpdate();
            return true;
        }
        if (_rec.togglePartner()) {
            WatchUi.requestUpdate();
            return true;
        }
        return false;
    }

    hidden function setUp() as Void {
        if (_rec.isRace()) {
            var m = new WatchUi.Menu2({:title => "Who's racing?"});
            m.addItem(new WatchUi.MenuItem("Singles", "Just me", :singles, null));
            m.addItem(new WatchUi.MenuItem("Doubles", "Me + partner", :doubles, null));
            if (m has :setFocus) {
                m.setFocus(_rec.doubles ? 1 : 0);
            }
            WatchUi.pushView(m, new RaceTypeDelegate(_rec), WatchUi.SLIDE_UP);
        } else {
            pushStations();
        }
    }
}

// Paused (or race finished). Saving mid-workout always goes through "Save whole workout?".
function pushPauseMenu(rec as Recorder) as Void {
    rec.pause();
    var m = new WatchUi.Menu2({:title => rec.finished ? "Finished" : "Paused"});
    if (rec.finished) {
        m.addItem(new WatchUi.MenuItem("Save workout", null, :save, null));
        m.addItem(new WatchUi.MenuItem("Not done, resume", null, :resume, null));
    } else {
        m.addItem(new WatchUi.MenuItem("Resume", null, :resume, null));
        m.addItem(new WatchUi.MenuItem("Finish workout", "Saves it all", :finish, null));
    }
    m.addItem(new WatchUi.MenuItem("Discard", null, :discard, null));
    WatchUi.pushView(m, new PauseDelegate(rec), WatchUi.SLIDE_UP);
}

// Training, during a break: what's next? Exercises first (suggestion focused), then the ways out.
function pushNextUp(rec as Recorder) as Void {
    var t = Stations.ticked();
    var want = rec.suggestNext();
    var m = new WatchUi.Menu2({:title => "Next up"});
    var focus = 0;
    var n = 0;
    for (var i = 0; i < t.size(); i++) {
        if (t[i] != Stations.REST) {
            m.addItem(new WatchUi.MenuItem(Stations.name(t[i]), null, t[i], null));
            if (t[i] == want) {
                focus = n;
            }
            n += 1;
        }
    }
    m.addItem(new WatchUi.MenuItem("Finish workout", "Saves it all", :finish, null));
    m.addItem(new WatchUi.MenuItem("Pause clock", "Not a break", :pause, null));
    m.addItem(new WatchUi.MenuItem("Discard", null, :discard, null));
    if (m has :setFocus) {
        m.setFocus(focus);
    }
    WatchUi.pushView(m, new NextUpDelegate(rec), WatchUi.SLIDE_UP);
}

function pushFinishConfirm(rec as Recorder) as Void {
    WatchUi.pushView(new WatchUi.Confirmation("Save whole workout?"), new SaveConfirmDelegate(rec, true), WatchUi.SLIDE_UP);
}

function pushDiscardConfirm(rec as Recorder) as Void {
    WatchUi.pushView(new WatchUi.Confirmation("Delete this workout?"), new SaveConfirmDelegate(rec, false), WatchUi.SLIDE_UP);
}

function pushPicker(rec as Recorder, mode as Symbol, focusCode as Number, title as String) as Void {
    var t = Stations.ticked();
    var m = new WatchUi.Menu2({:title => title});
    var focus = 0;
    for (var i = 0; i < t.size(); i++) {
        m.addItem(new WatchUi.MenuItem(Stations.name(t[i]), null, t[i], null));
        if (t[i] == focusCode) {
            focus = i;
        }
    }
    if (m has :setFocus) {
        m.setFocus(focus);
    }
    WatchUi.pushView(m, new PickerDelegate(rec, mode), WatchUi.SLIDE_UP);
}

function pushStations() as Void {
    var m = new WatchUi.CheckboxMenu({:title => "Today's exercises"});
    var t = Stations.ticked();
    for (var i = 0; i < Stations.ALL.size(); i++) {
        var c = Stations.ALL[i] as Number;
        if (c != Stations.RUN) {
            m.addItem(new WatchUi.CheckboxMenuItem(Stations.name(c), null, c, t.indexOf(c) >= 0, null));
        }
    }
    WatchUi.pushView(m, new StationsDelegate(m), WatchUi.SLIDE_UP);
}

class PickerDelegate extends WatchUi.Menu2InputDelegate {
    hidden var _rec as Recorder;
    hidden var _mode as Symbol;

    function initialize(rec as Recorder, mode as Symbol) {
        Menu2InputDelegate.initialize();
        _rec = rec;
        _mode = mode;
    }

    function onSelect(item as MenuItem) as Void {
        var code = item.getId() as Number;
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (_mode == :start) {
            _rec.begin(code);
        } else if (_mode == :switchTo) {
            _rec.switchTo(code);
        } else {
            _rec.relabel(code);
        }
        WatchUi.requestUpdate();
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

class NextUpDelegate extends WatchUi.Menu2InputDelegate {
    hidden var _rec as Recorder;

    function initialize(rec as Recorder) {
        Menu2InputDelegate.initialize();
        _rec = rec;
    }

    function onSelect(item as MenuItem) as Void {
        var id = item.getId();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (id == :finish) {
            pushFinishConfirm(_rec);
        } else if (id == :pause) {
            _rec.pause();
        } else if (id == :discard) {
            pushDiscardConfirm(_rec);
        } else {
            _rec.switchTo(id as Number);
        }
        WatchUi.requestUpdate();
    }

    // BACK out of the list: the break carries on
    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

// Yes/No for "Save whole workout?" (save = true) or "Delete this workout?" (save = false).
// No leaves everything as it was (a break keeps running; a paused workout stays paused).
class SaveConfirmDelegate extends WatchUi.ConfirmationDelegate {
    hidden var _rec as Recorder;
    hidden var _save as Boolean;

    function initialize(rec as Recorder, save as Boolean) {
        ConfirmationDelegate.initialize();
        _rec = rec;
        _save = save;
    }

    function onResponse(response) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            if (_save) {
                _rec.save();
            } else {
                _rec.discard();
            }
        }
        WatchUi.requestUpdate();
        return true;
    }
}

class RaceTypeDelegate extends WatchUi.Menu2InputDelegate {
    hidden var _rec as Recorder;

    function initialize(rec as Recorder) {
        Menu2InputDelegate.initialize();
        _rec = rec;
    }

    function onSelect(item as MenuItem) as Void {
        _rec.doubles = item.getId() == :doubles;
        Stations.saveDoubles(_rec.doubles);
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        WatchUi.requestUpdate();
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

class RaceFixDelegate extends WatchUi.Menu2InputDelegate {
    hidden var _rec as Recorder;

    function initialize(rec as Recorder) {
        Menu2InputDelegate.initialize();
        _rec = rec;
    }

    function onSelect(item as MenuItem) as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (item.getId() == :back) {
            _rec.raceBackOne();
        } else {
            _rec.raceAdvance();
            if (_rec.finished) {
                pushPauseMenu(_rec);
            }
        }
        WatchUi.requestUpdate();
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

class PauseDelegate extends WatchUi.Menu2InputDelegate {
    hidden var _rec as Recorder;

    function initialize(rec as Recorder) {
        Menu2InputDelegate.initialize();
        _rec = rec;
    }

    function onSelect(item as MenuItem) as Void {
        var id = item.getId();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (id == :resume) {
            _rec.resume();
        } else if (id == :save) {
            _rec.save();
        } else if (id == :finish) {
            pushFinishConfirm(_rec);
        } else if (id == :discard) {
            pushDiscardConfirm(_rec);
        }
        WatchUi.requestUpdate();
    }

    // BACK out of the menu = carry on, except after the finish (stays finished until saved)
    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (!_rec.finished) {
            _rec.resume();
        }
        WatchUi.requestUpdate();
    }
}

class StationsDelegate extends WatchUi.Menu2InputDelegate {
    hidden var _menu as CheckboxMenu;

    function initialize(menu as CheckboxMenu) {
        Menu2InputDelegate.initialize();
        _menu = menu;
    }

    function onSelect(item as MenuItem) as Void {
        store();
    }

    function onBack() as Void {
        store();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        WatchUi.requestUpdate();
    }

    hidden function store() as Void {
        var t = [Stations.RUN] as Array<Number>;
        for (var i = 0; i < Stations.ALL.size(); i++) {
            var c = Stations.ALL[i] as Number;
            var idx = _menu.findItemById(c);
            if (idx >= 0) {
                var it = _menu.getItem(idx) as CheckboxMenuItem;
                if (it.isChecked()) {
                    t.add(c);
                }
            }
        }
        Stations.setTicked(t);
    }
}
