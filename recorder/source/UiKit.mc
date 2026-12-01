import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// Screen helpers so one layout works on every watch: round, square, Instinct-style,
// 208 to 466 pixels, colour or black-and-white, buttons or touch.
module UiKit {

    // Times a line didn't fit even in the smallest font (checked by the layout tests)
    var overflows as Number = 0;

    // Black-and-white screens (Instinct family): monkey.jungle excludes one of these per device.
    (:color)
    function isMono() as Boolean {
        return false;
    }

    (:mono)
    function isMono() as Boolean {
        return true;
    }

    // Any colour on a colour screen; white on a black-and-white one (dark colours would vanish).
    function col(c as Number) as Number {
        if (isMono()) {
            return c == Graphics.COLOR_BLACK ? Graphics.COLOR_BLACK : Graphics.COLOR_WHITE;
        }
        return c;
    }

    // Dim grey for tracks and dividers; nothing on black-and-white screens.
    function dim() as Number {
        return isMono() ? Graphics.COLOR_BLACK : 0x555555;
    }

    function isRound() as Boolean {
        var s = System.getDeviceSettings().screenShape;
        return s == System.SCREEN_SHAPE_ROUND;
    }

    function isRect() as Boolean {
        return System.getDeviceSettings().screenShape == System.SCREEN_SHAPE_RECTANGLE;
    }

    function ringWidth(w as Number) as Number {
        var r = w / 26;
        return r < 6 ? 6 : r;
    }

    // Usable text width for a band of the screen from y0 to y1, leaving room for the ring.
    function widthAt(w as Number, h as Number, y0 as Number, y1 as Number) as Number {
        var margin = isRound() ? ringWidth(w) + 6 : 8;
        if (!isRound() && System.getDeviceSettings().screenShape != System.SCREEN_SHAPE_SEMI_OCTAGON) {
            return w - 2 * margin;
        }
        // round (and roughly Instinct): the narrowest point of the band is the edge furthest from centre
        var cy = h / 2.0;
        var r = w / 2.0 - margin;
        var dy = (y0 - cy).abs() > (y1 - cy).abs() ? (y0 - cy).abs() : (y1 - cy).abs();
        if (dy >= r) {
            return 0;
        }
        var half = Math.sqrt(r * r - dy * dy);
        if (System.getDeviceSettings().screenShape == System.SCREEN_SHAPE_SEMI_OCTAGON) {
            half = half * 1.08; // octagon corners are cut less than a circle's
        }
        return (2 * half).toNumber();
    }

    // Largest font from the list that fits the band's height and width.
    function fit(dc as Dc, text as String, fonts as Array<FontType>, y0 as Number, y1 as Number, maxW as Number) as FontType {
        var bandH = y1 - y0;
        for (var i = 0; i < fonts.size(); i++) {
            var f = fonts[i];
            if (dc.getFontHeight(f) <= bandH * 1.25 && dc.getTextWidthInPixels(text, f) <= maxW) {
                return f;
            }
        }
        var last = fonts[fonts.size() - 1];
        if (dc.getTextWidthInPixels(text, last) > maxW) {
            overflows += 1;
            System.println("does not fit: '" + text + "' needs " + dc.getTextWidthInPixels(text, last) + " px, has " + maxW);
        }
        return last;
    }

    // Instinct-style watches have a small round inset screen at the top right.
    // Returns [x, y, width, height] of it, or null.
    function subscreen() as Array<Number>? {
        if (!(WatchUi has :getSubscreen)) {
            return null;
        }
        var b = WatchUi.getSubscreen();
        if (b == null) {
            return null;
        }
        return [b.x, b.y, b.width, b.height] as Array<Number>;
    }

    // Draw text centred in a band, in the biggest font that fits.
    function band(dc as Dc, text as String, fonts as Array<FontType>, y0f as Float, y1f as Float, color as Number) as Void {
        bandAlt(dc, [text] as Array<String>, fonts, y0f, y1f, color);
    }

    // Same, trying each wording in turn (longest first) until one fits.
    function bandAlt(dc as Dc, texts as Array<String>, fonts as Array<FontType>, y0f as Float, y1f as Float, color as Number) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var y0 = (h * y0f).toNumber();
        var y1 = (h * y1f).toNumber();
        var cx = w / 2;
        var maxW = widthAt(w, h, y0, y1);
        // keep clear of an inset screen: use the space to its left
        var sub = subscreen();
        if (sub != null && y0 < sub[1] + sub[3]) {
            var left = w / 2 - maxW / 2;
            if (left < 4) {
                left = 4;
            }
            var right = sub[0] - 4;
            maxW = right - left;
            cx = (left + right) / 2;
        }
        var bandH = y1 - y0;
        var font = null;
        var text = texts[texts.size() - 1];
        for (var t = 0; t < texts.size() && font == null; t++) {
            for (var i = 0; i < fonts.size(); i++) {
                if (dc.getFontHeight(fonts[i]) <= bandH * 1.25 && dc.getTextWidthInPixels(texts[t], fonts[i]) <= maxW) {
                    font = fonts[i];
                    text = texts[t];
                    break;
                }
            }
        }
        if (font == null) {
            font = fit(dc, text, fonts, y0, y1, maxW);
        }
        dc.setColor(col(color), Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (y0 + y1) / 2, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---- button names: buttons on most watches, swipes/taps on touch-only ones ----

    function hasButton(button as Number) as Boolean {
        var s = System.getDeviceSettings();
        if (!(s has :inputButtons)) {
            return true;
        }
        return (s.inputButtons & button) != 0;
    }

    function startName() as String {
        return hasButton(System.BUTTON_INPUT_SELECT) ? "START" : "TAP";
    }

    function backName() as String {
        return hasButton(System.BUTTON_INPUT_ESC) ? "BACK" : "SWIPE RIGHT";
    }

    // UP button = "previous page"; on touch-only watches that is a swipe down
    function upName() as String {
        return hasButton(System.BUTTON_INPUT_UP) ? "UP" : "SWIPE DOWN";
    }

    function downName() as String {
        return hasButton(System.BUTTON_INPUT_DOWN) ? "DOWN" : "SWIPE UP";
    }
}
