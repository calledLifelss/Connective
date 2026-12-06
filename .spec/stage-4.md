TASK — Stage 4 of the Connective UI redesign: DASHBOARD (Connection page).

First read .spec/claude-prompt-v2.md section 3 (Dashboard, all of 3.1–3.5) and section 1 (tokens + shared widgets). Stages 1–3 are done: ConnectiveTheme tokens + ConnectiveMotion, all C* widgets in widgets/common.dart (CGroup, CRow, CSwitch, CSegmented, CChip, CStatusChip, CButton, CIconButton, CField, CFlag, restyled TrafficGraph), shell/sidebar/theme wiring in main.dart.

RULES (same as before):
- Edit ONLY frontend/lib UI code (here: frontend/lib/pages/dashboard_page.dart, frontend/lib/components/server_row.dart, frontend/lib/components/subscription_card.dart). Never modify backend/, daemon/IPC, services, or AppStore behavior/logic. Reading AppStore state is fine.
- Preserve every existing control, label, value and behavior: connect/disconnect, TUN toggle, mode selection, search/filter/sort logic, latency tests, favorites, subscription refresh/update/more-menu, expand/collapse, retry/reconnect actions. Restyle and restructure layout only.
- Do not touch .github/, scripts/, or frontend/test/.
- All colors/sizes from ConnectiveTheme.of(context) tokens. No gradients, glows, blurs, shadows (except popups/tooltips), no ink splash. Max two container levels: page background + group cards; rows inside cards separated by 1px dividers, never nested boxes.
- Do not use git commit.
- When done, reply with: files changed, short summary, flutter analyze result.

DO THIS:

1. PAGE FRAME: page padding 24 horizontal / 20 top; content centred with max width 840; section gap 24. Replace the slogan header ('Your private network' + its subtitle at ~line 134) with the plain page title 'Connection' in the pageTitle style (20/600). No eyebrow, no subtitle.

2. CONFLICT BANNER (spec 3.1): keep the existing visibility condition and the existing dynamic text ('Another VPN tunnel (...) is active. ...'). Restyle: full width, padding 12 vertical / 14 horizontal, rMd radius, warningTint fill, 1px warningBorder, 16px warning icon in warning color, 13px textPrimary text that wraps. 16px below it.

3. CONNECTION CARD (spec 3.2): rebuild _ConnectionHero/_ConnectionOrb/_ConnectAction/_LiveStats/_StatTile/_TunSection into ONE CGroup with three sections separated by the group's 1px dividers (no nested boxes):
   - Section A (status, padding 20): left = power button, 56px circle. Disconnected: surface fill, 1px border, 22px power icon textSecondary. Connecting: same + arc ring (the existing _ConnectionOrb already animates a ring — keep its mechanism, restyle colors to accent). Connected: accent fill, onAccent icon. Error: dangerTint fill, 1px danger at 40% alpha, danger icon. Hover: surfaceHover (accentHover when connected). No glow/outer ring at rest.
     Middle column (16px gap): Row 1: status title 18/600 (existing state label texts) + CStatusChip (Protected=success, Not protected=warning, Connecting=neutral, failed=danger with the failure text). Row 2: CFlag + server name 14/600 + '· NNN ms' 13 textSecondary tabular. Row 3: protocol caption 12 textTertiary (existing text). Row 4: 14px shield icon + 'Traffic is protected through tunnel' in success when connected / 'Traffic is not protected' in textSecondary when not. Row 5: caption 'Selected ...' line with 6px success dot, 'Selected' at 12/600 textSecondary (keep the existing _ModeCaption content/texts). Rows 4px apart, 8px before row 4.
     Right column (top-aligned, right-aligned): Connected → secondary CButton 'Disconnect' (existing icon), caption 'Close the tunnel' 12 textTertiary under it, then the TUN toggle 12px below: compact 28px-tall pill with shield icon, 'TUN' label 11.5/600 and a small CSwitch. Disconnected → the same slot holds the existing connect action as a primary CButton; the TUN toggle stays. Preserve the TUN toggle's existing behavior exactly. Daemon-unreachable state: keep the existing retry/reconnect actions working (their full restyle is a later stage; place them sensibly in this layout).
   - Section B (live traffic): 12/600 label 'Live traffic' at left; small 'Live' indicator (6px success dot + 'Live' caption) right-aligned, only when connected (reuse _LiveDot's behavior). Below: four-column row (Down, Up, Session, Time), cells separated by 1px VERTICAL hairlines (divider token), padding 12/16. Each cell: caption with 14px icon (Down ↓, Up ↑, Session list icon, Time clock icon) + stat value 18/600 tabular. Disconnected: Down/Up show '—' in textTertiary. Keep the existing value formatting/units exactly.
   - Section C (chart): the TrafficGraph widget from common.dart as-is (already restyled in stage 2), height 150, padding 16.

4. COMPACT STICKY BAR (spec 3.3): restyle the existing _CompactBar: height 44, surface background, 1px bottom border, full content width; content: 8px status dot, 'Connected' 13/500, '· <server> · <latency>' in textSecondary, and the CFlag. Disconnected: neutral dot + 'Disconnected'. Keep the existing show/hide trigger mechanism (its fade/slide polish comes in the animations stage).

5. SERVERS (spec 3.4):
   - Header row: section label 'Servers' + '<N> total' caption (existing dynamic count). Right side, in order: search field (width 220, height 32, leading search icon, placeholder 'Search servers…' — keep the existing controller/logic; a CField without label, compact), tinted CIconButton '+' (add subscription — existing action), then the three existing CIconButtons (server list, link, refresh — keep icons, tooltips and actions). Gap 8.
   - Below (12px gap): filter chips row at left (use the EXISTING filter set and labels, restyled as CChip) and the Sort control at right: a text button with 'Sort' in textTertiary + the current value in textPrimary + small chevron; its menu is a surface popup, rMd, 1px border, shadow 0 4 12 rgba(16,24,40,0.10), items 36px tall. Keep existing sort options/logic.
   - Server selection: one CGroup containing a CSegmented with the existing segments (Manual … Auto), full width, and under it the helper row: helper text (existing text, e.g. 'Manual — Germany-3 will be used.') 12 textSecondary at left + 'Use Auto' text button right-aligned (existing action). If the segmented/helper currently live elsewhere on the page, move them into this card without changing behavior.
   - Subscription groups: ONE CGroup for all groups; each group header row per item 6 below; expanded groups show their servers (ServerRow) indented below the header inside the same card.
   - Local servers: section label + a separate CGroup of ServerRows.

6. SUBSCRIPTION GROUP HEADER (spec 3.4, restyle SubscriptionHeader/SubscriptionCard internals; keep the public classes and their APIs): row min height 64.
   - Leading avatar: 36x36, rMd, neutralChip fill, first letter of the name 14/600 textSecondary. No gold, no border.
   - Title row: name 13/600, then '<N> servers' caption, then 16px info icon (textTertiary; warning color when the group has 0 servers or an update problem; danger on update failure — keep the existing conditions that drive these states).
   - Quota line (only when the subscription has usage data): '22 GB / 21 GB used' 12 textSecondary (keep existing formatting), then a 4px progress bar, rPill, track neutralChip, fill accent; above 90% fill warning; over quota fill danger and usage text danger.
   - Expiry (when present): 'Expires ...' 12 textTertiary (existing format); past date → danger.
   - Trailing: refresh CIconButton, more (⋯) CIconButton, expand chevron. Keep all existing actions/menus.
   - Disabled subscription: whole row at 55% opacity. Updating: refresh icon spins (keep existing behavior if present).

7. SERVER ROW (spec 3.5, restyle ServerRow in components/server_row.dart; keep its public API): height 52, padding 0/16, hover surfaceHover.
   - Star CIconButton (outline in textTertiary idle, filled favorite color when starred).
   - CFlag, 12px gap.
   - Radio: 18px circle, 1.5px border; selected = 1.5px accent border + 8px filled accent dot. 12px gap.
   - Name 13/500 over protocol caption 12 textTertiary (existing texts).
   - Trailing: keep whatever exists today (latency, test action, menu). Latency in 12px tabular, color-coded: <150ms success, 150–400ms warning, >400ms danger, timeout/untested '—' textTertiary. Loading test: 12px spinner (1.5px stroke, textTertiary) in the latency cell.
   - Selected row: accentTint background. Connected row: successTint background + CStatusChip 'Connected' (success, 12px check icon) right after the name.
   - Unhealthy/unreachable: name in textSecondary, latency '—' in danger.
   - Persian/mixed server names must keep rendering correctly (LTR container + font fallback already wired in the theme).

8. Run: cd frontend && flutter analyze. Fix every issue you introduced.
