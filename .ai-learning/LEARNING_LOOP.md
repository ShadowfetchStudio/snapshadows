# SnapShadows continuous review

**[Round 13 · Build 17 recording and Recent](CRUCIBLE_2026-12-17_R13.md)** · Repeat with independent moving video and sound while the capture service is under load. Track video progress separately from audio bytes. Verify access to Stop with keyboard and VoiceOver. Test clipboard-only behavior without replacing a personal clipboard.

**[Round 13 opening pass](CRUCIBLE_2026-12-17_R13.md)** · Dismiss a saved preview, rename the file and time retrieval from Recent. Test a clipboard-only capture separately.

**Round 12 · 0.3.1 build 16** · [Review](CRUCIBLE_2026-12-17_R12.md). Run a complete 30-minute audio recording once the startup disk has more free space, and repeat it with the microphone on a dedicated device. Record another application's sound only with the owner's consent. Then measure 30 fps cadence again with someone active at the Mac.

**Round 11 · 0.3.1 build 15** · [Review](CRUCIBLE_2026-12-17_R11.md). Repeat on a static display and a physical second screen across display mode changes. Verify the same selection, an accurate end time, real mouse dismissal and continuous audio.

**Round 10 · 0.3.1 build 14** · [Review](CRUCIBLE_2026-12-17_R10.md). Inject a stall with no callbacks of any status into a generated moving window and test a bounded restart. Check frame intervals, preserved media, false warnings on still pauses and Stop latency in every run.

**Round 9 · 0.3.1 build 13** · [Review](CRUCIBLE_2026-12-17_R9.md). Record a continuously moving fixture across display changes and interrupt audio on a dedicated device. Check frame intervals, audio drift, preserved media and menu focus in every run.

**Round 8 · 0.3.1 build 12** · [Review](CRUCIBLE_2026-12-17_R8.md). Compare a visible source with the same synthetic window hidden, logging source draws, frame callbacks and writer stalls on a dedicated display. Require full duration, no backward timestamps, no gaps over 0.5 seconds for continuous motion and a playable recovery file after interruption.

**Round 7 · 0.3.1 build 11** · [Review](CRUCIBLE_2026-12-17_R7.md). Repeat the complete moving window trial with more startup space and track menu changes separately from focus loss. Keep the duration, full decode and 0.5-second cadence requirements. Require all 40 requested visibility changes per launch.

**Round 6 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-17_R6.md). Repeat both durations with more startup storage available and retain simultaneous source and encoded timestamps. Require full duration, a complete decode and no interval above 0.5 seconds on the moving pattern.

Run `python3 -B .ai-learning/loop.py` from the project root to see the next experiments. Start with the first unresolved user risk. Read the cited evidence and [existing lessons](LEARNINGS.md) before changing code. Priority reflects the latest evidence for each case. This plan is separate from the two human scorecards.

## Run a review

1. Repeat the failure or measure a baseline with generated data and isolated storage. Record hardware, load, build and the success condition. Keep credentials, local paths and personal media out of notes.
2. Add a failing regression, make one change and repeat it. Check a neighboring workflow for unintended effects. Preserve failed approaches and the reason a change helped or was rejected.
3. Record the results in a new Markdown file here. Separate direct observations from explanations that still need testing. Include the command, fixture size, distribution, limitations, rollback condition and next comparison.
4. Run `python3 -B .ai-learning/loop.py --draft` and save stdout as a new JSONL draft in workspace scratch. It clears values, results and evidence, carries forward planned experiments and sets the checked-out revision. Use the revision actually tested and describe any uncommitted change in the note.
5. Complete each row. Cite a local Markdown filename in `evidence`. Record a nonnegative measurement or `null` when unmeasured. Set status to `blocked`, `regressed`, `open`, `pending` or `passed`. Give a specific lesson, next intervention and check that could rule it out. Add a new case on its own row when a different risk emerges.
6. Run `python3 -B .ai-learning/loop.py --append "$DRAFT"` with DRAFT pointing to the reviewed file. Inspect the Git diff and rerun the plan. Keep the notes and measurements in the same commit. CI validates structure and runs the regression tests. It does not certify that an observation is true.

## How results change the next run

Each blocked fixture stays visible until a measured pass matches its metric, unit, direction and fixture. A pass on a second fixture cannot clear the first. Use the listed round and note to recover the original conditions. A numerical change in the wrong direction prompts a repeat under matched conditions. It does not prove a regression by itself. A changed metric, unit, direction or fixture suppresses the delta. Use a new fixture label for a different workload, test duration, sample size, host class or profile. Do not remove or rename a case to clear its history. Keep skipped cases pending. Only humans assign product and release scores.

## Five experiments from round 4

| Pass | Improvement to investigate | Check before adopting it |
| --- | --- | --- |
| Destruction | Repeat the generated pattern on a second Mac at different refresh rates and with the window occluded. | Compare complete input samples, decoded motion and the longest timestamp gap for each preset. |
| Reconstruction | Interrupt finalization while another capture has the same proposed name. | Verify no existing movie or recoverable partial file changes and show the recovery location. |
| Acceleration | Compare full-window display and layer-only animation in alternating order with identical load. | Keep the same frame floor and retain the original probe as a control. |
| Refinement | Repeat rapid menu presses with Reduce Motion and VoiceOver in a disposable account. | Check keyboard focus starts on the selected capture type and returns to the menu after Escape. |
| Certification | Use a generated pattern, cancel local sharing and reopen History. | Check the original pixels, folder and file count, with no clipboard output. |

[Round 4 evidence](CRUCIBLE_2026-12-16_R4.md) · [Append-only observations](experiments.jsonl) · [Open work](IMPROVEMENT_BACKLOG.md)

## Five experiments from round 5

[Evidence and remaining risks](CRUCIBLE_2026-12-16_R5.md). Run the ranked plan first to see any earlier blockers.

| Pass | Next experiment | Decision check |
| --- | --- | --- |
| Destruction | Run the same capture under occlusion and foreground load on a second display. | Match the original five settings and log both delivered and decoded frame gaps. |
| Reconstruction | Force an interrupted final write while another recording owns the requested name. | Check that the old movie remains playable and the new one has a distinct recovery path. |
| Acceleration | Interleave layer and window updates with an unchanged control at 30 and 60 Hz. | Reject a timing change if the control improves equally or the longest gap worsens. |
| Refinement | Trigger a menu capture using only keys with Reduce Motion enabled. | Check the selected mode is announced and Escape restores menu focus. |
| Certification | Cancel a local share of a generated image, reopen History and clear that entry. | Verify the original survives and no private metadata appears in the exported copy. |
