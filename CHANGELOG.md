# Changelog

All notable changes to TouchBoost A50 are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [v1.0.0] - 2026-12-24

First public release.

### Added

- Native Samsung `input_booster` touch/multitouch CPU boost profile for the
  Galaxy A50 (SM-A505F, Exynos 9610).
- Verified profile for `touch/{freq,time}` and `multitouch/{freq,time}`,
  applied line-by-line and checked by readback.
- Automatic baseline capture into `orig/` before the first write, restored by
  `uninstall.sh`.
- Boot flow: wait for `sys.boot_completed=1` and display ON before applying;
  re-apply the profile each boot.
- Device guard in `customize.sh`, `post-fs-data.sh`, `service.sh`, and
  `uninstall.sh`.
- Opt-out methods: `disabled` file or `TOUCHBOOST_DISABLE=1`.
- Safe dry-run mode: `TOUCHBOOST_DRY_RUN=1` or `service.sh --dry-run`.
- Logging to `touchboost.log` with 64 KB rotation and logcat tag `TouchBoost`.
- Standard-library-only build script that produces a zip with Unix permission
  bits.
- Detailed documentation: installation, verification, tuning, troubleshooting,
  safety notes.

### Notes

- No APK, no daemon, no LSPosed/Xposed dependency.
- The A50 stays at 60 Hz; only CPU responsiveness during touch handling is
  affected.
