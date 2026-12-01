import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class RecorderApp extends Application.AppBase {
    var recorder as Recorder;

    function initialize() {
        AppBase.initialize();
        recorder = new Recorder();
    }

    function onStart(state as Dictionary?) as Void {
    }

    function onStop(state as Dictionary?) as Void {
        recorder.shutdown();
    }

    function getInitialView() {
        return [new RecorderView(recorder), new RecorderDelegate(recorder)];
    }
}
