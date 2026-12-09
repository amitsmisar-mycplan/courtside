# 0040 — A Mac version as the founder's admin tool (Mac Catalyst)

**Status:** Proposed · 2026-12-09. Not accepted; nothing is built. Feasibility and options are in the
[spike](../spikes/mac-app.md). Would change the spec's "iPhone only" and CLAUDE.md's iPad non-goal.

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
- **Never distributed.** The Mac build runs from Xcode on the founder's Mac with the free account.

## Proposed CLAUDE.md wording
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

## Open for the founder
- Accept Catalyst, or only the small Designed-for-iPhone fix for now?
- Is enabling the iPad family (unused) acceptable?
- Default export folder (proposed: ~/Movies/SnagPlay).
