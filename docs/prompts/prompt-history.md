# Prompt history

Every task, build instruction and decision sent to this repo's Claude Code sessions, oldest first: 78 messages,
2026-09-26 to 2026-12-09. **39 pasted** prompts and **39 typed** messages, each marked.

- **Pasted:** every message that contained pasted text. Reproduced exactly as sent, including any text typed around
  the paste; only the app's wrapper tags and a system notice the app attached to the first message are left out.
- **Typed:** messages typed directly that gave a task, a build instruction or a decision, exactly as sent. Left out:
  one- and two-word replies ("yes", "go ahead", "GO", "Stop", "done", "merged it, go ahead"), "ok, let me know when it
  finishes" and status checks, status reports, questions about how to do something, and any message containing a key,
  token or password.

Taken from the session transcript. Dates are UTC. "Branch" is the branch the message created, if any.

## 1. 2026-09-26 (14:50 UTC) · pasted

**Branch:** none directly (`phase-1/steps-1-5` came from your typed reply of 2026-09-28 17:16, below)

````text
Courtside — Phase 1 Technical Spec
Working name only. Replace throughout.
What this is
An iOS app for a parent whose kid plays basketball. A game video goes in — either imported from the camera roll or recorded live from a tripod. The parent taps when something good happens. Individual clips come out.
Phase 1 has no AI, no backend, no accounts, no upload. Everything is on-device.
The user is a parent, not a coach and not a videographer. They are watching their child play. The app must work without them looking at it.
Two paths in, one pipeline
A `Game` can be created two ways:

1. Import — pick an existing video from Photos or Files. Works in the Simulator.
2. Record — capture live from a tripod-mounted phone. Requires a physical device.

Both produce the identical result: a video file in `Documents/Games/` and a persisted `Game` record. Everything downstream is shared and must not know or care which path created the game. If you find yourself branching on source anywhere past game creation, that's a design error — tell me.
Marks can likewise be placed two ways:

1. During playback — play the imported game full-screen, tap during it. Simulator-friendly.
2. During recording — tap during live capture. Device-only.

Both write the same `Mark` rows. Clip extraction doesn't distinguish them.
Import is a shipping feature, not a test fixture. Parents already film games; the footage dies on their phones. "Import what you already shot, tap through it, get your kid's clips" is a complete product on its own.
Build order
The founder currently has no iPhone available, so build in this order. Steps 1–5 are fully verifiable in the iOS Simulator.

1. Models, `StorageManager`, clip-window math + unit tests
2. Games list, import flow, empty states
3. Playback marking (full-screen tap during playback)
4. Clip extraction + processing screen
5. Clip player, nudge trim, share, delete
6. `RecordingService` protocol + live `CaptureSessionController` — device required
7. Resilience (thermal, interruption, disk) — device required
8. Acceptance test — device required

Do not start step 6 until I confirm I have a device.
Non-goals for Phase 1
Explicitly do NOT build these. They are later phases.

* Player tracking, auto-crop, pose estimation, any computer vision
* Stat categories, box scores, season aggregates
* Cloud storage, sync, sign-in, accounts
* Reel stitching, music, transitions, text overlays
* Team rosters, schedules, multi-player support
* Android, iPad-specific layouts, Apple Watch, widgets

Platform targets

* iOS 17.0 minimum (SwiftData requires it)
* Swift 5.9+, SwiftUI
* iPhone only
* Recording and playback-marking screens are landscape-locked; everything else portrait
* No third-party dependencies

Architecture
Single target. No modules, no backend.

```
App/
  CourtsideApp.swift
Models/
  Game.swift
  Mark.swift
  Clip.swift
  StorageManager.swift
Import/
  VideoImporter.swift
Capture/                     # step 6, device-gated
  RecordingService.swift     # protocol
  CaptureSessionController.swift
Processing/
  ClipExtractor.swift
Views/
  GamesListView.swift
  ImportFlowView.swift
  PlaybackMarkingView.swift
  RecordingView.swift        # step 6
  ProcessingView.swift
  GameDetailView.swift
  ClipPlayerView.swift

```

Persistence: SwiftData.
Ownership rules. `StorageManager` is the only thing that builds a file URL. `ClipExtractor` is the only thing that runs an export. `CaptureSessionController` is the only thing that touches `AVCaptureSession`. Views render state and send intents — no AVFoundation, no file system, no queries beyond `@Query`.
Data model

```swift
enum GameSource: String, Codable {
    case imported
    case recorded
}

@Model final class Game {
    var id: UUID
    var label: String            // "vs Lincoln, Nov 14"
    var recordedAt: Date
    var videoFilename: String    // RELATIVE filename only — see gotcha #1
    var durationSeconds: Double
    var source: GameSource
    var isProcessed: Bool
    @Relationship(deleteRule: .cascade) var marks: [Mark]
    @Relationship(deleteRule: .cascade) var clips: [Clip]
}

@Model final class Mark {
    var id: UUID
    var offsetSeconds: Double    // seconds from start of the game video
    var createdAt: Date
    var game: Game?
}

@Model final class Clip {
    var id: UUID
    var filename: String         // RELATIVE filename only
    var startSeconds: Double     // in source game video
    var endSeconds: Double
    var createdAt: Date
    var game: Game?
}

```

`source` is for display and diagnostics only. No logic branches on it.
Clip window
Default clip = `[mark - 10s, mark + 3s]` → 13 seconds.
Rationale: a basketball possession runs roughly 8–12 seconds, and the parent taps after seeing the thing happen, so nearly all useful footage sits behind the tap.
Clamp to `[0, gameDuration]`. Make pre-roll and post-roll adjustable in Settings (pre-roll 5–20s, post-roll 0–10s), shipping the defaults above.
Unit test this. Cases: mark at t=2s with 10s pre-roll (clamps to 0); mark 1s before end (clamps to duration); mark at exactly 0; mark at exactly duration; zero-length game.
Storage

* Game videos: `Documents/Games/<gameUUID>.mov`
* Clips: `Documents/Clips/<clipUUID>.mov`
* Exclude both directories from iCloud backup via `URLResourceValues.isExcludedFromBackup = true` — otherwise multi-GB game files will destroy the user's iCloud quota.

Import flow
Entry point: "Add Game" on the games list → action sheet offering Import Video and Record Game (the latter disabled with "Coming soon" until step 6 lands).
Picking. Use `PhotosPicker` (SwiftUI, `PhotosUI`) filtered to `.videos`. Also offer `fileImporter` for `.movie` / `.video` so Files-app sources work. Avoid the older `UIImagePickerController`.
Critical: copy, don't reference. The picker gives a temporary URL that becomes invalid almost immediately. Copy the file into `Documents/Games/<uuid>.mov` before doing anything else. For file-importer URLs you must wrap access in `startAccessingSecurityScopedResource()` / `stopAccessingSecurityScopedResource()`. Referencing instead of copying is the single most common way this feature breaks, and it breaks later, not immediately.
Progress. A 90-minute video is several GB and the copy is not instant. Show determinate progress. Do the copy off the main thread. Handle cancellation by deleting the partial file.
After copying:

* Read duration via `AVURLAsset` → `load(.duration)`
* Reject anything with no video track, with a clear message
* Accept whatever container Photos hands over — `.mov` and `.mp4` both work with AVFoundation; don't transcode on import
* Pre-flight free disk space; require 2× the source file size, and block with a clear message if short

Label. Sheet pre-filled with "Game — <date the video was created>", editable.
Playback marking
This is how marks get placed without a camera, and it is a shipping feature in its own right.
Full-screen `AVPlayer`, landscape-locked, playing at 1x.

* The entire screen is the mark button, except a small control strip
* Controls: play/pause, scrub bar, jump back 10s, playback speed (1x, 1.5x, 2x), Done
* On tap: `UIImpactFeedbackGenerator(style: .heavy)`, a brief white border flash, mark count increments
* Mark offset = `player.currentTime().seconds` at tap
* Debounce to one mark per 2 seconds
* Undo button appears for 5 seconds after each mark
* Marks render as ticks on the scrub bar; tapping a tick seeks to it
* Allow re-entering marking on a game later to add more marks

Speed control is deliberate: a parent reviewing 90 minutes at home will watch at 2x, and timing tolerance is generous because the clip window is 13 seconds wide.
Clip extraction
`AVAssetExportSession` with:

* `presetName: AVAssetExportPresetHEVCHighestQuality`
* `timeRange` set to the clip window
* `outputFileType: .mov`

Do not use passthrough export. It's faster but cuts only on keyframes, so clips land up to a second or two off from where the parent tapped. Correctness wins.
Serial, not parallel — concurrent exports cause memory pressure and thermal spikes.
Processing screen shows per-clip and total progress. Wrap in `beginBackgroundTask` so it survives brief backgrounding. If an individual clip fails, log it, skip it, and continue — one bad export must not abort the batch.
After processing, prompt: "Keep the full game video? (4.2 GB)" with Keep / Delete. Auto-delete after 7 days via a launch-time cleanup pass. For imported games note that the original is still in Photos, which makes deleting an easy choice.
Games list (home)

* Newest first: label, date, source badge, clip count, duration, storage size
* Prominent "Add Game" button
* Swipe to delete with confirmation (cascades to video, clips, marks)
* Total storage used in the header

Game detail
Grid of clip thumbnails via `AVAssetImageGenerator` at clip midpoint, cached to disk. Tap opens the player. Button to add more marks (re-enters playback marking).
Clip player

* `AVPlayer`, loops by default
* Nudge start / nudge end: ±1s buttons that re-export with adjusted bounds. Highest- value editing feature and the only one worth building now — tap timing is often slightly off.
* Share via `UIActivityViewController`
* Delete

Recording — step 6, device required
Build behind a protocol so the rest of the app never depends on it:

```swift
protocol RecordingService {
    func startRecording() async throws -> URL
    func stopRecording() async throws -> (url: URL, duration: Double)
    func mark() -> Double          // returns offset in seconds
}

```

`CaptureSessionController` implements it with `AVCaptureSession` + `AVCaptureMovieFileOutput`. Do not use `AVAssetWriter` — more control, far more ways to lose a game.
Settings: 1920x1080, 60fps, HEVC, back wide camera at zoom 1.0, audio on, stabilization off (tripod-mounted; stabilization only costs thermal headroom).
Focus and exposure locked after a 3-second settle, with a manual refocus button. Continuous autofocus hunts every time a player crosses frame — the single most common reason phone game film looks bad.
Timestamps from `CACurrentMediaTime()` deltas, never `Date()` (the system clock can jump mid-game).
Recording screen: full-screen tap target; long-press (1s) to stop, preventing accidental stops; refocus top-left; undo bottom-left; elapsed time, mark count, and thermal warning top-right. After 30s idle, dim to near-black with only elapsed time visible and lower screen brightness — tap still marks. This meaningfully extends battery across a 90-minute game.
Pre-flight: block if free disk < 8GB; warn if battery < 50% and not charging, if thermal state is already serious, or if Low Power Mode is on.
Resilience — do not ship recording without all of this:

* `AVCaptureSession.wasInterruptedNotification` → stop cleanly, save what exists
* `scenePhase` → `.background` → stop and save
* `thermalStateDidChangeNotification` → warn at serious, warn harder at critical
* Poll free space every 60s; stop and save below 1GB
* `UIApplication.shared.isIdleTimerDisabled = true` during capture, reset on every exit path
* On launch, an orphaned video file with no `Game` record becomes a recoverable game

Every failure path must leave a playable file and a `Game` record. Losing footage is the one unforgivable bug in this app — a parent gets one shot at their kid's game.
Info.plist keys

* `NSCameraUsageDescription` — "Courtside uses the camera to record games."
* `NSMicrophoneUsageDescription` — "Courtside records game audio along with video."
* `NSPhotoLibraryAddUsageDescription` — "Save clips to your photo library."

`PhotosPicker` needs no read permission. Request the add permission only when the user taps save, never at launch.
Gotchas that will bite

1. Never store absolute file URLs. The app container UUID changes between installs, so stored absolute paths break and every video appears lost. Store filenames only; rebuild paths at read time through `StorageManager`.
2. Copy imported videos immediately. Picker URLs are temporary. Referencing instead of copying fails later, not now, which makes it hard to diagnose.
3. Security-scoped resources from `fileImporter` must be balanced — start/stop access, or you leak.
4. `AVCaptureMovieFileOutput.maxRecordedDuration` must stay `.invalid`, or long games silently truncate.
5. Simulator has no camera. All capture testing is device-only.
6. `AVAssetImageGenerator` with zero time tolerance is accurate but slow — leave default tolerance for thumbnails.
7. Videos from Photos can carry rotation metadata. Respect the preferred transform on export or clips come out sideways.

Verification
Simulator (steps 1–5). Drag a full-length game video onto the Simulator window to put it in Photos. Then: import it, confirm progress and correct duration; mark 20 times across the full video at 1x and 2x; confirm all 20 clips extract and each contains the moment tapped; nudge-trim one; share one; delete a game and confirm files are gone.
Test material should be a real 60–90 minute game shot from the stands, not a highlight reel. Badly-shot footage is the point.
Device (steps 6–8). Before relying on this for a real game:

1. Record 90 continuous minutes on a tripod in a gym-sized room
2. Tap at least 20 marks spread across the full duration
3. Confirm no interruption, no thermal shutdown, and >20% battery remaining from a 100% start
4. Confirm all 20 clips extract and contain the tapped moments
5. Force-quit mid-recording; confirm the partial game is recoverable
6. Take a phone call mid-recording; confirm graceful stop and save

Do not skip #1. A 90-minute capture behaves nothing like a 5-minute test.
````

## 2. 2026-09-28 (15:54 UTC) · typed

**Branch:** none

````text
Create a folder structure and let us save all documentation there.

Where is the code currently?
````

## 3. 2026-09-28 (17:12 UTC) · typed

**Branch:** none

````text
I think/code is better?

Should we create a place in git and commit code there?
````

## 4. 2026-09-28 (17:16 UTC) · typed

**Branch:** `phase-1/steps-1-5`

````text
* CLAUDE.md: should I replace it with a short Courtside version (spec summary, build order, the "do not start step 6" rule, links to `docs/`), or leave it alone? the one for KASH, do not touch it. Create a new one for this project
* GitHub: should I also create a private GitHub repo and push to it? Creating it puts your code on GitHub, so I'll only do that on a clear yes. Yes.
````

## 5. 2026-09-28 (17:19 UTC) · typed

**Branch:** none

````text
⚠️ Future sessions will still load that Kash file as well. It says, among other things, "never create native iOS code". The new file overrides it, but two contradicting instruction files is fragile. When you're ready, moving the Kash file into your Kash project would fix it for good. Your Documents folder also has a CLAUDE.md for "mycplan", which loads for every project under Documents. SUGGEST A WAY TO FIX THIS, LET US DO THIS FIRST
````

## 6. 2026-09-28 (17:27 UTC) · typed

**Branch:** none

````text
I have moved some files in the documents folder.

Check the moves and NOW make the suggested changes.

I will create a new github repo for courtside
````

## 7. 2026-09-28 (18:14 UTC) · typed

**Branch:** `keep-video-forever`

````text
* Revoke the token you pasted in chat, if you haven't yet. GitHub Desktop doesn't need it: https://github.com/settings/personal-access-tokens DONE
* Merge the branch into `main` when you're happy with it. The usual way is a pull request on GitHub, which gives you a page to review everything first. I can open one with a summary of what's in it, but I'd need you to do the GitHub side in GitHub Desktop (Branch → Create Pull Request). DONE
* Answer the open question about whether "Keep the full game video" means 7 days or forever. It's in docs/status/open-questions.md. FOREVER
````

## 8. 2026-09-28 (18:18 UTC) · typed

**Branch:** none

````text
let us get claude connected to terminal and git, so I don't have to keep going to multiple places
````

## 9. 2026-09-28 (18:19 UTC) · typed

**Branch:** none

````text
keep using github desktop
````

## 10. 2026-09-28 (19:56 UTC) · typed

**Branch:** none

````text
create the folder, I will get the videos
````

## 11. 2026-09-30 (00:03 UTC) · pasted

**Branch:** none (a summary question)

````text
Summarize this repo for me in 12 lines or fewer, no file dumps:
- Languages, framework + version, package manager
- Database/ORM, auth provider, other key services (payments, email, AI APIs)
- Test tools and existing package.json scripts (typecheck, lint, test, e2e)
- Deploy setup (vercel.json? other?)
- Does CLAUDE.md exist? What's in .claude/ (agents, skills, hooks, settings)?
- Current branch, and whether you commit straight to main or use branches
- Run the typecheck/lint/test commands that exist and report pass/fail counts only
````

## 12. 2026-09-30 (18:59 UTC) · typed

**Branch:** `testing/full-length-sim-run` (made after you added the video)

````text
Want me to create the Courtside Test Videos folder? And do you already have game footage, or do you still need to get some? create it
````

## 13. 2026-10-01 (00:07 UTC) · typed

**Branch:** `feature/slow-motion`

````text
Read docs/feature-slow-motion.md. Build it. The Clip schema change needs my approval first — show me the migration plan before applying it.
````

## 14. 2026-10-01 (19:52 UTC) · typed

**Branch:** `feature/marking-any-orientation`

````text
keep the old branches  for now.

Portrait videos appear tiny in the landscape-locked marking screen. Options: (a) lock marking to the video's own orientation, (b) allow both orientations when marking, (c) leave as is — most game footage is landscape. ANSWER IS B
````

## 15. 2026-10-06 (19:35 UTC) · typed

**Branch:** `docs/open-question-4`

````text
<!-- reply 1 -->
> (a) Leave it, since clips that short are rare.

a
````

## 16. 2026-10-06 (19:36 UTC) · typed

**Branch:** none

````text
Done.

And kep duplicates
````

## 17. 2026-10-06 (19:37 UTC) · typed

**Branch:** none

````text
can I see the slow mo clips and can I try to creat them as well
````

## 18. 2026-10-06 (19:45 UTC) · typed

**Branch:** none

````text
DJI_20261004_103627_14_null_video
DJI_20261004_103320_13_null_video

Load these two in the simulator. New folder. let us call it Game - Oct 4 - Amit Test.
````

## 19. 2026-10-06 (19:46 UTC) · typed

**Branch:** none

````text
<!-- reply 1 -->
> (a) Name both games after the folder: "Game - Oct 4 - Amit Test 1" and "… 2". I'd import …103627… and rename the DJI game that's already in the app. Easy, and they sit together in the list.

ok
````

## 20. 2026-10-07 (14:00 UTC) · typed

**Branch:** `chore/bundle-id-awave`

````text
Two things on my side before either option:

* The app's ID needs changing. It's currently `com.example.courtside`, a placeholder Apple won't accept for signing. I'd change it to something unique, like `com.amitmisar.courtside`. It's a one-line change on a branch; just say yes or give me the name you want. NAME: AWAVE
* Recording (step 6) is still locked. Your spec says not to start it until you confirm you have a device. Is this a real iPhone you have now? If so, confirm it and I'll start step 6 after the first install. Everything you can test today (import, marking, clips, slow mo) works on the phone as soon as it's installed. Testing on the phone also answers the H.264 fallback question. I HAVE AN IPHONE, MY SON'S.
````

## 21. 2026-10-07 (16:47 UTC) · typed

**Branch:** `feature/step-6-recording`

````text
<!-- reply 1 -->
> One option for while you're out: I could start building step 6 (recording) now, so it's ready to install tonight with everything else. I can build it and run its tests here, but the camera parts can only really be checked on the phone. Want me to start on it, or wait until the current app is on the phone?

Start
````

## 22. 2026-10-08 (20:19 UTC) · typed

**Branch:** none

````text
I think I should create a test app. And get it on the phone.
````

## 23. 2026-10-30 (18:07 UTC) · typed

**Branch:** none

````text
<!-- reply 1 -->
> Do you want me to load the new Oct 7 and Oct 14 videos into the Simulator too, so we can check them on the Mac first?

Yes
````

## 24. 2026-10-30 (18:11 UTC) · typed

**Branch:** `fix/playback-failure-message` (made after your "yes, make the fix")

````text
I added the .42 second video, it is not playing in the simulator
````

## 25. 2026-10-30 (19:03 UTC) · pasted

**Branch:** none directly (`feature/slowmo-fullscreen-preview` came from your typed follow-up of 2026-10-30 19:29, below)

````text
Read CLAUDE.md and docs/feature-slow-motion.md.

PROBLEM
In Views/SlowMoSheet.swift, the preview is an inline PlayerSurface pinned to a
16/9 aspect ratio inside a ScrollView, sitting above the controls. On a phone
it is small, and a portrait clip is letterboxed into a thin strip. I want to
actually watch the preview before deciding whether to save it.

WHAT I WANT
Tapping Preview plays the composition full screen, edge to edge, over the
whole display — not inline in the sheet.

Behaviour:
- Full screen respects the video's own aspect ratio and fills as much of the
  screen as it can without cropping. Portrait clips fill a portrait screen;
  landscape clips fill a landscape screen. Follow the approach already taken
  in decision 0008 for the marking screen rather than inventing a second one.
- Playback loops, so I can watch the slow part a few times.
- Minimal controls: a close affordance, and tap-to-pause/resume. Nothing else.
- Closing returns to the editor with all settings intact — speed, segment
  position, everything exactly as I left it.
- The inline area in the sheet stays, but becomes a still poster frame with a
  clear "Preview" affordance, rather than a tiny player. It should not be
  pinned to 16/9 — use the clip's real aspect ratio.

CONSTRAINTS
- Reuse SlowMoSession's existing player and composition. Do not build a second
  composition or a second AVPlayer — the session already owns that, and
  duplicating it will leak.
- Respect the existing teardown path: onDisappear calls session.tearDown().
  Full screen must not leave a player alive behind it.
- Preview must stay unavailable while session.isRendering is true, as now.
- Views stay dumb per CLAUDE.md. Player wrappers belong in Playback/.

BEFORE YOU CODE
Tell me your plan, and specifically how you intend to present full screen —
fullScreenCover, a custom overlay, or something else — and why. Flag anything
in the spec this contradicts; it changes the Preview behaviour described in
docs/feature-slow-motion.md, so this needs a decision record in docs/decisions/.

VERIFY IN THE SIMULATOR
Use files from ~/Documents/Courtside Test Videos/Test Clips Oct 30:
- DJI_20261004_103320_13_null_video.mp4 — natively portrait 1080x1920.
  Confirm it fills a portrait screen rather than letterboxing.
- 20261004_130544.mp4 — 4K landscape. Confirm it fills a landscape screen.
- DJI_20261007_173820_19_null_video.mp4 — 6.4s. Confirm a very short clip
  previews and loops sensibly.
Then: open preview, close, change the speed, open preview again — confirm
settings survive and memory does not climb across repeated opens.

Work on a branch. Update docs/status/progress.md and
docs/testing/simulator-verification.md when done.
````

## 26. 2026-10-30 (19:29 UTC) · typed

**Branch:** `feature/slowmo-fullscreen-preview`

````text
Go ahead, but auto-rotate the preview to match the video’s orientation rather than waiting for the phone to be turned. Record it in 0012 as a deliberate departure from 0008, with the reasoning: marking is a long session where the parent sets the phone down, preview is a short glance.
````

## 27. 2026-10-30 (19:52 UTC) · typed

**Branch:** `fix/clip-count-wording`

````text
<!-- reply 1 -->
> Small bug: I spotted “1 clips ready” on the clip-making screen; it should say “1 clip ready”. It’s a one-line fix if you want it.

Fix it
````

## 28. 2026-10-30 (20:02 UTC) · pasted

**Branch:** `feature/game-library`

````text
Feature: Game library.

Goal: Each video is a Game with metadata, and clips are listed under their game.

Requirements:
- Add or extend a Game model: opponent name (text), date (default today, or the imported video's creation date), our score and their score (both optional integers), an optional notes field, and the source video reference.
- Each Clip belongs to one Game. Migrate existing clips into an auto-created "Untitled game" per source video so no data is lost.
- Home screen: list of games, newest first. Each row shows opponent (or "Untitled game"), date, score if set, and clip count. Swipe to delete a game (with confirmation that its clips will also be deleted).
- Game detail screen: edit the metadata, see the clips in time order, and tap a clip to play it.
- Metadata entry must be fast. Opponent and score can be filled in after the game. Never block recording or importing on metadata.
- Empty state: a clear message and a button to record or import a game.

Acceptance:
- Importing a video creates a game; recording a game creates a game.
- Editing metadata persists after relaunch.
- Deleting a game removes its clips and any files only it owned.
- Existing v1 data migrates without loss.
````

## 29. 2026-10-30 (20:21 UTC) · pasted

**Branch:** `feature/undo-and-clip-delete`

````text
Feature: Undo mis-taps and delete clips.

Goal: A wrong tap should be cheap to fix, both while marking and afterward.

Requirements:
- After each tap, show an unobtrusive Undo control (for example, a small toast for about 5 seconds) that removes the most recent mark. It must never block further taps or add noticeable latency. Keep the haptic.
- Undo is repeatable (a stack of recent taps), not one-shot.
- Undo removes the mark by its stored timestamp or identifier, not by list position.
- In the clip list, support delete by swipe and by multi-select, with confirmation when deleting more than one. Deleted clips have their exported files removed via StorageManager. No orphaned files.
- Do not branch behavior on Game.source.

Acceptance:
- Tap 5 times, undo 3 times: 2 marks remain with the correct timestamps.
- Behavior is identical for imported video and in-app recordings.
- After deleting clips, the files are gone from disk.
````

## 30. 2026-10-30 (20:38 UTC) · pasted

**Branch:** none (commits on `feature/undo-and-clip-delete`)

````text
Make two separate commits on this branch, in this order:
1. Commit only CLAUDE.md, with the message "Add feature rules to CLAUDE.md". Don't include any other file.
2. Commit the remaining feature work (undo and clip delete, tests, docs) with a clear message.

Don't push and don't touch any other branch. When done, show me `git log --oneline -4` and `git status`.
````

## 31. 2026-10-30 (20:45 UTC) · typed

**Branch:** none

````text
Check out main (it should be at bbc9992). Run the full test suite and confirm all tests pass with zero warnings. Don't change anything.
````

## 32. 2026-10-30 (20:51 UTC) · typed

**Branch:** none

````text
Check out feature/undo-and-clip-delete and run `git merge origin/main`. Resolve any conflicts in docs/decisions/README.md, docs/status/progress.md, and docs/testing/simulator-verification.md by keeping BOTH sides' entries in date order (decisions 0012, 0013, 0014 should all be present, in that order). Don't change any code. Run the full test suite from a clean build and confirm all tests pass with zero warnings. Commit the merge, don't push. Show me `git status`, `git log --oneline -5`, and the conflicted files with how each was resolved.
````

## 33. 2026-10-30 (20:55 UTC) · pasted

**Branch:** `feature/clip-trim`

````text
Feature: Trim a clip after it is created.

Goal: The default window (10s before, 3s after) will not fit every play. Let the parent adjust any clip.

Requirements:
- Clip detail screen: video player with start and end handles over the surrounding source video. Allow extending up to 30 seconds before and 15 seconds after the original mark, clamped to the source video's bounds. Show current duration. Minimum clip length 2 seconds.
- Store the clip as the mark time plus adjusted start and end offsets. On save, re-extract the clip file from the source video through ClipExtractor (serial, with progress). Do not add a second export path.
- Scrubbing the preview must not trigger exports. Player wrappers belong in Playback/.
- "Reset to default window" restores 10s/3s.
- If the source video is no longer available (see feature 5A), disable trimming and explain why.
- Use the same export preset ClipExtractor already uses. Never passthrough.

Acceptance:
- Trim, save, relaunch: the clip keeps the new range.
- Extending past either end of the source clamps cleanly.
- Old clip file is replaced, not left behind.
````

## 34. 2026-10-30 (22:05 UTC) · typed

**Branch:** none

````text
Small fix on this branch: when a clip is deleted (swipe or multi-select), also delete its mark, so the game's mark count matches its clips. Add a test, update docs/status/progress.md, run the full tests from a clean build, commit separately from the trim commit, and don't push. End with a SHIP STATUS block.
````

## 35. 2026-10-30 (22:11 UTC) · typed

**Branch:** none

````text
On feature/clip-trim, run `git branch --unset-upstream`, then `git push -u origin feature/clip-trim` so the branch is created on GitHub under its own name. Don't touch main. If the push fails (for example, no credentials), only unset the upstream and tell me. Then show `git branch -vv`.
````

## 36. 2026-10-30 (22:16 UTC) · typed

**Branch:** none

````text
From main, delete these local branches using `git branch -d` (the safe delete, which refuses if anything isn't merged): feature/game-library, fix/clip-count-wording, feature/slowmo-fullscreen-preview, feature/undo-and-clip-delete, feature/clip-trim. If any refuses, stop and tell me why. Don't delete remote branches. Then show `git branch -vv`.
````

## 37. 2026-10-30 (22:19 UTC) · pasted

**Branch:** `feature/export-vertical`

````text
Feature: Export a clip to the camera roll, in 16:9 or vertical 9:16 for Instagram and TikTok.

Goal: One tap produces a video ready to post.

Requirements:
- On a clip, an Export action with two formats: Original (16:9) and Vertical (9:16, 1080x1920).
- Vertical layout: the video scaled to fit the width and centered over a blurred, scaled copy of itself (no black bars), built with AVMutableVideoComposition. The export runs through ClipExtractor (extend it or a composition builder it calls), serially, with progress and cancel. If the blurred-background approach is too slow or unreliable on a real device, tell me and propose a center-crop with a horizontal offset slider as an alternative. If the export preset has to change from the current one, stop and write a decision record first.
- Saving to Photos and presenting the share sheet must live in a service layer, not in views. Request add-only Photos permission with a clear usage description. Handle denied permission with a clear message and a link to Settings.
- Structure the export so slow-motion (feature 9) and the watermark/end card (feature 7) can be added as extra steps later without rewriting it.
- Remove temporary export files after saving, via StorageManager.

Acceptance:
- A 13-second clip exports in vertical in a reasonable time on a real device, with audio in sync, and plays correctly in Photos.
- Denied permission shows guidance, not a crash.
- Cancel leaves no partial files.
````

## 38. 2026-10-30 (23:43 UTC) · typed

**Branch:** none

````text
On feature/export-vertical, run `git branch --unset-upstream`, then `git push -u origin feature/export-vertical`. Don't touch main. If the push fails, only unset the upstream and tell me. Show `git branch -vv`.
````

## 39. 2026-10-30 (23:50 UTC) · pasted

**Branch:** `chore/ship-rule`

````text
Create a branch with `git checkout -b chore/ship-rule --no-track origin/main`. Add the section below to CLAUDE.md, and create scripts/repo-health.sh. The script should run `git fetch`, then print: the current branch, `git status -s`, and for every local branch the number of commits not in origin/main and its upstream. Commit both, then run `git push -u origin chore/ship-rule`. Don't touch main. Report using the SHIP STATUS format in the new section.

## Shipping rule (every task)
A task is not done until the work is safe on GitHub.
1. Start every session by running scripts/repo-health.sh. Before new work, tell me about any uncommitted changes, any branch with commits not in origin/main, and any branch whose upstream is origin/main.
2. Start each task from an up-to-date origin/main on a new branch named for the task, created with `git checkout -b <name> --no-track origin/main` so it never inherits origin/main as its upstream. Never commit or push to main.
3. Before finishing: commit everything (code, docs, tests; `git status` must be clean), merge origin/main in, resolve docs conflicts keeping both sides (renumber decisions on collision), and run the full test suite from a clean build with zero warnings.
4. Push the branch to its own name with `git push -u origin <branch>`, and open a pull request if `gh` is available.
5. End every report with a SHIP STATUS block: branch, last commit, working tree clean (yes/no), pushed (yes/no), tests (count and warnings), pull request link, and the one action left for the founder.
````

## 40. 2026-11-02 (15:38 UTC) · pasted

**Branch:** `test/corpus-nov-1`

````text
Task: Build a repeatable real-footage stress test and run it on the Test Videos Game November 1 folder. This is a test harness, not an app feature. Do not change app code. If you find bugs, report them; don't fix them.

Start by running scripts/repo-health.sh. Then create the branch with `git checkout -b test/corpus-nov-1 --no-track origin/main`.

Find the folder with `find ~ -maxdepth 5 -type d -name "Test Videos Game November 1" 2>/dev/null`. It is read-only input. Never modify, move, or delete the source videos. Never copy videos, clips, thumbnails, or frames into the repo (they show children). Check .gitignore and make sure nothing like that can be committed. Only metadata and text results go in docs.

Step 1: Inventory (no code yet)
- List every file with size, duration, resolution, codec, rotation, and audio. Measure the REAL frame rate as frame count / duration, not r_frame_rate or nominalFrameRate (see docs/testing/corpus-oct-30.md for why). Flag variable frame rate, split recordings, and portrait versus landscape.
- Check free disk space. If it is under 3x the largest file, stop and ask me.
- Write this to docs/testing/corpus-nov-1.md, in the same style as corpus-oct-30.md.

Step 2: Harness
- Add a test file CourtsideTests/CorpusStressTests.swift that is skipped unless the environment variable COURTSIDE_CORPUS_DIR is set, so the normal test run stays fast and the build keeps zero warnings.
- For each video, one at a time:
  a. Import it through the real VideoImporter and StorageManager path (copy, never reference), and check the progress and the final duration.
  b. Create marks through the same code the tap uses (MarkingSession), not by inserting models directly. Use a fixed random seed so runs are repeatable. Create at least 40 marks per game, spread across the whole video, and deliberately include: marks within the first 10 s and last 3 s (window clamping), marks less than 13 s apart (overlapping windows), and two marks within 1 s of each other.
  c. Process all clips serially through ClipExtractor. For each clip check: the file exists, duration matches the clamped window, video and audio tracks both present, resolution and orientation correct, thumbnail exists.
  d. Take 3 clips per game and run: a trim (extend both ends), a vertical 9:16 export, and a delete. Check the files are gone after deletion and no orphans remain in the app container.
  e. Exercise undo: make 5 marks, undo 3, and confirm the correct 2 remain.
  f. Record timings per step (import, per-clip extract, trim, vertical export), peak memory, and disk use. Report any clip over 60 s to produce.
- Where the real frame rate is 60 or higher, also create a slow-motion version for one clip and confirm the speed options offered match the real frame rate. Where it is 30, confirm slow-mo is not offered at 0.25x.
- Clean up everything the test created in the app container when it finishes, whether it passes or fails.

Step 3: Run and report
- Run it on the Simulator with the folder passed as TEST_RUNNER_COURTSIDE_CORPUS_DIR. If macOS blocks access to Documents, tell me exactly what to allow rather than working around it.
- Add the results to docs/testing/corpus-nov-1.md: a table per video, totals, failures with the file name and step, and a separate "bugs found" list ranked by whether they could lose or corrupt footage.
- Also run `xcrun simctl addmedia booted` on all the videos so I can import and clip some by hand in the Simulator. Tell me which ones are now in Photos.

Finish: run the full normal test suite (without the folder variable) from a clean build to confirm all tests still pass with zero warnings. Commit, push the branch to its own name, open a pull request if gh is available, and end with a SHIP STATUS block.
````

## 41. 2026-11-02 (17:05 UTC) · pasted

**Branch:** none (worked on `test/corpus-nov-1`)

````text
Stop the full stress run now. Don't delete the trial results or the committed harness.

Make the marks per video configurable with an environment variable (COURTSIDE_MARKS_PER_VIDEO, default 40). Run all 5 videos again with 6 marks each. Keep the edge cases (a mark in the first 10 s, a mark in the last 3 s, overlapping windows, and two marks within 1 s), so every video still hits each case. Extract all the clips, but do the trim, vertical export, and delete checks on just one clip per video. Keep the undo check.

Don't flag clips as "over 60 s" in the Simulator. Note instead that the Simulator encodes in software.

While it runs, don't switch branches or start other builds in this folder. When it finishes, finish the remaining steps: write the results into docs/testing/corpus-nov-1.md, load the videos into the Simulator's Photos, run the normal test suite from a clean build, commit, push, and end with a SHIP STATUS block. Estimate the new run time before you start and tell me.
````

## 42. 2026-11-02 (20:10 UTC) · pasted

**Branch:** `fix/background-clips-and-slowmo`

````text
Start by running scripts/repo-health.sh. Create the branch with `git checkout -b fix/background-clips-and-slowmo --no-track origin/main`. Follow CLAUDE.md. Don't change anything unrelated.

Fix 1: Clip-making must survive the app going to the background.
- Wrap the serial clip-making work (through ClipExtractor) so that when iOS is about to end the app's background time, the app stops cleanly: cancel the current export, delete only its partial file, and leave every finished clip, every mark, and the source video untouched.
- On the next launch or return to the foreground, automatically resume making the clips that are missing, one at a time, with a visible "Finishing your clips" state. Never remake a clip that already exists, and never create duplicates.
- Add unit tests for the stop-and-resume logic using a simulated background expiry. Then give me a short checklist to test on a real iPhone (start clips, switch apps for a minute, return).

Fix 2: Slow motion should not be switched off by the brief startup gap at the start of phone recordings.
- Measure the real frame rate without the stutter at the start (for example, from the second frame, or from the typical gap between frames), while still refusing 0.25x slow-mo for footage that is truly 30 fps.
- Use the November 1 results in docs/testing/corpus-nov-1.md and the earlier 27.25 fps case as test data. Footage reading 28.9 to 29.6 fps because of the startup gap must be treated as 30 fps. Footage that is genuinely below that must still behave as before.
- Update decision record for open question 4 (or write the next free decision record).

Run the full test suite from a clean build with zero warnings. Update docs/status/progress.md. Commit, merge origin/main in, push the branch to its own name, and end with a SHIP STATUS block.
````

## 43. 2026-11-02 (20:43 UTC) · pasted

**Branch:** `feature/game-labels`

````text
Feature: Game labels (team, tournament, date) and a burned-in label at the open and close of exported clips.

Start by running scripts/repo-health.sh. Then create the branch with `git checkout -b feature/game-labels --no-track origin/main`. Follow CLAUDE.md. Read decision 0016 (export to Photos) and 0013 (game library) first and extend them; don't create a second path.

Part 1: Labels on the game
- Game already has opponent, score, notes, and date. Add two optional text fields: team name and tournament name. Lightweight SwiftData migration; existing games must keep working with both empty.
- A "My team" setting. New games prefill team from it, and it can be changed per game.
- Tournament is free text with suggestions: while typing, offer names already used on other games (most recent first). No separate Tournament model.
- Game list rows: show "Team vs Opponent" as the title when both are set, with tournament and date as the secondary line. Keep today's fallbacks when fields are empty ("vs Opponent", then name, then "Untitled game"). Never block recording or importing on these fields.
- Edit screen: add Team and Tournament next to Opponent, with the date field already there.

Part 2: Burned-in label on exported video
- Label text: line 1 "Team vs Opponent", line 2 "Tournament · Mon D, YYYY". Leave out any part that is empty, and drop a line entirely if both its parts are empty. Do not include the score or any player names. Truncate long names with an ellipsis so the label never exceeds about 70% of the frame width.
- Style: a small semi-transparent dark rounded label in the lower-left, inside the title-safe margin, in both 16:9 and 9:16 exports (for 9:16, keep it clear of where Instagram and TikTok put their own buttons). Fade in and out over 0.3 seconds.
- Timing: the label shows for 2.5 seconds at the open of the clip and 2.5 seconds at the close. Never in the middle. If the clip is shorter than 7 seconds, show it only at the open, for a third of the clip's length. The two windows must never overlap or merge.
- A setting "Label on exported clips": Off or Open and close. Default: Open and close. If the game has no label text, never draw an empty label, whatever the setting.
- Build the label as a step in the existing export pipeline (ExportPlan / ExportComposer, run through ClipExtractor), designed so the later watermark and end-card features can reuse the same overlay mechanism. No new export path.
- Tradeoff to handle: "Original" currently saves without re-encoding (about 1 second). When a label applies, Original must go through the composition path. When the label is Off or empty, keep the fast path. Tell the user in the export sheet which one is happening ("Adding label, takes longer").
- Slow-mo clips and trimmed clips must carry the label too, placed by their final length.

Tests and acceptance
- Unit tests for the label text rules: all fields set, each missing combination, very long names, and date formatting.
- Export tests: sample frames from the exported file. On a 13-second clip, the label region differs from the plain video at t=1 s and t=12 s, and matches it at t=6 s. On a 3-second clip, the label appears only at the open. With the setting Off or the label empty, the fast path is still used.
- Migration test: a game created before this change opens with empty team and tournament.
- Run the full test suite from a clean build with zero warnings. Verify in the Simulator with screenshots of the edit screen, the game list, and one exported frame in each format.
- Write the next free decision record. Update docs/status/progress.md.
- Don't build anything else. List extras at the end instead.

Finish by committing, merging origin/main in, pushing the branch to its own name, and ending with a SHIP STATUS block.
````

## 44. 2026-11-02 (21:42 UTC) · pasted

**Branch:** `feature/label-on-share`

````text
Start by running scripts/repo-health.sh. Create the branch with `git checkout -b feature/label-on-share --no-track origin/main`. Follow CLAUDE.md.

Make Share carry the game label the same way Save to Photos does.
- Today, Share sends the clip file without the label. Change it so that when a label applies (setting is Open and close and the game has label text), Share first renders the labelled version through the existing export pipeline (ExportPlan / ExportComposer, run through ClipExtractor), then presents the share sheet with that file. No new export path.
- When the label is Off or the game has no label text, keep the instant fast path as today.
- Show progress and a Cancel while the labelled file is being made, with the same wording as export ("Adding label, takes longer"). Cancel must leave no partial files.
- Remove the temporary labelled file after the share sheet closes, and clear any leftovers at next launch, as export does.
- Share should use Original format (16:9 or the clip's own shape). Don't add a format choice.
- Tests: Share with a label produces a labelled file; Share with the label Off or empty uses the fast path; Cancel leaves no files.
- Write the next free decision record, update docs/status/progress.md, run the full test suite from a clean build with zero warnings, and don't build anything else. List extras at the end.

Finish by committing, merging origin/main in, pushing the branch to its own name, and ending with a SHIP STATUS block.
````

## 45. 2026-11-02 (23:18 UTC) · typed

**Branch:** `chore/test-simulator`

````text
Start by running scripts/repo-health.sh. Create the branch with `git checkout -b chore/test-simulator --no-track origin/main`. Follow CLAUDE.md.

Automated tests must never use the iPhone 17 Simulator, which I use for manual testing. Create a dedicated Simulator device named "Courtside Tests" (iPhone 17 Pro or the nearest equivalent) if it doesn't exist. Change the test command in CLAUDE.md, scripts, and docs to use it. Make the change in CLAUDE.md as a rule too: "Automated builds and tests use the 'Courtside Tests' Simulator, never 'iPhone 17'." Run the full test suite on it from a clean build with zero warnings. Don't change any app code. Commit, merge origin/main in, push the branch, open a pull request with gh if available, and end with a SHIP STATUS block.
````

## 46. 2026-11-02 (23:36 UTC) · pasted

**Branch:** `feature/faster-label-export`

````text
Start by running scripts/repo-health.sh. Create the branch with `git checkout -b feature/faster-label-export --no-track origin/main`. Follow CLAUDE.md. Don't use the iPhone 17 Simulator, since I'm testing manually on it. Use a separate Simulator device and derived data path.

Problem: exporting a clip with the game label (Save to Photos Original, Vertical, and Share) is very slow, because a label forces a full re-encode and the source clips are often 4K.

Step 1: Measure. On a separate Simulator, time a labelled Original export for one 13-second 4K clip and one 1080p clip, for Save to Photos and Share. Report the numbers and say where the time goes.

Step 2: Implement.
- Labelled exports are capped at 1080p on the long side (use the 1080p HEVC export preset), run through ClipExtractor like every other export, serially. Clips with no label and the fast path stay unchanged, at original quality.
- A setting "Labelled clip quality": "1080p (faster)" is the default, "Full quality" keeps today's behavior. Put it in Settings with the label settings.
- Write the next free decision record explaining why this export preset differs from the rule in CLAUDE.md (clips are never touched; only labelled exports change).
- Cache the labelled copy while the app is running so that sharing or saving the same clip a second time, with the same label and quality, is instant. Invalidate it if the label text, the game, or the quality setting changes, and delete cached copies when the clip or game is deleted and at next launch. No stray files.
- Show elapsed or estimated time in the progress sheet if you can do it accurately; otherwise leave it as is.

Step 3: Verify. Report the before and after timings in the same format, run the full test suite from a clean build with zero warnings, update docs/status/progress.md, and don't build anything else. Commit, merge origin/main in, push the branch to its own name, open a pull request with gh if available, and end with a SHIP STATUS block.
````

## 47. 2026-11-03 (18:46 UTC) · pasted

**Branch:** `feature/multi-part-games`

````text
Feature: Games with more than one video ("parts").

Start by running scripts/repo-health.sh. Create the branch with `git checkout -b feature/multi-part-games --no-track origin/main`. Follow CLAUDE.md, especially: no logic branching on Game.source, copy and never reference picked videos, relative filenames only, StorageManager builds all URLs, ClipExtractor runs all exports, and never delete a complete game video that has no Game record.

The founder tests manually on the "iPhone 17" Simulator. Never use it. Use the dedicated "Courtside Tests" Simulator and a separate derived data path (-derivedDataPath) for all your builds and tests.

Problem: a Game holds exactly one video (videoFilename). Parents often have one game in several files (halves, split recordings, a pause between quarters). Let a game hold several videos, in order, and let the parent add another video to an existing game.

STEP 1: Plan only. No code yet.
Read the Game, Mark, and Clip models, the import flow, playback marking, ClipExtractor, ClipResume (background resume), StorageManager (retention, orphan recovery, deletion), trim, export and share (including the label and the cached labelled copies), and the retention rules in decision 0004. Then write a short plan and stop for my "go". The plan must cover:
- The data model. Suggested: a new GamePart model (video filename, duration, file size, order, recorded date, availability, processed state, and keep/expiry if those belong per part), with Game owning an ordered list of parts. Each Mark and Clip points to its part, and times are relative to that part's video. Say what stays on Game and what moves.
- Migration: every existing game becomes one part ("Part 1") with its existing video, marks, and clips intact. Lightweight migration if possible; if not, explain why and how data is protected. I need to be sure no existing game, mark, clip, or video file is lost.
- How each existing flow changes (and only if it must): import, recording, orphan recovery (an unreferenced video file is still an orphan), marking, clip making, background resume, trim, export, share, the label and its cache, storage numbers, retention and the Keep/Delete prompt, and deleting a game.
- Rules you propose where my brief is silent, such as: what happens to retention and Keep when a part is added to a game that has already been processed or already had its video deleted or expired; whether a clip may cross a part boundary (my answer: no, clamp it to its own part).
- The riskiest points for losing footage, and how the design avoids them.
- An estimate of the number of files touched.
If the plan conflicts with a hard rule in CLAUDE.md, say so. Write the plan to docs/decisions as the next free decision record, marked "proposed", commit it, and wait.

STEP 2: Build after I say "go". Required behavior:
- On a game's page, a button "Add Video" imports another video into that game, through the same import path (copy, progress, cancel, and the free-space check). New games from the Games list import exactly as today and start with one part.
- A game with more than one part shows its parts in order ("Part 1", "Part 2", with duration), and I can open any part to mark it with the existing playback marking screen. Marks, undo, and the 2-second guard work per part.
- Clips are made from the marks of whichever part they belong to. The clip list shows all clips in part order, then time order, and shows the part label only when the game has more than one part.
- A clip never crosses a part boundary. Trim is limited to its own part's video.
- Game duration and storage are the totals across parts. A game with several parts still shows as one row in the Games list.
- Deleting a game removes all its parts' files and clips. Deleting a clip still deletes its mark.
- Background resume and "Finishing your clips" keep working across parts, with one clip per mark and no duplicates.
- Do not build: reordering or deleting individual parts, recording into an existing game, merging games. List them as extras.

Tests and verification:
- Migration test with an old-format store (follow the existing migration test style): one existing game with marks and clips opens as a game with one part and everything intact.
- Unit tests for the model, the clamping rule, clip naming (no duplicates), and deletion (no orphaned files).
- Extend the stress harness (CorpusStressTests) with a multi-part scenario: import two videos from "Test Videos Game November 1" as two parts of one game (choose the two smallest), make 3 marks on each, make all clips, trim one, export one vertical, share one, delete the game, and confirm no stray files. Run it with COURTSIDE_MARKS_PER_VIDEO=3 on those two videos only. Do not run the full corpus.
- Run the normal test suite from a clean build with zero warnings.
- Verify in the Simulator with screenshots of the game page with two parts and the clip list.
- Update docs/status/progress.md and docs/testing/. Don't build anything else.

Finish by committing, merging origin/main in, pushing the branch to its own name, opening a pull request with gh if available, and ending with a SHIP STATUS block.
````

## 48. 2026-11-03 (19:01 UTC) · pasted

**Branch:** none (follow-up on `feature/multi-part-games`)

````text
This is very clear and I agree with this

 


On a game's page, a button "Add Video" imports another video into that game, through the same import path (copy, progress, cancel, and the free-space check). New games from the Games list import exactly as today and start with one part.
- A game with more than one part shows its parts in order ("Part 1", "Part 2", with duration), and I can open any part to mark it with the existing playback marking screen. Marks, undo, and the 2-second guard work per part.
- Clips are made from the marks of whichever part they belong to. The clip list shows all clips in part order, then time order, and shows the part label only when the game has more than one part.
- A clip never crosses a part boundary. Trim is limited to its own part's video.
- Game duration and storage are the totals across parts. A game with several parts still shows as one row in the Games list.
- Deleting a game removes all its parts' files and clips. Deleting a clip still deletes its mark.
- Background resume and "Finishing your clips" keep working across parts, with one clip per mark and no duplicates.


What questions still remain.
````

## 49. 2026-11-03 (19:05 UTC) · typed

**Branch:** none

````text
1. Part order: parts go in the order you add them, so a video added second is Part 2 even if it was filmed earlier, and reordering isn’t built. The other option is to sort parts by when each video was filmed. CONFIRMED
2. Game date: the game keeps Part 1’s date. Adding a part doesn’t change it. CONFIRMED
3. Mark button with several parts: the “Mark More Plays” button gives way to the Parts list, and you tap a part to mark it. A game with one part keeps the button as today. CONFIRMED
4. Same video added twice: allowed, with no warning. Catching it would mean comparing files. CONFIRMED
5. Part name in the clip player: “Part 2” appears in the clip player’s details (multi-part games only). It’s never burned into exported or shared videos; those keep today’s game label. CONFIRMED
6. An Add Video cut off by a crash: that video comes back as its own “Recovered” game, and you can delete it or import it again. Moving it into the right game would need merging games, which is on the extras list. CONFIRMED
7. Database backup: the one-time backup copy stays on the phone until a later decision removes the old video fields. It’s small, since it holds records, not videos. CONFIRMED
````

## 50. 2026-11-03 (21:51 UTC) · pasted

**Branch:** `feature/clip-quality`

````text
Start by running scripts/repo-health.sh. Create the branch with `git checkout -b feature/clip-quality --no-track origin/main`. Follow CLAUDE.md. Use only the "Courtside Tests" Simulator and a separate derived data path.

Problem: making clips and trimming from 4K game videos is very slow (about 160 s per clip on the Simulator), because every clip is re-encoded at full 4K quality.

Step 1: Measure. On the Courtside Tests Simulator, time making one 13-second clip and one trim from a 4K video and from a 1080p video. Report the numbers.

Step 2: Implement.
- A new setting in Settings: "Clip quality": "1080p (faster)" is the default, and "Full quality" keeps today's behavior. It applies to new clips and to trims. Existing clips are not changed or remade.
- For 1080p, cap the long side at 1920 (the clip's shape is kept, so portrait video stays portrait). Never upscale a lower-resolution source. Use the HEVC 1080p export preset, reusing the mechanism from decision 0021 for labelled exports. It stays in ClipExtractor, serial, accurate to the tap, and never passthrough.
- Slow-mo, labelled exports, and export to Photos keep their current behavior. If a labelled export now starts from an already-1080p clip, it should not re-scale needlessly.
- Write the next free decision record explaining why clips now differ from the CLAUDE.md rule. Update CLAUDE.md to point to it, as 0021 does.
- Tests: a 4K source gives a 1080p clip at the right length and shape; a 1080p or smaller source is not upscaled; Full quality matches today's output size class; trim follows the setting; an existing clip is untouched when the setting changes.

Step 3: Verify. Report the before and after timings in the same format. Run the full test suite from a clean build with zero warnings, update docs/status/progress.md, and don't build anything else. List extras (for example, running a trim in the background so the screen isn't blocked) at the end.

Commit, merge origin/main in, push the branch to its own name, open a pull request with gh if available, and end with a SHIP STATUS block.
````

## 51. 2026-11-03 (23:31 UTC) · pasted

**Branch:** `feature/vertical-zoom`

````text
Start by running scripts/repo-health.sh. Create the branch with `git checkout -b feature/vertical-zoom --no-track origin/main`. Follow CLAUDE.md. Use only the "Courtside Tests" Simulator and a separate derived data path.

Feedback from reviewers: Vertical (9:16) exports of landscape clips are too small, because the video sits in a strip over a blurred background. They want it more zoomed in.

Feature: zoom and aim for Vertical export.
- In the export sheet, when Vertical is chosen for a landscape or wider clip, show a still frame from the clip with a 9:16 window over it. I can drag the window left and right (and up and down if the source has room) to aim, and a zoom slider makes the window smaller or larger. Zoom 0% is today's layout (width fits, blurred background above and below). Zoom 100% fills the whole 1080x1920 frame, cropping the sides. Default zoom 60%, centered. Remember the last zoom used and use it as the next default. Portrait clips are unaffected.
- Quality limit: compute how far the crop can go before it upscales the source more than about 1.5x, and limit the slider to that. For a 4K source that should allow close to full fill; for a 1080p source it should stop well short. Show a short note when the slider is at its limit ("Zoom limited by video quality").
- Build it as a step in the existing export pipeline (ExportPlan / ExportComposer through ClipExtractor, serial, never passthrough). It must work with slow-mo clips, trimmed clips, Save to Photos, and Share (Share always uses Original, so Share doesn't change).
- The game label: when the zoomed video fills the frame, there's no blurred area for the label. Place it over the video in the lower-left safe area, on its dark rounded box, above where Instagram and TikTok put their buttons. At zoom 0% keep today's placement.
- Keep the result 1080x1920 and keep export cost about the same as today.
- Cached labelled copies must be keyed by zoom and aim, so a different zoom makes a new copy.

Tests and verification: unit tests for the crop-window math (limits, centering, the upscale cap, portrait sources), and export tests that sample frames at zoom 0%, 60%, and 100% from a 4K and a 1080p source, checking the output is 1080x1920, the crop window shows the right region, and the label stays inside the safe area. Run the full test suite from a clean build with zero warnings. Verify in the Simulator with screenshots of the sheet at three zoom levels and one exported frame at each. Write the next free decision record and update docs/status/progress.md. Don't build anything else. List extras at the end (for example, following the player automatically).

Commit, merge origin/main in, push the branch to its own name, open a pull request with gh if available, and end with a SHIP STATUS block.
````

## 52. 2026-11-04 (16:30 UTC) · typed

**Branch:** none

````text
clear the test videos from the Courtside Tests Photos
````

## 53. 2026-11-05 (22:16 UTC) · pasted

**Branch:** `feature/bigger-video`

````text
Feature: bigger video on the Clip and Trim screens.

Read CLAUDE.md and the shipping rule first. Run scripts/repo-health.sh, then
`git checkout -b feature/bigger-video --no-track origin/main`. Never commit or push to main.

Problem: on the Clip detail screen and the Trim screen, the video uses only about
40% of the screen height. The rest is white space. Parents want to see the play,
so the video should dominate.

Goal: the video area takes about 80% of the available height (the space between
the nav bar and the bottom safe area) on both screens.

Clip detail screen:
- The player fills the full width and most of the height, aspect-fit, never
  cropped, and keeps the rounded corners.
- The info line ("Part 4 · 3:32 – 3:45 · 13 sec") stays directly under the video.
- The controls (Trim, Slow Mo, Save to Photos, Share, Delete) must still fit
  without scrolling on a standard iPhone, with every control still reachable.
  Make them more compact to do this: for example Trim and Slow Mo as one row of
  two buttons, Save to Photos as the primary button, and Share and Delete as a
  row. Keep the current colors, icons and labels.
- Hit targets stay at least 44 pt.

Trim screen:
- The video takes about 80% of the height. The filmstrip with the handles, the
  time labels, "10.0 s before the tap · 3.0 s after the tap" and "Reset to
  Default" stay below it. Tighten their spacing and keep the handles easy to grab.
- Cancel and Save stay where they are.

Both screens:
- Works for portrait and landscape source videos, and on a small phone
  (iPhone SE size) and a large one. On the small phone, shrink the video before
  letting any control fall off-screen. If it still doesn't fit, scroll as a last resort.
- Respect safe areas and Dynamic Type.
- Layout only. No change to player wrappers' logic, export, trim math or storage.
  Views render state only. Player wrappers stay in Playback/.
- Do only this feature. List extras at the end instead of building them.

Verify in the Simulator (use the "Courtside Tests" device for automated runs,
leave "iPhone 17" for me):
- Screenshots of both screens on iPhone 17 Pro and on a small-screen device, for
  a portrait clip and a landscape clip.
- Confirm the video takes about 80% of the available height on each.

Also report one thing without changing it: are the clips I tested showing the
court sideways because of how the source video was recorded, or because of how
the app handles orientation? Check the video's preferredTransform / orientation
metadata.

Add a decision record only if you deviate from the spec. Update
docs/status/progress.md and docs/testing/ if the verification changes.
Ship per the shipping rule: merge origin/main in, full suite from a clean build
with zero warnings, push to the branch's own name, open the PR, and end with a
SHIP STATUS block.

End the report with: what changed, what to test on a real device, known limits,
possible extras (not built).
````

## 54. 2026-11-11 (17:15 UTC) · pasted

**Branch:** `feature/ultra-wide-lens`

````text
Feature: ultra-wide recording lens.

Read CLAUDE.md, the shipping rule, and the capture section of the spec. Run
scripts/repo-health.sh, then `git checkout -b feature/ultra-wide-lens --no-track origin/main`.
Never commit or push to main.

Problem: the app records only with the main 1x camera (.builtInWideAngleCamera,
zoom 1.0). On a tripod it captures about half a basketball court. Parents need the
whole court. The iPhone's 0.5x ultra-wide lens (.builtInUltraWideCamera) shows
about twice the horizontal field of view.

Change (CaptureSessionController only; it stays the only thing that touches
AVCaptureSession):
- Support both lenses: ultra-wide (0.5x) and main (1x).
- Default to ultra-wide on phones that have it, main otherwise.
- Add a simple lens choice on the record screen (0.5x / 1x), changeable only
  before recording starts and locked while recording. Remember the last choice
  across launches (UserDefaults is fine; no SwiftData schema change).
- Keep the existing settings: 1080p, 60 fps if the chosen lens/format supports it
  (otherwise the best available fps, and say so in the report), HEVC, audio on,
  stabilization off, focus and exposure locked after settling, idle timer disabled,
  interruption handling, no max duration. Leave geometric distortion correction at
  the system default.
- Views render state and send intents only. No AVFoundation in views.
- No logic branches on Game.source. No data model changes.
- Add a decision record (this departs from the spec's "wide camera at zoom 1.0").
- Do only this feature. List extras instead of building them.

Report also, without changing it: how the wider view affects the vertical-zoom
feature (decision 0024) on 1080p clips, since the player will be smaller in the
frame and the 77% upscale cap may matter more.

Simulator has no camera, so tests cover lens selection logic, fallback when a lens
is missing, and that the choice is remembered. Update docs/status/progress.md and
docs/testing/device-acceptance.md with a lens check.

Ship per the shipping rule (clean build, zero warnings, push to the branch's own
name, PR link, SHIP STATUS block). End with: what changed, what to test on a real
device, known limits, possible extras (not built).
````

## 55. 2026-11-11 (22:22 UTC) · pasted

**Branch:** `spike/tap-to-follow`

````text
Experiment: tap-to-follow tracking on one clip. This is a feasibility test, not a
product feature. The founder explicitly approves this experiment despite
computer vision being a listed non-goal. Nothing ships in the normal app UI.

Read CLAUDE.md and the shipping rule. Run scripts/repo-health.sh, then
`git checkout -b spike/tap-to-follow --no-track origin/main`. Never commit or
push to main.

Build a debug-only screen (#if DEBUG, reachable from a debug menu, not visible in
a release build):
- Pick any existing clip, show its first frame, and let me tap my player.
- Track that player through the clip using Apple's Vision framework only
  (e.g. VNTrackObjectRequest, with person detection to snap my tap to a body box).
  No third-party dependencies, no network.
- Play the clip back with the tracked box drawn on it.
- Two buttons: "Stayed on my player" / "Lost or switched". Log each result with
  the clip id, processing time, and a failure note, to a local debug log file.
- Optional: preview the vertical 9:16 crop that follows the box, with smoothing.
  Do not touch ClipExtractor or any export path.

Do not change models, storage or the shipped UI. Do only this. List extras at the end.

Deliver docs/spikes/tap-to-follow.md with: how it works, processing time per clip
on the simulator and, if the phone is connected, on the iPhone, the failure
patterns, and a go/no-go with a size estimate for building the real feature.

I will test about 20 real clips (mix of open court and crowded paint). Success
means the box stays on the right player for the whole clip on at least 70% of clips
without correction.

Ship per the shipping rule. End with: what changed, what to test on a real device,
known limits, possible extras (not built).
````

## 56. 2026-11-12 (04:39 UTC) · pasted

**Branch:** `feature/aim-keyframes`

````text
Feature: Aim keyframes. In a vertical (9:16) export, let me point the window at
up to 5 moments in the clip, and the export glides between them.

Read CLAUDE.md, the shipping rule, and decisions 0021, 0023 and 0024 (vertical
zoom and aim) first. Run scripts/repo-health.sh, then
`git checkout -b feature/aim-keyframes --no-track origin/main`. Never commit or
push to main. For the decision record number, use the next free one counting ALL
pushed branches (spike/tap-to-follow already uses 0027).

Background: a computer-vision tracker was tested and failed (docs/spikes/tap-to-follow.md
on the spike branch). Do not add any computer vision. This is a manual feature.

Today a vertical export has one static aim and zoom. Change:
- Replace the single aim with an ordered list of aim points (clip time, horizontal
  aim, and vertical aim if 0024 has it). A clip with one point must export exactly
  as it does today. Existing clips and exports must be unaffected.
- Zoom stays one static value per export (zoom keyframes are an extra, not now).
- UI in the vertical export screen: a scrub bar and the preview. Drag the 9:16 window
  over the video; "Add point" saves the aim at the current time; points show as marks
  on the timeline; tap a point to move or delete it. Start simple: new clips start with
  one point, and adding a second one is obvious. Largest-text and small-screen layouts
  must keep working (see 0025 layout rules).
- Motion: smooth glide between points (ease-in/out), hold before the first and after
  the last, and a maximum pan speed so it never whips. If true easing is hard with the
  composition API, linear ramps are acceptable; tell me which and why.
- Preview and export must use the same math and look the same.
- Export extends ClipExtractor or the composition builder it calls. No second export
  path. It must work together with slow-mo, labels, the end card if present, the
  1.5x upscale cap, and the clip quality presets.
- Trim interplay: if a clip is trimmed after points are set, clamp or re-map points
  into the new range, and tell me what you chose.
- Storage: store the points per clip in the existing model (lightweight migration,
  nil means static as today). Design the data so an automatic tracker could fill it
  in later, but do not build one. Deleting the clip removes it. Never store absolute
  file URLs.
- No logic branches on Game.source. Views render state and send intents only; no
  AVFoundation logic in views.

Tests: interpolation math (single point equals static, ease, speed cap, clamping,
holds), migration, trim re-mapping, and a real export test with 3 points checking
duration, dimensions, and that the crop moves in the expected direction. Report
export time versus a static export for the same clip.

Do only this feature. List extras at the end instead of building them.

Ship per the shipping rule: merge origin/main in, full suite from a clean build with
zero warnings, push to the branch's own name, PR link, SHIP STATUS block. Update
docs/status/progress.md and docs/testing/. End with: what changed, what to test on a
real device, known limits, possible extras (not built).
````

## 57. 2026-11-12 (15:28 UTC) · pasted

**Branch:** `feature/find-moments`

````text
Feature: Find the moments. Suggest highlight candidates from a game video's audio.

Read CLAUDE.md, the spec and the shipping rule. Run scripts/repo-health.sh, then
`git checkout -b feature/find-moments --no-track origin/main`. Never commit or
push to main.

Approval: the founder approves using Apple's built-in on-device sound
classification (SoundAnalysis) for this feature, despite the Phase 1 "no AI"
wording. It runs entirely on the device, with no network, no third-party
dependencies, and no audio stored. Record this in a decision record.

Problem: many parents get game video after the fact and never tapped marks live,
or they missed moments while tapping. They face 60-90 minutes of footage with
nothing marked. Crowd noise is a strong signal: after a made basket or a big
play, the crowd cheers.

Requirements:
- New analysis component in Processing/ (e.g. MomentFinder). It is analysis only,
  never an export, so ClipExtractor stays the only thing that runs exports. It gets
  the video URL from StorageManager and never builds URLs itself.
- Read the audio track only (AVAssetReader), not decoded video frames.
- Detection: use SoundAnalysis (SNClassifySoundRequest, built-in classifier) for
  cheering/applause/crowd/whistle-type classes, combined with a loudness
  (RMS) energy signal as a fallback and tie-breaker. FIRST inspect which labels
  the built-in classifier actually offers and tell me, rather than assuming.
- Peak picking: adaptive to each video's own noise floor (gyms are loud and
  echoey), a minimum spacing of about 20 seconds between suggestions, and skip any
  moment within the default clip window (13 s) of an existing mark. Cap the
  count at a sensible number per hour so the list stays reviewable.
- Run serially and in the background-safe way the clip pipeline already does:
  cancellable, resumable, never blocks the UI, no battery-hungry busy loop.
- Persist results (SwiftData model, e.g. SuggestedMoment: part, time, score,
  status pending/accepted/dismissed). Lightweight migration required; existing data
  must survive. Deleting a game or part removes its suggestions.
- UI: a "Find moments" action on a game part. A review screen lists suggestions
  with a time, a short preview using the existing player wrappers in Playback/, and
  Accept / Dismiss. Accept creates an ordinary Mark at that time, so the normal
  clip pipeline, trim, slow-mo and exports handle it with no second path. The
  default 10 s before / 3 s after window fits well because the cheer comes after
  the play. Suggestions never become clips automatically.
- Works the same for recorded and imported video. No logic branches on Game.source.
- Views render state and send intents only. No AVFoundation or file-system logic in
  views.

Tests (unit): the peak-picking logic with synthetic energy arrays (spacing, skipping
existing marks, adaptive threshold), the migration, accept/dismiss behavior.
Real-footage test only when COURTSIDE_CORPUS_DIR is set: for each corpus video, report analysis
time per minute of video and the list of suggested timestamps, so I can compare
them against my own marks.

Do only this feature. List extras at the end instead of building them.

Report also: which sound classes were available and used, analysis speed (Simulator
and, if I connect the phone, the iPhone), and how noisy the suggestion list looks
on the corpus.

Ship per the shipping rule: merge origin/main in, full suite from a clean build with
zero warnings, push to the branch's own name, PR link, SHIP STATUS block. Update
docs/status/progress.md and docs/testing/. End with: what changed, what to test on a
real device, known limits, possible extras (not built).
````

## 58. 2026-11-12 (17:38 UTC) · pasted

**Branch:** `docs/tap-to-follow-findings`

````text
Docs-only: bring the tap-to-follow findings onto main without the debug code.

Run scripts/repo-health.sh, then `git checkout -b docs/tap-to-follow-findings --no-track origin/main`.
Never commit or push to main. From spike/tap-to-follow take ONLY: decision 0027,
its line in docs/decisions/README.md, and docs/spikes/tap-to-follow.md. Add a
short progress.md note: tracking spike failed (0 of 6 clips), debug screen stays
on branch spike/tap-to-follow and is not merged, next step is manual aim keyframes.
In decision 0027 add one line saying the code remains unmerged on that branch.
No source code changes. Ship per the shipping rule and give me the PR link.
````

## 59. 2026-11-12 (18:14 UTC) · pasted

**Branch:** none (asked for approval first; `feature/player-tag` came from the next prompt)

````text
Prerequisite: CLAUDE.md non-goals allow lightweight player tags (not a full roster
feature). If it doesn't, stop and tell me.

Feature: Player tag on clips.

Read CLAUDE.md, the shipping rule, and decision 0025 (Clip screen layout) first.
Run scripts/repo-health.sh, then
`git checkout -b feature/player-tag --no-track origin/main`. Never commit or push
to main. For the decision record number, use the next free one counting ALL
pushed branches.

Goal: a parent can mark who is in a clip, and filter to their own kid. Manual only;
no AI, no computer vision, no face recognition.

Requirements:
- A Player model: name, optional jersey number, a color. Players are global, not per
  game. Names and numbers stay on the device only; nothing about them is uploaded or
  added to exported video in this feature.
- A clip has an optional tag to one Player. Existing clips are untagged. Lightweight
  SwiftData migration; existing data must survive. Clips in multi-part games work the
  same way.
- Clip detail: a "Tag player" control with an inline "Add player". It must NOT shrink
  the video on the Clip screen (decision 0025); put it in the existing compact area
  (for example a chip next to the info line) and check small phones and the largest
  text size.
- Quick tagging: first inspect whether the game's clip list already has a selection
  mode. If it does, add "Tag player" there for several clips at once. If it doesn't,
  tell me and add only the clip-detail control; do not build a new selection mode.
- Settings: "My player". In a game's clip list, filter chips: All / My player /
  Untagged / each player. The filter choice is remembered.
- Show the tag as a small chip on clip rows (name, or jersey number, plus color).
- Tagging happens afterward only, never during marking or recording.
- Deleting a player makes their clips untagged and never deletes a clip or any file.
  Deleting a clip, game or part leaves players alone.
- Keep it minimal: no team, roster, season or stats concepts.
- Views render state and send intents only. No logic branches on Game.source.

Tests: migration over existing clips, tagging and untagging, filter logic (All, My
player, Untagged, a specific player), deleting a player keeps the clips and files,
and the filter and "My player" persist across relaunch.

Verify in the Simulator on "Courtside Tests" (and SE for the Clip screen layout);
leave "iPhone 17" for my manual testing. Include screenshots.

Do only this feature. List extras at the end instead of building them (for example:
player name as a lower-third on reels, tag on export labels).

Ship per the shipping rule: merge origin/main in, full suite from a clean build with
zero warnings, push to the branch's own name, PR link, SHIP STATUS block. Update
docs/status/progress.md and docs/testing/. End with: what changed, what to test on a
real device, known limits, possible extras (not built).
````

## 60. 2026-11-12 (18:38 UTC) · pasted

**Branch:** `feature/player-tag`

````text
Approved. Lightweight player tags are an approved exception to the roster non-goal,
and so is the highlight reel (the next planned feature). Please proceed with the
player-tag feature as specified, with these additions:

1. In the same feature branch, as its own first commit, update CLAUDE.md's non-goals
   line so it no longer lists reels, and add: "Lightweight player tags (name, number,
   color on clips) and highlight reels are allowed. Rosters, teams, seasons, stats,
   computer vision and cloud/accounts remain out of scope, except where a numbered
   decision record grants a specific exception (see 0027 and 0029)."
2. Add a note to the spec's Phase 1 non-goals pointing at the decision record, instead of rewriting the spec.
3. Record this approval in the feature's decision record, including that it covers
   tags and reels only.

Then continue with the original requirements. Branch from origin/main with --no-track,
never push to main, and ship per the shipping rule.
````

## 61. 2026-11-18 (01:10 UTC) · typed

**Branch:** `feature/moments-review-layout`

````text
This UI, we need to make the video larger.

The moments can fade away after accepted/dismissed
````

## 62. 2026-11-18 (06:12 UTC) · pasted

**Branch:** `feature/clearer-export-screens`

````text
Feature: clearer Slow Mo and Vertical screens. Copy and layout only. No logic changes.

Read CLAUDE.md, the shipping rule, and decisions 0025, 0028 and 0031. Run
scripts/repo-health.sh, then
`git checkout -b feature/clearer-export-screens --no-track origin/main`. Never commit
or push to main. Only add a decision record if you deviate from a spec or an earlier
decision; if you do, use the next free number counting ALL pushed branches.

Problem: the founder found two screens confusing.

SlowMoSheet:
1. There are two "Preview" controls that do the same thing (the label on the video and
   the button at the bottom). Keep one. Keep the video tappable, with only a small
   play icon on it, and keep the bottom Preview button.
2. "Save" sounds like it saves to Photos, but it only saves the slow-mo version with the
   clip. Rename it "Save Slow Mo" and add a short line near it: "Saved with this clip.
   Use Save to Photos on the clip screen to put it in your camera roll."
3. After a successful save, show the clip screen with the Slow Mo version selected and
   a short confirmation: "Slow mo saved with this clip. Tap Save to Photos to add it to your camera roll."
4. Replace the summary line ("8.0-11.5 s of the clip plays at 0.5x . whole video plays
   as 16 s . about 24 MB") with plain words, for example "Slow part: 3.5 s. Final
   video: 16 s. About 24 MB." Add a one-line hint under the handles: "Drag the circles
   to choose what slows down. The yellow line is your tap." Label the yellow marker "your tap".

ExportSheet (Vertical framing step):
1. Title it "Vertical Video" while framing. Keep "Save to Photos" for the saving states.
2. Dim the part of the picture that will be cut off and outline the kept window, with a
   caption: "Only the bright part is kept."
3. Replace the helper text with two clear steps: "1. Drag the frame to aim it. 2. To follow
   a moving play, scrub ahead, tap Add Aim Point, and drag again."
4. Rename "Add Point" to "Add Aim Point" and "Delete Point" to "Delete Aim Point".
5. Reword "Zoom limited by video quality" to say the actual limit, for example
   "This video's quality limits zoom to 77%."

Rules: no change to export, ClipExtractor, models, storage or timing. Views render
state and send intents only. Keep decision 0025's layout rules (video stays as big as
possible, small phones and the largest text size must still work). VoiceOver labels
must match the new wording.

Verify in the Simulator on "Courtside Tests" and "Courtside Tests SE" (leave "iPhone 17"
for my manual testing), with screenshots of both screens before and after, including
the largest text size.

Do only this. List extras at the end instead of building them.

Ship per the shipping rule: merge origin/main in, full suite from a clean build with
zero warnings, push to the branch's own name, PR link, SHIP STATUS block. Update
docs/status/progress.md and docs/testing/. End with: what changed, what to test on a
real device, known limits, possible extras (not built).
````

## 63. 2026-11-18 (06:50 UTC) · pasted

**Branch:** `feature/framing-presets`

````text
Feature: Wide / Medium / Tight framing for Vertical exports. Copy and layout only.

Read CLAUDE.md, the shipping rule, and decisions 0024, 0028 and the clearer-screens
decision (or progress.md entry) first. Run scripts/repo-health.sh, then
`git checkout -b feature/framing-presets --no-track origin/main`. Never commit or push
to main. Only add a decision record if you deviate from an earlier decision; if you do,
use the next free number counting ALL pushed branches.

Problem: a vertical frame is a narrow slice of a landscape clip, and the zoom slider
only shows a percentage, so it is easy to cut players off. A founder's clip at 77% zoom
with one aim point lost the players at both sides.

In the Vertical framing step:
1. Replace the raw Zoom percentage slider with three choices: Wide / Medium / Tight.
   Map them to zoom values using the EXISTING zoom math in decision 0024 (do not invent
   new math), targeting roughly: Wide shows about two thirds of the court width,
   Medium about half, Tight as tight as the clip allows. If the 1.5x upscale cap makes
   Tight equal the cap on a 1080p clip, say so and use the cap. Report the zoom values
   you chose.
2. Default to Medium. It is less zoomed in than today's 60% default.
3. Under the choice, show a plain readout such as "Shows about 45% of the court width,"
   computed from the actual window and source sizes.
4. When Tight is selected, or the clip has only one aim point, show one line:
   "Players near the sides may be cut off. Use Add Aim Point to follow the play."
5. Keep the existing slider available as an "Advanced" option if removing it would break
   anything. Existing saved zoom values on clips must keep working.
6. Keep one static zoom per export (decision 0028). No change to export math, timing,
   ClipExtractor, models or storage. Views render state and send intents only.
7. Keep the layout rules from decision 0025 (small phones, largest text size). VoiceOver
   labels must match the new wording.

Verify in the Simulator on "Courtside Tests" and "Courtside Tests SE" (leave "iPhone 17"
for my manual testing), with before and after screenshots, including the largest text size.

Do only this. List extras at the end instead of building them.

Ship per the shipping rule: merge origin/main in, full suite from a clean build with
zero warnings, push to the branch's own name, PR link, SHIP STATUS block. Update
docs/status/progress.md and docs/testing/. End with: what changed, what to test on a
real device, known limits, possible extras (not built).
````

## 64. 2026-11-18 (18:53 UTC) · pasted

**Branch:** `feature/auto-follow`

````text
Feature: Auto-follow for Vertical exports. Founder-approved experiment with an exception to the computer-vision non-goal.

APPROVAL: The founder approved this exception in writing today. Write it as decision 0033 and edit nothing else in CLAUDE.md. The exception covers ON-DEVICE MOTION ANALYSIS ONLY: frame differencing or optical flow on the video's pixels. No ML models, no player or face recognition, no stats, no cloud, no third-party dependencies. It does not widen 0027 or 0029.

WHY: Parents will not learn Add Aim Point. Today's Vertical export crops the middle of the court, and the basket is often near a side, so the shooter gets cut off. The default must give a good vertical clip with zero setup. Tripod footage (fixed camera) is the target, so the background is static and motion is where the players are.

Setup: scripts/repo-health.sh; git checkout -b feature/auto-follow --no-track origin/main. Read docs/spec, decisions 0024, 0027, 0028, 0032, Processing/AimPath.swift, Models/AimTrack.swift and Services/ClipExportSession.swift first.

Build:
1. Analyzer in Processing/: for a clip's time range, sample frames about 4 per second at low resolution, difference against a recent frame, and find where the motion is concentrated horizontally and vertically (a weighted center, robust to a lone mover; ignore the outer edge strips where benches and fans are, and the scoreboard overlay area if it is static). Produce a time series of center points.
2. Turn the series into aim points using the EXISTING AimPath rules: max 5 points, ease in/out, max pan speed of 1 window width per second, smoothing so brief outliers (a ref, a sub) do not pull the crop. Auto points live in the same AimTrack as manual ones, marked as auto, so the parent can move or delete them. No second export path: ClipExtractor and the existing aim keyframe render stay the only export code.
3. Vertical screen: Auto-follow ON by default, with one line of copy ("Follows the action automatically. Adjust if it's off."). Turning it off returns to today's behavior. Moving or adding a manual point converts to manual with the auto points kept as editable points. Wide / Medium / Tight still controls how much of the court shows. Keep 0025 layout rules, VoiceOver labels, and largest-text checks on both simulators.
4. Cache analysis results under the caches directory via StorageManager (follow the MomentScans pattern), never absolute URLs, and delete them with the clip or game. Run analysis serially and cancellably, off the main thread, with a short progress state. Must work identically for recorded and imported video. No branching on Game.source.

EVALUATE BEFORE MAKING IT THE DEFAULT. This is the key deliverable:
- Use the Northwood vs Tesoro game in the Simulator (iPhone 17 sim A734FE0F-AE34-4973-BEF5-9BB5F169E118 holds it; Courtside Tests simulators are for automation). Pick at least 8 different moments, including a fast break, a made shot at the right basket, a made shot at the left basket, a half-court set, and a timeout or dead ball. Include the clip made from the landscape original IMG_0061 (a 16-second play ending in a shot at the right basket around 12 to 14 seconds).
- For each moment, export Medium twice: once with auto-follow, once with the old fixed center crop. Sample a frame every 1 second from each export and look at them. Count the frames where the ball handler or shooter and the nearby play are inside the crop. Report a table: moment, frames sampled, center crop in frame, auto-follow in frame. Note any case where auto-follow was worse than center, and why (refs, bench, camera shake, etc.).
- Report scan time per clip on the iPhone 17 simulator and the SE simulator, and a note on battery or heat risk for 16-second clips.
- Do not commit any media or frames (they show real game footage and kids).
- DEFAULT RULE: make auto-follow the default ONLY if it keeps the play in frame in clearly more sampled frames than center crop overall and was not worse in more than 1 of the 8 moments. Otherwise ship it OFF by default as an opt-in "Auto-follow" button, say so plainly, and list what failed.

Rules: zero warnings; add unit tests for the analyzer on synthetic moving-block frames (left, right, two movers, edge-strip motion that must be ignored, no motion falls back to center), the aim-path conversion, cache cleanup, and that manual edits convert auto to manual; update docs/status/progress.md, decision 0033, device-acceptance.md (a short auto-follow checklist for the iPhone at a real game) and simulator-verification.md. Keep to this feature; list extras at the end (for example, per-play zoom or detecting the basket). Ship per the shipping rule (full test suite from clean build, merge origin/main, push to the branch's own name, PR link, SHIP STATUS block).

End the report with: what changed, the evaluation table and the default decision, what to test on a real device, known limits.
````

## 65. 2026-11-19 (04:54 UTC) · pasted

**Branch:** `fix/recording-flow`

````text
Fix: three recording-flow problems found at a real game. Behavior fixes only; no new features.

Setup: scripts/repo-health.sh; git checkout -b fix/recording-flow --no-track origin/main. Read the spec, decisions 0004, 0022 and 0026, Capture/RecordingView.swift, Capture/CaptureSessionController.swift, GameDetailView.swift and GamesListView.swift first.

1. KEEP THE SCREEN AWAKE WHILE RECORDING. The phone's screen auto-locks or dims in the middle of a game. While the recording screen is up and the session is running, disable the idle timer (UIApplication.isIdleTimerDisabled), and restore it when recording ends, the view disappears, or the app goes to the background. Route it through one small helper so it can be unit-tested with a fake. Do not touch brightness. Confirm the idle timer does not stay disabled anywhere else in the app.

2. A WAKE-UP TOUCH MUST NOT CREATE A MOMENT FLAG. When the founder touched the dimmed screen to wake it, the touch registered as a tap that marked a moment. Item 1 should remove most of this. Also: report whether the whole screen is a tap target, and add a guard so a tap does not mark a moment during the first ~1 second after the app becomes active (scenePhase change) or after the recording screen appears. Normal marking during play must feel unchanged. Unit-test the guard's timing rule.

3. STOPPING A RECORDING MUST NOT FORCE A NEW GAME. After starting a recording and stopping it, the founder had to create a new game to record again. Expected: the game stays open, and Record starts the next part of the SAME game (decisions 0004 and 0022 describe parts). FIRST reproduce this and write down the exact cause in your report (what state the game ends up in, and which code refuses the second recording). Then fix it the smallest way. Constraints:
   - Never delete or hide footage. A start-then-stop with very little video is still kept as a part unless an existing decision says otherwise. If you think accidental ultra-short parts need handling (for example, hiding parts under 2 seconds), do not build it. List it as an extra.
   - If the fix changes any rule in 0004 or 0022, write a numbered decision record. If not, say so.
   - Works for games that are recorded only, imported only, and a mix (no logic branching on Game.source past game creation).
   - No schema change unless unavoidable. If needed, a lightweight migration with a test.

Rules: zero warnings; full test suite from a clean build; update docs/status/progress.md and docs/testing/device-acceptance.md (a short checklist for each item: screen stays on for a 20-minute recording; touching the phone after a long idle does not add a flag; stop, then Record again, creates Part 2 in the same game; app backgrounded or recording ended restores auto-lock). Verify what the Simulator can show and say plainly what only a device can show. Ship per the shipping rule (merge origin/main, push to the branch's own name, PR link, SHIP STATUS block). End with: what changed, the cause of item 3, what to test on a real device, known limits, extras not built.
````

## 66. 2026-11-19 (06:21 UTC) · pasted

**Branch:** `fix/recording-dim-and-stop`

````text
Follow-up to fix/recording-flow (now merged). Branch: fix/recording-dim-and-stop, from origin/main with --no-track. Read decisions 0011 and 0034, docs/status/open-questions.md item 5, RecordingView.swift and RecordingSession.swift first.

The founder answers open question 5 with option (b), plus backdating:

1. WAKE TOUCH ONLY WAKES. When the screen is self-dimmed, the first touch only wakes it (restore brightness, show controls) and places no mark. If a second touch arrives within 3 seconds of that wake touch, place that mark at the time of the FIRST touch (backdated), so a deliberate quick double tap does not lose the moment. With no second touch, nothing is marked. Awake behavior is unchanged: touch-down marks, the existing debounce, haptics, Undo. Keep the 1-second guard after returning to the app. Unit-test with the fake clock: wake only, wake plus tap inside 3 s, wake plus tap at 3.5 s, awake tap, debounce, backdated offset correct.

2. DIMMED SCREEN MUST LOOK LIKE IT IS RECORDING. The founder read the dim as "the screen turned off." Keep the battery dim, but show a clear recording state while dimmed: a red dot, elapsed time and mark count at readable brightness (no controls). Add a Settings switch "Dim screen while recording", default On. Off means it never dims. Auto-lock stays disabled via ScreenAwake either way. Decision record for the switch and for resolving open question 5.

3. STOP BY TAP. Replace the 1-second HoldToStopButton with a normal tap (same position and size; update the accessibility label and hint). The finished screen already offers Record Part N, which is the safety net for an accidental stop. Make Record Part N the primary button on that screen. If you think a single tap is unsafe, say why and leave the hold in place; do not decide silently.

Rules: do only these items; zero warnings; full tests from a clean build; update progress.md, device-acceptance.md (checklist: touch to wake does not flag; wake plus quick second tap does mark at the right moment; the dimmed screen shows a recording state; Settings switch Off never dims; stop by tap, then Record Part N continues the same game) and open-questions.md (close item 5). State what only a real device can show. List extras instead of building. Ship per the shipping rule with a SHIP STATUS block.
````

## 67. 2026-11-19 (17:08 UTC) · typed

**Branch:** none

````text
turn on remote control
````

## 68. 2026-11-20 (20:24 UTC) · typed

**Branch:** none

````text
I recorded 3–4 slow-motion clips in my app running on the booted iOS Simulator. Find them and copy them to ~/Desktop/sim_clips so I can review them on my Mac.

Check both places: the simulator’s Photos library (data/Media/DCIM under the booted device’s CoreSimulator folder) and my app’s data container (use xcrun simctl get_app_container booted <bundle ID from this project> data). Look for .mov and .mp4 files created in the last 4 hours.

Copy them, don’t move them. Afterward, list each file with its size, duration and frame rate (use ffprobe if it’s installed), so I can confirm they really are slow motion, then open the folder.
````

## 69. 2026-11-20 (20:37 UTC) · typed

**Branch:** none

````text
look into why HEVC failed on those two

Also, copy 4 more slo mo videos created to the same folder
````

## 70. 2026-11-24 (17:20 UTC) · pasted

**Branch:** `investigate/find-moments-tail`

````text
Investigate, do not change behavior: Find Moments found nothing in the last ~6 minutes of a 68.9-minute game. Branch: investigate/find-moments-tail from origin/main with --no-track. Read decisions 0029 and 0031, Processing/MomentListener.swift, MomentPicker.swift, MomentFinder.swift.

Known: the video's audio is the full 4131 s. A raw loudness check shows the last 6 minutes are flat: 3 seconds at 6 dB or more over the local floor, against 61 across the whole game, max lift 6.2 dB against 9.3. The picker caps suggestions at ceil(n / 3600 * 20) = 23 for this length, strongest first.

Do this:
1. Add temporary diagnostic logging or a skipped-by-default test harness that, for this video, outputs per minute: the number of seconds scoring above the threshold, the highest score, and how many peaks were dropped by the per-hour cap, by spacing, and by mark clearance. Also report the threshold value, the cap, and whether the scan completed (isComplete) or was interrupted.
2. Report, with numbers, why the last 6 minutes got zero suggestions: below threshold, ranked out by the cap, cleared by marks, or an incomplete scan.
3. If the cause is the global strongest-first cap or one threshold for the whole game, propose (do not build) options and compare them on this video: (a) a cap spread across time slices so every ~10 minutes keeps its best moment; (b) a threshold normalized per section; (c) a lower spreads value. For each, show how many suggestions appear in the last 6 minutes, the total, and how many land on the already-found moments. Do not commit the video or any frames.

Ship only docs and the diagnostic harness (skipped by default, zero warnings, full tests from a clean build). End with the findings table, the recommended option and why, and a SHIP STATUS block.
````

## 71. 2026-11-24 (19:31 UTC) · pasted

**Branch:** none (added to `investigate/find-moments-tail`)

````text
Addition to this branch: "Scan Again" for Find Moments.

Why: a finished scan saves its suggestions and the app never redoes them, so a game scanned before a ranking fix can't pick it up. The founder needs to rescan games he has already scanned (starting with the Northwood vs Edison game).

Read first: Views/MomentsView.swift, Services/MomentReviewSession.swift, Processing/MomentFinder.swift, Models/SuggestedMoment.swift, and how StorageManager saves and removes MomentScans.

Build:
1. On the Find Moments screen for a part that has already been scanned, show a Scan Again action, in the toolbar or a menu (not the main button), so it isn't tapped by accident. It re-listens to the part's video from the beginning (the saved scan is deleted when a scan finishes, so a full re-listen is expected) and runs the picker with the current ranking.
2. What happens to existing suggestions: keep every decision the parent already made. Accepted ones are marks and stay. Dismissed ones stay dismissed and must NOT come back. Suggestions still waiting for review are replaced by the new results. New suggestions never sit within the existing clearance of any mark, or within the spacing of another suggestion, same as today. Never delete footage or marks.
3. Before replacing the waiting suggestions, show a short confirmation: "Scan again? Suggestions you haven't reviewed will be replaced. Your marks and dismissed ones are kept." with Scan Again and Cancel.
4. Works the same for every part of every game (recorded, imported, mixed); no logic branching on Game.source. Scan time, progress, cancel, background interruption and the existing one-scan-at-a-time rule behave exactly as for the first scan. Keep the "Find Moments again" retry behavior for failed or interrupted scans.
5. Unit tests: a rescan keeps accepted and dismissed, replaces only waiting suggestions, creates no duplicates near marks or each other, and cancel leaves everything unchanged. Run it on the Edison game in the Simulator (iPhone 17 sim; do not commit media) and report how many suggestions it ends with, how many are in the last 6 minutes, and how many dismissed ones stayed gone.

Add the decision record (amend 0029), update progress.md and the device checklist. Do only this; list extras. Ship per the shipping rule and note a failed push instead of working around it.
````

## 72. 2026-12-09 (02:57 UTC) · pasted

**Branch:** `feature/rename-snagplay`

````text
Rename the app's display name from Courtside to SnagPlay. Display name only. Branch: feature/rename-snagplay from origin/main with --no-track. Read decision 0010 (bundle ID) first.

Founder-approved. SnagPlay is provisional pending a trademark attorney review, so this must be cheap to change again.

DO:
1. One source of truth: add an AppInfo.name constant ("SnagPlay") and use it for every user-visible string that currently says "Courtside" (errors, notices, Settings, onboarding or empty states, share or label text, accessibility labels and hints). Keep the strings reading naturally.
2. Set INFOPLIST_KEY_CFBundleDisplayName to SnagPlay (both build configs) and rewrite the three permission strings (camera, microphone, Photos add) to say SnagPlay. Check for any other place the home-screen name or "Settings → Courtside" text appears.
3. Docs: add a decision record (next number) stating: display name only, bundle ID com.awave.courtside unchanged and why (existing data survives, App ID limits, name pending attorney), the Xcode project, target, scheme, repo, folder names and Logger subsystems stay "Courtside" for now. Add one line to CLAUDE.md saying the app is named SnagPlay and the code and project name is still Courtside. Update docs that tell a person what to tap or look for; leave historical decision records alone.

DO NOT: change the bundle ID, target, scheme or project names, Logger subsystems, file or class names, or anything in storage or the data model. No data migration should be needed. Do not add any marketing, store or website text.

Verify: existing data survives (install the new build over an existing Simulator install and confirm games and clips remain); screenshots of the home screen name, Settings, one error notice and a permission prompt on both test Simulators; the app still says nothing about Courtside anywhere the founder can see. Report a grep of every remaining "Courtside" in the repo, grouped as changed / kept on purpose and why.

Rules: zero warnings; full tests from a clean build; ship per the shipping rule with a SHIP STATUS block, and report a failed push rather than working around it.
````

## 73. 2026-12-09 (03:22 UTC) · pasted

**Branch:** `feature/organizer-branding`

````text
Feature: Organizer branding, watermark and end card for exported videos. Branch: feature/organizer-branding from origin/main with --no-track. Read the spec, decisions 0019 to 0021 (labels), 0024 and 0028 (vertical), the rename decision, Processing/ClipExtractor.swift and ExportComposer, ExportSheet.swift, SlowMoSheet.swift, StorageManager.swift and Models/Game.swift before changing anything.

Goal: every exported video carries a small SnagPlay mark, and the founder can add an end card that credits a tournament organizer. This is how the founder makes co-branded videos for organizers. It must work for recorded and imported games alike.

Build:
1. Organizer model (lightweight SwiftData migration, with a test): name, optional tagline (one line), optional website text, accent color, optional logo. The logo is copied into app storage through StorageManager (new Organizers folder, relative filename only, removed with the organizer, never an absolute URL). Settings gets an Organizers screen: add, edit, delete (confirm), pick a logo from Photos or Files. No teams, rosters or accounts. An organizer is only a branding profile.
2. SnagPlay watermark: a small semi-transparent wordmark in a lower corner of exported clips (Original, Vertical, Slow Mo and labelled exports). The name comes from AppInfo.name; draw it as text, no new asset. It must not cover the action, and in 9:16 it sits inside the safe area away from platform UI. One function decides whether it shows (Settings toggle "SnagPlay mark on exports", default On) so it can be tied to a paid plan later.
3. End card: a 1.5-second card at the end of an export, shown as an "End card" choice in the export sheets: None (default) / SnagPlay / [each organizer]. The organizer card shows the logo, name, tagline and website text on the accent color, with "Made with SnagPlay" small underneath. Remember the last choice. Placeholder copy lives in one place.
4. Implementation rules: everything is a step in the existing export path through ClipExtractor and the composition it already builds. No second export path. Exports stay serial, re-encoded HEVC highest quality (never passthrough), cancellable, with progress, and leave no partial files. Design the end card and watermark steps so a reel (built next) can reuse them for every clip and a single closing card.
5. Keep the vertical aim, zoom and auto-follow behavior exactly as it is. Add tests for the end card duration (total duration grows by 1.5 s), watermark position in 16:9 and 9:16, organizer delete cleanup, migration, and that choosing None changes nothing about today's exports.

Verify in the Simulator with screenshots and a short exported test clip on both test Simulators and the largest text size. Do not commit any media or logos. Add a decision record, update progress.md, device-acceptance.md and simulator-verification.md. Zero warnings; full tests from a clean build; ship per the shipping rule with a SHIP STATUS block, and report a failed push rather than working around it.

Report: what changed, what to test on a real device, known limits, and extras not built (for example, per-organizer color themes, a logo in the watermark, organizer on the game page).
````

## 74. 2026-12-09 (05:03 UTC) · pasted

**Branch:** `feature/highlight-reel`

````text
Feature: Highlight reel and tournament recap. Branch: feature/highlight-reel from origin/main with --no-track. Read the spec, decisions 0019 to 0021, 0028 to 0033, 0037, Processing/ClipExtractor.swift, ExportComposer.swift, Branding.swift, ExportPlan.swift, ClipExportSession.swift, GameDetailView.swift, GamesListView.swift and Models/Game.swift. CLAUDE.md allows lightweight reels (decision 0030). No teams, rosters, stats or AI selection.

Goal: the founder makes videos for tournament organizers. Two cases, one feature:
(a) a reel of selected clips from ONE game;
(b) a tournament recap of selected clips from SEVERAL games.
Recorded, imported and mixed games behave the same. No logic on Game.source.

Build:
1. Entry points: "Make Reel" on a game's clip list (clips from that game), and "Make Recap" on the games list (a picker that groups clips by game and lets the founder select across games; if Game already has a tournament or label field, use it to group or filter; do not add a new concept). Selecting: tap to include, drag to reorder, remove. Default order: game date then time within the game. The reel's working state lives in memory; no new saved Reel model in this version (list "saved reels" as an extra).
2. Content of each clip: its own range and, if it has a slow-mo version, offer a per-clip "slow-mo" toggle. Each clip may show the game's existing label as a caption (decision 0019): default on for recaps (it says which game), off for a single-game reel. The SnagPlay mark follows the existing setting.
3. Opening and closing: an optional 1.5 s opening title card with an editable title (default: the game or tournament label) drawn like the organizer card (use the organizer choice from the End card picker); and the end card choice from 0037 (None / SnagPlay / organizer) once at the end. Reuse WatermarkStep, the label step and EndCardTimeline.appendCard. Do not copy their code.
4. Format: 16:9 or 9:16. For 9:16, use auto-follow per clip at the Medium framing, using the cached motion scans (scan any clip that has none, with progress "Finding the action… clip 3 of 8"). No manual aim points per clip in this version. Hard cuts between clips for now; cross-dissolves only if they fit the existing per-frame step without a new export path (otherwise list as an extra).
5. Music: none shipped with the app. Offer "Music: None / Clip audio only / Add music from Files". An added track is copied into app storage by StorageManager (relative filename only, removed when the reel is finished or cancelled), plays under the clip audio at a low level with a 1.5 s fade out at the end, trimmed to the reel length. The founder is responsible for the music license; say so on the screen in one line.
6. Length: show running length. Soft warning above 60 s for a single-game reel and above 180 s for a recap. Never block.
7. Export: a new composition builder called by ClipExtractor (no second export path). Serial, cancellable with progress, no partial files on cancel or failure, honors the Export quality setting (0037), result goes to Photos or Share exactly like a single clip. If a selected clip's file is missing at export time, skip it with a clear notice and keep going. Deleting a clip never touches reels (there are none stored).
8. Tests: duration equals the sum of clips plus opening and end cards; order; slow-mo clips; deleted-clip handling; music trimmed and removed afterwards; cancel leaves nothing behind; recaps across recorded, imported and mixed games; the vertical path uses cached scans.
9. Verify on both test Simulators and the largest text size with screenshots: an 8-clip reel from one game and a recap from 2 games. Report export time and peak memory. Do not commit any media. State what only the phone can show.

Decision record, update progress.md, device-acceptance.md (include: it works when the app runs on a Mac as "Designed for iPhone", with drag-to-reorder) and simulator-verification.md. Zero warnings; full tests from a clean build; ship per the shipping rule with a SHIP STATUS block, and report a failed push rather than working around it. List extras instead of building them.
````

## 75. 2026-12-09 (15:54 UTC) · pasted

**Branch:** `fix/find-moments-time-slices`

````text
Fix: Find Moments gives no suggestions near the end of long games. Branch: fix/find-moments-time-slices from origin/main with --no-track. Read the spec, decision 0029 (and its Scan Again amendment), Processing/MomentPicker.swift, MomentListener.swift, MomentFinder.swift, Views/MomentsView.swift and Services/MomentReviewSession.swift.

Problem: the picker keeps only the strongest ceil(n/3600 x 20) suggestions across the whole video. In a ~70 minute game, the top cheers all tie near the classifier ceiling and the cap fills with early-game cheers, so the last minutes got none (Edison game, minutes 55-69, confirmed). The founder reviewed the earlier suggestions and judged them good, so do not change scoring (0.8 crowd-reaction lift + 0.2 loudness lift), the minimum score of 1.5, the 20 s spacing or the 13 s clearance from existing marks.

Change only how the cap is applied:
1. Split the video into consecutive 10-minute slices (the last slice may be shorter).
2. Give each slice its own cap, proportional to its length (same 20 per hour rate, rounded up, at least 1 for any slice of 2+ minutes).
3. Within each slice, keep the strongest first, then merge all slices in time order. Spacing and mark-clearance still apply across slice boundaries.
4. The classifier ties: break ties by loudness lift, then by earlier time, so the choice is deterministic.
5. Scan Again must use the new logic, and must not remove marks or suggestions the founder has already accepted, rejected or placed.

Tests: a synthetic 70-minute timeline where early cheers tie at the ceiling and the last 10 minutes contain real cheers gets suggestions from the last slice; the total stays near the old cap; spacing and mark-clearance hold across a slice boundary; ties are deterministic; a short video (under 10 minutes) behaves the same as before; Scan Again keeps accepted marks.

Verify on both test Simulators with a long imported video. Do not commit media. State what only the phone or the founder's Edison game can show.

Decision record (amend 0029 or add a new numbered one), update progress.md and simulator-verification.md. Zero warnings; full tests from a clean build; ship per the shipping rule with a SHIP STATUS block, and report a failed push rather than working around it. List extras instead of building them.
````

## 76. 2026-12-09 (18:57 UTC) · typed

**Branch:** `docs/prompt-history`

````text
List every prompt I pasted into this repo's Claude Code sessions, oldest first, with the date and the branch each one created. Print each prompt in full, exactly as I sent it. Do not summarize or edit them. Save the result to docs/prompts/prompt-history.md and commit it on a branch named docs/prompt-history.
````

## 77. 2026-12-09 (19:06 UTC) · pasted

**Branch:** `docs/mac-app-spike`

````text
Task: Feasibility spike for a Mac version of SnagPlay (an admin tool for the founder). Do NOT build it. Branch: docs/mac-app-spike from origin/main with --no-track. Read the spec, CLAUDE.md, decisions 0010, 0022, 0037, 0038, 0039 and the project's Info.plist and build settings.

Context: the founder runs the iPhone app on his MacBook as "My Mac (Designed for iPhone)". It is unusable: the window is tiny and phone-sized, the Games list appears rotated sideways and cut off, with a black block at the bottom. He wants a proper desktop tool to import game videos, mark or find moments, make clips, reels and tournament recaps, apply organizer branding, and export to a Mac folder, without the Simulator. It is for the founder only; the app stays private.

Answer these, with file and line references where relevant:
1. Why does the Designed-for-iPhone run look this way (orientation lock, scene or window settings, layout assumptions)? Is there a cheap fix, and what would it leave unsolved?
2. Mac Catalyst: what would adding it involve? Which of our files use UIKit-only or iOS-only APIs (capture, haptics, UIScreen brightness or idle timer, PhotosUI, share sheet, document pickers, orientation)? Which of AVFoundation, Vision, SoundAnalysis, SwiftData, Core Image and Photos behave differently on Mac? Does anything block it?
3. A native macOS target sharing code with the iOS target: what could be shared (Models, Processing, Services), what must be rewritten (Views, Import, Capture), and the duplication risk against the "folder-synced, single app target" setup.
4. Signing and running with the free Apple account for each option.
5. Mac-specific needs: drag and drop of video files, Finder file import, choosing an export folder, large-file performance, window resizing, keyboard shortcuts, menus.
6. Where the library lives on the Mac and how videos and any marks get from the phone (AirDrop or Finder only; no iCloud, no backend). Do not design sync.
7. Which rules in CLAUDE.md would need a numbered decision to change (iPhone only, single target, others), with proposed wording.
8. A recommendation among: fix Designed-for-iPhone, Mac Catalyst, native macOS. Give a size estimate for each (small, medium, large), the first 3 steps of the build, and the main risks.

Deliver only docs/spikes/mac-app.md (a short design doc with a text sketch of the main Mac window) and a decision stub in docs/decisions/ marked Proposed. Change no app code and no project settings. Do not commit media. Zero warnings and full tests from a clean build are still required. Ship per the shipping rule with a SHIP STATUS block, and report a failed push rather than working around it. List extras instead of building them.
````

## 78. 2026-12-09 (19:16 UTC) · typed

**Branch:** none

````text
Add to docs/prompts/prompt-history.md every message I typed (not only the ones I pasted) that gave you a task, a build instruction or a decision: for example "Read docs/feature-slow-motion.md. Build it…" (2026-10-01) and the chore/test-simulator request (2026-11-02). Keep the same format: date, time in UTC, the branch it created, and the exact text. Mark each one "typed" so I can tell them from pasted prompts. Leave out one-word replies like "yes", "go ahead", "merged" and thanks, and leave out any message that contains a key, token or password. Scan the whole file again for secrets before committing. Then finish the clean test run and push as planned, with a SHIP STATUS block.
````
