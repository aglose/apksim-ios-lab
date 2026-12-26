"""The app's own scripts in a web view, with JavaScriptCore and without a page engine, and pages of the app's own schemes. The program checks itself and ends."""
import os

GAPS = set() if os.environ.get("APKSIM_IOS_PLUGINS") else {
    'web pages (the plugin "web" is not there: PLUGINS.md)',
    "WKWebView: document.querySelector for a script of the app (there is no page engine)",
    "WKWebView: document.body.style for a script of the app (there is no page engine)",
    "WKWebView: localStorage for a script of the app (there is no page engine)",
}
EXITS = 0


def check(app):
    app.expect(any(s.startswith("DONE") and s.endswith(" 0 failed") for s in app.log), app.tail())
