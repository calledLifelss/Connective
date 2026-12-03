Connective Android debug-prototype report
=========================================
Produced: 2026-10-01T19:17:36Z by scripts/collect-android-debug.sh
Package: com.connective.app

Contents:
- connective-debug.log : rolling copy of the in-app session log
                         (Kotlin + Go + Flutter lines, redacted).
- app-debug/           : every session file from files/debug/
                         (connective-debug-<timestamp>.log per run).
- logcat.txt           : full device logcat at collection time.
- logcat-filtered.txt  : Connective/VPN/TUN-relevant tail.
- device-info.txt      : model, android/API, ABI, package + VPN state.
- tombstones.txt       : crash tombstone listing (names only).
- build-info.txt       : MISSING unless filled from the in-app
                         Debug Logs screen header (version/commit/API).

Privacy: session logs are redacted (uuid/password/token/secret/keys
and URL credentials masked), but may contain server hostnames, package
names and timings. Review before forwarding if that matters to you.
