# 0042 — Vertical (9:16) in the Mac's folder exports

**Status:** Accepted · 2026-12-15 (founder's "Mac step 4, Vertical (9:16) in folder exports" brief). Part of the Mac
admin tool ([0040](0040-mac-admin-app.md)), extending the export folder ([0041](0041-mac-export-folder.md)). Built on
`feature/mac-vertical-export`.

## Why
The founder exports finished organizer videos from the Mac into the export folder. Until now a folder export of clips
was Original (16:9) only, so a Vertical for posting meant going back to the phone. He needs Vertical from the Mac too.

## Decision
### Format choice (Mac only)
- The folder export sheet has a **Format** choice: **Original (16:9)**, **Vertical (9:16)** or **Both**. It applies to
  one clip, the selected clips and all of a game's clips.
- **Remembered** like the reel format: `FolderExportSettings` (`lastFolderExportFormat` in `UserDefaults`). Original is
  the default until another is picked.
- The sheet says which format is being made and how many files ("Makes 6 files: an Original and a Vertical (9:16) of
  each clip…"). Progress counts files ("Making file 3 of 6 (Vertical)…").

### Vertical framing, per clip, without asking
Vertical is the phone's Vertical: `ExportPlan` with `.vertical`, rendered by `ClipExtractor` at 1080×1920, re-encoded
and serial. It carries the same label, SnagPlay mark, end card and Export quality as the phone's Vertical (0037).
- **A landscape clip with stored aim points** (an `AimTrack`, set on the phone or the Mac, by hand or by auto-follow)
  uses them, read onto the exported file's timeline exactly as the phone's framing editor reads them
  (`AimTrack.fileKeys(on:)`).
- **The zoom is Medium** (0032), held to what the clip's resolution allows. Clips have no stored zoom today: the phone's
  editor keeps its zoom only for the export in progress. So "at its stored zoom if there is one" always lands on Medium.
  Storing the zoom would be a schema change; it is not made here. For 1080p and 4K footage Medium is also where the
  phone's editor starts, so a clip with stored points comes out as the phone would export it unchanged (tested).
- **A landscape clip with no stored aim follows the action** (0033), as a 9:16 reel does. It uses the clip's saved
  motion scan, or scans the clip first and saves the scan for next time. The sheet shows "Finding the action… clip 3 of
  8", counting only the clips that need a scan. If a scan fails, that clip is centered, and the result says so, naming
  the clips. Nothing is stored on the clip: auto-follow in a batch never writes aim points, as in a reel.
- **A portrait clip is fitted**, as on the phone's Vertical (no framing).
- **Slow-mo:** a clip exported with its slow-mo version showing uses that file. Its stored points are converted onto the
  slow-mo timeline, as on the phone.

### One framing implementation (the refactor)
The reel's auto-follow lived in a private method of `ReelSession`. The smallest refactor moved it, unchanged, into
`Services/AutoFollowBatch.swift`. It does three things:
- loads the saved scans, and scans in order the clips that have none, numbered among those only;
- frames each clip at Medium, following the scan;
- frames each clip at Medium from its stored points.

`ReelSession` and `FolderExportSession` both call it. The phone's stored-point conversion moved from
`ClipExportSession`'s init to `AimTrack.fileKeys(on:)`, which the folder export also uses. Tests show that:
- a 9:16 reel's clip gets the same framing and aim path as the old code produced;
- the phone's Vertical plan for a clip with stored points is the plan the old code built;
- the existing reel, auto-follow and phone export tests pass unchanged.

### Files
Folder behavior is unchanged from 0041. Vertical files end in " - Vertical" ("vs Eagles - 12.04 to 12.19 -
Vertical.mov"), and the name is shortened first so the ending always fits. Both writes two files per clip, Original
then Vertical. The free-space check counts both. The cache key carries the format, framing and aim, so an Original and
a Vertical never reuse each other's file (tested). Cancel or failure removes only the files this export wrote,
including an Original already copied in when the Vertical is cancelled. A cancel during the scan writes nothing (scans
already finished stay saved: they are app data, as for reels).

## Not built
- **"Frame it…" on the Mac clip screen** (hand framing before a single export). The phone's framing editor
  (`VerticalFramingEditor` in `ExportSheet.swift`) is private to the phone's sheet, and its button saves to Photos
  through `ClipExportSession`. Its zoom isn't stored on the clip, so a folder export couldn't pick it up afterwards.
  Reusing it would need more than a small change (a folder destination for `ClipExportSession`, or a shared editor
  view), so per the brief it is listed as an extra. Hand-set points from the phone are used.

## Known limits
- The zoom is always Medium; a zoom chosen on the phone isn't stored, so it isn't reused.
- Auto-follow points made during a folder export aren't saved to the clip (only the scan is), as with reels.
- The 4K timing in `docs/testing/simulator-verification.md` is on synthetic clips (plain court, one moving block),
  which encode faster than real footage. Real 4K clips will take longer per render.
