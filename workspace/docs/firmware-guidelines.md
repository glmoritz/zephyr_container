# Firmware guidelines for our Zephyr projects

Rules for every new project under `workspace/projects/`. They come from
MISRA C:2012, cut down to what makes sense for small single-developer
firmware, plus the structure we want in every control application. The
reference implementation is `projects/peristaltic_pump/firmware`.

Think embedded. The target is a microcontroller with a few hundred KB of RAM
and often no FPU (ESP32-C3, -C6, Cortex-M0/M3), not a PC.

---

## 1. Program structure

### `main()` only initialises

`main()` loads the configuration, initialises the hardware and the modules
in dependency order, starts the threads and **returns**. It holds no logic
and no loop.

```c
int main(void)
{
	(void)params_init();      /* 1. stored configuration       */
	persist_init();           /* 2. storage work queue         */
	(void)ctl_task_init();    /* 3. control hardware + state   */
	ctl_task_start();         /*    ... and its thread         */
	net_start();              /* 4. the network, lower priority */
	return 0;
}
```

### Threads

- One thread per timing domain. A control loop, the network, storage and
  the shell each get their own.
- Define threads statically:
  `K_THREAD_DEFINE(..., SYS_FOREVER_MS)` (not started), then
  `k_thread_start()` from main once their dependencies are initialised.
  Never `k_thread_create()` with a stack from the heap.
- **Priorities and stack sizes in Kconfig**, in one "Threads" menu. A
  `BUILD_ASSERT` checks the order (the control thread highest, flash writes
  lowest).
- The control thread **never blocks** on anything another thread owns:
  - **outwards**: a snapshot struct copied under a `k_spinlock`, and events
    posted with `k_msgq_put(..., K_NO_WAIT)`, dropped and counted when full;
  - **inwards**: requests written under the same spinlock and taken once
    per cycle;
  - **flash writes, reboots, network**: never in the control thread. Hand
    them to a low-priority `k_work_q`.
- A task watchdog (`task_wdt`, hardware fallback) on the control thread,
  fed once per completed cycle.

### The control loop

A control thread is released by a **periodic `k_timer`**, not by
`k_sleep()` after the work (which drifts). Each cycle is four stages,
each in its own function, in this order:

```c
for (;;) {
	cycle_wait();          /* 0. k_timer_status_sync(); >1 expiry = overrun, counted */
	read_inputs(&in);      /* 1. sample sensors, positions, clock, requests: once   */
	compute(&in, &out);    /* 2. pure decisions from `in` only                       */
	actuate(&out);         /* 3. outputs: motor, relays, buzzer                      */
	publish(&in, &out);    /* 4. short, non-blocking: snapshot, events, persistence  */
	task_wdt_feed(wdt);
}
```

- **Time inside a cycle is the cycle clock**: cycle count × period. It is not
  a fresh `k_uptime_get()`, so every decision of one cycle sees the same
  instant, and a test can replay it.
- `struct cycle_in` and `struct cycle_out` hold everything that flows
  between the stages, with **every field commented**: meaning and unit.
- The control law (state machine, regulator) is a **pure function** in its
  own file. It takes no I/O, no time source and no threads, so the test drives
  it directly.
- Telemetry, logging and persistence are **short functions called after
  actuation**, never in the middle of the control computation.

---

## 2. Numbers: no float

Most of our targets have no FPU, and float costs flash, cycles and
determinism. **The firmware does not use `float` or `double`, not even for
telemetry.** Values are formatted from integers. (A float would only be
acceptable at the very last presentation step if a library forced it, and
none does.)

| What | Representation | Example |
|------|----------------|---------|
| Physical quantity | integer in an explicit unit, **unit as name suffix** | `int32_t flow_mlh`, `int64_t pumped_ul`, `int64_t now_ms` |
| Accumulator that grows without bound | `int64_t` | lifetime volume in µL |
| Dimensionless gain, ratio, filter weight | `fix16_t` (Q16.16, libfixmath) | `fix16_t k_lo`, `ema_alpha` |
| Value with a fraction inside a control law | `fix16_t` in its unit | `fix16_t q_hat_mlh` |
| User-facing decimal setting | integer scaled by 10^n, shown with its point | `night_start_ch` = hours × 100 |

Choose the unit so that **the resolution you need is 1 and the range fits
`int32_t`**. µL for volumes, mL/h for flow, ms for time.

### Library: libfixmath

`workspace/modules/libfixmath` is a Zephyr module: upstream libfixmath (MIT),
vendored at a pinned commit, with its options in menuconfig.

- `fix16_t`: range ±32768, resolution 1/65536.
- Saturating `fix16_smul`, `fix16_sadd`, `fix16_ssub`, `fix16_sdiv`.
- Rounding on by default.
- `fix16_from_str` / `fix16_to_str`: decimal text without float or stdio.
- `F16C(0, 85)` builds the constant 0.85 with integers only.
- `fix16_sqrt`, `exp`, `log`, trig: Kconfig options.

```cmake
list(APPEND ZEPHYR_EXTRA_MODULES ${WORKSPACE_MODULES}/libfixmath)   # CMakeLists.txt
```
```
CONFIG_LIBFIXMATH=y                                                 # prj.conf
```

Why this one:
- **libfixmath** is portable C, scalar, maintained, and has the text
  conversion we need.
- **Zephyr's DSP subsystem** (`zdsp`, CMSIS-DSP backend) is for *vectors* of
  Q1.31 fractions in [−1, 1). It is ARM-oriented and has no text conversion:
  the wrong shape for a scalar control law.

For integer unit conversions use Zephyr's own macros:
- `DIV_ROUND_CLOSEST` rounds; it is correct for negative values too;
- `CLAMP`, `MIN`, `MAX`;
- `MSEC_PER_SEC`, `SEC_PER_HOUR`.

Rules:
- **Widen before multiplying**: `(int64_t)a * b`, then divide or saturate.
- **Round, do not truncate**, in anything a loop accumulates.
- **Carry remainders**: when a per-cycle division loses a fraction (volume
  per step), keep the remainder for the next cycle, so nothing drifts.
- **Saturate** instead of overflowing. Signed overflow is undefined
  behaviour.
- **Fixed-point EMA**: with rounded integer math, `avg += α(x − avg)` stalls
  short of `x` once the step rounds to 0. Use Q16 for the average, or force
  a ±1 step.
- Kconfig has no fractions: give gains in per-mille and convert once at
  boot (`fix16_div(fix16_from_int(pm), fix16_from_int(1000))`).

### Enforced, not hoped for

- `prj.conf`: `CONFIG_CBPRINTF_FP_SUPPORT=n`, so there is no float
  formatting.
- **Build check** on FPU-less RISC-V targets. A custom target runs
  `cmake/check_no_float.cmake`, which runs `nm -u` on `libapp.a` and
  `liblibfixmath.a`. Any soft-float routine (`__mulsf3`, `__floatsisf`, ...)
  or float libc call fails the build and names the symbols. Copy it from
  the pump project.
- **The pure control law is compiled with `-mgeneral-regs-only`** in its
  test, so any float in it is a compile error, on x86 too.

---

## 3. Configuration: Kconfig, not `#define`

Every constant someone might want to change is a **Kconfig option**, so it
shows in `west build -t menuconfig`. That covers:
- timings, periods and timeouts;
- thresholds, buffer and queue sizes;
- thread priorities and stacks;
- default ports, servers and names;
- defaults of runtime tunables.

- The project Kconfig goes in `Kconfig.<project>`, sourced from the app's
  `Kconfig` *and* from the tests, so both see the same symbols:
  ```
  mainmenu "..."
  rsource "Kconfig.pump"
  source "Kconfig.zephyr"
  ```
- Organise it in menus: control loop, hardware, alarm, persistence,
  threads, network, defaults of the tunables.
- Every option gets a `help` text when the name alone is not enough, and a
  `range` when there is one.
- **A `#define` is fine only for facts**, not settings:
  - unit factors (`UL_PER_ML`);
  - bit flags;
  - values derived from Kconfig (`MIN_MEAS_MS = CONFIG_..._S * MSEC_PER_SEC`);
  - devicetree helpers;
  - table-building macros.
- Hardware (pins, peripherals, timers) goes in the **devicetree overlay**,
  never in Kconfig or C.
- Runtime tunables live in the settings subsystem (NVS). Their *defaults*
  come from Kconfig.

---

## 4. Coding rules (MISRA C:2012 subset)

Followed:

| Rule | What we do |
|------|------------|
| Dir 4.6 | Fixed-width types (`int32_t`, `uint8_t` ...) for data; `bool` for flags; plain `char` only for text |
| Dir 4.1, Rule 1.3 | No undefined behaviour: widen, saturate, check divisors; never shift a negative value |
| Rule 21.3 | **No dynamic memory**: no `malloc`/`free`, no `k_malloc`, no `k_heap` in application code. Static buffers, sized in Kconfig |
| Rule 17.2 | No recursion (bounded stacks) |
| Rule 17.1 | No `<stdarg.h>` in our code: no variadic functions of our own |
| Rule 21.6 (partly) | `snprintk` only, always bounded; never `sprintf`/`gets`/`scanf`. Logging through `LOG_*` |
| Rule 21.7 | No `atoi`/`atof`/`atol`: use `strtol` with an end pointer and range check, or `fix16_from_str` |
| Rule 15.6 | Braces on every `if`/`else`/loop body |
| Rule 15.7 | Every `if ... else if` chain ends in `else` (a comment if empty) |
| Rule 16.4 | Every `switch` has a `default` |
| Rule 15.1 | No `goto` |
| Rule 17.7 | Use every return value, or cast it to `(void)` on purpose |
| Rule 9.1 | Initialise every variable at its definition |
| Rule 8.7, 8.9 | `static` for anything file-local; narrowest scope |
| Rule 8.13 | `const` pointers for read-only parameters |
| Rule 10.x | No implicit signed/unsigned or narrowing conversions in arithmetic: cast explicitly, compare like types (`0u` vs `0`) |
| Rule 12.1 | Parenthesise mixed operators |
| Rule 13.5 | No side effects on the right of `&&` / `\|\|` |
| Rule 14.4 | Conditions are `bool`: `if (err != 0)`, not `if (err)` |
| Dir 4.9 | `static inline` functions instead of function-like macros, except Zephyr's |
| Rule 2.x | No dead code, no unused parameters without `ARG_UNUSED` |

Waived, deliberately:

- **Rule 15.5** (single exit point) is advisory; early returns are
  allowed in command handlers and parsers.
- **Rule 21.6** stdio: `snprintk` is allowed (Zephyr's, bounded).
- **Zephyr's own macros and headers** are not ours to change.
- **Vendored code** (libfixmath, `wifi_prov` derived from hello_eink) is
  exempt, but every change we make to it follows these rules.

Naming:
- **The unit is the suffix**: `_ms`, `_s`, `_ul`, `_ml`, `_mlh`, `_usteps`,
  `_ch` (hundredths of an hour). Gains carry the gain name (`k_lo`,
  `ema_alpha`); their type `fix16_t` says the rest.
- Booleans read as a fact: `low_is_wet`, `high_got_dry`, `alarm_muted`.
- **Every variable that lives beyond one statement gets a comment**: what
  it is, its unit, and who writes it if another thread reads it.
- Module prefix on public functions (`pump_`, `ctl_`, `params_`).

Tooling:
- Zephyr's warnings, and zero warnings tolerated.
- The pure control law is built in its test with
  `-mgeneral-regs-only -Wconversion -Wsign-conversion`.
- Vendored headers are system includes (`zephyr_system_include_directories`),
  so they do not drown our warnings. Zephyr's own headers trip
  `-Wconversion`: wrap their includes in a
  `#pragma GCC diagnostic push/ignored/pop` in that file.
- `west build -t menuconfig` to review the configuration.

---

## 5. Tests

- The control law is tested **closed-loop** against a plant model, as a
  **ztest suite on `native_sim`** (`tests/<name>/`, `testcase.yaml`):
  ```sh
  west build -p always -b native_sim -d build-test tests/control && ./build-test/zephyr/zephyr.exe
  west twister -T tests -p native_sim
  ```
  Time is simulated, so days of cycles run in under a second. The plant
  model uses integers too.
- The whole firmware also builds for **`native_sim`**, with a simulated
  plant behind the same hardware interface (`hw.h`). It uses host sockets for
  the network (`CONFIG_NET_NATIVE_OFFLOADED_SOCKETS`, no TAP setup).
- Every bug found in a test gets a scenario, like the EMA stall above.
- Before the hardware: the native_sim run against the real services. For
  MQTT and Home Assistant, Mosquitto and HA in containers.

---

## 6. Checklist for a new project

- [ ] `main()` = init + thread start, returns
- [ ] Control thread on a `k_timer`; read → compute → actuate → publish; watchdog
- [ ] Control law in a pure file; ztest closed-loop suite on native_sim
- [ ] Thread priorities/stacks in Kconfig with a `BUILD_ASSERT` on the order
- [ ] No blocking call, flash write or network call in the control thread
- [ ] No `float`/`double`; libfixmath for gains; units as suffixes; `CBPRINTF_FP_SUPPORT=n`
- [ ] `check_no_float.cmake` hooked in for FPU-less targets
- [ ] Every tunable constant in `Kconfig.<project>`; hardware in the overlay
- [ ] No heap; every buffer static and sized in Kconfig
- [ ] Every variable commented with meaning and unit
