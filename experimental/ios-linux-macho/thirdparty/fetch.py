#!/usr/bin/env python3
"""Fetches the libraries that `build.py thirdparty` compiles, at fixed commits. Their code is not kept in this repository.

  thirdparty/fetch.py DEST [LIBRARY...]     unpacks what is needed of each into DEST/<library>, unless it is there already

Each comes from its GitHub archive, or, when $APKSIM_THIRDPARTY_CLONES names a folder with git clones in <owner>/<repository>
that hold the commit, from there. Either is used only if the SHA-256 over the names and contents of the files matches, so
that a different compression of the same archive does no harm. Needs only Python (and git for clones).
"""
import hashlib
import io
import os
import pathlib
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

# library: (owner/repository, commit, SHA-256 of what is wanted, wanted prefixes)
LIBRARIES = {
    "AFNetworking": ("AFNetworking/AFNetworking", "d9f589cc2c1fe9d55eb5eea00558010afea7a41e", "4bab3feac2d8f2efe3f2c6f86c6a2ba8219d3028aeb785fe6948969d0870d102",
                     ("LICENSE", "AFNetworking/", "UIKit+AFNetworking/", "Framework/AFNetworking.h", "Example/main.m", "Example/Classes/", "Example/Prefix.pch",
                      "Example/iOS Example/", "Example/Assets.xcassets/profile-image", "Tests/")),
    "SDWebImage": ("SDWebImage/SDWebImage", "c3ad5e1a9bf55c9b76d4c362430b5fcded96c502", "8cb07688fc57ee69046c542cfd375778996ff44ac07a506efacbb9a3e41a1eff",
                   ("LICENSE", "SDWebImage/", "WebImage/SDWebImage.h", "Examples/SDWebImage Demo/", "Tests/Tests/")),
    "Masonry": ("SnapKit/Masonry", "8bd77ea92bbe995e14c454f821200b222e5a8804", "a53be199fbfe8dd528b89045998ac5cd98c8ab8b37a40c584dfb2321ce9e94bf",
                ("LICENSE", "Masonry/", "Examples/Masonry iOS Examples/", "Tests/")),
    "FMDB": ("ccgus/fmdb", "9affbae94f9cbc5ef88261fbd0fb6dac86d3781b", "af05c589040fd361baec30e30c891e345384865e37a41f0f97fe6022cfa2ce4d", ("LICENSE.txt", "src/", "Tests/")),
    "MBProgressHUD": ("jdg/MBProgressHUD", "65c2c696d68f3fe7252f1a46e99e4f16236e37f5", "3eb6c2f448215e67e0a98bb646bf47136df6a1b9b1c23a489ac6bfb0d481b04c",
                      ("LICENSE", "MBProgressHUD.h", "MBProgressHUD.m", "MBProgressHUD-Prefix.pch", "Demo/HudDemo/", "Demo/HudTests/")),
    "CocoaLumberjack": ("CocoaLumberjack/CocoaLumberjack", "c2854577b6ad72dd81a322258189f484ba3e583d", "a32c9374d0ddb5031da8616d0710ef7cd08ef08fdcaa2137e7bdb0aa1af4e923",
                        ("LICENSE", "Sources/CocoaLumberjack/", "Tests/CocoaLumberjackTests/", "Demos/")),
    "Mantle": ("Mantle/Mantle", "2a8e2123a3931038179ee06105c9e6ec336b12ea", "9c3ac9ef5d7627545c0408a90dde4c5f5bf922dc29abb56904699469b286ed10", ("LICENSE.md", "Mantle/", "MantleTests/")),
    "IQKeyboardManager": ("hackiftekhar/IQKeyboardManager", "0ea3febb36cfcec2afb5841fd8809a9c0fa545b3",
                          "a53d947566a040aa182cb07b43932c8ea099eebd42fb635af4f43afadf6343ea", ("LICENSE.md", "IQKeyboardManager/")),
    "DZNEmptyDataSet": ("dzenbot/DZNEmptyDataSet", "9bffa69a83a9fa58a14b3cf43cb6dd8a63774179",
                        "83d78a991b02a7f36613732320fc293482d32740e769188b1d7eb03aee6a9a11", ("LICENSE", "Source/")),
    "FDFullscreenPopGesture": ("forkingdog/FDFullscreenPopGesture", "44ddc103fd7ce7ffd5250b5a39ee69aca4465c95",
                               "9583f3bfc6bb87a6870caeb1745b29c7d047b5d45dd53e88a68ab720d8831425", ("LICENSE", "FDFullscreenPopGesture/")),
    "FDTemplateLayoutCell": ("forkingdog/UITableView-FDTemplateLayoutCell", "c624e4db4c6bc3723ba971218aa5454dd59c7415",
                             "34fa37665f3b7faac250a9b3abfe7ff73846d3cb462ed1ccf2b94be1f920a55b", ("LICENSE", "Classes/")),
}


def archive(repo, commit):
    """The commit as a tar stream whose names start with one folder, and where it is from."""
    clones = os.environ.get("APKSIM_THIRDPARTY_CLONES")
    clone = pathlib.Path(clones, *repo.lower().split("/")) if clones else None
    if clone and clone.is_dir():
        r = subprocess.run(["git", "-C", clone, "archive", "--format=tar", "--prefix=x/", commit], capture_output=True)
        if r.returncode:
            sys.exit(f"thirdparty/fetch.py: {clone}: {r.stderr.decode().strip()}")
        return r.stdout, str(clone)
    url = f"https://codeload.github.com/{repo}/tar.gz/{commit}"
    try:
        with urllib.request.urlopen(url, timeout=60) as r:
            return r.read(), url
    except OSError as e:
        sys.exit(f"thirdparty/fetch.py: {url}: {e}")


def fetch(dest, name):
    repo, commit, want, wanted = LIBRARIES[name]
    dest = pathlib.Path(dest) / name
    mark = dest / ".fetched"
    if mark.exists() and mark.read_text() == want:
        return dest
    data, origin = archive(repo, commit)
    files = {}
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:*") as tar:
        for m in tar:
            path = m.name.split("/", 1)[-1]
            if m.isfile() and path.startswith(wanted) and ".." not in path.split("/"):
                files[path] = tar.extractfile(m).read()
    h = hashlib.sha256()
    for path in sorted(files):
        h.update(path.encode() + b"\0" + hashlib.sha256(files[path]).digest())
    if h.hexdigest() != want:
        sys.exit(f"thirdparty/fetch.py: {name} from {origin}: the SHA-256 of its files is {h.hexdigest()}, not {want}")
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as t:
        fresh = pathlib.Path(t) / "src"
        for path, content in files.items():
            (fresh / path).parent.mkdir(parents=True, exist_ok=True)
            (fresh / path).write_bytes(content)
        (fresh / ".fetched").write_text(want)
        if dest.exists():
            shutil.rmtree(dest)
        fresh.rename(dest)
    print(f"fetched {name} from {origin} into {dest}")
    return dest


if __name__ == "__main__":
    if len(sys.argv) < 2 or set(sys.argv[2:]) - set(LIBRARIES):
        sys.exit(__doc__)
    for each in sys.argv[2:] or LIBRARIES:
        fetch(sys.argv[1], each)
