# Android Direction-B screenshots

Captured at 390×844 logical pixels (1×) from the shared golden harness:
`frontend/test/android_design_test.dart` for the new UI, and a throwaway
capture test against the pre-redesign revision (`eef3390`) for the baseline.

- `before/` — the five tabs before the redesign, captured on the baseline.
  The baseline Android shell hard-coded the dark palette, so its “light”
  captures are byte-identical to its dark captures; both are included for a
  complete before/after matrix.
- `after/` — the five tabs after the redesign, in the soft-light and dark
  palettes. The Android app now follows `ThemeMode.system`.

| Tab | Before | After (light) | After (dark) |
| --- | --- | --- | --- |
| Home | `before/home-dark.png` | `after/home-light.png` | `after/home-dark.png` |
| Servers | `before/servers-dark.png` | `after/servers-light.png` | `after/servers-dark.png` |
| Subs | `before/subs-dark.png` | `after/subs-light.png` | `after/subs-dark.png` |
| Settings | `before/settings-dark.png` | `after/settings-light.png` | `after/settings-dark.png` |
| Logs | `before/logs-dark.png` | `after/logs-light.png` | `after/logs-dark.png` |

The seeded fixture is intentionally the same in both sets (subscription
remarks with ⭐/♾️ markers, mixed health/latency, three log levels), so the
images show the design change rather than a content change.
