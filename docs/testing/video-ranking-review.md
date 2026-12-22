# Find Moments video-ranking review

Review branch: `codex/video-assisted-moments`, based on merged `ff0c3cb`.
The original research/signing checkout has not been switched or modified.
The founder authorized committing and pushing the reviewed prototype after the results below
were reported. The PR remains draft pending broader footage and device acceptance; no merge
is authorized.

## Mac and iPhone walkthrough — pending founder verification

1. Open the Xcode project in the **video-assisted-moments worktree**, rather than the original
   Documents/Courtside checkout. Choose the Courtside scheme and the intended Mac Catalyst or
   physical iPhone destination. Keep any local signing setup out of staged changes.
2. Use a disposable test game. Record its pending/accepted/dismissed moments, marks and clips
   before scanning. Verify existing games still open after the schema migration.
3. Choose **Find Moments**. The audio stage should behave as before. The optional second stage
   says **Checking video evidence**, explains that audio results are saved, and offers Stop.
4. Stop during that second stage. The audio suggestions should remain reviewable. Repeat while
   backgrounding/returning to the app. There must be no automatically accepted marks or clips.
5. If a moment receives positive video evidence, its caption includes **Video supported**.
   More → **Suggested first** moves supported moments forward. More → **Time order** restores
   chronology. Selection, next/previous, Accept, Dismiss and Undo must remain consistent.
6. Scan footage with a missing/off-screen hoop, a pan, an occlusion and a covered lens. Those
   cases must preserve audio suggestions even when the video stage abstains.
7. Scan Again must preserve accepted/dismissed decisions and existing marks/clips while replacing
   pending suggestions. Changing parts must not mix timestamps or evidence between parts.
8. On the iPhone, inspect upright/rotated footage, responsiveness, memory termination, heat and
   battery use. The stage has a cooperative 60-second budget; the current native decode/inference
   cannot be interrupted instantly. Confirm the result is useful before treating it as ready.

No physical-iPhone or manual Mac acceptance is claimed. A passing build or test is not proof of
ranking quality. The initial native smoke found no boosts; the anchoring revision below supersedes that result for
the three selected sequences only. Broader ranking-quality evaluation remains pending.

## Agent-operated simulator check — 2026-12-22

On Courtside Tests, opened the existing **MCP Disposable QA** fixture, entered Find Moments
for its available second part, observed the existing “Nothing stood out” result, opened More,
and switched to Time order. The menu displayed both review orders and the selected checkmark.
This verifies the menu/empty-result flow, not a positive-evidence row or the physical-phone flow.
No founder Mac-library or source-video changes were made.

## Hoop anchoring regression — 2026-12-22

Same frozen Core ML packages, CPU/GPU path, 960-pixel decode, production timestamp tolerance,
16 frames at 10 Hz and threshold **0.7740465998649597**. No training, threshold adjustment or
reference coordinates in the automatic path. These are previously exposed **training sequences**;
they are development regression checks, not independent accuracy/coverage/precision evidence.

| Sequence | Retained label | Fresh/tracked boxes | Automatic score | Ranking boost |
| --- | --- | --- | --- | --- |
| E01, 4.50–6.00 s | Make | 15/16 | 0.7831873298 | Yes, narrowly |
| E02, 24.65–26.15 s | Miss | 15/16 | 0.0008679586 | No |
| E03, 18.50–20.00 s | Miss | 15/16 | 0.0006258269 | No |

The first frame waits for the second confirming anchor, then uses the existing nearest-valid
fill rule. All 16 final crop frames per sequence were inspected against the reference crops:
the actual hoop is retained throughout, rather than E01's previous sideline lock. E01's prior
controlled automatic score was 0.0002028047; reference crops on the same decoded frames scored
0.9127761126. The corrected score is only 0.00914 above threshold and is sensitive to preparation.
Do not interpret the three outcomes as established production accuracy.

Standalone Mac sequence checks (decode, automatic and reference classification plus diagnostic
PNG/tensor output; excluding model compilation) took approximately 8.1, 6.0 and 6.5 seconds.
These are not iPhone latency measurements or full Find Moments timings. Whole-stage throughput,
audio-window alignment, varied gyms/rim colors, pans/occlusions and device heat remain pending.

Retained local evidence: project diagnostics `hoop-anchor-v2-2026-12-22`, including the exact
rerun harness, per-frame boxes, scores, crop contact sheets and immutable-input checks. No
source media or diagnostic media belong in Git. All 13 frozen model/input files and all 36
protected original-checkout files matched their pre-task hashes at inspection.


Final automated validation: focused iOS **16/0/0**, full Mac **478/0/10**. Full iOS test cases
logged **477/0/10**, but Xcode stalled in post-test diagnostic collection and was terminated
(exit 143); its bundle is incomplete. That full command is not claimed green. Details and
warnings are in [simulator verification](simulator-verification.md#hoop-anchoring--mandatory-renewal--2026-12-22-follow-up).
The simulator menu/empty-result flow was rechecked; manual Mac, positive-row and physical-phone
acceptance remain pending. Review the narrow E01 score margin and non-red-rim limitation.
