# Spike: a Mac version of SnagPlay (founder admin tool)

**2026-12-09 · feasibility only, nothing built.** No app code or project settings changed. Proposed decision:
[0040](../decisions/0040-mac-admin-app.md).

**Goal.** A desktop tool, for the founder only, to import game videos, mark or find moments, make clips, reels and
recaps, apply organizer branding, and export to a Mac folder, without the Simulator. The app stays private.

**How this was checked.** By reading the code, `project.pbxproj` and Apple's platform rules. The app was **not run** on
the Mac here: running it needs the signing team in the founder's uncommitted `project.pbxproj` change, which this work
leaves alone. Statements about Mac behavior that weren't observed are marked *(unverified)*.

**Recommendation in one line:** Mac Catalyst, in the existing single target, with a Mac-only window layout.
Size: **medium**. See §8.

---

## 1. Why "Designed for iPhone" looks like this

The project is built for iPhone only:
- `SDKROOT = iphoneos` (`Courtside.xcodeproj/project.pbxproj:219`);
- `TARGETED_DEVICE_FAMILY = 1`, iPhone (`:271`);
- portrait plus both landscapes (`:261`).

No Mac or Catalyst setting is present, so Xcode's default "My Mac (Designed for iPhone)" destination runs the iPhone
binary on Apple silicon.

Three things combine:

1. **The window is a phone.** An iPhone-only app on the Mac gets a fixed window at an iPhone's size. It can't be resized
   like an iPad or Mac window. Nothing in our code can change that while the device family is iPhone only.
2. **We rotate the window ourselves.**
   - `AppDelegate.orientationMask` starts as `.portrait` (`App/Orientation.swift:5`).
   - `OrientationLock.set` calls `requestGeometryUpdate(.iOS(interfaceOrientations:))` on every scene
     (`App/Orientation.swift:18-24`).
   - Screens lock and unlock as they appear and go away: marking (`Views/PlaybackMarkingView.swift:62`, `:160`),
     Find Moments (`Views/MomentsView.swift:41`, `:159`, `:310-320`), the Slow Mo preview
     (`Playback/SlowMoPreviewPlayer.swift:56`) and recording (`Views/RecordingView.swift:32`).
   - On the Mac, a rotation request turns the *window*. When a landscape screen closes, `.onDisappear` asks for portrait
     again (`App/Orientation.swift:33`). If the window doesn't come back cleanly, the portrait Games list is drawn in a
     landscape-shaped window, sideways and cut off. The unused area is the black block. *(Unverified; this is the code
     path that requests it, and it matches the description.)*
3. **The layout assumes a phone.**
   - Full-screen views key off `verticalSizeClass` (`Views/MomentsView.swift:11`, `:141`;
     `Views/PlaybackMarkingView.swift:13`, `:118`).
   - They hide the status bar and system overlays (`PlaybackMarkingView.swift:59-60`, `MomentsView.swift:390-391`).
   - Heavy haptics fire on every mark (`PlaybackMarkingView.swift:17`).
   - None of these mean anything in a Mac window.

**Cheap fix (small):** make `OrientationLock.set` a no-op when `ProcessInfo.processInfo.isiOSAppOnMac` is true. The
window then stays portrait and stops turning sideways.

**What it leaves unsolved:**
- The window is still phone-sized and fixed.
- It's still a touch UI: no menus, no keyboard shortcuts, no drag and drop.
- Import is only through the Photos and Files pickers.
- Export only goes to Photos or the share sheet, not a chosen folder.
- The library is hidden in the app's container.
- The 7-day cleanup (below) still deletes game videos.

It fixes the symptom, not the tool.

## 2. Mac Catalyst

**What adding it involves**
- In the existing target, tick Mac Catalyst as a destination (`SUPPORTS_MACCATALYST = YES`).
- **Catalyst requires the iPad device family:** `TARGETED_DEVICE_FAMILY = "1,2"`. That makes iPad a supported
  destination too. It needs a decision, because the spec says "iPhone only" (`docs/spec/phase-1-technical-spec.md:66`)
  and CLAUDE.md lists iPad as a non-goal.
- Choose "Scaled to match iPad" at first (least work); "Optimize Interface for Mac" can come later.
- Catalyst gets its own bundle ID by default (`maccatalyst.com.awave.courtside`) unless unified. That's fine for a
  private tool.
- It's one target, one folder-synced file set and one test target. Tests run with
  `-destination 'platform=macOS,variant=Mac Catalyst'`.

**iOS-only APIs in our code, and what each needs**

| Where | API | On Catalyst | Needed |
|---|---|---|---|
| `App/Orientation.swift:5-34` | orientation mask, `requestGeometryUpdate` | meaningless | skip on Mac |
| `App/ScreenAwake.swift:16` | `isIdleTimerDisabled` | ignored | nothing (or prevent sleep during long exports) |
| `Views/RecordingView.swift:356-371` | `UIScreen.brightness` | not available on Mac | hide recording on Mac |
| `Views/PlaybackMarkingView.swift:17`, `Views/RecordingView.swift:21` | `UIImpactFeedbackGenerator` | no-op | nothing |
| `Capture/*` (`CaptureSessionController.swift:16`, `CameraPreview.swift:5`), `Capture/RecordingPreflight.swift:57` (`UIDevice`) | capture, battery and thermal | Mac webcams, not a tripod phone | hide "Record Game" on Mac; the code can stay compiled |
| `Processing/ClipResume.swift:17-24`, `ClipExtractor.swift:57`, `MomentFinder.swift:39` | `beginBackgroundTask` | Mac apps aren't suspended | works as is |
| `Services/ShareService.swift:28-37` | `UIActivityViewController` | a popover that needs an anchor | anchor it, or prefer export to folder |
| `Views/GamesListView.swift:67`, `:77`; `Views/GameDetailView.swift:117`, `:127`; `Views/OrganizersView.swift:145`; `Views/ReelEditorView.swift:75` | `PhotosPicker`, `fileImporter` | available (open panel) | works |
| `Services/PhotoLibraryService.swift:28-46` | Photos add-only, `openSettingsURLString` | adds to the Mac's Photos; the settings link differs | keep; the main Mac export is a folder |
| `.statusBarHidden`, `.persistentSystemOverlays` (`PlaybackMarkingView.swift:59`, `MomentsView.swift:390`, `RecordingView.swift:30`, `SlowMoPreviewPlayer.swift:54`) | | ignored | nothing |

`UIImage`, `UIColor` and `UIFont` in `Processing/` and `Models/Organizer.swift` work unchanged on Catalyst. This is
Catalyst's biggest advantage over native macOS (§3).

**Frameworks on the Mac**
- **AVFoundation:** export sessions, readers, writers and composition are all present. Our presets, HEVC included, are
  available on Apple silicon *(unverified per preset)*. Capture exists but isn't wanted.
- **SoundAnalysis:** the built-in classifier exists on macOS 12+. `MomentListener` should work unchanged. Speed differs:
  0.12 s per minute was measured on the Mac in 0029.
- **SwiftData:** works on Mac Catalyst 17 / macOS 14. Its store is in the Mac app's container.
- **Core Image:** same.
- **Photos:** add-only works into the Mac's Photos library.
- **Vision:** not used by the app (auto-follow is our own frame differencing in `MotionAnalyzer`).

**Does anything block it?** Nothing technical found. The blockers are rules: iPad device family, "iPhone only" and the
7-day video cleanup (§6, §7).

## 3. A native macOS target

**Could be shared** (by adding the files to a second target):
- most of `Models/` (13 files, ~2,000 lines);
- `Processing/` (15 files, ~3,250 lines);
- the logic in `Services/` (10 files, ~1,850 lines).

But 13 of those shared files import UIKit (`UIImage`, `UIColor`, `UIFont`, `UIApplication`):
- `Models/Organizer.swift`;
- `Processing/`: `Branding.swift`, `ExportOverlay.swift`, `ThumbnailGenerator.swift`, `ClipExtractor.swift`,
  `ClipResume.swift`, `MomentFinder.swift`;
- `Services/`: `ClipExportSession.swift`, `OrganizerEditor.swift`, `PhotoLibraryService.swift`, `ShareService.swift`;
- `Playback/`: `TrimSession.swift`, `SlowMoSession.swift`.

Each needs a `CGImage` / Core Text rewrite or `#if canImport(AppKit)` type aliases. The burned-in text (labels, mark,
end card) must render identically on both platforms, so it needs its own tests.

**Must be rewritten:**
- `Views/` (19 files, ~5,200 lines) as Mac views;
- `Playback/` player wrappers (`PlayerSurface` is a `UIViewRepresentable`, `Playback/PlayerSurface.swift:6`);
- `Import/` for Finder and drag and drop.

`Capture/` is dropped.

**Duplication risk:**
- The project is folder-synced with a single app target: every new file joins the iOS app automatically. A Mac target
  needs per-target folder exceptions, or a shared Swift package for Models, Processing and Services.
- Either way, there are two UIs to keep in step with every feature, two test hosts, and the "no second export path"
  rule must hold across both.
- This is the largest ongoing cost of the three options.

## 4. Signing with the free Apple account

| Option | How it runs | Catch |
|---|---|---|
| Designed for iPhone | Xcode → My Mac (Designed for iPhone), personal team | the free profile expires after 7 days, so re-run from Xcode weekly; the Mac must be on the team (Xcode does this) *(unverified on this Mac)* |
| Mac Catalyst | Xcode → My Mac (Mac Catalyst), personal team; App Sandbox with user-selected-file and Photos access needs no paid capability | profile lifetime as above, or "Sign to Run Locally" if no provisioned entitlement is needed *(to confirm in step 1)* |
| Native macOS | "Sign to Run Locally" (ad hoc); runs on this Mac with no account | none for one Mac; another Mac or TestFlight needs the paid program |

None of the options needs the paid program for founder-only use on one Mac. TestFlight for Mac would.

## 5. Mac-specific needs

- **Drag and drop:** `.dropDestination(for: URL.self)` on the games list and a game page. It feeds the existing copy
  path in `Import/VideoImporter.swift`: copy, never reference, with security-scoped access balanced.
- **Finder import:** `fileImporter` already exists (`GamesListView.swift:77`) and becomes an open panel. Add
  File → Import Game… (⌘I).
- **Export folder:** File → Export Clips… with a folder chosen once and remembered as a security-scoped bookmark.
  That bookmark is a user-chosen location outside the app, not a library file: it needs wording against "never store
  absolute file URLs" (§7). The default is ~/Movies/SnagPlay.
- **Large files:** a 4K game is 10–20 GB. Import copies it, so check free disk space first (as on the phone). Mac
  exports are faster, and serial exports stay. No background-time limits.
- **Window:** resizable, with a minimum of about 900×600. A `NavigationSplitView` replaces the phone's push navigation,
  used only on the Mac (`horizontalSizeClass == .regular`), so the phone layout doesn't change.
- **Keyboard:** Space play/pause, M mark, ←/→ step 5 s, ⇧←/→ nudge 1 s, ⌘Z undo mark, A/D accept or dismiss a
  moment, ⌘E export.
- **Menus:** File (Import, Export, New Recap), Edit (Undo Mark), Game (Find Moments, Make Reel), View (Show Reviewed).
  Built with SwiftUI `.commands`.

**Main window (text sketch):**
```
┌ SnagPlay ───────────────────────────────────────────────────────────────────────────────┐
│ Games            ⌕ │  vs Edison · Northwood Tournament · Dec 6      [Find Moments] [Make Reel] │
│ ─────────────────  │ ┌───────────────────────────────────────────────┐ ┌─ Moments (27) ───┐ │
│ ▸ Northwood Tourn. │ │                                               │ │ ● 1:04:12 Cheer  │ │
│   vs Edison      ● │ │               video player                    │ │   ✓ Accept  ✕    │ │
│   vs Lakers        │ │       (space play · M mark · ←/→ seek)        │ │ ○ 1:06:32 Loud   │ │
│ ▸ Oct 4 Scrimmage  │ │                                               │ │ ○ 1:08:52 Cheer  │ │
│                    │ └───────────────────────────────────────────────┘ └──────────────────┘ │
│ Drop videos here   │  ▁▂▅▂▁▁▃▇▂▁▁▂▆▃▁  timeline: marks ▲, moments ●, parts │              │
│ to import          │ ─ Clips (16) ──────────────────────────────────────────────────────── │
│                    │ [thumb] 54:10–54:23  [thumb] 1:04:02–1:04:15  …   [Export to Folder…]   │
│ Organizers         │                                                                        │
└────────────────────┴────────────────────────────────────────────────────────────────────────┘
```

## 6. Where the library lives and how footage gets there

- **Library:** the Mac app's own container, `~/Library/Containers/<bundle ID>/Data/`, the same layout as the phone:
  - `Documents/Games`, `Documents/Clips`, `Documents/Organizers`;
  - `Library/Application Support/default.store`;
  - caches under `Library/Caches` (`Models/StorageManager.swift:16-60`).

  Nothing changes in `StorageManager`; the Mac and phone libraries are separate.
- **Retention:**
  - Launch cleanup deletes a part's video 7 days after its clips are made (`StorageManager.swift:504`, `:524`). On an
    admin tool that keeps a season's footage, that is the wrong default: the Mac should keep videos until deleted.
    This needs a decision.
  - `recoverRecordings` (`:575`) must not treat dropped-in files as orphans.
- **From the phone:** AirDrop the game video (or copy it from Photos with Finder or Image Capture), then drag it into the
  Mac window. Videos only.
- **Marks don't travel:**
  - The phone's marks, clips and suggestions stay in the phone's store. On the Mac, re-mark or run Find Moments, which
    is fast there.
  - A later, separate feature could export a game's marks as a small file next to the video. **Not designed here; no
    sync.**

## 7. CLAUDE.md rules that would need a numbered decision

| Rule now | Proposed wording |
|---|---|
| "iOS 17 minimum, Swift 5 language mode, SwiftUI + SwiftData, iPhone only, no third-party dependencies." | "…iPhone app, plus a founder-only Mac Catalyst build (decision 0040). The iPad device family is enabled only because Catalyst requires it; no iPad layouts, testing or release." |
| Non-goals: "Android/iPad/Watch" | "Android, iPad layouts, Watch. Mac exists only as the founder's admin tool (0040)." |
| "single app target + unit-test target" | Unchanged with Catalyst. Native macOS would need "plus a macOS target sharing Models/Processing/Services". |
| "Automated builds and tests use the 'Courtside Tests' Simulator" | "…and, for Mac changes, also `-destination 'platform=macOS,variant=Mac Catalyst'`." |
| "Never store absolute file URLs." | "…except the Mac export folder, stored as a security-scoped bookmark in settings, never in a model." |
| Retention (0004 / 0022 7-day video cleanup) | "On the Mac, game videos are kept until the founder deletes them." |
| Capture ownership | Unchanged; "Record Game" is hidden on the Mac. |
| "The app stays private" | Unchanged; the Mac build is never distributed. |

## 8. Recommendation

| Option | Size | Gets you | Leaves |
|---|---|---|---|
| Fix Designed for iPhone | **small** (an hour, one file) | no sideways window | phone-sized, touch UI, no folder export, videos deleted after 7 days |
| **Mac Catalyst** | **medium** (about 1–2 weeks of sessions) | the whole app on the Mac from one codebase: resizable window, menus, keys, drag in, export to folder | a slightly iPad-like feel; adds the iPad family |
| Native macOS | **large** (several weeks, then ongoing double UI work) | the most Mac-like app | two UIs, 13 shared files ported off UIKit, test duplication |

**Recommend Mac Catalyst.**
- It keeps the single folder-synced target, one test suite and the one export path (`ClipExtractor`).
- All of Processing (Find Moments, clips, reels, branding) runs unchanged, so the Mac makes the same videos as the
  phone.
- The phone layout stays as it is; the Mac window is added beside it.
- The cheap orientation fix is worth folding into step 1 anyway.

**First 3 steps**
1. **Turn it on, change nothing visible.**
   - Accept 0040 and update CLAUDE.md.
   - Enable Mac Catalyst (iPad family), "Scaled to match iPad".
   - Gate orientation, brightness, haptics and recording on `targetEnvironment(macCatalyst)`.
   - Keep game videos on the Mac.
   - Get the full suite green on both destinations with zero warnings, then launch it on the Mac and import one video.
2. **The Mac window.** `NavigationSplitView` (games, game, moments and clips), drag-and-drop import, menus and keyboard
   shortcuts. Phone views are reused inside it.
3. **Export to a folder.** Choose a folder once, export clips, reels and recaps with branding through `ClipExtractor`,
   and reveal them in Finder.

**Main risks**
- **iPad as a side effect.** Enabling the iPad family makes iPad builds possible. Keep them out of scope by decision,
  not code.
- **SwiftUI on Catalyst quirks.** Sheets, full-screen covers and the review screen's sideways full-screen mode need
  Mac-specific handling.
- **Footage safety.** The 7-day cleanup and recovery logic were written for the phone. A wrong default on the Mac
  deletes a season of video: the one unforgivable bug.
- **Free-account signing:** the 7-day profile, and a separate Catalyst bundle ID and container. Confirm in step 1.
- **Disk:** a season of 4K games is hundreds of GB. Show free space and per-game sizes.

## Extras (not built)
- Export or import a game's marks with the video (a small file next to it), still with no sync.
- "Optimize Interface for Mac" instead of iPad scaling, for native-sized controls.
- Spacebar quick-look of clips; a contact sheet of a game's clips.
- Batch export of a whole tournament's recaps.
- Keep the Mac awake during long exports.
