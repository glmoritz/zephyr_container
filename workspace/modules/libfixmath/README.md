# libfixmath (vendored Zephyr module)

[libfixmath](https://github.com/PetteriAimonen/libfixmath) (MIT, see
`LICENSE`), the `libfixmath/` source directory **unmodified**, at upstream
commit `aa19cbf9142cc41344608bd2dec07fa12e35b55a` (2026-11-19). Only the
Zephyr glue here (`zephyr/module.yaml`, `CMakeLists.txt`, `Kconfig`) is ours.

Why this library, and how to use it next to plain integers:
[`../../docs/firmware-guidelines.md`](../../docs/firmware-guidelines.md),
section "Numbers".

## Use it in a project

```cmake
# CMakeLists.txt, before find_package(Zephyr)
list(APPEND ZEPHYR_EXTRA_MODULES ${CMAKE_CURRENT_SOURCE_DIR}/<path to>/workspace/modules/libfixmath)
```

```
# prj.conf
CONFIG_LIBFIXMATH=y
```

The options (rounding, overflow checks, 64-bit, divider, text, sqrt, exp,
trig) are under **menuconfig → libfixmath**; each maps to one of the
library's `FIXMATH_*` switches.

Vendored rather than fetched: the lab network drops GitHub downloads, and a
pinned copy cannot change under a project.

## Update

```sh
./update.sh <commit-sha>   # replaces libfixmath/, LICENSE, AUTHORS
```

Then update the commit above, rebuild every project that uses it, and
commit.
