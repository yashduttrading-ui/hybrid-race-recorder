import Toybox.Lang;
import Toybox.Math;

// Live rep / step / stroke counter on the wrist accelerometer (25 samples a second).
// Same maths as the Mac simulation (lab/counter_sim.py) so counts can be checked offline:
//   m     = total acceleration in g
//   band  = fast smoothed m - slow smoothed m
//   count a rep when band rises above the trigger after dropping below the re-arm level,
//   and enough time has passed since the last rep.
class RepCounter {
    const SAMPLE_MS = 40;
    var count as Number = 0;
    var hold as Boolean = false;   // true while paused or while the partner is working
    hidden var _on as Boolean = false;
    hidden var _af as Float = 0.0;
    hidden var _as as Float = 0.0;
    hidden var _hi as Float = 0.0;
    hidden var _lo as Float = 0.0;
    hidden var _gapMs as Number = 0;
    hidden var _fast as Float = 1.0;
    hidden var _slow as Float = 1.0;
    hidden var _armed as Boolean = true;
    hidden var _tMs as Number = 0;
    hidden var _lastMs as Number = -100000;

    function initialize() {
    }

    function configure(p as Array<Float>?) as Void {
        count = 0;
        _armed = true;
        _lastMs = _tMs - 100000;
        if (p == null) {
            _on = false;
            return;
        }
        _on = true;
        _af = (1.0 - Math.pow(Math.E, -1.0 / (25.0 * p[0]))).toFloat();
        _as = (1.0 - Math.pow(Math.E, -1.0 / (25.0 * p[1]))).toFloat();
        _hi = p[2];
        _lo = p[3];
        _gapMs = (p[4] * 1000).toNumber();
    }

    function isOn() as Boolean {
        return _on;
    }

    // m = total acceleration in g for one sample
    function feed(m as Float) as Void {
        _tMs += SAMPLE_MS;
        _fast += _af * (m - _fast);
        _slow += _as * (m - _slow);
        if (!_on || hold) {
            return;
        }
        var b = _fast - _slow;
        if (_armed && b > _hi && _tMs - _lastMs >= _gapMs) {
            count += 1;
            _lastMs = _tMs;
            _armed = false;
        } else if (!_armed && b < _lo) {
            _armed = true;
        }
    }

    // x, y, z in milli-g, as the watch delivers them
    function feedXYZ(x as Array<Number>, y as Array<Number>, z as Array<Number>) as Void {
        var n = x.size();
        for (var i = 0; i < n; i++) {
            var fx = x[i].toFloat();
            var fy = y[i].toFloat();
            var fz = z[i].toFloat();
            feed((Math.sqrt(fx * fx + fy * fy + fz * fz) / 1000.0).toFloat());
        }
    }
}
