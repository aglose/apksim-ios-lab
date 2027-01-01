"""Stands in for a runner in selftest.py: a shopping list that speaks the control protocol. FAKE says what is wrong with it: nothing, `forgets`
(its items are gone after a restart), `crashes` (when it is restarted), `once` (crashes, but only the first time: FAKE_STATE), `hangs`, `never` (does not start),
`refuses` (ends when its port is there, before anybody has asked), `dies` (ends at the first question), `dies-once` (so, but only the first time)."""
import base64
import os
import pathlib
import socket
import sys

MODE = os.environ.get("FAKE", "")
PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")
if MODE == "never":
    sys.exit("fatal: no such framework")
if MODE in ("once", "dies-once"):
    mark = pathlib.Path(os.environ["FAKE_STATE"])
    MODE = "" if mark.exists() else {"once": "crashes", "dies-once": "dies"}[MODE]
    mark.touch()
server = socket.create_server(("127.0.0.1", 0))
if MODE == "refuses":
    port = server.getsockname()[1]
    server.close()
    print(f"[apksim] control port {port}", flush=True)
    sys.exit("fatal: image not found")
print(f"[apksim] control port {server.getsockname()[1]}", flush=True)
print("[apksim] first frame 12.5 ms", flush=True)
items, typed, focus, swiped = [], "", False, False


def nodes():
    out = [f'text="{typed}" hint="New item" role="EditText" [0,100,400,140] field ']
    for i, x in enumerate(items):
        out.append(f'desc="{x}" role="StaticText" [0,{200 + 50 * i},400,{240 + 50 * i}] ')
        if swiped:
            out.append(f'text="Delete" role="Button" [320,{200 + 50 * i},400,{240 + 50 * i}] clickable ')
    return "; ".join(out)


connection, _ = server.accept()
with connection, connection.makefile("rw", encoding="utf-8", newline="\n") as f:
    for line in f:
        command, *args = line.split()
        if MODE == "dies":
            print("fatal: no delegate", flush=True)
            os._exit(134)
        reply = "pong" if command == "ping" else "ok"
        if command == "nodes":
            reply = nodes()
        elif command == "display":
            reply = "400x800 density 1"
        elif command == "gaps":
            reply = "AVPlayer.play; CLGeocoder"
        elif command == "tap":
            x, y = map(int, args)
            focus = 100 <= y <= 140
            if swiped and x > 320 and 200 <= y <= 240:
                items, swiped = items[1:], False
        elif command == "type" and focus:
            typed = line.rstrip("\n")[5:]
        elif command == "key" and args[0] == "ENTER" and typed:
            items, typed = [*items, typed], ""
        elif command == "drag":
            swiped = True
        elif command == "restart":
            if MODE == "crashes":
                print("fatal: unrecognized selector", flush=True)
                os._exit(134)
            if MODE == "hangs":
                continue
            if MODE == "forgets":
                items = []
        elif command == "shot":
            pathlib.Path(args[0]).write_bytes(PNG)
        f.write(reply + "\n")
        f.flush()
        if command == "quit":
            break
