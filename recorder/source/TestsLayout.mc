import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

// Draws every screen of the app off-screen at this watch's real size and checks every line fits.
// Run the test build on several devices (see CONTRIBUTING.md) to cover round, square and Instinct screens.

function offscreenDc() as Dc {
    var s = System.getDeviceSettings();
    var opts = {:width => s.screenWidth, :height => s.screenHeight};
    if (Graphics has :createBufferedBitmap) {
        return (Graphics.createBufferedBitmap(opts).get() as BufferedBitmap).getDc();
    }
    return new Graphics.BufferedBitmap(opts).getDc();
}

(:test)
function testEveryScreenFits(logger as Logger) as Boolean {
    var s = System.getDeviceSettings();
    var dc = offscreenDc();
    UiKit.overflows = 0;
    var rec = new Recorder();
    var view = new RecorderView(rec);
    view.antiAlias = false;
    var drawn = 0;

    // ready screens
    rec.mode = Stations.MODE_TRAINING;
    Stations.setTicked(Stations.ALL);
    view.onUpdate(dc); drawn++;
    rec.mode = Stations.MODE_RACE;
    rec.doubles = false;
    view.onUpdate(dc); drawn++;
    rec.doubles = true;
    view.onUpdate(dc); drawn++;

    // training: every exercise, plus the colour flash
    rec.mode = Stations.MODE_TRAINING;
    rec.begin(Stations.RUN);
    view.onUpdate(dc); drawn++;
    for (var i = 0; i < Stations.ALL.size(); i++) {
        rec.switchTo(Stations.ALL[i] as Number);
        view.onUpdate(dc); drawn++;
        rec.flashUntil = 0;
        rec.counter.count = 188;
        view.onUpdate(dc); drawn++;
    }
    // a break (colour card, then the break screen with long clocks), paused break, and the summary
    rec.switchTo(Stations.ROW);
    rec.startBreak();
    view.onUpdate(dc); drawn++;
    rec.flashUntil = 0;
    rec.clockOverrideMs = 5999000;
    view.onUpdate(dc); drawn++;
    rec.pause();
    view.onUpdate(dc); drawn++;
    rec.save();
    view.onUpdate(dc); drawn++;
    rec.clockOverrideMs = null;

    // race, doubles: every step, with partner working and DONE showing
    rec.mode = Stations.MODE_RACE;
    rec.doubles = true;
    rec.begin(Stations.RUN);
    for (var step = 0; step < 16; step++) {
        rec.flashUntil = 0;
        rec.counter.count = 999;
        view.onUpdate(dc); drawn++;
        rec.doneAlerted = true;
        view.onUpdate(dc); drawn++;
        rec.doneAlerted = false;
        if (rec.togglePartner()) {
            view.onUpdate(dc); drawn++;
            rec.togglePartner();
        }
        rec.raceAdvance();
        view.onUpdate(dc); drawn++;
    }
    Test.assertMessage(rec.finished, "race finished");
    view.onUpdate(dc); drawn++;
    rec.save();
    view.onUpdate(dc); drawn++;
    rec.showSummary = false;
    Stations.setTicked(Stations.DEFAULT_ON);

    logger.debug(s.screenWidth + "x" + s.screenHeight + " shape " + s.screenShape + ", touch " + s.isTouchScreen
        + ", mono " + UiKit.isMono() + ": drew " + drawn + " screens, " + UiKit.overflows + " lines did not fit");
    Test.assertEqualMessage(UiKit.overflows, 0, "every line must fit on this screen");
    return true;
}
