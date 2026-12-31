# Stop point, 2026-12-31 (evening, before the January draw)

Resume message for a new session: read CLAUDE.md, then docs/agent-script-protocol.md, then this file, then docs/handoff/improvement-plan.md section 6. Do not redo what is done.

## Done (local commits, none pushed)
- a3e48b50 dbl01: "double champion" title when the month champion also won the Elite Cup.
- 3522a7aa imp05b, 3920b716 imp05c, 62bcf071 imp05d: part-file splits (champion_spotlight, fixture_predictions_board_page, home_screen).
- 4542bebe imp06a: improvement plan closed; section 6 of the plan is the pre-push list.
- Improvement plan (imp00 to imp06a) is complete. Every script ran analyze, import_lint and the affected tests on the device and passed.
- Migration 0259_h2h_return_turns is applied on the live database (function draw_h2h_return_turns exists).
- About 26 local commits are ahead of origin/main (run: git log --oneline origin/main..HEAD). The only migration inside the push is 0259.

## Before the push (owner only, explicit permission)
1. January draw starts Fri 2027-01-01 00:00 Riyadh. Touch nothing on the database during it.
2. 00:15 Riyadh: run the read-only draw check from docs/handoff/season-groups-plan.md (section "draw night check"). Success: jan_drawn not null, jan_seats > 0, dec_closed = 1. If not, do not push; read the plan's three failure lines.
3. OPEN: egr15_check.sql (egress plan line 380: score_diff = 0 and picks_diff = 0) does not exist in the repo, in /sdcard/Download, in the egr15 script or in its log. Either write it from the plan lines 373 to 382 (packed reads of fixture scores and cup picks must equal the old reads) and run it, or the owner accepts the risk. Commit b845d845 (egr15) is inside the push.
4. Push: git push origin main. Then watch db-tests (first run of the 0259 test) and Build Verification in GitHub Actions.
5. The December champion celebration lasts 48 hours from the crowning, so push soon after step 2 for dbl01 to be seen.

## Notes
- The weekly treble UI is postponed by the owner (trb01a and trb01b are in, unwired). First treble week is 2027-01-11. Later scripts that anchor on home_screen, the predictions board, champion_spotlight or the match card must target the new part files (scr14: fixture_predictions_board_cells.dart).
- The imp section in docs/project-context.md was appended at the end of the file, under the tg09a season plan section, not under "2. Progress". Optional: move it.
- Not run here: nothing on a real device after the push (frame statistics, [slow-request] and [db-egress] lines for a full day, plan section 4).
