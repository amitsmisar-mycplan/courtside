# 0040 — A Mac version as the founder's admin tool (Mac Catalyst)

**Status:** Accepted · 2026-12-09 (founder's "Mac step 1, Mac Catalyst foundation" brief). Feasibility and options are
in the [spike](../spikes/mac-app.md). Changes the spec's "iPhone only" and CLAUDE.md's iPad non-goal. Step 1 (the
foundation) is built on `feature/mac-catalyst-foundation`; see "Step 1 as built".

## Why
Running the iPhone app on the Mac ("My Mac (Designed for iPhone)") is unusable: a fixed phone-sized window, and our own
orientation locks turn it sideways (`App/Orientation.swift:18-33`). The founder wants a desktop tool to import game
videos, mark or find moments, make clips, reels and recaps with organizer branding, and export to a Mac folder. It is
for the founder only.

## Proposal
- **Mac Catalyst in the existing single, folder-synced target.** No second target, no second export path: everything
  still goes through `ClipExtractor`. One test suite, run on the "Courtside Tests" Simulator and on
  `platform=macOS,variant=Mac Catalyst`.
- **The iPad device family is enabled only because Catalyst requires it.** No iPad layouts, testing or release.
- **On the Mac:** recording is hidden; orientation, brightness and haptics are skipped. A Mac-only split-view window is
  added (games, game, moments, clips), with drag-and-drop import (copied, never referenced), menus and keyboard
  shortcuts. Export goes to a folder the founder chooses.
- **Library:** in the Mac app's own container, separate from the phone's. Videos come from the phone by AirDrop or
  Finder; marks don't travel. No iCloud, backend or sync.
- **Footage:** on the Mac, game videos are kept until the founder deletes them (no 7-day cleanup).
- **Never distributed.** The Mac build runs from Xcode on the founder's Mac. As built it signs to run locally (ad hoc),
  so it needs no Apple account at all.

## CLAUDE.md wording (applied in step 1, except the export-folder bookmark, which waits for the export step)
- Hard rules: "iOS 17 minimum, Swift 5 language mode, SwiftUI + SwiftData, iPhone app plus a founder-only Mac Catalyst
  build (decision 0040), no third-party dependencies. The iPad device family is enabled only for Catalyst; no iPad
  layouts, testing or release."
- Non-goals: "Android, iPad layouts, Watch. Mac exists only as the founder's admin tool (0040)."
- Build and test: "…and for Mac changes also `-destination 'platform=macOS,variant=Mac Catalyst'`."
- "Never store absolute file URLs, except the Mac export folder, kept as a security-scoped bookmark in settings, never
  in a model."
- Retention: "On the Mac, game videos are kept until the founder deletes them."

## Alternatives considered
- **Fix Designed for iPhone** (small): stops the sideways window, but stays phone-sized with no folder export.
- **Native macOS target** (large): the most Mac-like, but two UIs, 13 shared files ported off UIKit, and duplicated
  tests.

## Founder's answers (2026-12-09)
- **Mac Catalyst is accepted,** in the existing single target: no second target, no second export path.
- **Turning on the iPad device family** (unused, required by Catalyst) is accepted.
- **Default Mac export folder:** ~/Movies/SnagPlay, for a later step.
- The Mac is the founder's private admin tool and is never distributed.

## Step 1 as built (the foundation: the app builds, launches and works on the Mac; no new Mac screens)
- **Project:** Mac Catalyst on (`SUPPORTS_MACCATALYST`, macOS 14 minimum, the iPad family). "Designed for iPhone" is
  off, so "My Mac" means the Catalyst build. The iPad family and the Mac's signing settings apply **only to the Mac
  SDK** (`[sdk=macosx*]`): the iPhone build keeps device family 1 (iPhone), Automatic signing, its bundle ID, display
  name and Info.plist, so iPad isn't even a side effect.
- **Its own bundle ID (founder, 2026-12-09):** the Mac build is `maccatalyst.com.awave.courtside`
  (`DERIVE_MACCATALYST_PRODUCT_BUNDLE_IDENTIFIER`); the iPhone stays `com.awave.courtside`. Found while testing: with the
  iPhone's ID, the Mac build and its tests opened the container of the founder's "Designed for iPhone" runs, which holds
  his real Mac library (1 game, 11 parts). Nothing in it was lost or changed (every file checked), but tests must not run
  beside real footage. **Known limit:** the test suite runs inside the app, so Mac test runs share the Mac build's own
  library; once real games are imported there, tests run beside them (as on the phone's Simulators, but this is a real
  library). Separate test storage is a later step.
- **Signing:** the Mac build signs to run locally (ad hoc, no team). No team ID, certificate or account is in the repo,
  and the founder's local `DEVELOPMENT_TEAM` lines don't affect it. The scripted Mac test command works on any Mac.
- **Sandbox:** the Mac build has the App Sandbox (`Courtside/CourtsideMac.entitlements`: sandbox, user-selected files,
  Photos), so its library is in `~/Library/Containers/maccatalyst.com.awave.courtside`, empty to start. The library
  made by "Designed for iPhone" runs stays in its own container, untouched; its games must be re-imported. Without the sandbox "Documents" would be the
  founder's own ~/Documents, so the app refuses to start unsandboxed (`Platform.hasPrivateStorage`), before writing any file.
- **One helper:** `App/Platform.swift` answers every Mac question (`canRecord`, `controlsDevice`, `keepsGameVideos`).
  On the Mac: orientation locks and window rotation, auto-lock, brightness and haptics are skipped; Record a Game,
  Record Game, Record Part N and the Recording settings are hidden, so the lens choice is unreachable.
- **Footage:** a part's video never expires on the Mac (`GamePart.videoExpiry(keepingEveryVideo:)`), so launch cleanup
  never deletes it and the game page shows no "kept until" date. The keep-or-delete prompt after making clips stays:
  it's the founder's explicit delete. Orphan recovery is unchanged and the same on both.
- **Window:** resizable, never smaller than 900×650, opened at 1500×1000 on every launch, capped at 90% of the screen
  (`App/MacWindow.swift`). Sizes are UIKit points, which "Scaled to match iPad" shows at 77%: about 690×500 and
  1150×770 on screen (1226×786 on a 14-inch MacBook Pro). macOS doesn't keep a Catalyst window's size between launches.
  The existing iPhone screens fill it; no split view yet.
- **Rotation on the Mac:** the Mac's HEVC encoder writes a portrait video's rotation into the pixels (identity transform,
  width and height swapped) where the iPhone keeps it as the track's transform. Both display upright (checked by
  rendering a frame); the two rotation tests now accept either form and still fail on anything sideways.
