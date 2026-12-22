# 0047 — Direct vertical sharing on iPhone

Date: 2026-12-21. Status: implemented; founder approved branch push on 2026-12-21.

## Decision

On iPhone, a clip's Share button opens Original / Vertical using the existing
export sheet. Landscape Vertical opens the existing framing editor, with Wide /
Medium / Tight, aim points and the existing motion-based Auto-follow. Portrait
footage uses the existing fitted vertical export. Share Vertical prepares the
video locally and opens the iOS share sheet, without first saving to Photos or
requesting Photos permission.

`ClipExportSession` now has a destination, defaulting to Photos for existing
callers. `ClipExtractor`, `ExportPlan` and `SystemFileSharing` remain the export
and handoff implementations. The selected original or slow-motion file is used;
slow motion is not applied a second time. Labels, optional player banners,
watermark, end card and export quality use the existing pipeline and settings.

Sharing reads saved clip aim points but keeps framing edits session-local.
Existing Save to Photos aim persistence is unchanged. Originals, game parts,
marks, clips and saved aim metadata are not replaced or deleted. Existing motion
scan and Original-export caches may still be used; these are derived caches.

A new Vertical share file survives until the system activity closes, then is
removed. Existing cache-owned exports are never removed by the sharing session.
Cancellation removes only that operation's temporary render. Repeated taps cannot
start overlapping exports. Closing the share sheet is reported as “Share sheet
closed,” not a claim that a recipient received the video.

## Scope

Single-clip iPhone sharing only. Mac folder export, multi-clip sharing, reels,
source retention, scoring and basket-detection experiments are unchanged.
Antigravity research remains in the original checkout; this work is isolated on
`codex/iphone-vertical-sharing` from main `161211e`.

## Verification

See the dated direct vertical sharing entry in
[simulator verification](../testing/simulator-verification.md).
Physical-phone sharing and founder visual acceptance remain separate checks.
