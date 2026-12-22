# 0048 — Zoom choice for vertical reels and recaps

**Status:** Local commit approved, 2026-12-22; manual acceptance pending. Extends
[0038](0038-highlight-reel.md) and [0043](0043-vertical-zoom-wide-court.md).

## Behavior

When Format is 9:16, Make Reel and Make Recap show a Zoom menu: Wide / Medium /
Tight. Wide is the initial choice. The last choice is remembered across reels and
recaps on that installation, independently of format and Mac folder-export zoom.
Missing or unknown stored values fall back to Wide. Switching to 16:9 hides Zoom
and leaves the choice ready for the next vertical reel; 16:9 still fits the whole clip.

Each landscape segment passes that preset through the existing AutoFollowBatch
helper. Resolution limits use the closest available wider preset. Portrait clips
remain fitted. Existing motion scans are reused; changing zoom does not replace
them or modify the analyzer. Failed scans retain the existing centered fallback.
The original or selected slow-motion file determines the dimensions and timeline.

This applies to iPhone Save/Share and Mac reel/recap folder export through the same
ReelSession and ClipExtractor path. Labels, player banners, music, cards and clip
order are unchanged. No model migration, new tracking, per-clip zoom, saved reel,
source-video edit or Antigravity research change is included. Reels continue their
existing automatic framing behavior rather than using stored manual aim points.

## Validation

Tests exercise default/persistence, both reel kinds and all presets, cached scans,
16:9 and portrait bypass, 720p slow-motion fallback with overlays/audio retained,
and decoded pixels from actual exports. Existing Medium compatibility coverage
now requests Medium explicitly. See the current verification record in
[simulator verification](../testing/simulator-verification.md).

The earlier Wide framing evaluation motivates this default; this change makes no
new detection-accuracy or real-game framing-success claim. Physical-phone and
founder visual acceptance remain separate from automated tests.
