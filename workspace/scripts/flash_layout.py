#!/usr/bin/env python3
"""Print the MCUboot flash layout of a built Zephyr image as shell variables.

Usage: flash_layout.py <app build dir>      (the dir holding zephyr/edt.pickle)

Reads the devicetree the image was actually built with, so the flash and
debug scripts never carry partition offsets of their own: change the board's
partition table and they follow.

Output (sizes and offsets in hex), e.g.
    BOOT_OFFSET=0x0
    SLOT0_OFFSET=0x20000
    SLOT0_SIZE=0x600000
    SLOT1_OFFSET=0x620000
    SLOT1_SIZE=0x600000
A label the devicetree lacks is printed empty.
"""

import os
import pickle
import sys

LABELS = {
    "BOOT": "boot_partition",
    "SLOT0": "slot0_partition",
    "SLOT1": "slot1_partition",
}


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2

    # The container's default ZEPHYR_BASE is a stale /workspace/zephyr that
    # does not exist; only trust it if it does.
    zephyr_base = os.environ.get("ZEPHYR_BASE", "")
    if not os.path.isdir(os.path.join(zephyr_base, "scripts", "dts")):
        zephyr_base = "/opt/toolchains/zephyr"
    sys.path.insert(0, os.path.join(zephyr_base, "scripts", "dts", "python-devicetree", "src"))

    pickle_path = os.path.join(sys.argv[1], "zephyr", "edt.pickle")
    with open(pickle_path, "rb") as f:
        edt = pickle.load(f)

    for prefix, label in LABELS.items():
        node = edt.label2node.get(label)
        if node is None or not node.regs:
            print(f"{prefix}_OFFSET=")
            print(f"{prefix}_SIZE=")
            continue
        reg = node.regs[0]
        print(f"{prefix}_OFFSET={reg.addr:#x}")
        print(f"{prefix}_SIZE={reg.size:#x}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
