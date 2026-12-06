TASK — Stage 6 of the Connective UI redesign: SETTINGS (Preferences) page.

First read .spec/claude-prompt-v2.md section 5 (Settings) and section 1 (tokens + shared widgets). Stages 1–5 are done: theme tokens + ConnectiveMotion, C* widgets, shell/sidebar, dashboard, routing.

RULES (same as before):
- Edit ONLY frontend/lib UI code (here: frontend/lib/pages/settings_page.dart). Never modify backend/, daemon/IPC, services, or AppStore behavior/logic. Reading AppStore state is fine.
- Preserve every existing control, label, caption, value and behavior: all switches, the port/interval/timeout/concurrency fields and their save logic, the theme picker and the setting it writes, update channel + check flow, notification/login toggles, advanced path fields and their browse buttons. Restyle and restructure layout only. Where the spec below names a caption, it should already match the app's text — if it does not, keep the existing text and note the difference in your summary.
- Do not touch .github/, scripts/, or frontend/test/.
- All colors/sizes from ConnectiveTheme.of(context) tokens. No gradients, glows, blurs, shadows (except popups/dropdowns), no ink splash. Max two container levels.
- Do not use git commit.
- When done, reply with: files changed, short summary, flutter analyze result.

DO THIS in frontend/lib/pages/settings_page.dart:

1. PAGE FRAME: padding 24 horizontal / 20 top; content centred, max width 840; section gap 24; label-to-card gap 8. Replace the 'Make it yours' header + its subtitle with the plain page title 'Preferences' (20/600 pageTitle style). Section labels (Connection, Auto server, Appearance, Updates, Notifications, Advanced) in sentence case, 12/600 textSecondary. Each section is ONE CGroup of CRows (existing icons, titles, captions). Rebuild the local _Group/_LeadIcon/_NumberTile internals on CGroup/CRow/CField as needed; keep the page's public class.

2. CONNECTION section: 'Auto-connect on startup' CRow + CSwitch; 'Update subscriptions on startup' CRow + CSwitch; 'Local proxy port' CRow with caption 'Mixed SOCKS5+HTTP inbound' and a trailing numeric CField width 96, right-aligned (existing controller/save logic).

3. AUTO SERVER section: 'Health check interval' (numeric CField width 96, right-aligned, suffix 's'), 'Test timeout' (suffix 'ms'), 'Test concurrency' (numeric CField width 96). Keep existing captions and save logic; the suffix renders as the field's suffix text in caption style.

4. APPEARANCE section: rebuild the existing theme picker as two selectable tiles side by side, each 132x84, rLg, 1px border, containing a tiny schematic preview drawn with FLAT RECTANGLES in that theme's own colors (window bg, sidebar strip, card, accent bar — simple rects, no text inside the preview), with the label below the tile at 12/500: 'Light theme' with caption 'Soft light — cool grey', 'Dark theme' with caption 'Soft dark — graphite'. Selected tile: 2px accent border. Tapping a tile writes the same settings.theme value the current picker writes ('light' / 'dark'; if the current picker offers a 'system' option too, add a third tile 'System theme' in the same style with a half-light/half-dark preview and keep its value).

5. UPDATES section: rows: 'Current version' (trailing value in textSecondary, caption 'Stable channel'), 'Update channel' (dropdown styled like the dashboard Sort dropdown: surface popup, rMd, 1px border, shadow 0 4 12 rgba(16,24,40,0.10), items 36px; keep existing channels/logic), 'Check automatically' CRow + CSwitch (caption 'Background check at most every few hours'), 'Last checked' (trailing value textSecondary). Below the rows, inside the same CGroup, a final row holding the update action as a CButton, states driven by the EXISTING update state: Idle → secondary CButton 'Check for updates'. Checking → spinner + 'Checking…'. Up to date → 'Check for updates — Up to date' with a 14px success check icon on the 'Up to date' part. Update available → primary CButton (existing label). Error → danger text with a retry action. Keep all existing update wiring (store calls, dialogs) identical.

6. NOTIFICATIONS section: 'Desktop notifications' CRow + CSwitch (caption 'Connect, failover, updates (never spam)'), 'Launch on login' CRow + CSwitch.

7. ADVANCED section: 'sing-box binary' row: path in a CField (mono 12px text) + folder CIconButton (existing browse action). 'Privileged helper' row with 'Auto-detect' in the same pattern (keep whatever the current row actually contains — path field + button — restyled the same way). If a path is invalid/missing, the field shows the error state with 'File not found' (only if the current code validates; if it does not validate today, skip validation and note it).

8. Run: cd frontend && flutter analyze. Fix every issue you introduced.
