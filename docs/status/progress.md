# Progress

_Last updated: 2026-12-22_

**Ten-day break handoff — 2026-12-22:** Main is merged through PR #61 at
`d55888a`; the main testing checkout is clean and matches live GitHub main at
inspection. See the [restart handoff](break-handoff-2026-12-22.md) for the Xcode
project, reviewed test counts, unresolved cleanup failure/warnings, pending
Mac/iPhone workflow checks and research/signing boundaries. This is documentation
only; no next feature started. The founder reviewed the handoff and authorized
commit, push and PR merge from `codex/break-handoff-2026-12-22`. That documentation
merge advances main without changing the application baseline. Historical sections below retain
their original verification state; the player-freeze feature is now merged.


**Manual player freeze — ready for founder review, 2026-12-22:**
`codex/player-freeze-highlight` starts from merged main `0d520c4`. Highlight Player
opens a manual frame/ring editor with preview, Save/Cancel and Remove. Exports insert
one silent second, resume clip audio in sync and keep reel music continuous. Source
files remain unchanged; metadata respects trims/slow motion and saved-draft snapshots.
See [0051](../decisions/0051-manual-player-freeze.md).

Final clean Mac: **500/0/10**. Final-code full iOS: **498/1/10**, with the previously
documented background-expiry partial-file assertion; separate ClipResumeTests rerun:
**8/0/0**. All twelve highlight tests passed on both final platforms. The earlier
full iOS run was **499/0/10** before Mac-specific hold/card fixes. Mac first found two
timing failures; those and two boundary-test investigation failures remain documented
in [verification](../testing/simulator-verification.md#manual-player-freeze--2026-12-22).
Counts are passed/failed/skipped; retries do not erase earlier failures.

Final clean builds each emitted two AppIntents warnings; final full iOS/Mac recorded
8/1 runtime QoS warnings, and iOS logged three long-background-task advisories.
The zero-warning gate remains unmet. Agent-operated SE simulator preview/save/reopen/
remove/cancel checks completed; corrected build and a saved synthetic example are
available. Founder review, manual Mac and physical-iPhone checks remain pending.
All 36 protected research/signing files and the clean main checkout are unchanged.
The founder subsequently authorized committing, pushing and merging this feature after
reviewing these results. Recorded warnings, the intermittent iOS failure and pending
manual acceptance remain known limits; authorization does not claim those checks passed.


**Saved reel drafts — merge authorized, 2026-12-22:**
`codex/saved-reel-drafts` starts from merged main `486690a` (PR #59).
Save Draft, reopen from Saved Reels on iPhone/Mac, and confirmed draft deletion
preserve clip references and persistent music without duplicating videos or
changing the SwiftData schema. See [0050](../decisions/0050-saved-reel-drafts.md).
Full iOS: **487/0/10**; separate full Mac: **488/0/10**; focused iOS: **31/0/0**
(passed/failed/skipped). The earlier Mac run was **487/1/10**, hitting the previously
documented background-export cleanup assertion; the separate rerun passed without
changing that code. Final row styling was rebuilt on both platforms and checked on
Courtside Tests SE. See [verification](../testing/simulator-verification.md#saved-reel-drafts--2026-12-22).
Explicit saving only; no autosave/cloud sync. Manual Mac, physical-phone and founder
acceptance remain pending. After reviewing the implementation and reported results,
the founder authorized commit, push and PR merge, with the documented warnings and
prior intermittent failure retained as known limits.
Research, local signing settings and the main testing checkout remain untouched.

**Audio-first Find Moments + video-assisted ranking — branch push approved:**
Implemented on `codex/video-assisted-moments` from merged `ff0c3cb` in the isolated
video-assisted-moments worktree. Frozen S3D + retained D-FINE models run through
native Core ML; automatic rim anchoring and Vision tracking prepare the crops.
Audio suggestions save first, and optional video only boosts review order. Errors,
uncertain crops, missing models, cancellation and resource limits preserve audio results.
No automatic marks/clips, training, uploads or paid API calls.

Founder direction: Gemini owns all further basket/basketball-action model refinement.
SnagPlay integration remains here; runtime detection stays on-device without server round trips.
A reviewed-data, versioned-model improvement cycle is recommended; automatic self-learning
is not implemented or newly authorized.

**Hoop anchoring follow-up:** fixed multiscale views, elongated red/orange rim validation,
two-frame confirmation, tight upper-rim tracking and mandatory detector renewal. Failed
renewal clears a track; mixed-anchor sequences abstain. Both model packages and the
0.7740465998649597 classifier threshold are unchanged. Version is `s3d-20261221-dfine2`.

Same E01/E02/E03 training sequences: **15/16 localized frames each**. E01's make now scores
**0.7831873298** and receives a narrow boost; the two misses score **0.0008679586** and
**0.0006258269**, with no boost. All 48 filled crops were inspected on the actual hoops;
the retained smoke script reproduced the scores exactly. This is a development regression,
not new coverage/precision evidence. See [review evidence](../testing/video-ranking-review.md).

Final clean Mac suite: **478 passed / 0 failed / 10 skipped**, exit 0. Final focused iOS:
**16 passed / 0 failed / 0 skipped**, successful runner. Full clean iOS SE test-case log:
**477 passed / 0 failed / 10 skipped**, including the previously intermittent background-expiry
export test. However, Xcode stalled collecting simulator diagnostics after tests completed;
a graceful interrupt did not release it, and it was terminated (exit 143). Its result bundle
remains incomplete. Do not describe that command as a clean full-suite success. The focused
rerun used `-collect-test-diagnostics never` and finished normally. No unrelated app fix made.

Warnings: two AppIntents metadata warnings per clean platform build; iOS logged nine QoS
warnings and three long-background-task advisories, Mac zero of either. Export tests also
logged AVFoundation/codec diagnostics. The zero-warning shipping gate is not met. All 36
protected original research/signing files and all 13 frozen model/input files match hashes.
Founder authorized committing and pushing this reviewed prototype after the results above were
reported. A draft PR will retain the warnings and runner limitation; merge is not authorized.
The designated simulator launch/menu/empty-result flow
was rechecked; positive-row visual review,
physical-iPhone latency/heat/battery, manual Mac and founder acceptance remain pending.
See [0049](../decisions/0049-audio-first-video-ranking.md),
[model evidence](../models/README.md), and [review walkthrough](../testing/video-ranking-review.md).

**Direct vertical sharing on iPhone — branch push approved:** Share now offers
Original / Vertical and reuses the existing crop/aim editor before the system
share sheet. No Photos permission is needed for sharing; saved clips and aim
metadata are preserved. New transient vertical files live until sharing closes.
See [decision 0047](../decisions/0047-iphone-vertical-sharing.md).

Implemented on `codex/iphone-vertical-sharing` from main `161211e`, in an isolated
worktree so the original Antigravity/research checkout and local signing changes
remain untouched. Founder authorized committing and pushing the reviewed feature
on 2026-12-21 after the test and warning report. Merge and physical-phone
acceptance remain pending.

Verification: focused run **19 passed / 0 failed / 0 skipped**; final clean iOS
suite **456 passed / 0 failed / 10 skipped**; Mac Catalyst suite **457 passed /
0 failed / 10 skipped**. All 12 new sharing tests pass. The 10 skips per full run
are opt-in real-footage/timing checks. Two AppIntents build warnings per platform;
iOS/Mac result bundles contain 8/2 runtime QoS warnings respectively, with further
system diagnostics in raw logs. The zero-warning shipping gate is not met.

Agent-operated UI: SE rendered a synthetic clip into the actual share sheet,
dismissed it and reopened Share; regular test iPhone framing/back navigation
was also inspected. Physical-phone receipt, large-text checks, founder visual
review and manual Mac acceptance remain pending. Detailed evidence and tooling
limits are in [simulator verification](../testing/simulator-verification.md#direct-vertical-sharing-on-iphone--2026-12-21).

**Vertical reel framing — local commit approved, 2026-12-22:**
`codex/vertical-reel-framing` starts from merged main `252c5f9` (PR #57, direct
vertical sharing). Make Reel and Make Recap gain a remembered Wide / Medium / Tight
choice for 9:16, defaulting to Wide. See [0048](../decisions/0048-vertical-reel-framing.md).
Focused iOS: 39 passed / 0 failed / 0 skipped, exit 0. Clean full iOS completed
461 passed / 0 failed / 10 skipped, but its runner stalled after all cases and
was terminated (exit 143); no successful full-run exit is claimed. Clean Mac:
462 passed / 0 failed / 10 skipped, exit 0. Two AppIntents warnings per clean
platform build and eight iOS runtime QoS warnings; no Mac QoS warning lines.
SE simulator UI verified Wide default, all three choices, 16:9 hiding, and Medium
persisting from Recap into Make Reel. Physical-phone, manual Mac, larger-text and
founder acceptance remain pending; see [verification](../testing/simulator-verification.md#vertical-reel-framing--2026-12-21).
Founder authorized a local commit on 2026-12-22 after the test and warning report.
Push and merge are not authorized; pending manual acceptance is unchanged.
Antigravity's checkout and local signing settings remain untouched.

| Step | What | Status |
|---|---|---|
| 1 | Models, `StorageManager`, clip-window math + tests | ✅ Done |
| 2 | Games list, import flow, empty states | ✅ Done |
| 3 | Playback marking | ✅ Done |
| 4 | Clip extraction + processing screen | ✅ Done |
| 5 | Clip player, nudge, share, delete | ✅ Done |
| 6 | `RecordingService` + `CaptureSessionController` | 🧪 Built and unit-tested; needs the device test |
| 7 | Resilience (thermal, interruption, disk) | 🧪 Footage-safety parts built with step 6 ([0011](../decisions/0011-recording.md)); needs the device test |
| 8 | Acceptance test | ⏳ After step 7 |

**Since steps 1–5:** "Keep the full game video" now means keep forever (decision 0004).

**Feature: slow motion** ([spec](../feature-slow-motion.md), [decision 0007](../decisions/0007-slow-motion.md)) — built on `feature/slow-motion`; Simulator verification in [testing](../testing/simulator-verification.md#slow-motion).

**Slow-mo preview** now plays full screen, looping, turned to match the video, with a poster in the sheet ([0012](../decisions/0012-slowmo-fullscreen-preview.md)) — built on `feature/slowmo-fullscreen-preview`, Simulator-verified.

**Feature: game library** — opponent, score and notes on each game, edit screen, rows titled "vs Opponent", empty-state
buttons ([0013](../decisions/0013-game-library.md)). Built on `feature/game-library`; existing data migrates in place.

**Feature: undo mis-taps and delete clips** — repeatable Undo by mark ID in both marking screens; clip list with swipe and
multi-select delete ([0014](../decisions/0014-undo-stack-and-clip-delete.md)). Built on `feature/undo-and-clip-delete`.

**Feature: trim a clip** — trim screen with handles over the surrounding game video, 30 s before / 15 s after the tap,
2 s minimum, reset to 10/3, re-cut through `ClipExtractor`; replaces nudge ([0015](../decisions/0015-clip-trim.md)).
Built on `feature/clip-trim`.

**Fix:** deleting a clip (swipe, multi-select, or the clip screen) now also deletes the mark it came from, so a game's mark
count matches its clips ([0014](../decisions/0014-undo-stack-and-clip-delete.md)). Older clips without a stored tap time
keep their mark.

**Feature: save to Photos** — Original or Vertical (1080×1920, video over a blurred copy of itself), add-only Photos
permission with a Settings link when refused, cancel, temp files cleaned up ([0016](../decisions/0016-export-to-photos.md)).
Built on `feature/export-vertical`. Device timing still to measure.

**Test: real-footage stress run** — `CorpusStressTests` (skipped unless `COURTSIDE_CORPUS_DIR` is set) imported,
marked, extracted, trimmed, exported vertical and deleted across the 5 Nov 1 videos (51 min, 15.9 GB): 40 of 40 clips,
0 failures, no orphans ([results](../testing/corpus-nov-1.md#stress-test)). Three bugs found, none touching footage.

**Fix: background clip-making** — clip-making stops cleanly when iOS ends background time (current partial deleted,
everything else untouched) and finishes the missing clips by itself on return or next launch, under "Finishing your
clips"; never remakes or duplicates a clip ([0017](../decisions/0017-background-clip-resume.md)). Simulator-verified with
a force-quit; device check in [device-acceptance](../testing/device-acceptance.md#background-clip-making).

**Fix: slow-mo frame rate** — measured from the median gap between frames, so the start-up pause in phone recordings and
very short clips no longer switch off 0.5× on 30 fps footage ([0018](../decisions/0018-frame-rate-from-frame-gaps.md),
closes open question 4).

**Feature: game labels** — team and tournament on each game ("My team" setting prefills new games; tournament suggests
names already used), rows titled "Team vs Opponent" with "Tournament · date" under it, and a label burned into saved clips
for 2.5 s at the open and close (open only under 7 s), in both Original and Vertical. Setting: Off / Open and close.
Original keeps its instant save when there's no label ([0019](../decisions/0019-game-labels.md)). Built on
`feature/game-labels`.

**Feature: label on Share** — Share now sends the labelled Original when a label applies (rendered first, with
progress and Cancel, temp file removed when the sheet closes); without a label it shares the clip instantly as before
([0020](../decisions/0020-label-on-share.md)). Built on `feature/label-on-share`.

**Test Simulator** — automated builds and tests now run on a dedicated "Courtside Tests" Simulator (iPhone 17 Pro,
iOS 27), never "iPhone 17", which is kept for manual testing. Command updated in CLAUDE.md, README and docs/testing.

**Faster label export** — labelled Save to Photos, Vertical and Share are capped at 1080p by default (HEVC 1080p preset):
a 13 s 4K clip takes 65 s instead of 178 s on the Simulator. "Labelled clip quality" in Settings keeps Full quality as
an option. Labelled copies are cached while the app runs, so the same clip again is instant. Elapsed time in the
progress sheets ([0021](../decisions/0021-faster-label-export.md)). Built on `feature/faster-label-export`.
UI not yet checked in the Simulator.

**Feature: games with more than one video (parts)** — a game holds its videos in order ("Part 1", "Part 2"); "Add Video"
on the game page imports another through the same import path. Marking, clips, trim and retention work per part, and
a clip never crosses into another part. Existing games migrate to one part with everything intact (store backed up
first). Also fixes a crash when background time ran out just as a clip's export started
([0022](../decisions/0022-multi-part-games.md)). Built on `feature/multi-part-games`; Simulator-verified on "Courtside
Tests" and run on two real November 1 videos as one game.

**Feature: clip quality** — new "Clip quality" setting: "1080p (faster)" (default) makes clips and trims from 4K game
videos at 1920 on the long side with the HEVC 1080p preset; smaller videos keep their size, and "Full quality" is the old
behavior. Existing clips aren't remade ([0023](../decisions/0023-clip-quality.md)). Built on `feature/clip-quality`;
timed on real footage in the "Courtside Tests" Simulator.

**Feature: Vertical zoom and aim** — saving a landscape clip as Vertical now shows a still with the 9:16 window over it:
drag to aim, zoom from 0 % (the old fit-width layout) to 100 % (fills the frame), default 60 % then the last zoom used,
capped where the video would be stretched past 1.5× ("Zoom limited by video quality"). Same export pipeline; label
placement unchanged; labelled copies cached per zoom and aim ([0024](../decisions/0024-vertical-zoom.md)). Built on
`feature/vertical-zoom`; Simulator-verified on "Courtside Tests".

**Feature: bigger video** — the Clip and Trim screens give the video all the height the controls leave: 78 % on an
iPhone 17 Pro, 72–73 % on an iPhone SE (was about 29 %). Clip controls in two rows (Trim + Slow Mo; Save to Photos with
Share and Delete as tiles), falling back to more rows on small screens or large text; Trim spacing tightened, Reset on
the time row ([0025](../decisions/0025-bigger-video.md)). Layout only. Built on `feature/bigger-video`; Simulator-verified
on "Courtside Tests" and "Courtside Tests SE".

**Feature: ultra-wide recording lens** — recording uses the 0.5× ultra-wide lens by default (the main 1× camera on
phones without one), so a tripod sees the whole court. 0.5× / 1× buttons before recording, locked once it starts; the
last choice is remembered. Same 1080p / 60 fps (or best available) / HEVC settings on either lens
([0026](../decisions/0026-ultra-wide-lens.md)). Built on `feature/ultra-wide-lens`; lens logic unit-tested (no camera in
the Simulator); needs the lens check on the iPhone.

**Spike: tap-to-follow tracking** ([0027](../decisions/0027-tap-to-follow-spike.md),
[report](../spikes/tap-to-follow.md)) — failed: 0 of 6 real clips kept the right player with Apple Vision tracking.
The debug screen and tracker stay on branch `spike/tap-to-follow` and are not merged. The next step was manual aim
keyframes, now built (below).

**Feature: aim points (Vertical keyframes)** — in Save to Photos → Vertical the clip now plays under the 9:16 window
with a scrub bar. "Add Point" saves the aim at that moment (up to 5); the export glides between points with ease-in/out,
holds before the first and after the last, and never pans faster than one window width per second. One point exports
exactly as before. Points are stored per clip (new optional field, lightweight migration), follow the clip through
trims and slow mo, and go through the same `ExportComposer` path ([0028](../decisions/0028-aim-keyframes.md)). Built on
`feature/aim-keyframes`; Simulator-verified on "Courtside Tests" and "Courtside Tests SE".

**Feature: Find Moments** — a game part's sound is analyzed on the phone for cheering, applause, shouting and crowd
noise (Apple's built-in sound classifier, approved for this feature, plus loudness), and the moments that stand out
from that video's own noise floor are listed for review: at least 20 s apart, none within 13 s of an existing mark, at
most 20 per hour. Each one plays its clip window; Accept adds an ordinary mark (clips made the usual way), Dismiss hides
it, Undo reverses either. Scans are cancellable and resume where they stopped; no audio is kept. New `SuggestedMoment`
model and a `GamePart` field (lightweight migration) ([0029](../decisions/0029-find-moments.md)). Built on
`feature/find-moments`; Simulator-verified on "Courtside Tests SE"; real-footage results in
[testing](../testing/simulator-verification.md#find-moments). Needs the speed and usefulness check on the iPhone.

**Feature: player tags** — a clip can be tagged with one player (name, optional jersey number, color); players are
global. Tag from a chip on the Clip screen's info line (the video keeps its size: 563 pt / 431 pt as before) with
"Add Player" inline, or several clips at once from the clip list's existing Select mode. A game's clips filter by All /
My Player / Untagged / each player, remembered across launches; Settings → Players sets My Player and edits or deletes
players (deleting one untags its clips, nothing else). New `Player` model and an optional `Clip.player` (lightweight
migration). Approved exception to the roster non-goal, which also covers highlight reels
([0030](../decisions/0030-player-tags.md)). Built on `feature/player-tag`; Simulator-verified on "Courtside Tests" and
"Courtside Tests SE".

**Find Moments review layout** — the preview is taller (45% of the height; wide footage zoomed to fill it, portrait
footage whole), tapping it or turning the phone sideways plays the moment full screen with Accept / Dismiss and arrows,
and decided moments fade out of the list with an Undo bar ("Show N Reviewed" brings them back)
([0031](../decisions/0031-moments-review-layout.md)). Built on `feature/moments-review-layout`; Simulator-verified on
"Courtside Tests" and "Courtside Tests SE".

**Clearer Slow Mo and Vertical screens** (copy and layout only) — Slow Mo: one Preview (a small play icon on the
video plus the Preview button), "Save Slow Mo" with a line saying it's kept with the clip, a plain summary ("Slow part:
3.5 s. Final video: 16 s. About 2.8 MB."), a hint under the handles and "your tap" under the yellow line; after saving,
the clip shows its Slow Mo version with a note to use Save to Photos. Vertical: titled "Vertical Video", outside the frame
darker with "Only the bright part is kept.", two numbered steps, "Add Aim Point" / "Delete Aim Point", and the zoom note
names the limit ("This video's quality limits zoom to 36%."). Built on `feature/clearer-export-screens`; Simulator-verified
on "Courtside Tests" and "Courtside Tests SE", before and after, default and largest text.

**Framing presets for Vertical** — the zoom slider is replaced by Wide / Medium / Tight (two thirds, half, and as close as
the clip allows of the court width, on decision 0024's zoom scale), defaulting to Medium each time, with "Shows about N%
of the court width." and a warning about players near the sides; the slider stays under Advanced
([0032](../decisions/0032-framing-presets.md)). Built on `feature/framing-presets`; Simulator-verified on "Courtside
Tests" and "Courtside Tests SE".

**Feature: auto-follow for Vertical** — on-device motion analysis (frame differencing with pan compensation) turns
where the play is into aim points, on by default, with an Auto-follow switch; a hand edit makes the points manual
([0033](../decisions/0033-auto-follow.md), an approved exception to the computer-vision non-goal, motion analysis only).
Evaluated on 18 real moments: the play stayed in frame in 221 of 241 sampled frames against 167 for the center crop,
worse in 1 moment. Built on `feature/auto-follow`; Simulator-verified on "Courtside Tests" and "Courtside Tests SE".

**Fix: recording flow** (three problems from a real game):
- **Screen awake.** Auto-lock is held off through one helper, `ScreenAwake`, while the recording camera is up and the
  app is in front. It was already off before, but four other screens switched it back on independently; now every
  screen goes through the helper.
- **Wake-up touch.** Taps are ignored for 1 s after the app comes back or the recording screen opens.
- **Record again.** Stopping no longer strands the game: **Record Part N** on the finished screen, and in the game's
  Add Video menu, adds the next part to the same game ([0034](../decisions/0034-record-more-parts.md)).

Built on `fix/recording-flow`. Open question 5 (taps on the self-dimmed screen) is for the founder.

**Fix: dimmed recording screen and Stop** ([0035](../decisions/0035-dim-wake-and-stop.md), closes open question 5):
- **Wake touch.** The first touch on the dimmed screen only wakes it; a second within 3 s marks the moment of the first.
- **Dimmed screen.** It shows a red dot, the time and the mark count, and Settings has "Dim screen while recording"
  (on by default).
- **Stop.** It's a tap, and Record Part N is the primary button after stopping.

Built on `fix/recording-dim-and-stop`.

**Investigation: Find Moments found nothing in a game's last 6 minutes**
([report](../investigations/find-moments-tail.md)). The cause is the strongest-first cap, not the threshold, marks, or
an incomplete scan. The tail had 18 peaks above threshold, and its best (9.69) missed the 23rd place by 0.05. The
recommendation, not built: give each 10-minute slice its best moment first. A diagnostic harness, skipped by default,
is on `investigate/find-moments-tail`.

**Find Moments: Scan Again** ([0029, amended](../decisions/0029-find-moments.md#amendment--scan-again-2026-11-24)).
A "⋯" menu on the Find Moments screen offers Scan Again for a part already scanned, after a confirmation. It listens
again from the start and replaces only the suggestions still waiting; accepted ones (marks) and dismissed ones stay, and
nothing new comes near them. The picker now skips decided moments before counting toward its limit. Built on
`investigate/find-moments-tail`; the ranking itself is unchanged.

**Display name: SnagPlay** ([0036](../decisions/0036-display-name-snagplay.md)). The home screen, Settings, the
permission prompts and every in-app mention say SnagPlay (`AppInfo.name`). The bundle ID, project, code and storage stay
"Courtside", so existing data carries over. Provisional, pending a trademark review. Built on `feature/rename-snagplay`.

**Feature: organizer branding** ([0037](../decisions/0037-organizer-branding.md)):
- **The mark.** Every saved or shared video carries a small "SnagPlay" in a lower corner, drawn as text: lower right in
  16:9, lower left above the label in 9:16. Settings → Exports → "SnagPlay mark on exports" (on by default) is the one
  switch.
- **End card.** Save to Photos has an "End card" choice: None (default), SnagPlay, or an organizer. It adds a 1.5 s
  silent card: the organizer's logo, name, tagline and website on their color, with "Made with SnagPlay". The last
  choice is remembered and Share uses it.
- **Organizers.** Settings → Exports → Organizers adds, edits and deletes them, with logos from Photos or Files. Logos
  are copied into the app and removed with the organizer. New `Organizer` model (lightweight migration).
- **Same pipeline.** Both are steps in the existing pipeline. Exports that draw anything follow "Export quality" (was
  "Labelled clip quality").

Built on `feature/organizer-branding`; Simulator-verified on "Courtside Tests" and "Courtside Tests SE" (largest text).

**Feature: highlight reels and recaps** ([0038](../decisions/0038-highlight-reel.md)):
- **Make Reel / Make Recap.** "Make Reel" on a game's clip list; "Make Recap" on the games list for clips from several
  games, filterable by Tournament. Pick clips, then drag to reorder, remove, and switch to a clip's slow-mo version.
  Default order: game date, then part, then time in the game. Nothing is stored: the arrangement lives while the screen
  is open.
- **Cards and labels.** Optional 1.5 s opening title (editable, styled like the organizer card), the end card from
  0037, the mark as set, and the game label on each clip (on by default for recaps).
- **Format.** 16:9, or 9:16 where landscape clips follow the action at Medium framing from saved motion scans
  (missing ones are scanned first: "Finding the action… clip 3 of 8").
- **Sound.** None, Clip audio only, or music from Files under the clips' sound, faded out over the last 1.5 s, copied in
  for the export and removed afterwards. A line reminds that the music must be licensed.
- **Export.** One composition built by `ReelComposer` and run by `ClipExtractor` (no second export path): cancellable,
  no partial files, honors Export quality. Missing clip files are skipped with a notice. Length shown live, with a soft
  warning above 60 s (one game) or 180 s (recap).

Built on `feature/highlight-reel`; Simulator-verified on "Courtside Tests" and "Courtside Tests SE" (largest text).

**Fix: Find Moments at the end of long games** ([0039](../decisions/0039-find-moments-time-slices.md)):
- The 20-per-hour limit now applies to each 10-minute slice of the video (rounded up: 4 per full slice; a last slice
  under 2 minutes joins the one before), strongest first within each, merged in time order. Before, the strongest
  cheers of the first hour took every place: the Edison game's minutes 55–69 got none.
- Scoring, the 1.5 minimum, 20 s spacing and 13 s mark clearance are unchanged and still apply across slice
  boundaries; ties go to the louder, then the earlier. Videos of 10 minutes or less pick exactly as before.
- Scan Again uses the new limit and keeps accepted (with their marks and clips) and dismissed ones.
- Long games get a few more suggestions: 70 minutes, 28 instead of 24.

Built on `fix/find-moments-time-slices`; Simulator-verified with a generated 70-minute video on "Courtside Tests" and
"Courtside Tests SE". The Edison game itself needs a Scan Again on the phone (device-acceptance.md → Find Moments).

**Next action:** install on the iPhone, verify import/marking/clips/slow mo, then run a short recording test (docs/testing/device-acceptance.md → First install), then the 90-minute acceptance test.

Remaining Simulator work before calling 1–5 fully verified: see [../testing/simulator-verification.md](../testing/simulator-verification.md#not-yet-verified).

**Mac step 1: the Mac Catalyst foundation** ([0040](../decisions/0040-mac-admin-app.md), accepted):
- The app builds, launches and runs on the Mac as a Catalyst app ("My Mac" in Xcode), from the same single target,
  with no new Mac screens yet. The iPhone build is unchanged: same Info.plist (compared byte for byte), device family,
  signing and bundle ID.
- The Mac build is `maccatalyst.com.awave.courtside`, sandboxed, signed to run locally (no account or team), with its
  own empty library. Libraries from earlier "Designed for iPhone" runs stay where they are.
- On the Mac: no Record buttons or Recording settings, and no orientation locks, auto-lock, brightness or haptics
  (`App/Platform.swift`). Game videos are never auto-deleted. The window is resizable with a minimum size and opens at
  a comfortable size.
- The suite runs on both destinations; `scripts/test-mac.sh` runs the Mac one.
- Known limits: Mac test runs share the Mac build's library. Not yet built: the split-view window, drag and drop,
  menus, keyboard shortcuts, export to a folder (~/Movies/SnagPlay), marks transfer.

Built on `feature/mac-catalyst-foundation`; tested on "Courtside Tests" and Mac Catalyst. Mac screenshots weren't
possible (no Screen Recording permission); the founder's Mac checklist is in device-acceptance.md.

**Mac step 2: the Mac window** ([0040](../decisions/0040-mac-admin-app.md), "Step 2 as built"):
- Mac test runs now use a library of their own (test folders and an in-memory store), so they never see, change or
  delete the founder's real Mac games. A test proves it.
- On the Mac only: a split-view window. Games with search, Organizers, Make Recap, used and free space, and a drop
  zone on the left; the selected game's player, timeline, Moments panel, parts and clips on the right.
- Marking happens in the player: M or the Mark button, through the phone's marking session (same marks, guard and Undo).
- Drag and drop: videos on the sidebar become new games (several at once), on a game page its next parts. File >
  Import Game… (⌘I). Each goes through the existing import copy with progress and Cancel.
- Menus: Import Game…, New Recap, Undo Mark, Find Moments, Make Reel, Show Reviewed. Shortcuts: Space, M, arrows,
  ⇧arrows, ⌘Z, A and D; none of them fire while typing.
- The iPhone app is unchanged.
- Not built: one timeline across all parts, export to a folder (step 3), marks transfer, remembering the window size,
  keeping the Mac awake.

**Mac step 3: export to a folder, wide recaps, window polish** ([0041](../decisions/0041-mac-export-folder.md)), built on
`feature/mac-export`:
- On the Mac, Export to Folder replaces Save to Photos and Share: one clip, the selected clips, a game's clips (File >
  Export Clips…), a reel and a recap. Same label, SnagPlay mark, end card and Export quality as the phone, through
  `ClipExtractor`, one at a time, with progress, Cancel and a free-space check.
- The folder is picked once (starts in ~/Movies/SnagPlay; Settings or File > Choose Export Folder… to change it), kept
  as a security-scoped bookmark. A moved or missing folder asks again.
- Files go in a subfolder per game with readable names, never replace a file, and a cancelled or failed export leaves
  nothing behind. Show in Finder opens the folder.
- Reels and recaps open on 16:9 and remember the last format (phone and Mac).
- Mac window: the game's header no longer slides under the title bar, Edit moved into it, and the Moments panel is a
  readable card.
- The iPhone's Save to Photos and Share are unchanged.
- Not built: batch export of a whole tournament, an export history, Vertical in folder exports (now step 4), marks
  transfer, remembering the window size.

Built on `feature/mac-window`; the founder's Mac checklist is in device-acceptance.md ("The Mac window, step 2").

**Mac step 4: Vertical (9:16) in folder exports** ([0042](../decisions/0042-mac-vertical-folder-export.md)), built on
`feature/mac-vertical-export`:
- The folder export sheet offers Original (16:9), Vertical (9:16) or Both, remembered (Original by default), for one
  clip, the selected clips and a game's clips.
- Vertical frames each clip without asking:
  - stored aim points, at Medium;
  - otherwise it follows the action from the saved scan, or scans first ("Finding the action… clip 3 of 8"), and
    centers the clip if the scan fails, saying so;
  - portrait clips are fitted; slow-mo is used when showing.
  - Label, mark, end card and Export quality as on the phone; 1080×1920.
- Files named "… - Vertical"; Both writes two per clip and checks space for both; cancel removes only this export's files.
- The reel's auto-follow moved into `AutoFollowBatch`, shared by reels and folder exports; tests show reels and the
  phone's Vertical are unchanged. "Frame it…" (hand framing on the Mac) not built: the phone's editor can't be reused as is.

**Mac step 5: Vertical on wide-court footage** ([0043](../decisions/0043-vertical-zoom-wide-court.md), spike
[vertical-follow-wide-court](../spikes/vertical-follow-wide-court.md)), built on `fix/vertical-follow-wide-court`:
- **Diagnosis.**
  - The founder's Part 3 Vertical was one fixed Medium window: the clip's stored automatic track has one point,
    because the motion center jumps too much for AutoAim to add a second.
  - Near-camera movers do pull the center (H2), Medium leaves too little room (H1), and smoothing isn't the cause (H3).
- **Evaluation.** 26 moments, 349 sampled seconds: 10 Huntington Beach moments plus 0033's 16 Northwood clips.
  - Today's analyzer holds the play in 240 seconds at Medium and **311 at Wide**.
  - A capped-mover analyzer (C) got 239 and 303 and failed the rule, so **the analyzer is unchanged** (no scan
    version bump; phone and reels as before).
- **Zoom choice.** The Mac folder export sheet has Wide / Medium / Tight under Format when a Vertical is made.
  - Remembered, **Wide by default**, for every clip (stored aim points or following).
  - A clip that can't zoom that far uses the closest wider zoom.
- **Not built:**
  - Wide for 9:16 reels (the same numbers apply);
  - a stored per-clip zoom with "Frame it…" on the Mac;
  - AutoAim changes for jumpy motion.

**Mac fix: the Slow Mo window shows everything** (built on `fix/mac-slowmo-window`):
- On the Mac the Slow Mo sheet opens at least 780 × 900 pt, measured in the running app, so the poster, Speed, Slow
  part, the summary line, Preview, Save Slow Mo and the footnote show with no scrolling.
- Its poster cap goes from 340 to 420 pt (`SlowMoLayout`), and 780 pt is the width at which a 16:9 poster reaches that
  cap, so a portrait clip's poster is no taller.
- The minimum never exceeds the window (80 pt kept free); in a short window the sheet is shorter and the editor
  scrolls.
- The iPhone sheet is unchanged.
- Other Mac sheets from the clip screen were checked, not changed: Trim fits but is cramped; Export to Folder fits.

**Codex handoff setup — 2026-12-16:** Added repository-level Codex instructions in
`AGENTS.md` and corrected stale recording status in README.md and CLAUDE.md.
Validation was documentation-only; no application tests, manual Mac acceptance
checks or phone checks were performed.


**Game results and individual source deletion — 2026-12-17** ([0044](../decisions/0044-game-results-and-part-deletion.md)).
Implemented on `codex/game-scores-part-footage`; founder authorized a local commit on the current
`codex/simulator-workflow-setup` branch after reviewing the reported results and remaining checks: W/L/T in shared game rows,
Save/Skip final score on recording Done (including completion after Make Clips), and explicit per-part video deletion
on iPhone/Mac preserving marks, clips and Keep settings. No schema or signing-file changes.
Verification (clean builds, 2026-12-17): iOS full suite 431 passed / 0 failed / 10 skipped; final iOS
regression group 10 passed / 0 failed / 0 skipped; Mac Catalyst full suite 433 passed / 0 failed / 10 skipped.
The final regression group covers the scan guard added after the full iOS build. Mac's full run includes that guard.
Each completed build reported two App Intents metadata warnings; the full iOS run also reported eight runtime
priority-inversion warnings. The full iOS runner hung after all tests completed and was stopped; the final focused
iOS run and Mac run exited successfully. Details and remaining UI/device checks are in
[verification](../testing/simulator-verification.md#game-results-and-part-source-deletion--2026-12-17).
Physical recording and interactive UI checks remain pending; the computer-control tool could not access Simulator
and a later attempt stalled. No manual Mac or physical-phone verification is claimed.
[Effects evaluation](../investigations/highlight-effects-feasibility.md) is documentation only; no effects were built.


**Codex simulator workflow and XcodeBuildMCP setup — 2026-12-17:** Added the
approved implementation/build/test/agent UI inspection/founder review/approval
sequence to AGENTS.md and [the workflow guide](../testing/codex-simulator-workflow.md).
Configured local Codex with XcodeBuildMCP 2.7.0, simulator/UI tools, telemetry
disabled and server-specific timeouts. Direct MCP verification passed for tool
discovery, simulator enumeration, explicit session defaults, existing-app launch,
log creation, UI snapshots, screenshots, opening Simulator, and Settings tap
navigation returning to Games. The guide records warnings and two corrected
navigation-check failures. In-chat MCP availability was subsequently confirmed
on 2026-12-17: this desktop chat successfully called XcodeBuildMCP `list_sims`,
which returned 13 available simulators, including booted Courtside Tests. The
chat-level connection check is complete; manual feature acceptance remains separate.
Documentation-only validation: no app builds or test suites run (0 passed,
0 failed, 0 skipped); no founder manual, Mac acceptance or phone check claimed.
The founder accepted the current score/deletion checkout as the baseline.
Created codex/simulator-workflow-setup at eb58338 without changing existing
application/signing files; prior progress and simulator evidence preserved.
At completion of the setup checks, nothing was staged, committed, pushed, merged or submitted as a PR.
The founder subsequently authorized committing this documentation, pushing the current branch, and opening
a draft PR alongside score/deletion commit `cbd2780`. Manual feature acceptance and previously reported
warnings remain pending; this authorization does not approve a merge. Documentation text, local links and
diff whitespace were validated; no application code changed and no application tests were rerun.


**Player lower-thirds — 2026-12-17, local commit approved**
([0045](../decisions/0045-player-lower-thirds.md)): built on `codex/player-lower-thirds` from
merged main `244e3e0`. Settings → Exports → Player banner on exports (default Off) adds the existing
player's name/jersey/color for up to three output seconds at each tagged clip's opening, including
Save/Share, Mac folder exports and reels. Untagged clips omit it; existing labels/branding retain
their positions. No tracking, schema change, stored-media rewrite or score/deletion modification.

Clean iOS full suite: 444 passed / 0 failed / 10 skipped, exit 0. Clean Mac full suite: 444 passed /
1 failed / 10 skipped, exit 65 (unchanged background-expiry partial-file assertion). Focused Mac
rerun: all eight ClipResumeTests and 12 PlayerLowerThirdTests passed (20 / 0 / 0), exit 0; the earlier
failure was not reproduced, and is not erased by the retry. Both full suites passed all 12 new tests.
Two App Intents warnings per clean build, eight iOS priority-inversion warnings; no Swift compiler
warnings. [Evidence and limitations](../testing/simulator-verification.md#player-lower-thirds--2026-12-17).

Agent inspected real-export fixture frames and the installed simulator Games screen. Settings taps
failed to navigate through the UI tooling, so interactive toggle, small-screen, VoiceOver, founder
visual review, manual Mac and phone acceptance remain pending. Nothing staged, committed, pushed,
merged or submitted as a PR. Protected signing additions and `spike/tap-to-follow` preserved.


**Founder export review — 2026-12-17:** The founder enabled player banners on Mac and exported
an existing clip. The first copy had no banner because the clip was untagged. After tagging and
re-exporting, inspection of the new file confirmed the player name/jersey banner at 0.5 and 1.5
seconds above the game label, and the founder confirmed seeing it. This verifies that Mac export
case only; full manual Mac acceptance, iPhone, small-screen and VoiceOver checks remain pending.
The founder authorized a local commit after the reported test results and warnings. No push,
PR or merge is authorized. Signing additions remain local and excluded.
