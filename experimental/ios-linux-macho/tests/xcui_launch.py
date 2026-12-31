#!/usr/bin/env python3
"""A hung or crashed app must fail launch itself. Run python3 tests/xcui_launch.py in the test image."""
import os
import pathlib
import subprocess
import tempfile
import xml.etree.ElementTree as ET

from apptest import HERE, OUT, RUNNER, SLOW

# setUp launches the app and the test immediately terminates it. No query of the running app can catch a failed launch for us.
for mode, reason in (("hang", "the main thread did not answer"), ("null", "ended with status 134")):
    with tempfile.TemporaryDirectory() as state:
        report = pathlib.Path(state) / "report.xml"
        run = subprocess.run([RUNNER, "--headless", "--state", state, "--junit", report, "--xcuitest", HERE / "fixtures/UITestAppUITests.zip",
                              "--only", "PassingTests/testEndedApp", OUT / "host-check/HostCheck.app"],
                             env={**os.environ, "HOSTCHECK_CRASH": mode, "APKSIM_COMMAND_SECONDS": str(5 * SLOW)},
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace", timeout=60 * SLOW)
        assert run.returncode == 1 and report.exists(), f"{mode}: exit {run.returncode}\n{run.stdout}"
        cases = ET.parse(report).findall("testcase")
        assert len(cases) == 1 and cases[0].get("name") == "testEndedApp", run.stdout
        errors = [e.get("message") for e in cases[0] if e.tag in ("failure", "error")]
        assert len(errors) == 1 and "Failed to launch" in errors[0] and reason in errors[0], f"{mode}: {errors}\n{run.stdout}"
        print(f"ok   {mode}: {errors[0]}")
