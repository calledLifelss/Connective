TASK — Stage 5 of the Connective UI redesign: ROUTING & PRIVACY page.

First read .spec/claude-prompt-v2.md section 4 (Routing & privacy) and section 1 (tokens + shared widgets). Stages 1–4 are done: ConnectiveTheme tokens + ConnectiveMotion, all C* widgets in widgets/common.dart, shell/sidebar in main.dart, dashboard restyled.

RULES (same as before):
- Edit ONLY frontend/lib UI code (here: frontend/lib/pages/routing_page.dart). Never modify backend/, daemon/IPC, services, or AppStore behavior/logic. Reading AppStore state is fine.
- Preserve every existing control, label, caption text, value and behavior: routing mode selection, TUN enable + MTU field, DNS selection, kill switch, split-tunneling mode + app picker (add-by-name, filter, refresh, checkboxes). Restyle and restructure layout only.
- Do not touch .github/, scripts/, or frontend/test/.
- All colors/sizes from ConnectiveTheme.of(context) tokens. No gradients, glows, blurs, shadows (except popups), no ink splash. Max two container levels.
- Do not use git commit.
- When done, reply with: files changed, short summary, flutter analyze result.

DO THIS in frontend/lib/pages/routing_page.dart:

1. PAGE FRAME: padding 24 horizontal / 20 top; content centred, max width 840; section gap 24; section label to its card gap 8. Page title stays 'Routing & privacy' in the pageTitle style (20/600) — DELETE the subtitle 'Decide precisely what travels through the tunnel — and what stays local.' Section labels in sentence case (Routing mode, TUN, DNS, Kill switch, Split tunneling), 12/600 textSecondary. Each section is ONE CGroup.

2. RADIO GROUPS (Routing mode, DNS, Split tunneling): rebuild _ChoiceTile visuals as rows inside the section's CGroup. Each option is a CRow-like row: existing 18px icon at left, title 13/500, caption = the existing helper text, and a radio on the RIGHT: 18px circle, 1.5px border; selected = 1.5px accent border + 8px filled accent dot. Selected row: accentTint background + accent icon. Unselected: transparent, hover surfaceHover. Exactly one selection per group; keep the existing selection state and onChanged wiring identical.

3. TUN section: 'Enable TUN' row (existing icon if any, existing caption) with a CSwitch at right. 'Interface MTU' row: title + existing caption ('Lower it if large packets misbehave'), trailing numeric CField width 96, right-aligned text, wired to the existing controller/logic. When TUN is off, the MTU row stays visible at 55% opacity and non-interactive.

4. KILL SWITCH section: one row, existing title/caption, CSwitch at right. Existing wiring unchanged.

5. SPLIT TUNNELING section: the radio group from item 2 (Off / Bypass VPN for these apps / Only these apps use VPN, with existing captions). When the mode is not 'Off', show BELOW the radios, inside the same CGroup and separated by a divider, the app picker (keep all existing logic):
   - A CField 'Add app by exe name (e.g. firefox)' (existing hint if different — keep existing) with an inline 'Add' text button at its right (existing action).
   - A CField with leading search icon, 'Filter apps…' (existing filter controller).
   - Caption row: 'Running apps appear first' with its existing small leading icon; keep the existing 'Refresh' text action at the right if present today.
   - Scrollable list, max height 320, of app rows, each 48px: checkbox (18px, radius 5, 1.5px border; checked = accent fill with white tick), name 13/500, caption in the existing format (running state / count / id texts as today).
   - Empty filter result: centred caption 'No apps match your filter.' Empty running-apps list: centred caption 'No running apps found.' (Only add these if the current code has no equivalent empty state; if it has one, keep its text.)

6. Run: cd frontend && flutter analyze. Fix every issue you introduced.
