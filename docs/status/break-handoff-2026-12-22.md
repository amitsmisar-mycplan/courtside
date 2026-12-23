# SnagPlay — ten-day break handoff

Prepared December 22, 2026 (America/Los_Angeles). Tentative return: January 1, 2027,
if the break lasts ten days. This is a restart note, not a scheduled reminder or
permission to continue development during the break.

## Restart here

- **Application baseline on merged main:** `d55888aaac7f46bf12f26cc60380fa4b1cf6cc56` (`d55888a`).
- **Last merge:** [PR #61 — manual freeze-frame player highlights](https://github.com/amitsmisar-mycplan/courtside/pull/61).
- **Reviewed feature commit:** `b8deafc81520e52731377a912778dc671b8e2bb7`.
- Main and live GitHub main were verified equal when this handoff was prepared.
  The merged tree exactly matched the reviewed feature tree; all 23 feature files
  matched the retained review manifest. Tests were not rerun for the merge.
- **Use this existing checkout for testing:**
  `/Users/amitmisar/.codex/worktrees/video-assisted-moments/Courtside`
- **Open this project in Xcode:**
  `/Users/amitmisar/.codex/worktrees/video-assisted-moments/Courtside/Courtside/Courtside.xcodeproj`
  Scheme: `Courtside`. This checkout remains clean on main.

This handoff supersedes older conversation restart SHAs. Historical verification
sections describe their state at the time, including pre-merge statements; PR #61
is merged. Current Git state must still be inspected on return. If it differs from
this handoff beyond its documentation-only merge, stop and reconcile with the founder
before changing anything. The authorized handoff merge will advance main without
changing application code; use that merged main for the next session.

## What is built

The merged application includes direct Original/Vertical sharing on iPhone,
Wide/Medium/Tight vertical reel framing (Wide default), saved reel/recap drafts,
player lower-thirds, and the new manual freeze-frame highlight. Score prompts,
game results and per-part source deletion remain intact.

Manual highlight interaction: open a clip → Highlight Player → scrub to a frame →
tap/drag and size the ring → Preview → Save. Cancel writes nothing; Remove clears
only highlight metadata. One fixed one-second freeze is inserted on export, with
a green ring and dark outline. Clip audio is silent for that second and resumes
in sync; reel music continues. Ordinary clip playback still shows source footage;
the editor preview and exports show the effect.

Highlight metadata respects slow-motion timing and trims. A moment outside the
trim is omitted, not moved to another play; widening the trim restores it. New
saved drafts snapshot the highlight choice. A Vertical crop can hide the selected
player; there is no automatic reframing or player tracking. Originals are unchanged.
See [decision 0051](../decisions/0051-manual-player-freeze.md) and
[decision 0050](../decisions/0050-saved-reel-drafts.md).

## Verification baseline — historical, not new tests

Counts are passed / failed / skipped, per run; do not add them together.

| Reviewed run | Passed | Failed | Skipped | Result |
| --- | ---: | ---: | ---: | --- |
| Final clean Mac Catalyst | 500 | 0 | 10 | Exit 0, finalized bundle |
| Final-code full iOS | 498 | 1 | 10 | Exit 65, finalized bundle |
| Separate iOS ClipResumeTests rerun | 8 | 0 | 0 | Exit 0, same build |

All twelve highlight tests passed on both final platforms. Coverage includes actual
synthetic exports, frame/ring timing, audio gap/resume, reel music/cards, rotation,
vertical aim, slow motion, short clips/end frames, cancellation, old-store migration,
metadata, draft snapshots and cache invalidation. Ten full-suite skips are existing
opt-in footage/timing checks; they are not passes.

Agent-operated Courtside Tests SE checks covered preview, save, reopen, remove and
cancel. A corrected build and a saved synthetic sample were available at handoff;
recheck their availability after the break. These observations are not founder
visual approval, manual Mac acceptance or physical-iPhone verification.

Detailed evidence, including earlier failed runs and fixes:
[simulator verification](../testing/simulator-verification.md#manual-player-freeze--2026-12-22).
Local final bundles are `/tmp/snagplay-freeze-mac-final.xcresult`,
`/tmp/snagplay-freeze-ios-final.xcresult` and `/tmp/snagplay-freeze-ios-resume.xcresult`.
Temporary files may disappear after a reboot or cleanup. The repository's written
results are retained; do not claim missing raw artifacts were inspected anew.

## Known issues and limits

1. **Intermittent background-export cleanup failure remains unresolved.**
   `ClipResumeTests.testBackgroundExpiryStopsCleanlyThenResumeMakesOnlyMissingClips`
   failed at line 114 because a temporary partial export remained at the interrupted
   phase. The separate eight-test rerun passed; that does not erase the full-suite
   failure or prove a fix. This test and its cleanup implementation were unchanged.
   Investigate reproducibility and cleanup ordering before broader release.
2. **Warnings remain.** Final clean iOS and Mac builds each emitted two AppIntents
   metadata warnings. Final iOS/Mac bundles recorded eight/one runtime QoS warnings.
   Full iOS logged three long-background-task advisories; the eight-test rerun had
   one runtime QoS warning and no background-task advisories. No Swift compiler
   warnings were reported. Codec/audio/simulator diagnostics also remain in logs.
   The zero-warning gate is unmet; the founder approved merging with these reported
   limits, not a claim that they were resolved.
3. **Real-device performance is unmeasured.** Export duration, memory, heat, battery,
   responsiveness and large-text usability need representative footage on hardware.
4. **Drafts require explicit saving.** No autosave/crash recovery or cloud sync.
5. **Freeze scope is deliberately small.** One manual highlight per clip, fixed
   one-second hold, no automatic player identity, tracking or crop correction.

Mac closing-card truncation and lost terminal-frame holds were found and corrected
during this feature; final tests cover them. They are resolved regression cases,
not additional outstanding defects.

## First session back — validate one complete parent workflow

Before coding, inspect cwd, branch, HEAD, origin/main, remote, status/index, stashes,
unmerged branches and upstreams. Read AGENTS.md, CLAUDE.md, this handoff and current
progress. Confirm the intended Xcode checkout; do not switch the research checkout
or discard unexpected changes to make it match main.

Use one representative game and disposable clips/drafts for destructive checks.
Record actual results separately for Mac and physical iPhone:

- [ ] Mark a play, make a clip, tag the player and check lower-third export behavior.
- [ ] Choose a freeze frame, place/resize the ring, preview, Save and reopen; verify Cancel and Remove.
- [ ] Export Original and Vertical: ring appears for exactly one second; clip audio pauses then resumes with the action.
- [ ] Try Wide/Medium/Tight with landscape and rotated/portrait footage; keep the player inside the crop.
- [ ] Make a reel with a title, end card, slow motion and music; verify segment/card timing and continuous music during the freeze.
- [ ] Save Draft, quit/relaunch, reopen and share; verify order, framing, music and saved highlight choices.
- [ ] Change/remove a clip highlight and verify an already-saved draft preserves its snapshot.
- [ ] On disposable clips, trim out the chosen frame and verify omission; widen the trim and verify restoration.
- [ ] Test direct iPhone sharing and Mac folder export, including actual exported playback and audio.
- [ ] Check small screens/larger text and measure export time and memory/heat on real footage.
- [ ] On a disposable recording, confirm Done offers final-score Save/Skip across multipart recording.
- [ ] Through the app only, confirm deleting a disposable part's source footage keeps its marks, clips and retention choices.

Use [device acceptance](../testing/device-acceptance.md) as the complete checklist;
this short sequence does not close other pending recording/lifecycle/data-safety
checks. Do not mark boxes complete from unit tests alone.

If implementation resumes, run relevant focused tests and required clean full suites
on designated Courtside Tests simulators (never automate the founder's iPhone 17
simulator). Run platform suites sequentially. Mac tests use temporary media and an
in-memory database; confirm the founder's Mac app is closed because some tests share
settings. Preserve exact failures/skips/warnings in the report.

## Research, signing and repository boundaries

- Original research checkout: `/Users/amitmisar/Documents/Courtside`, branch
  `codex/local-detector-adaptation`, HEAD `161211e` at inspection. Its modified and
  untracked research files are intentional, not abandoned work to clean up.
- Exactly two local DEVELOPMENT_TEAM additions in its project.pbxproj are intentional.
  Never print their values, remove, revert, stash, overwrite, stage or commit them.
- All **36 protected research/signing files** matched the existing preservation
  snapshot at handoff inspection. This task does not inspect or alter research results.
- Gemini/Antigravity owns further basketball-model refinement. The merged app has
  audio-first suggestions with optional video-assisted ranking, not proven automatic
  basket/rebound/assist detection. Do not claim the 50% coverage / 80% precision
  research targets were achieved. Obtain the current research handoff before any
  later model integration; no training, uploads, spending or research changes here.
- Preserve `spike/tap-to-follow` at `117363edda9a1776e5dab7704a48b08b89d9ff96`,
  retained locally/remotely and intentionally unmerged. Retain existing worktrees
  and feature branches. Never duplicate or rename the original repository.
- Do not delete imported media from Finder/the filesystem; app confirmations govern
  user-data deletion. No cleanup, new feature or shipping is authorized by this note.

## Where this handoff is saved

Documentation branch: `codex/break-handoff-2026-12-22`, based on merged main `d55888a`,
in the existing `/Users/amitmisar/.codex/worktrees/iphone-vertical-sharing/Courtside`
checkout. Only this file and `docs/status/progress.md` are changed. The founder
reviewed the handoff and authorized commit, push, PR creation and merge into main
on December 22. After that merge, this note is available in GitHub main and the
existing main testing checkout at `docs/status/break-handoff-2026-12-22.md`.
No additional worktree was created and the merged feature branch is retained.

For this documentation-only task, application tests were not run: **0 passed,
0 failed, 0 skipped**. Validate document paths/links and diff whitespace. Build
warnings were not reassessed; no new manual or physical-device verification claimed.

## Resume prompt

> Resume SnagPlay from the December 22 ten-day break handoff. Last verified merged
> application baseline is d55888aaac7f46bf12f26cc60380fa4b1cf6cc56 (PR #61), followed
> by the authorized documentation-only handoff merge. Inspect current main and
> reconcile any other divergence first. Keep Antigravity research, all local signing
> settings and spike/tap-to-follow untouched. Start with the documented Mac/iPhone
> parent-workflow review and the known intermittent export-cleanup issue. Do not
> start another feature, commit, push or merge without my new instruction.

Manual punch-in zoom is a suggested later backlog item only. It is not selected or
started; first use the workflow review to decide whether fixes should take priority.
