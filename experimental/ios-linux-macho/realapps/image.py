#!/usr/bin/env python3
"""Finds an image of the Linux runner that ios-linux-macho.yml or real-apps.yml has kept and that is made of the same source as this checkout, so
that real-apps.yml has not to build one for half an hour. Prints `run=ID`, `name=ARTIFACT` and `commit=SHA`, or `run=`, for $GITHUB_OUTPUT. Needs `gh`
and the history.
"""
import json
import subprocess
import sys

REPO = sys.argv[1]
SOURCES = ("experimental/ios-linux-macho/", "native/ios/common/")
NAMES = ("ios-linux-image", "real-apps-image")
NOT_IN_IT = ("experimental/ios-linux-macho/realapps",)


def ask(*command):
    return subprocess.run(command, capture_output=True, text=True, check=True).stdout


def source(commit):
    return [line for line in ask("git", "ls-tree", commit, "--", *SOURCES).splitlines() if line.split("\t")[1] not in NOT_IN_IT]


def main():
    ours, tried = source("HEAD"), set()
    kept = [a for name in NAMES for a in json.loads(ask("gh", "api", f"repos/{REPO}/actions/artifacts?name={name}&per_page=50"))["artifacts"]]
    for a in sorted(kept, key=lambda a: a["created_at"], reverse=True):
        run = a["workflow_run"]
        # Only what was built from a branch of this repository: a pull request from elsewhere can put anything into its artifact.
        if a["expired"] or run["head_repository_id"] != run["repository_id"] or run["head_sha"] in tried:
            continue
        tried.add(run["head_sha"])
        try:
            same = source(run["head_sha"]) == ours
        except subprocess.CalledProcessError:  # a commit that is on no branch here
            continue
        if same:
            return print(f"run={run['id']}\nname={a['name']}\ncommit={run['head_sha']}")
        print(f"{run['head_sha'][:12]} is of other source", file=sys.stderr)
    print("run=")


if __name__ == "__main__":
    main()
