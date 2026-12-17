# Courtside — project context for Claude Code

## What this is

Native iOS app for a parent whose kid plays basketball. A game video goes in through import or live recording; recording is built and unit-tested, with device verification pending.
The parent taps when something good happens. Individual clips come out. Everything on-device: no AI, backend,
accounts, or upload in Phase 1.

Full spec: [`docs/spec/phase-1-technical-spec.md`](docs/spec/phase-1-technical-spec.md). Read it before any
non-trivial change.

## Where things are

- `Courtside/Courtside.xcodeproj` — single app target + unit-test target, folder-synced groups (new files are picked up automatically)
- `Courtside/Courtside/` — `App/`, `Models/`, `Import/`, `Processing/`, `Playback/`, `Views/`
- `Courtside/CourtsideTests/` — clip-window math, storage, real export tests
- `docs/status/progress.md` — current build step; `docs/status/open-questions.md` — pending founder decisions
- `docs/decisions/` — numbered records of every deviation from the spec. **Add one whenever you deviate.**

## Build and test

```
xcodebuild -project Courtside/Courtside.xcodeproj -scheme Courtside -destination 'platform=iOS Simulator,name=Courtside Tests' test
```

For Mac changes (decision 0040), the same suite also runs on Mac Catalyst (`scripts/test-mac.sh`):

```
xcodebuild -project Courtside/Courtside.xcodeproj -scheme Courtside -destination 'platform=macOS,variant=Mac Catalyst' test
```

All tests must pass and the build must have zero warnings before committing. The Mac build signs to run locally (ad hoc,
no team) and must run in its App Sandbox; never commit a team ID, certificate or account name.

Automated builds and tests use the 'Courtside Tests' Simulator, never 'iPhone 17'. 'iPhone 17' is the founder's
manual-testing device: don't build to it, install on it, or run tests on it. 'Courtside Tests' is an iPhone 17 Pro
(iOS 27); if it's missing, create it with
`xcrun simctl create "Courtside Tests" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro com.apple.CoreSimulator.SimRuntime.iOS-27-0`.

## Hard rules

- **Build status.** Steps 1–5 are done. Step 6 (recording) and step 7's footage-safety work are built and unit-tested; device verification remains pending. Follow `docs/status/progress.md` for current status and `docs/testing/device-acceptance.md` for the outstanding device checks.
- The app is named **SnagPlay** (decision 0036, provisional); the code and project name is still Courtside. User-visible text uses `AppInfo.name`, never a literal.
- Bundle ID is `com.awave.courtside` (decision 0010); the Mac build is `maccatalyst.com.awave.courtside` (0040). The Simulator app ID changed with it, so the old `com.example.courtside` Simulator data is a separate app.
- iOS 17 minimum, Swift 5 language mode, SwiftUI + SwiftData, iPhone app plus a founder-only Mac Catalyst build
  (decision 0040), **no third-party dependencies**. The iPad device family is enabled only for Catalyst; no iPad
  layouts, testing or release. Mac differences go through `Platform` (`App/Platform.swift`), never scattered checks.
- **Never store absolute file URLs,** except the Mac export folder, kept as a security-scoped bookmark in settings, never
  in a model (decision 0041). Models store relative filenames; `StorageManager` is the only thing that builds URLs for the
  app's own files, and `ExportFolder` the only other thing that touches a URL, the export folder's.
- **Ownership:** `ClipExtractor` is the only thing that runs an export; `CaptureSessionController` (step 6) the only thing that touches `AVCaptureSession`.
  Views render state and send intents — no AVFoundation logic, no file system, no queries beyond `@Query`
  (player wrappers live in `Playback/`, see decision 0003).
- **No logic branches on `Game.source`** past game creation. If you need to, stop and raise it.
- **Copy, never reference,** picked videos. Balance security-scoped access.
- Clip export: `AVAssetExportPresetHEVCHighestQuality`, never passthrough; serial, never parallel. Only labelled
  exports (decision 0021) and clips and trims at "Clip quality: 1080p" from footage over 1920 on the long side
  (decision 0023) may use the HEVC 1080p preset.
- **Losing footage is the one unforgivable bug.** Never delete a complete game video that has no `Game` record — orphans are for step 7 recovery.
  On the Mac, game videos are kept until the founder deletes them (no 7-day cleanup, decision 0040).
- Non-goals (computer vision, stats, cloud/accounts, rosters, Android, iPad layouts, Watch) are out of scope. The Mac
  exists only as the founder's admin tool (0040) and is never distributed.
  Lightweight player tags (name, number, color on clips) and highlight reels are allowed. Rosters, teams, seasons, stats,
  computer vision and cloud/accounts remain out of scope, except where a numbered decision record grants a specific
  exception (see 0027 and 0029).

## Feature rules

- SwiftData schema changes need a lightweight migration. Existing user data must survive.
- Deleting a clip, game, or source video removes only the files it owned, via `StorageManager`. No orphans. Anything that deletes a source video needs explicit user confirmation and a decision record.
- Trims, exports, slow-motion, reels, and overlays extend `ClipExtractor` (or a composition builder it calls). No second export path.
- Do only the requested feature. List worthwhile extras at the end of your report instead of building them.
- End each task with: what changed, what to test on a real device, known limits. Update `docs/status/progress.md`.
- The app stays private (founder-only TestFlight) until the founder says otherwise.

## Working style

- Read files before changing them; match the surrounding code's style and comment density.
- Verify behavior in the Simulator for UI changes, not just tests (in 'Courtside Tests', not 'iPhone 17').
- Update `docs/status/progress.md` and `docs/testing/` when a step or verification changes.
- Work on a branch; `main` changes only with the founder's go-ahead.

## Shipping rule (every task)
A task is not done until the work is safe on GitHub.
1. Start every session by running scripts/repo-health.sh. Before new work, tell me about any uncommitted changes, any branch with commits not in origin/main, and any branch whose upstream is origin/main.
2. Start each task from an up-to-date origin/main on a new branch named for the task, created with `git checkout -b <name> --no-track origin/main` so it never inherits origin/main as its upstream. Never commit or push to main.
3. Before finishing: commit everything (code, docs, tests; `git status` must be clean), merge origin/main in, resolve docs conflicts keeping both sides (renumber decisions on collision), and run the full test suite from a clean build with zero warnings.
4. Push the branch to its own name with `git push -u origin <branch>`, and open a pull request if `gh` is available.
5. End every report with a SHIP STATUS block: branch, last commit, working tree clean (yes/no), pushed (yes/no), tests (count and warnings), pull request link, and the one action left for the founder.