TASK — Stage 8 of the Connective UI redesign: ADD SUBSCRIPTION DIALOG + GLOBAL STATES.

First read .spec/claude-prompt-v2.md section 7 (Add subscription dialog) and section 8 (Global states). Stages 1–7 are done: theme tokens + ConnectiveMotion, C* widgets, shell/sidebar, dashboard, routing, settings, logs.

RULES (same as before):
- Edit ONLY frontend/lib UI code. Never modify backend/, daemon/IPC, services, or AppStore behavior/logic. Reading AppStore state is fine.
- Preserve every existing control, label, value and behavior: the dialog's fields, save/cancel flow and error handling; all existing state handling on the dashboard. Restyle and restructure layout only.
- Do not touch .github/, scripts/, or frontend/test/.
- All colors/sizes from ConnectiveTheme.of(context) tokens. No gradients, glows, blurs, no ink splash. Shadows only on dialogs/popups.
- Do not use git commit.
- When done, reply with: files changed, short summary (including which global states you found already correct and which you fixed), flutter analyze result.

PART A — ADD SUBSCRIPTION DIALOG (spec section 7). Find the existing add-subscription dialog (search the codebase for the 'Add subscription' title — it lives in the dashboard/subscription components; there is also a widget test frontend/test/subscription_dialog_test.dart that must keep passing — do NOT edit the test, but keep the dialog's keys/labels/semantics it relies on):
- Modal: scrim in the scrim token, width 440, surface fill, rXl radius, 1px border, shadow 0 8 24 rgba(16,24,40,0.14).
- Header (padding 20/20/12): a 32x32 rMd tile in accentTint holding the cloud-download icon in accent; title 'Add subscription' at 16/600; a CIconButton close (28px) at the right. NO subtitle — delete the tagline 'Bring a whole server list into Connective' if present.
- Body (padding 0/20): CField 'Name' with placeholder 'e.g. Germany Servers'; CField 'Subscription URL' with placeholder 'https://…'; then a CRow-style line 'Enabled' with caption 'Disabled subscriptions are skipped on update' and a CSwitch (on by default). 16px between elements. Keep the existing controllers, initial values and the enabled flag's wiring.
- Footer (padding 16/20, right-aligned, 8px gap, 1px top divider): text CButton 'Cancel' and primary CButton 'Save'. Keep the existing callbacks.
- Validation: Save is disabled until both fields are non-empty. An invalid URL shows the field's error state with 'Enter a valid URL starting with https://' (if the current code validates differently, adopt this message and keep its validation trigger). While saving, the Save button shows its spinner (CButton loading). A save failure shows a danger caption above the footer with the existing error text.
- Keep the current dialog show/dismiss mechanism as-is (its entrance/exit transitions are the next stage).

PART B — GLOBAL STATES (spec section 8). Audit the current app against every state below; fix only what is missing or wrong, and list in your summary what was already correct:
1. Daemon unreachable: the connection card shows status title 'Daemon not running' with a danger chip, the power button disabled at 45% opacity, and the existing retry action presented as a secondary CButton.
2. Connecting / Disconnecting / Failed states render as specified in spec 3.2 (titles, chips, power-button styles).
3. Empty servers: when there are 0 servers, the servers area shows centred 13px textSecondary 'No servers'; when a search/filter returns nothing it shows 'No servers match your filters'; when no subscriptions exist, the existing add action appears there as a text button.
4. Empty subscription group (0 servers): the group row is muted with the amber (warning) info icon.
5. Search with no results anywhere it applies: 'No results for "<query>"'.
6. Expired / over-quota subscription: expiry date in danger, progress fill in danger (already in stage 4 — verify).
7. Loading latency tests: the latency cell shows a 12px indeterminate spinner (1.5px stroke, textTertiary), never a shimmer.
8. Disabled controls everywhere: 45% opacity, no hover response (check the C* widgets and page-level controls).
9. Focus: every focusable control shows the 2px accent focus ring (45% alpha, offset 2) from the theme; everything reachable by keyboard.

Run: cd frontend && flutter analyze. Fix every issue you introduced. Also run the subscription dialog test (flutter test test/subscription_dialog_test.dart) and confirm it passes.
