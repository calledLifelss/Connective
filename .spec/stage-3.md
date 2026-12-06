TASK — Stage 3 of the Connective UI redesign: APP SHELL + SIDEBAR + THEME WIRING.

First read .spec/claude-prompt-v2.md section 2 (Layout / Shell / Sidebar) and section 9.2 (sidebar parts). Stages 1-2 are done: ConnectiveTheme is a ThemeExtension (ConnectiveTheme.of(context), buildLightTheme()/buildDarkTheme(), ConnectiveMotion) and widgets/common.dart has the C* widgets (CGroup, CRow, CSwitch, CSegmented, CChip, CStatusChip, CButton, CIconButton, CField, CFlag).

RULES (same as before):
- Edit ONLY frontend/lib UI code (here: frontend/lib/main.dart). Never modify backend/, daemon/IPC, services, or AppStore behavior/logic. Reading AppStore state is fine.
- Preserve every existing control, label, value, navigation target and behavior (tray menu, auth dialog flow, page switching, window controls).
- Do not touch .github/, scripts/, or frontend/test/.
- All colors/sizes from ConnectiveTheme.of(context) tokens. No gradients, glows, blurs, shadows, ink splash. The OS/KDE title bar stays untouched.
- Do not use git commit.
- When done, reply with: files changed, short summary, flutter analyze result.

DO THIS in frontend/lib/main.dart:

1. THEME WIRING: the desktop MaterialApp (ConnectiveApp, ~line 227) currently uses theme: ConnectiveTheme.buildDarkTheme(). Change it to follow the saved preference: theme: ConnectiveTheme.buildLightTheme(), darkTheme: ConnectiveTheme.buildDarkTheme(), themeMode: derived from the store's settings.theme string ('light' -> ThemeMode.light, 'system' -> ThemeMode.system, anything else -> ThemeMode.dark). The build method already rebuilds when the store notifies; read settings from the same store instance the build already uses. The Android MaterialApp keeps buildDarkTheme() as its theme (Android UI is out of scope for this redesign).

2. SIDEBAR (_Sidebar, _BrandMark, _SidebarItem, _SidebarStatus if present): rebuild to spec section 2:
   - Sidebar container: background = sidebar token, 1px right border in border token, fixed width 208. NO gradient (remove sidebarGradient usage here).
   - Brand row at top: padding 16px top/sides, 12px bottom. Brand tile: 28x28, accent fill, rSm radius, white infinity glyph (use the existing infinity mark/drawing if one exists in _BrandMark; otherwise the Material icon Icons.all_inclusive at 18px in onAccent). Next to it: "Connective" in 15px w600 textPrimary. NO tagline text under it (delete the "PRIVATE NETWORK" caption if present).
   - Nav items (Dashboard, Routing, Logs, Settings): height 36, rMd radius, horizontal margin 8, internal padding 10. Icon 18px + label 13.5px w500, gap 8. Selected: accentTint background, accent icon, accent label at w600. Unselected: transparent background, textSecondary icon+label. Hover (unselected only): surfaceHover background, 100ms (ConnectiveMotion.dur). Gap between items: 2px.
   - Count badge: if a nav item shows a count today (e.g. server count on Dashboard), keep it: right-aligned pill, neutralChip fill, 11px textSecondary text, rPill, padding 6 horizontal / 1 vertical. If no count exists today, do not invent one.
   - Remove any "Workspace"/"Session" section labels if present.
   - Session status pinned at the bottom: 1px top divider (divider token). Row: 8px status dot (success when connected, danger when the daemon is unreachable, textTertiary otherwise), then a column: server name (or state text) 12.5px w500 textPrimary with ellipsis, caption below in caption style (e.g. "Connected · Germany" when connected; "Tap to connect" when disconnected — keep the exact texts the current code shows if it shows equivalents). The whole row is tappable and navigates to the Dashboard page (preserve any existing tap behavior if different). Hover: surfaceHover.
   - Page area: background = bg token. Do NOT add max-width/padding wrappers in this stage (pages are normalized in their own stages).

3. AUTH DIALOG (_AuthDialog in main.dart): restyle only its visuals to the spec's dialog rules (surface fill, rXl radius, 1px border, 20px padding, title pageTitle style... title here is a dialog title: use 15px w600 textPrimary, body caption style, primary CButton for the main action if it has one). Keep its logic, fields and buttons identical. If _AuthDialog is not in main.dart, skip this item and say where it lives.

4. Run: cd frontend && flutter analyze. Fix every issue you introduced.
