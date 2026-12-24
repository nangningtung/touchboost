# TouchBoost A50

**Native Samsung `input_booster` touch CPU boost for the Galaxy A50 (SM-A505F, Exynos 9610).**
Shell-only KernelSU / Magisk module. No APK, no daemon, no Xposed, no background process.

[![Platform](https://img.shields.io/badge/platform-Magisk%20%7C%20KernelSU-2ea44f)](#installation)
[![Device](https://img.shields.io/badge/device-SM--A505F%20(Exynos%209610)-1f6feb)](#compatibility)
[![Release](https://img.shields.io/badge/release-v1.0.0-blueviolet)](../../releases/latest)
[![License](https://img.shields.io/badge/license-MIT-yellow)](#license)

---

## Table of contents

- [The short version](#the-short-version)
- [Why this exists](#why-this-exists)
- [Measured results](#measured-results)
- [Compatibility](#compatibility)
- [What it changes (and what it does not)](#what-it-changes-and-what-it-does-not)
- [Tuning profile](#tuning-profile)
- [How it works](#how-it-works)
- [Installation](#installation)
- [Verify it is active](#verify-it-is-active)
- [Configuration and opt-out](#configuration-and-opt-out)
- [Uninstall and rollback](#uninstall-and-rollback)
- [Logs and troubleshooting](#logs-and-troubleshooting)
- [Project layout](#project-layout)
- [Build from source](#build-from-source)
- [Safety notes and limits](#safety-notes-and-limits)
- [FAQ](#faq)
- [Credits and license](#credits-and-license)

---

## The short version

During a touch, the Galaxy A50's kernel exposes four Samsung `input_booster`
tables that decide which big/little CPU frequencies are requested for the touch
head and tail phases. Out of the box those tables ask for conservative CPU
speeds.

TouchBoost writes a higher, **verified** frequency profile into those four
tables. The result is that the CPU is already at a responsive frequency while
your finger is touching the screen, instead of ramping up late.

- Works entirely in the kernel's existing `input_booster` interface.
- Active by default after install — no switches to remember.
- Saves the original table contents before the first write and restores them on
  uninstall.
- Writes **only** the four booster nodes. It does not touch the CPU governor,
  thermal limits, display mode, or the touch controller.

> The A50 panel is 60 Hz (~16.67 ms per frame). TouchBoost does **not** make the
> screen faster than 60 Hz; it makes the CPU react faster while a touch is being
> handled.

---

## Why this exists

On the A50, touch latency is dominated by two things:

1. **Display pipeline** — fixed 60 Hz AMOLED (~16.67 ms quantization). Software
   cannot change this.
2. **CPU wake-up during input** — how quickly the big cores reach a useful
   frequency once the touch driver reports input.

TouchBoost targets the second part using the mechanism Samsung already built
into the kernel: `input_booster`. Because the kernel itself requests these
frequencies on input, the effect is real CPU boosting triggered by real touches,
not a governor tweak or a placebo foreground script.

---

## Measured results

Measured on a Galaxy A50 (SM-A505F, Exynos 9610) with real touch input:

| State | Big cores (cpu4–7) | Little cores (cpu0–3) |
| --- | --- | --- |
| Idle, before touch (stock) | 1.04 – 1.24 GHz | 0.70 – 1.05 GHz |
| While touching / scrolling | **1.51 – 2.31 GHz** (avg ≈ 2.05 GHz) | **1.33 – 1.74 GHz** |
| Idle again | 1.04 – 1.14 GHz | — |

The boost appears only while the touch booster windows are active and falls
back to normal idle frequencies afterward.

---

## Compatibility

| Item | Requirement |
| --- | --- |
| Device | Samsung Galaxy A50 (`a50`, `a50dd`, `a50*`), model `SM-A505*` |
| SoC | Exynos 9610 |
| Display | 60 Hz AMOLED (no refresh-rate claims) |
| Root | Magisk or KernelSU with working root shell |
| ROM | GSI/Treble or stock-based ROM that keeps Samsung's `input_booster` sysfs nodes |

`customize.sh` and the runtime scripts both check the device fingerprint and
abort on unsupported devices. If your ROM does not expose
`/sys/devices/virtual/input_booster`, the module will log that the nodes are
missing and make no writes.

---

## What it changes (and what it does not)

**Writes only these four kernel nodes:**

- `/sys/devices/virtual/input_booster/touch/freq`
- `/sys/devices/virtual/input_booster/touch/time`
- `/sys/devices/virtual/input_booster/multitouch/freq`
- `/sys/devices/virtual/input_booster/multitouch/time`

**Does not touch:**

- CPU governor, scaling min/max, or thermal configuration
- IRQ affinity, scheduler, or VM settings
- Display refresh rate, panel mode, GPU, or resolution
- Touch controller firmware/state (no I2C writes, no touch IC commands)
- Any other kernel node

---

## Tuning profile

All frequencies are in kHz and were verified against the phone's available OPP
lists. The profile is applied by default.

| Phase | Table | Entry |
| --- | --- | --- |
| touch head | `touch/freq` | `2 1976000 1456000 0 0 1 0` |
| touch head | `touch/time` | `2 200 0 0` |
| touch tail | `touch/freq` | `3 1508000 1118000 0 0 1 0` |
| touch tail | `touch/time` | `3 0 800 0` |
| multitouch head | `multitouch/freq` | `1 1976000 1456000 0 0 1 0` |
| multitouch head | `multitouch/time` | `1 1000 0 0` |
| multitouch tail | `multitouch/freq` | `2 1508000 1118000 0 0 1 0` |
| multitouch tail | `multitouch/time` | `2 0 800 0` |

**Line formats**

```text
freq: <level_id> <big_khz> <little_khz> <mif_khz> <int_khz> <hmp_boost> <dma_latency>
time: <level_id> <head_ms> <tail_ms> <phase_ms>
```

**Available OPPs on this device**

- Big (cpu4–7), kHz: `2314000 2210000 2184000 2080000 1976000 1898000 1760000 1664000 1508000 1456000 1350000 1248000 1144000 1040000`
- Little (cpu0–3), kHz: `1742000 1638000 1534000 1456000 1326000 1222000 1118000 1053000 910000 806000 702000`

All tunables are plain variables near the top of `service.sh`
(`TOUCH_FREQ_HEAD`, `TOUCH_FREQ_TAIL`, `TOUCH_TIME_HEAD`, `TOUCH_TIME_TAIL`,
`MULTI_FREQ_HEAD`, `MULTI_FREQ_TAIL`, `MULTI_TIME_HEAD`, `MULTI_TIME_TAIL`).
Edit them before building if you want to experiment; values outside the OPP
lists will not produce a useful frequency.

---

## How it works

### Kernel store behavior

The Samsung `input_booster` store parses only the **first newline-delimited
entry** of each write. The module therefore writes each table entry as its own
single-line write (for example, the touch head frequency line and then the
touch tail frequency line separately), and reads each node back afterward to
verify both expected lines are present.

### Boot and apply flow

1. **Install** — `customize.sh` checks the device and sets file permissions
   only. It performs no kernel writes.
2. **`post-fs-data.sh`** — early device check and logging only; no kernel
   writes.
3. **`service.sh`** — waits for `sys.boot_completed=1`, checks the opt-out
   state, then waits for display ON (`mScreenState=ON`) with a 5 s poll loop.
4. **Baseline** — on first apply, when `input_booster.baseline` does not exist
   yet, the four current node values are copied to `orig/` inside the module
   directory before any profile write. Later boots keep the same baseline,
   because the kernel resets the tables on reboot and the saved originals are
   still what uninstall must restore.
5. **Apply** — each profile line is written and verified by readback. Failures
   are logged individually.
6. **Exit** — the service exits after applying. The kernel keeps the tables
   until the next reboot; the module re-applies on every boot.

### Logging

- File: `/data/adb/modules/touchboost/touchboost.log`
- Rotation: 64 KB, previous log kept as `touchboost.log.old`
- logcat tag: `TouchBoost`

---

## Installation

1. Download `TouchBoost-A50-v1.0.0.zip` from the
   [latest release](../../releases/latest).
2. Install the zip in **Magisk** (Modules → Install from storage) or
   **KernelSU** (Module → Install).
3. Reboot.
4. Unlock the screen once (the service waits for display ON) and use the phone
   normally.

The module directory after install is `/data/adb/modules/touchboost`.

> If you previously installed an older test build with module id
> `touchboostv2`, remove or disable that module before installing v1.0.0 to
> avoid two modules writing the same nodes.

---

## Verify it is active

With root:

```sh
cat /sys/devices/virtual/input_booster/touch/freq
cat /sys/devices/virtual/input_booster/touch/time
cat /sys/devices/virtual/input_booster/multitouch/freq
cat /sys/devices/virtual/input_booster/multitouch/time
cat /data/adb/modules/touchboost/touchboost.log
```

Expected `touch/freq` value:

```text
2 1976000 1456000 0 0 1 0|3 1508000 1118000 0 0 1 0
```

The log should contain lines showing the profile applied and verified, for
example the saved baseline, the applied writes, and
`service: input_booster profile applied and verified`.

To see the effect live, compare CPU frequencies while idle and while touching the
screen:

```sh
cat /sys/devices/system/cpu/cpu4/scaling_cur_freq
cat /sys/devices/system/cpu/cpu0/scaling_cur_freq
```

---

## Configuration and opt-out

| What | How |
| --- | --- |
| Disable after reboot | `touch /data/adb/modules/touchboost/disabled` (creates the standard module `disabled` file) |
| Disable via environment | `TOUCHBOOST_DISABLE=1` in the service environment |
| Dry run (no writes) | `TOUCHBOOST_DRY_RUN=1` or run `service.sh --dry-run` |
| Tune profile | Edit the `TOUCH_*` / `MULTI_*` variables at the top of `service.sh`, then rebuild/reinstall |

Dry-run performs the same boot/display guards and logs every line it would
write, but makes **zero** sysfs writes and does not create a baseline.

When disabled, the service logs that it is skipping all writes and exits. The
kernel tables return to defaults on the next reboot; to restore saved originals
immediately in the current boot, use uninstall or reboot.

---

## Uninstall and rollback

Remove the module in Magisk/KernelSU, or run its `uninstall.sh`.

`uninstall.sh`:

1. Checks the device guard.
2. If `input_booster.baseline` exists, reads the four files from `orig/` and
   writes each saved entry back as its own single line (best effort).
3. Logs the result and removes logs, `orig/`, and the baseline file.
4. Uses **no** touch controller commands.

With no saved baseline, it logs and leaves the kernel nodes untouched. The
kernel also resets the booster tables on reboot, so a reboot always returns to
stock behavior.

---

## Logs and troubleshooting

| Symptom | Likely cause | Check |
| --- | --- | --- |
| Module installs but no boost | ROM lacks the `input_booster` nodes, or device guard rejected | `ls /sys/devices/virtual/input_booster`; `touchboost.log` |
| Log says display not ON / boot timeout | Service exited before unlock or boot completion | Reboot, unlock the screen once, wait a few seconds |
| Values revert after reboot | Normal until `service.sh` reapplies after unlock | Wait for display ON, check log again |
| Only first entry present in a node | Kernel store parsed only the first line | Module already writes entries one line at a time; check for write failures in log |

Useful commands:

```sh
# module state
ls -l /data/adb/modules/touchboost
cat /data/adb/modules/touchboost/module.prop

# logs
cat /data/adb/modules/touchboost/touchboost.log
logcat -d -s TouchBoost

# saved originals
ls -l /data/adb/modules/touchboost/orig
cat /data/adb/modules/touchboost/orig/*
```

---

## Project layout

```text
touchboost/
├── module.prop          # module metadata (id, name, version)
├── customize.sh         # install-time device guard + permissions
├── post-fs-data.sh      # early device check and logging only
├── service.sh           # boot/display wait, baseline save, apply + verify
├── uninstall.sh         # restore originals and clean module state
├── build.py             # builds the installable zip with Unix permissions
├── README.md            # this file
├── CHANGELOG.md         # release history
├── LICENSE              # MIT
└── .gitignore           # excludes build output and local artifacts
```

The installable zip is written to `../dist/TouchBoost-A50-v1.0.0.zip` relative
to the repository root.

---

## Build from source

Requirements: Python 3.8+ (standard library only).

```sh
python build.py
```

The script creates a zip rooted at the module files and stores correct Unix
permission bits (`0644` for config/docs, `0755` for shell scripts) via
`external_attr`, so the module works when installed directly by Magisk or
KernelSU.

---

## Safety notes and limits

- **Power and heat:** higher CPU frequencies during touch can increase power
  draw and temperature. Values stay within the device's verified OPP lists and
  apply only to the touch/multitouch head and tail windows.
- **Scope:** this is a static shell module; it does not hook apps, modify
  framework behavior, or require LSPosed/Xposed. Keeping it in `input_booster`
  also means there is nothing that can crash SystemUI or bootloop the device.
- **60 Hz ceiling:** the panel stays 60 Hz. Responsiveness gains come from CPU
  readiness on touch, not extra frames.
- **Verified by readback:** the service checks node contents after writing and
  logs any mismatch; it never claims success silently.
- **Tested on:** Samsung Galaxy A50 (SM-A505F, Exynos 9610). Other devices and
  ROMs are unsupported.

---

## FAQ

**Does it need LSPosed, Xposed, or an APK?**
No. It is pure shell and sysfs.

**Will it conflict with other performance modules?**
It only writes the four `input_booster` nodes. Conflicts are possible only with
another module that also writes the same nodes (for example an older
`touchboostv2` test build); do not run two boost modules at once.

**Does it change the CPU governor or overclock?**
No. It selects frequencies from the phone's existing OPP lists through the
kernel's booster interface.

**Why do values disappear after reboot?**
The kernel resets booster tables at boot by design; `service.sh` re-applies the
profile after boot completes and the screen is on.

**How do I get back to stock?**
Uninstall the module (restores saved originals immediately, best effort) and/or
reboot.

---

## Credits and license

Built and tested on a Galaxy A50 (SM-A505F) by
[nangningtung](https://github.com/nangningtung).

Licensed under the [MIT License](LICENSE).
