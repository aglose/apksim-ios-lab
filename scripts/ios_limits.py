"""How long the coresim runner can take before it gives up by itself, from the limits it is built with (sim_limits.h)."""
import re
from pathlib import Path

HEADER = Path(__file__).resolve().parent.parent / "native/ios/coresim/sim_limits.h"
# What the sums leave out: calls of options that the E2E scripts do not use, and parts of a sum that is in them.
ELSEWHERE = {"SIM_KEYCHAIN_MS", "SIM_SHUTDOWN_MS", "SIM_TERMINATE_MS", "SIM_UNINSTALL_MS", "SIM_CONTROL_MS", "SIM_QUEUE_MS", "SIM_RELAUNCH_MS", "SIM_SHOT_MS", "SIM_LOCKSTATE_MS",
             "SIM_DIET_CALL_MS", "SIM_READY_CALL_MS", "SIM_APP_REPLY_MS"}
# Killing what hangs, unpacking and starting processes on a Mac at a load average of 600.
MARGIN_SECONDS = 120.0


def limits() -> dict:
    return {k: int(v) for k, v in re.findall(r"^#define (SIM_\w+) (\d+)\b", HEADER.read_text(encoding="utf-8"), re.M)}


class _Reader(dict):
    """The limits, and which of them were asked for."""

    def __init__(self):
        super().__init__(limits())
        self.used = set()

    def __getitem__(self, key):
        self.used.add(key)
        return super().__getitem__(key)


def _sums() -> tuple:
    v = _Reader()
    warm = (2 * v["SIM_LIST_MS"] + v["SIM_XCODE_MS"] + 2 * v["SIM_PROXY_MS"] + v["SIM_DIET_LIST_MS"] + v["SIM_DIET_TOTAL_MS"]
            + install_ms(v) + v["SIM_LAUNCH_ATTEMPTS"] * v["SIM_LAUNCH_LIMIT_MS"] + v["SIM_APP_WINDOW_MS"] + v["SIM_CONTAINER_MS"])
    # The list of devices is read a second time only when another run takes the new simulator: not in a pool of one's own.
    cold = warm + v["SIM_CREATE_MS"] + v["SIM_BOOT_MS"] + v["SIM_BOOTSTATUS_MS"] + v["SIM_READY_LIMIT_MS"]
    return warm / 1000.0, cold / 1000.0, {k for k in v if k.endswith("_MS")} - v.used - ELSEWHERE


def install_ms(v) -> int:
    return v["SIM_INSTALL_ATTEMPTS"] * v["SIM_INSTALL_LIMIT_MS"] + (v["SIM_INSTALL_ATTEMPTS"] - 1) * v["SIM_INSTALL_PAUSE_MS"]


def warm_start_seconds() -> float:
    """A launch in a pool whose simulator is booted."""
    return _sums()[0] + MARGIN_SECONDS


def cold_start_seconds() -> float:
    """A launch that creates its simulator."""
    return _sums()[1] + MARGIN_SECONDS


def not_counted() -> set:
    """Limits of the header that neither the sums nor ELSEWHERE know."""
    return _sums()[2]
