# 0041 — Mac export folder, and reels open on 16:9

**Status:** Accepted · 2026-12-14 (founder's "Mac step 3, export to a folder, wide recaps, window polish" brief). Part of
the Mac admin tool ([0040](0040-mac-admin-app.md)). Built on `feature/mac-export`.

## Why
The founder makes videos for tournament organizers on the Mac. Until now the Mac exported the phone's way, through the
share sheet or Photos. He needs finished files in a folder he can hand over. Reels opened on 9:16, which crops the sides
of landscape court footage; for organizers 16:9 is the right start.

## Decision
### Export folder (Mac only, `Platform.exportsToFolder`)
- **One folder, picked once.** The folder picker starts in ~/Movies/SnagPlay, which the app creates when the picker
  opens. It's reached from Settings ("Export folder"), File > Choose Export Folder…, and from any export when no folder is
  set. It can be changed at any time.
- **Kept as a security-scoped bookmark in settings** (`ExportFolder.bookmarkKey` in `UserDefaults`), never in a model.
  This is the one exception to "never store absolute file URLs", added to CLAUDE.md. A bookmark that can't be resolved,
  or a folder that was deleted or is on a disconnected drive, asks again: the export screen says why and offers
  "Choose Export Folder…". It never fails silently. A stale bookmark, meaning the folder was moved or renamed and can
  still be found, is saved again. Each start of security-scoped access is balanced by a stop.
- **One small service:** `Services/ExportFolder.swift`. It holds the bookmark, access, free space, names, and placing
  files without overwriting. `StorageManager` still builds every URL for the app's own files. `ExportFolder` is the only
  other code that touches a URL outside the app, and the only one it touches is the export folder.
- **Entitlements, Mac only** (`CourtsideMac.entitlements`; the iPhone build has none of these):
  - `com.apple.security.files.bookmarks.app-scope`: keeping the security-scoped bookmark.
  - `com.apple.security.assets.movies.read-write`: creating ~/Movies/SnagPlay, so the picker can start there.
  - `com.apple.security.files.user-selected.read-write` (already there from step 1) covers writing to the picked folder.

### Export to Folder (Mac only)
- **Replaces Save to Photos and Share on the Mac:**
  - one clip from the clip screen (its slow-mo version when that's showing);
  - one clip from a clip's context menu in the game page;
  - the selected clips (Select in the clips area), or all of a game's clips (Export All…, or File > Export Clips…,
    which exports the selection if there is one);
  - a reel or a recap, from Export to Folder on the reel screen.
- **The phone's plan and pipeline:** each clip uses the phone's Share plan, `ExportPlan` Original. The game label,
  SnagPlay mark, end card (picked in the export sheet, remembered as on the phone) and Export quality apply as on the
  phone ([0021](0021-labelled-exports.md), [0037](0037-organizer-branding.md)). Every render goes through `ClipExtractor`,
  one at a time. Reels and recaps use their existing `ReelPlan` and `ClipExtractor.exportReel`
  ([0038](0038-highlight-reel.md)). A clip with nothing drawn on it is copied as it is, which is what Share does on the
  phone. A labelled copy already cached is reused, as on the phone.
- **Files:**
  - A subfolder per game, named with its title and date: "Eagles vs Lakers 2026-11-01".
  - Clips are named "Eagles vs Lakers - Part 2 - 12.04 to 12.19". The part appears only when the game has several, and
    "- Slow Mo" is added for the slow-mo version. Times use a dot because Finder shows a colon as a slash.
  - A reel is named for its opening title ("Reel" when there is none) and goes in its game's subfolder. A recap ("Recap"
    when untitled) goes at the top of the export folder, since it spans games.
  - Names are cleaned for Finder: no slashes or colons, no control characters, no leading dots, at most 120 characters.
  - An existing file is never replaced: the next free name gets a number ("… 2.mov").
- **Nothing partial, nothing left behind:**
  - Each file is copied in under a hidden temporary name and renamed only when it is whole.
  - The render in tmp/Exports is removed after the copy; only files this export made are removed.
  - A cancelled or failed export removes every file it had already copied in, and any game subfolder it created that is
    now empty. Nothing else in the folder is touched.
- **Free space** at the folder's drive is checked before anything is made: about 1.5× the source files plus 20 MB. When
  it won't fit, the export says so plainly ("this needs about X and its drive has Y free").
- **Show in Finder** opens the folder holding the exported files (the game's subfolder) in Finder. Selecting the files
  themselves needs `NSWorkspace`, which Mac Catalyst only reaches through a separate AppKit bundle; that's more than a
  small change, so this uses the fallback the brief allowed.
- The phone's Save to Photos and Share paths are unchanged.

### Reels and recaps open on 16:9 (phone and Mac)
- The reel screen now opens on 16:9 (`ReelSettings.defaultFormat = .wide`) instead of 9:16. The last choice is
  remembered in settings (`lastReelFormat`) and used for the next reel or recap.
- This is a default change only. Neither format's composition changes. 9:16 still frames each clip at Medium and follows
  the action.

### Window polish (Mac only)
- **The detail's header stays put.** It used to scroll with the page, so the game's stats line slid under the window's
  title bar and showed faded behind it. The header is now a fixed band above the scrolling page:
  - title and score;
  - one stats line ("Dec 8, 2026 · 28:55 · 43 marks · 10.27 GB · 561.2 GB free on this Mac") at subheadline size
    instead of caption;
  - Find Moments, Make Reel, Add Video… and Edit, which shrink to icons when the window is narrow.
- **Edit moved out of the toolbar into the header.** As a toolbar button it floated over the Moments panel when the page
  scrolled. The duplicate title in the bar is blanked; it's kept only for the clip screen's Back button.
- **The window's own title is hidden** (`titlebar.titleVisibility = .hidden`). It was drawn faintly as "Games" over the
  detail column, beside the window controls. Each column already shows its own title.
- **The Moments panel is a card:** a background with its own edge, a divider under its title row, and full-strength text
  for its explanations, which wrap instead of being clipped.

## Alternatives considered
- **A second export path for the Mac** (a Mac-only composition): rejected; CLAUDE.md allows only `ClipExtractor`.
- **Save the folder's path as text:** a sandboxed app loses access to a plain path after relaunch; it needs the bookmark.
- **Keeping files from a cancelled multi-clip export:** rejected for now; the brief asks that a cancelled export leave
  nothing. Each finished file is whole, so keeping them would be a small change if wanted.
- **Revealing the files in Finder via an AppKit plug-in bundle:** a second bundle and target for one button; not built.

## Known limits
- ~~Folder exports of clips use Original framing. Vertical with zoom and aim is still on the phone's Save to Photos only.~~
  Lifted by [0042](0042-mac-vertical-folder-export.md): folder exports offer Original, Vertical or Both, with Vertical
  framed from stored aim points or auto-follow.
- The free-space figure is an estimate; a full drive during the copy fails cleanly and removes what was copied in.
- Show in Finder opens the folder rather than selecting the files.
