#!/usr/bin/env python3
"""Finds an image of the Linux runner that ios-linux-macho.yml or real-apps.yml has kept and that is made of the same source as this checkout, so
that real-apps.yml has not to build one for half an hour.

  image.py OWNER/REPO      prints `id=RUN` and `name=ARTIFACT`, or `id=`, for $GITHUB_OUTPUT. Needs `gh` and the history.
"""
import json
import subprocess
import sys

SOURCES = ("experimental/ios-linux-macho/", "native/ios/common/")
NAMES = ("ios-linux-image", "real-apps-image")
NOT_IN_IT = ("experimental/ios-linux-macho/realapps",)
# These build what their head_sha has. A pull request's run builds the merge with its base, which that commit does not tell.
EVENTS = ("push", "workflow_dispatch", "schedule")


def ask(*command):
    return subprocess.run(command, capture_output=True, text=True, check=True).stdout


def source(commit):
    return [line for line in ask("git", "ls-tree", commit, "--", *SOURCES).splitlines() if line.split("\t")[1] not in NOT_IN_IT]


def choose(kept, source, event, say=lambda text: None):
    """The newest of these artifacts that is of our source, or None. source(commit): what an image of it is made of; event(run id): what began the run."""
    ours, same = source("HEAD"), {}
    for a in sorted(kept, key=lambda a: a["created_at"], reverse=True):
        run = a["workflow_run"]
        sha = run["head_sha"]
        # A fork's run can put anything into its artifact.
        if a["expired"] or run["head_repository_id"] != run["repository_id"]:
            continue
        if sha not in same:
            try:
                same[sha] = source(sha) == ours
            except subprocess.CalledProcessError:  # a commit that is on no branch here
                same[sha] = False
            if not same[sha]:
                say(f"{sha[:12]} is of other source")
        if same[sha]:
            if (by := event(run["id"])) in EVENTS:
                return a
            say(f"run {run['id']} of {sha[:12]} was for a {by}")
    return None


def main():
    repo = sys.argv[1]
    kept = [a for name in NAMES for a in json.loads(ask("gh", "api", f"repos/{repo}/actions/artifacts?name={name}&per_page=50"))["artifacts"]]
    found = choose(kept, source, lambda run: json.loads(ask("gh", "api", f"repos/{repo}/actions/runs/{run}"))["event"], lambda text: print(text, file=sys.stderr))
    print(f"id={found['workflow_run']['id']}\nname={found['name']}" if found else "id=")


if __name__ == "__main__":
    main()
