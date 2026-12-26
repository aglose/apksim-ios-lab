EXITS = 0
GAPS = {
    "BackgroundTasks: no background scheduler",
    "OSLog: no unified log store",
    "CoreSpotlight: no search index",
    'web pages (the plugin "web" is not there: PLUGINS.md)',
    "AuthenticationServices: no credential providers",
}


def check(app):
    app.expect("service checks passed" in app.log, app.tail())
    app.expect(GAPS <= app.gaps(), app.tail())
