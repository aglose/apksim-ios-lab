#!/usr/bin/env python3
"""Checks that the report of a run that ends while its tests go on is whole (runtime/results.c), with a C compiler, on Linux.

    tests/results.py [TIMES]
"""
import os
import pathlib
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

HERE = pathlib.Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as folder:
    report = pathlib.Path(folder) / "report.xml"
    tool = HERE / "results_race"  # built with the host for the test image, which has no compiler
    if not tool.exists():
        tool = pathlib.Path(folder) / "race"
        subprocess.run([os.environ.get("CC") or "cc", "-g", "-O1", "-D_GNU_SOURCE", "-pthread", "-I", HERE.parent / "runtime", "-o", tool,
                        HERE / "results_race.c", HERE.parent / "runtime/results.c"], check=True)
    seen = 0
    for i in range(int(sys.argv[1]) if len(sys.argv) > 1 else 300):
        subprocess.run([tool, report, str(i * 37 % 4000)], check=True, timeout=60)
        root = ET.parse(report).getroot()
        names = [c.get("name") for c in root]
        cases = [n for n in names if n not in ("class fixtures", "the run")]
        ended = [c for c in root if c.find("error") is not None]
        assert len(set(names)) == len(names) == int(root.get("tests")), f"a test is there twice: {len(names)}, {root.attrib}"
        assert cases == [str(n) for n in range(len(cases))], f"a test is not there: {cases[-3:]} of {len(cases)}"
        assert len(ended) == int(root.get("errors")) == 1 and (not cases or root.find("testcase[@name='class fixtures']/failure") is not None), root.attrib
        assert len(root.findall("testcase/failure")) >= int(root.get("failures")), root.attrib
        seen += len(cases)
print(f"results check: ok, {seen} tests in the reports")
