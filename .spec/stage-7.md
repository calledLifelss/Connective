TASK — Stage 7 of the Connective UI redesign: LOGS page.

First read .spec/claude-prompt-v2.md section 6 (Logs) and section 1 (tokens + shared widgets). Stages 1–6 are done: theme tokens + ConnectiveMotion, C* widgets, shell/sidebar, dashboard, routing, settings.

RULES (same as before):
- Edit ONLY frontend/lib UI code (here: frontend/lib/pages/logs_page.dart). Never modify backend/, daemon/IPC, services, or AppStore behavior/logic. Do NOT alter stored or streamed log data — display layer only.
- Preserve every existing behavior: the log stream/source, filter logic, auto-scroll/pin behavior, any pause/clear actions that exist today. Restyle and restructure layout only.
- Do not touch .github/, scripts/, or frontend/test/.
- All colors/sizes from ConnectiveTheme.of(context) tokens. No gradients, glows, blurs, shadows, no ink splash. Max two container levels.
- Do not use git commit.
- When done, reply with: files changed, short summary, flutter analyze result.

DO THIS in frontend/lib/pages/logs_page.dart:

1. PAGE FRAME: padding 24 horizontal / 20 top; content centred, max width 840. Page title 'Logs' (20/600 pageTitle). Under it, ONE caption line: 'Secrets are redacted before they reach this view.' (12/400 textSecondary). Replace the current header text ('A live, searchable paper trail. Secrets are redacted before they reach this view.') with this — drop the first sentence, keep the second exactly.

2. FILTER: a CField with leading search icon and hint 'Filter logs…' (existing hint/controller), full width, no label. 12px gap below it. Keep the existing filter logic (what it matches against) identical.

3. LOG PANEL: ONE CGroup containing:
   - Header row: height 40, padding 0/16, with the 'Live' indicator at the left: 6px success dot + 'Live' 12/600. (Static here — its pulse animation comes in the final stage. If the page already shows a live/streaming indicator elsewhere, move it here and keep its state logic.)
   - The log list below the header (existing ListView.builder and scroll behavior).

4. ROWS (rebuild _LogRow): padding 4 vertical / 16 horizontal, minimum height 28, long messages WRAP (no clipping/ellipsis). Layout in one row:
   - Time: 12px mono, textTertiary, fixed 64px width (existing time format).
   - Level badge: fixed 52px width, height 18, rXs radius, 10.5/600 uppercase text, centred: DEBUG → neutralChip fill, textSecondary text; INFO → accentTint fill, accent text; WARN → warningTint fill, warning text; ERROR → dangerTint fill, danger text. (Map the existing level values to these four; any other level uses the DEBUG styling.)
   - Message: 12px mono, textPrimary, selectable (SelectableText or selection enabled as today).
   - Row hover: surfaceHover background.
   - ANSI: strip ANSI escape sequences from the DISPLAYED text (e.g. '[36mINFO[0m', '[38;5;96m…') with a display-side regex in the row builder. The stored/streamed entries must not be modified.
   - Filter highlight: when a filter is active, the matched substring(s) in the message render with an accentTint background (TextSpan split), everything else unchanged.

5. EMPTY STATES (centred, textTertiary): no entries at all → 'No log entries yet'. Filter with no matches → 'No entries match "<filter>"' (with the actual filter text in quotes). Add these if missing; if equivalents exist, keep their behavior and use these texts.

6. Run: cd frontend && flutter analyze. Fix every issue you introduced.
