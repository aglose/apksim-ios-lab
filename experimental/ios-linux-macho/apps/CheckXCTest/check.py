"""Both entry paths, including a deliberately failing suite. Check statuses and the parsed report."""
import pathlib
import xml.etree.ElementTree as ET

from apptest import App

ARGS = ["--headless"]
EXITS = 0


def check(app):
    app.expect("observed 6 starts, 6 finishes, 2 skips" in app.log, app.tail(50))

    def run(status, *filters):
        report = pathlib.Path(app.tmp.name) / "report & results.xml"
        report.unlink(missing_ok=True)
        test = App(app.ipa, args=["--headless", "--xctest", "--junit", report, *filters], exits=True)
        try:
            test.wait_exit(status, 60)
            app.expect(not test.gaps() and report.exists(), test.tail(60))
            root = ET.parse(report).getroot()
            cases = {(c.get("classname").split(".")[-1], c.get("name")): c for c in root.findall("testcase")}
            app.expect(root.tag == "testsuite" and int(root.get("tests")) == len(cases), root.attrib)
            app.expect(all(float(c.get("time")) >= 0 for c in cases.values()), root.attrib)
            return root, cases, "\n".join(test.log)
        finally:
            test.close()

    root, cases, log = run(1)
    app.expect([int(root.get(k)) for k in ("tests", "failures", "errors", "skipped")] == [13, 5, 2, 2], log)
    app.expect("cleanup after stop" in log and "should never execute" not in log, log)
    app.expect("Executed 13 tests" in log and "2 unexpected" in log, log)
    app.expect(cases["SwiftFailureTests", "testAsyncThrows"].find("error") is not None, log)
    app.expect(cases["ObjCTests", "testSkip"].find("skipped").get("message") == "skipped <&>", log)
    app.expect(cases["SwiftTests", "testSkip"].find("skipped") is not None, log)
    app.expect(cases["FailureTests", "testException"].find("error") is not None, log)
    app.expect("timed out" in cases["FailureTests", "testTimeout"].find("failure").text, log)
    failures = cases["FailureTests", "testContinue"].findall("failure")
    app.expect(len(failures) == 2 and "second 2" in failures[1].text, log)
    app.expect("café 🧪 <&> \"quoted\" 'word'\n�" in failures[0].get("message"), failures[0].attrib)
    app.expect("main.m:" in failures[0].text and "SwiftTests.swift:" in cases["SwiftFailureTests", "testFailure"].find("failure").text, log)
    app.expect(len(cases["SwiftFailureTests", "testUnwrap"].findall("failure")) == 1, log)

    _, cases, log = run(0, "--only", "SwiftTests", "--skip", "SwiftTests/testSkip")
    app.expect(set(cases) == {("SwiftTests", "testAssertions"), ("SwiftTests", "testAsync")}, log)
    _, cases, log = run(0, "--only", "ObjCTests/testWait")
    app.expect(set(cases) == {("ObjCTests", "testWait")}, log)
