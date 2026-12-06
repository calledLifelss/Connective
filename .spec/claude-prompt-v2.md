The target look is a calm, compact, native-feeling desktop utility. It should look like something a senior product designer drew by hand for GNOME/KDE users: neutral, soft-cornered, quiet. The current dark “midnight and honey” theme (gold gradients, glows, tracked uppercase eyebrows, big slogan headings, tinted boxes inside boxes) is being removed entirely.
0. Hard rules (read twice)

    No copy that sells. Delete these slogans and eyebrows:
        “Your private network” and its subtitle “A single, quiet layer between you and the open internet.”
        “Make it yours” and its subtitle.
        The subtitle under “Routing & privacy” (“Decide precisely what travels…”).
        The eyebrow labels CONNECTION, NETWORK, PREFERENCES and DIAGNOSTICS, including the dash prefix.
        The sidebar tagline “PRIVATE NETWORK”.
        The dialog tagline “Bring a whole server list into Connective”.

    Page titles become plain: Connection, Routing & privacy, Preferences, Logs. All functional labels and helper text stay (for example “Traffic is protected through tunnel”, “Manual — Germany-3 will be used.”, “Running apps appear first”, “Secrets are redacted before they reach this view” as a one-line caption under the log filter).
    No decorative effects. No gradients, glows, blurs, inner shadows, tinted overlays or animated backgrounds. The only shadows allowed are on dialogs and popup menus. Cards use a 1px border and no shadow.
    No oversized type. The largest text in the app is 20px.
    Maximum two container levels. Level 1 is the page background. Level 2 is a group card. Inside a card, rows are separated by 1px dividers, never by nested boxes. Stat cells inside the connection card are divided by vertical hairlines, not boxed. The only small “containers” allowed are chips, badges, icon buttons and inputs.
    Corners are soft and consistent. Use only the radius tokens below. Nothing is sharp (0–3px) and nothing is pill-shaped unless it is a chip, switch, segmented thumb or progress bar.
    Compact. Row heights, paddings and type sizes follow the tokens below. If in doubt, go smaller, not bigger.
    Colour is semantic. The accent blue is for selection and primary actions only. Green means connected or protected, amber means warning, red means error or over-quota. Everything else is neutral grey.
    The OS draws the window title bar (“Connective” centred, with window buttons). Leave it alone. Do not draw a custom title bar.
    Minimum window width is 900px. Verify every screen at 900×600 and at 1280×800 with no overflow, and no clipping of text on the right edge. Content is centred with a max width of 840px; the sidebar is fixed.

1. Design tokens

Create these as a ThemeExtension inside ConnectiveTheme and remove all old colours. Ship two themes, Light (default) and Dark, so the existing Appearance row stays functional.
Colours (hex)
Token	Light	Dark
bg (window)	#F5F6F8
	#15171B
sidebar	#EEF0F3
	#1A1D22
surface (cards, inputs)	#FFFFFF
	#1E2227
surfaceHover	#F6F7F9
	#242930
surfacePressed	#EEF0F3
	#2A2F37
border	#E2E5EA
	#2E333B
divider	#ECEEF2
	#272B32
textPrimary	#1B1F27
	#E8EAEE
textSecondary	#5B6472
	#A3ABB8
textTertiary	#8A93A1
	#727A88
accent	#2F6FEB
	#5B8DEF
accentHover	#2A63D4
	#6F9BF2
accentPressed	#2458BC
	#4A7BDD
accentTint	#E8F0FD
	#1F2D4A
onAccent	#FFFFFF
	#0F1420
success	#1E8E5A
	#4CC38A
successTint	#E4F4EC
	#1A2E25
warning	#9A6A12
	#E0B050
warningTint	#FBF1DC
	#33291A
warningBorder	#F0DDB0
	#4A3B20
danger	#C93C3C
	#EE7272
dangerTint	#FBE8E8
	#35201F
neutralChip	#EEF0F3
	#2A2F37
favorite (filled star)	#E0A526
	#E0B050
chartDown	#2F6FEB
	#5B8DEF
chartUp	#0E9F8E
	#3CC3B0
scrim	#000000 at 40%
	#000000 at 55%
switchOff	#C9CED6
	#3A404A
Corner radii
Token	Value	Used for
rXs	6	checkboxes (5), log level badge, small tags
rSm	8	sidebar items, icon buttons, flags (3), list rows inside a card
rMd	10	buttons, inputs, segmented control, banner, dropdowns
rLg	14	group cards, theme preview tiles
rXl	16	dialogs
rPill	999	chips, switches, progress bars
Spacing (4px base)

Scale: 4, 8, 12, 16, 20, 24, 32. Use only these.

    Page padding: 24 horizontal, 20 top.
    Gap between sections: 24.
    Section label to its card: 8.
    Row padding: 12 vertical, 16 horizontal.
    Icon-to-text gap: 12.

Borders

1px for cards, inputs, buttons and dividers. The focus ring is 2px accent at 45% alpha, offset 2, on every focusable control. Selected input border is 1.5px accent.
Typography

    Family: Adwaita Sans, fallback Cantarell, then Red Hat Text, then Vazirmatn for Persian. Mono: JetBrains Mono, fallback Adwaita Mono. Use fontFamilyFallback lists.
    Server names can mix Latin and Persian (for example “Germany-2 (ایرانسل جدید)”). Render names in an LTR container with Vazirmatn in the fallback so the mixed string looks right.
    Numeric values use FontFeature.tabularFigures().

Role	Size / weight / line height
Page title	20 / 600 / 28
Section label (sentence case, no tracking)	12 / 600 / 16, textSecondary
Row title	13 / 500 / 18
Body and helper text	13 / 400 / 18
Caption	12 / 400 / 16, textSecondary or textTertiary
Stat value	18 / 600 / 24 (tabular)
Status title (“Connected”)	18 / 600 / 24
Chip text	11.5 / 500
Log text	12 / 400 mono
Button text	13 / 500
Shared widgets (build these first in widgets/common.dart)

    CGroup: group card, surface, 1px border, rLg, children separated by 1px divider inset 16 each side.
    CRow: leading icon (18px, textSecondary, no tile behind it), title plus optional caption, trailing control. Min height 48 (44 if single line). Hover surfaceHover (100ms).
    CSwitch: 36×20 track, 16 thumb, 2 inset. On is accent, off is switchOff.
    CSegmented: height 36, track neutralChip with rMd, 2px inner padding. The selected thumb is surface with a 1px border and rSm plus 1 (9px), no shadow. Labels are 13/500, with accent text on the selected segment.
    CChip (filter): height 30, horizontal padding 12, rPill, 12/500. Idle is transparent with 1px border and textSecondary. Selected is accentTint fill, accent text, and no border.
    CStatusChip: height 22, rPill, 11.5/500, optional 6px dot. Variants are success, warning, danger and neutral (tint background plus the matching strong colour for text).
    CButton: height 36, horizontal padding 14, rMd. Primary is accent fill with onAccent text. Secondary is surface with 1px border and textPrimary. Text variant has no fill and accent text. Disabled is 45% opacity.
    CIconButton: 32×32, rSm, 18px icon textSecondary, hover surfaceHover. Tinted variant (for “add”) uses accentTint and an accent icon.
    CField: label above (12/500 textSecondary, 6px gap), input height 36, rMd, surface, 1px border, 12px padding, 13px text, placeholder textTertiary. Optional leading icon (16px) and trailing suffix text (for example “ms”, “s”). Error state has a danger border and a 12px danger message 4px below.
    CFlag: 22×15 flag with radius 3 and a 1px inset border at 12% black. Fallback for unknown country is a 22px circle in neutralChip with a 14px globe icon in textSecondary.

Disable Material ink splash and sparkle everywhere. Use splashFactory: NoSplash.splashFactory, and use hover and pressed colour changes instead.
2. App shell and sidebar

    Sidebar is 208px wide, sidebar background, with a 1px right border. Content area is bg.
    Brand block (top, 16px padding): a 28×28 rSm+2 (10px) tile filled with flat accent, holding the infinity glyph in onAccent. Next to it, the text “Connective” at 14/600. Nothing under it.
    Nav (Dashboard, Routing, Settings, Logs): 8px side margin, items 36px tall with rSm, 18px icon and 13/500 label, 10px gap. Idle is textSecondary, hover is surfaceHover at 60%. Selected is accentTint background with accent icon and text. Section labels “Workspace” and “Session” are removed (they were decoration).
    Session status, pinned to the bottom of the sidebar with 12px margin: a 8px dot plus “Connected” (12/500, textPrimary) and “Protected” (12, success). Disconnected shows a textTertiary dot, “Disconnected” and “Not protected” (textSecondary). This is a plain row, not a boxed card. Use a 1px top divider above it.

3. Dashboard (Connection)

Scroll view, page title “Connection”. Section order is: conflict banner (if any), connection card, servers.
3.1 Conflict banner (visible only when another tunnel is active)

Text as today: “Another VPN tunnel (tailscale0) is active. Connecting may conflict — the backend will fail safely rather than corrupt routes.”

Full width, padding 12/14, rMd, warningTint fill, 1px warningBorder, a 16px warning icon in warning, 13px textPrimary text that wraps. 16px below it.
3.2 Connection card (one CGroup, three sections separated by dividers, no nested boxes)

Section A, status (padding 20):

    Left: power button, 56px circle.
        Disconnected: surface fill, 1px border, 22px power icon in textSecondary.
        Connecting: same, with an arc ring (see animations), icon in accent.
        Connected: accent fill, onAccent icon.
        Error: dangerTint fill, 1px danger at 40%, danger icon.
        Hover adds surfaceHover (or accentHover when connected). No glow, no outer ring in the resting state.
    Middle column (16px gap from button):
        Row 1: status title (“Connected” / “Disconnected” / “Connecting…” / “Disconnecting…” / “Connection failed”) at 18/600 plus a CStatusChip (“Protected” success, “Not protected” warning, “Connecting” neutral). The failed state uses a danger chip with the failure text.
        Row 2: CFlag + server name 14/600 + “· 108 ms” in 13 textSecondary (tabular).
        Row 3: protocol caption “VLESS / REALITY” (12, textTertiary).
        Row 4: 14px shield icon plus “Traffic is protected through tunnel” in success when connected, or “Traffic is not protected” in textSecondary when not.
        Row 5: caption line “Selected Manual selection” with a 6px success dot, and “Selected” at 12/600 textSecondary.
        Rows are 4px apart, with 8px before row 4.
    Right column, top-aligned, right-aligned:
        Connected: secondary CButton “Disconnect” (with its existing icon), a caption “Close the tunnel” (12, textTertiary) under it, then a TUN toggle (a compact 28px-tall pill with shield icon, “TUN” label 11.5/600 and a CSwitch small variant) 12px below.
        Disconnected: the same slot holds the existing connect action as a primary CButton. The TUN toggle stays.

Section B, live traffic: a 12/600 label “Live traffic” at left with a small success “Live” indicator (6px dot plus “Live” caption, right-aligned) only when connected. Below it, a four-column row (Down, Up, Session, Time), each cell separated by a 1px vertical divider, padding 12/16. Each cell holds a caption with a 14px icon (Down ↓, Up ↑, Session list icon, Time clock icon) and a stat value 18/600. When disconnected, Down and Up show “—” in textTertiary.

Section C, chart (height 150, padding 16):

    Two lines: Download in chartDown and Upload in chartUp, both 1.5px stroke, round caps, no area fill, no gradients, no dots.
    Smooth curve that must not overshoot below zero. Use monotone cubic interpolation (in fl_chart set preventCurveOverShooting: true; with a custom painter use monotone X splines).
    3 horizontal gridlines (0, ½, max) in divider, 1px. Y labels 11px textTertiary at the left. 4 time labels at the bottom, 11px textTertiary. Tooltip on hover is a surface pill with 1px border and 12px text (shadow allowed here).
    Legend at the bottom right: 6px dots plus “Download” and “Upload” in 12px textSecondary.
    Zero data (disconnected, no samples): flat baseline in divider and centred caption “No traffic data” in textTertiary.

3.3 Compact sticky bar

When the connection card scrolls out of view, a pinned bar (height 44, surface, 1px bottom border, full content width) shows: 8px status dot, “Connected” 13/500, “· Germany-3 · 108 ms” in textSecondary, and the flag. When disconnected, the dot is neutral and the text reads “Disconnected”. Use SliverPersistentHeader(pinned: true) or an equivalent overlay.
3.4 Servers

    Header row: section label “Servers” followed by “24 total” in caption. On the right, in order: search field (width 220, height 32, leading search icon, placeholder “Search servers…”), tinted CIconButton “+” (add subscription), then three CIconButtons with the existing icons (server list, link, refresh). Gap 8. Keep their tooltips.
    Below it (12px gap), a row with the filter chips (All, Healthy, Favorites, Fastest, Recently used) at the left and a Sort dropdown at the right. The dropdown is a text button with “Sort” in textTertiary and the value (“Latency”) in textPrimary, with a small chevron. Its menu is a surface popup, rMd, 1px border, shadow 0 4 12 rgba(16,24,40,0.10), items 36px tall.
    Server selection (section label): a CSegmented with the existing segments (Manual … Auto), full width of the card. Under it, the helper text “Manual — Germany-3 will be used.” (12 textSecondary) with a Use Auto text button right-aligned in the same row.
    Subscription groups are one CGroup, each group a row (min 64). Layout:
        Leading avatar: 36×36, rMd, neutralChip fill, first letter in 14/600 textSecondary (no gold, no border).
        Title row: name 13/600, then “4 servers” caption, then a 16px info icon (textTertiary; becomes warning when the group has 0 servers or an update problem, danger on update failure).
        Quota line (only if the subscription has data): “22 GB / 21 GB used” 12 textSecondary, then a 4px progress bar (rPill, track neutralChip, fill accent).
            Over quota: fill danger, usage text danger.
            Above 90%: fill warning.
        Expiry (when present): “Expires Dec 1, 2026” 12 textTertiary; when the date is in the past it turns danger.
        Trailing: refresh CIconButton, more (⋯) CIconButton, and an expand chevron.
        Disabled subscription: whole row at 55% opacity.
        Updating: the refresh icon spins.
        Expanded group: its servers appear below as indented rows (see 3.5).
    Local servers (section label, separate CGroup): see 3.5.

3.5 Server row (shared by local servers and expanded groups)

Height 52, padding 0/16, hover surfaceHover.

    Star CIconButton (idle outline in textTertiary, filled favorite when starred).
    CFlag (or the globe fallback), 12px gap.
    Radio, 18px circle with 1.5px border; selected is 1.5px accent with a 8px filled accent dot. 12px gap.
    Name 13/500 over the protocol caption (for example “VLESS / REALITY” or “VMESS”, 12 textTertiary).
    Trailing, keeping whatever exists in the current widget (latency, test, menu): latency in 12px tabular, colour-coded by value (under 150ms success, 150–400ms warning, over 400ms danger, timeout or untested “—” textTertiary).
    Selected row: accentTint background (the group’s rounded corners clip it). Currently connected row: successTint background and a CStatusChip “Connected” (success, with a 12px check icon) placed right after the name, replacing nothing else.
    Unhealthy or unreachable server: name in textSecondary, latency shows “—” in danger.

4. Routing & privacy

Page title “Routing & privacy”. Section labels in sentence case: Routing mode, TUN, DNS, Kill switch, Split tunneling. Each section is one CGroup.

    Routing mode (Global / Rules), DNS (Proxy-aware / System) and Split tunneling (Off / Bypass VPN for these apps / Only these apps use VPN) are radio groups. Each option is a CRow with its existing 18px icon, a title (13/500) and a caption (the existing helper text), and a radio on the right. The selected row gets accentTint background and an accent icon. One selection per group, hover surfaceHover.
    TUN: “Enable TUN” with its caption is a CRow with a CSwitch. “Interface MTU” with its caption is a CRow with a numeric CField (width 96, right-aligned text). When TUN is off, the MTU row stays visible but at 55% opacity and non-interactive.
    Kill switch: a CRow with CSwitch (caption “Block non-tunnel egress (nftables, needs elevation)”).
    Split tunneling app picker: when mode is not “Off”, show below the radios, inside the same group and separated by a divider, a section with:
        A CField “Add app by exe name (e.g. firefox)” with an inline text “Add” button at the right.
        A CField with a leading search icon, “Filter apps…”.
        Caption “Running apps appear first” with its small leading icon.
        A scrollable list (max height 320) of app rows. Each is 48px: checkbox (18px, rXs-ish radius 5, 1.5px border, checked is accent fill with a white tick), name 13/500, caption “Running ×8 · bash” (12 textTertiary).
        Empty filter result: centred caption “No apps match your filter.”
        Empty list of running apps: centred caption “No running apps found.”

5. Settings (Preferences)

Page title “Preferences”. Section labels: Connection, Auto server, Appearance, Updates, Notifications, Advanced. Each is a CGroup of CRows with the existing icons, titles and captions.

    Connection: Auto-connect on startup (CSwitch), Update subscriptions on startup (CSwitch), Local proxy port (numeric CField, width 96, caption “Mixed SOCKS5+HTTP inbound”).
    Auto server: Health check interval (numeric field with suffix “s”), Test timeout (suffix “ms”), Test concurrency. Fields are 96px wide, right-aligned text.
    Appearance: a row of two selectable theme tiles (each 132×84, rLg, 1px border, containing a tiny schematic preview drawn with flat rectangles in that theme’s colours, and the label below at 12/500). Labels “Light theme” and “Dark theme” with captions “Soft light — cool grey” and “Soft dark — graphite”. The selected tile has a 2px accent border.
    Updates: Current version (value trailing in textSecondary, caption “Stable channel”), Update channel (dropdown, same style as the Sort dropdown), Check automatically (CSwitch, caption “Background check at most every few hours”), Last checked (trailing value in textSecondary). Below the rows, inside the same group, a final row with the update button as a secondary CButton:
        Idle: “Check for updates”.
        Checking: spinner plus “Checking…”.
        Up to date: shows “Check for updates — Up to date” with a 14px success check icon on the “Up to date” part.
        Update available: primary CButton.
        Error: danger text with a retry.
    Notifications: Desktop notifications (CSwitch, caption “Connect, failover, updates (never spam)”), Launch on login (CSwitch).
    Advanced: “sing-box binary” with its path in CField (mono 12) and a folder CIconButton; “Privileged helper” with “Auto-detect” in the same pattern. Invalid or missing path: field gets the error state with “File not found”.

6. Logs

Page title “Logs”. Under it, a caption: “Secrets are redacted before they reach this view.”

    Filter CField (leading search icon, “Filter logs…”) full width, then 12px gap.
    The log panel is one CGroup with a header row (height 40, padding 0/16) holding the “Live” indicator on the left (6px success dot plus “Live” 12/600). Below, the list.
    Strip ANSI escape sequences for display (for example [36mINFO[0m and [38;5;96m…). Render the clean text only. This is a display-layer change; do not alter stored or streamed data.
    Each row has a 4/16 padding and a minimum height of 28, and wraps long messages instead of clipping them. Layout is: time (12 mono, textTertiary, fixed 64px width), level badge (fixed 52px width, height 18, rXs, 10.5/600 uppercase: DEBUG on neutralChip with textSecondary; INFO on accentTint with accent; WARN on warningTint with warning; ERROR on dangerTint with danger), then the message (12 mono, textPrimary, selectable).
    Row hover is surfaceHover. Filter match is highlighted with accentTint background on the matched substring.
    Empty states: “No log entries yet” (nothing logged) and “No entries match “…”” (filter with no result), centred in textTertiary.

7. Add subscription dialog

    Modal with scrim, width 440, surface, rXl, 1px border, shadow 0 8 24 rgba(16,24,40,0.14).
    Header (padding 20/20/12): a 32×32 rMd tile in accentTint holding the cloud-download icon in accent, title “Add subscription” at 16/600, and a CIconButton close (28px) at the right. No subtitle.
    Body (padding 0/20): CField “Name” with placeholder “e.g. Germany Servers”, CField “Subscription URL” with placeholder “https://…”, then a CRow-style line “Enabled” with caption “Disabled subscriptions are skipped on update” and a CSwitch (on by default). 16px between elements.
    Footer (padding 16/20, right-aligned, 8px gap, 1px top divider): text CButton “Cancel” and primary CButton “Save”.
    Validation: Save disabled until both fields are non-empty. Invalid URL shows the error state on the field (“Enter a valid URL starting with https://”). Saving shows a spinner in the button. Save failure shows a danger caption above the footer with the error text.

8. Global states (design every one)

    Daemon unreachable: the connection card shows the status title “Daemon not running” (danger chip), power button disabled at 45%, with the existing retry action as a secondary button.
    Connecting / Disconnecting / Failed: as specified in 3.2.
    Empty servers (24 total becomes 0, or filter returns nothing): inside the card, centred 13px textSecondary text “No servers” or “No servers match your filters”, with the existing add action as a text button when no subscriptions exist.
    Empty subscriptions group (0 servers): row is muted, with the amber info icon.
    Search with no results: “No results for “…””.
    Expired / over-quota subscription: red date and red progress as above.
    Loading latency tests: the latency cell shows a 12px indeterminate spinner (1.5px stroke, textTertiary); never shimmer.
    Disabled controls: 45% opacity, no hover.
    Focus: 2px accent ring (see tokens). Everything reachable by keyboard.

9. Animations

Implement a single ConnectiveMotion class holding all durations and curves so nothing is hard-coded elsewhere.
9.1 Motion tokens
Token	Value
fast	120ms
base	180ms
slow	240ms
standard curve	Cubic(0.2, 0.0, 0.0, 1.0)
enter curve	Cubic(0.05, 0.7, 0.1, 1.0)
exit curve	Cubic(0.3, 0.0, 0.8, 0.15)
Spring	SpringDescription(mass: 1, stiffness: 500, damping: 44.7) (critically damped, zero overshoot)

If MediaQuery.disableAnimations is true, set every duration to zero except spinners.
9.2 What to animate (and exactly how)

    Power button states.
        Press: scale to 0.97 in 90ms and back in 120ms (AnimatedScale driven by pointer down/up).
        Colour and fill changes between disconnected, connecting, connected and error: AnimatedContainer, 220ms, standard.
        Icon swap: AnimatedSwitcher, 150ms, fade only.
        Connecting: a 2.5px arc ring around the button (100° sweep, accent, round caps) rotating with an AnimationController repeating at 1100ms, linear (CustomPainter plus RotationTransition). The ring fades in over 120ms and out over 120ms.
        Connected arrival: a single 500ms ripple ring (stroke 1.5px, accent at 25% alpha, scale 1→1.3, opacity to 0, enter curve), once per connection, no loop.
        Failure: the ring and fill cross-fade to the danger style over 200ms. No shaking.
    Status changes (title, chip, line 4, session block in the sidebar, compact bar): AnimatedSwitcher, 160ms, a fade plus a 4px vertical slide (SlideTransition from Offset(0, 0.25) relative to line height) with the enter curve. Chip colours: AnimatedContainer, 200ms.
    Stat values: TweenAnimationBuilder<double> between the previous and new value, 400ms, Curves.easeOut, with tabular figures so the width never jitters. Session and Time tick without tweening.
    Chart: the line glides continuously between 1-second samples. Drive an AnimationController of 1000ms (linear) that shifts the x offset by one sample on each tick. The Y-axis max rescale uses TweenAnimationBuilder, 300ms, standard. Gridline labels change without animation.
    Screen transitions: AnimatedSwitcher around the page body, keyed by route. New page enters with fade (0→1) plus a 6px upward slide, 200ms, enter. Old page fades out in 100ms, exit. Pages do not overlap. Preserve each page’s state (scroll position, filter text) with PageStorageKeys or an IndexedStack-backed approach. The sidebar selection pill slides between items with a SpringSimulation (spring above) or AnimatedPositioned at 200ms standard. Text and icon colours cross-fade in 120ms.
    List entrances: only on a page’s first build and when server data first arrives. One AnimationController (total 420ms) with staggered Intervals: each of the first 10 rows fades in and slides up 8px over 180ms, starting 24ms after the previous one. Rows after the tenth appear instantly. No entrance animation on scroll, on live latency updates, or on re-sort. Filter changes: AnimatedSwitcher fade, 120ms, over the whole list.
    Selection:
        Server row: background colour AnimatedContainer, 150ms, standard. The radio dot scales from 0 to 1 in 140ms, enter (no overshoot). The “Connected” chip fades in and scales from 0.92 to 1 in 120ms.
        Segmented control (Manual/Auto): the thumb moves with the critically damped spring, and the label colours cross-fade in 120ms. Helper text uses AnimatedSwitcher, 150ms.
        Theme tiles: border colour and width, 150ms. Filter chips: fill colour, 120ms.
    Subscription groups: expand and collapse with AnimatedSize (200ms, standard, alignment: topCenter, clipped) plus children fading with 160ms delayed by 40ms. Chevron AnimatedRotation, 180ms, standard. Quota bar fill: TweenAnimationBuilder, 400ms, enter, on first display and after data refresh. Refresh icon spins while updating (800ms per turn, linear, finishes the current turn before stopping).
    Dialogs: use showGeneralDialog. Scrim fades to its target in 150ms. The dialog fades from 0, scales from 0.97 to 1 and slides up 8px over 200ms, enter. Exit runs reversed over 120ms, exit. Input focus border: AnimatedContainer, 120ms. Validation message appears with AnimatedSize 150ms plus fade. Save button label to spinner: AnimatedSwitcher, 120ms.
    Toggles and checkboxes: switch thumb AnimatedAlign 160ms standard, track colour 160ms. Checkbox tick is a fade plus scale from 0.8 over 120ms. No bounce.
    Banners and expanding panels: the conflict banner and the split-tunnel app picker enter with AnimatedSize (220ms, standard) plus a 160ms fade, so content below moves down smoothly instead of jumping.
    Compact sticky bar: when the connection card leaves the viewport, fade in over 160ms with a 6px downward slide (AnimatedOpacity plus AnimatedSlide), triggered once by a scroll threshold, not tied to scroll position.
    Update button: states cross-fade with AnimatedSwitcher, 150ms. The check icon draws in over 180ms (CustomPainter path progress) when “Up to date” appears.
    Logs: the Live dot pulses between opacity 1.0 and 0.4 on a 2s ease-in-out loop, only while streaming. A new row fades in over 120ms only when the list is pinned to the top and fewer than 5 rows arrive in the same frame; otherwise rows appear instantly.
    Hover and focus: every interactive element changes colour over 100ms (AnimatedContainer). Focus ring appears in 100ms. Tooltips wait 500ms and fade over 100ms.
    Theme switch: AnimatedTheme, 200ms. Do not run it on startup.

9.3 What NOT to animate

    No bounce, elastic or overshoot curves. No underdamped springs.
    No pulsing, glowing or breathing on the power button or any card.
    No parallax, no animated or shimmering backgrounds, no skeleton shimmer, no confetti.
    No hover lift, scale or shadow changes on cards or rows.
    No Material ink ripples or sparkles.
    No digit-rolling or counting effects beyond the 400ms stat tween.
    No page title, section label or icon animations.
    No list animations on scroll, on every live update, or when sort order changes because of new latency values.
    No shake on errors.
    Nothing longer than 240ms, except the chart glide, the connecting ring, the stat tween, the quota bar fill, the sidebar log pulse and spinners.
    Hero is not used. The app has no list-to-detail navigation.

10. Implementation order

    ConnectiveTheme (colours, radii, spacing, type, motion, light and dark) and ThemeData wiring, with ink splash disabled.
    Shared widgets in widgets/common.dart (section 1).
    App shell and sidebar (section 2).
    Dashboard: banner, connection card, compact bar, servers, subscription groups, server rows (section 3).
    Routing (section 4).
    Settings (section 5).
    Logs (section 6).
    Add subscription dialog (section 7).
    Global states (section 8).
    Animations (section 9), then tune.

11. Acceptance checklist

    No gradients, glows, blurs, tinted section boxes, slogans, eyebrows or text above 20px anywhere.
    At most two container levels on any screen.
    Only the radius, spacing, colour and type tokens above are used; no raw hex or magic numbers outside ConnectiveTheme.
    Every control, label, state and value visible in the original screenshots is still present and functional.
    Layout holds at 900px and 1280px widths with no overflow; Persian server names render correctly.
    Both themes verified on all four screens plus the dialog.
    flutter analyze is clean, and the daemon and IPC code are unchanged (git diff should show only frontend/lib UI files).


Claude is AI and can make mistakes. Please double-check responses.

