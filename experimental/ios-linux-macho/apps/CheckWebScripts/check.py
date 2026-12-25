"""The app's own scripts in a web view, with JavaScriptCore and without a page engine, and pages of the app's own schemes. The program checks itself and ends."""
GAPS = {
    "WKWebView shows the text of pages (no style sheets, scripts, images or forms)",
    "WKWebView: document.querySelector for a script of the app (there is no page engine)",
    "WKWebView: document.body.style for a script of the app (there is no page engine)",
    "WKWebView: localStorage for a script of the app (there is no page engine)",
}
EXITS = 0


def check(app):
    app.expect(any(s.startswith("DONE") and s.endswith(" 0 failed") for s in app.log), app.tail())
