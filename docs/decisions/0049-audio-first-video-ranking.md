# 0049 — Audio-first Find Moments with optional video ranking

Approved 2026-12-22 for a private founder-review build from ff0c3cb. After reviewing the
anchoring results and test limitations, the founder authorized a branch commit/push and draft
PR. Merge and production acceptance remain pending.

## Behavior

Existing crowd/loudness detection remains the candidate generator. Save its complete results
before optional video work. Neither model rejection nor uncertain crops remove a suggestion,
change its time/audio score, accept it, make a mark, export footage, or alter a source file.
Video supports review priority only: “Suggested first” moves positively supported moments
forward, preserving chronological order within each group. “Time order” restores the old list.
Accept, Dismiss, Undo and navigation share the same ordered list. Old results stay chronological
until Scan Again. Accepted/dismissed suggestions remain untouched.

Stop/background expiration during audio preserves the existing resume behavior. During video,
stop keeps the completed audio results and discards that stage's pending evidence. Decode,
model-load and inference errors fall back to the completed audio list. A normal resource-limit
exit may retain completed evidence. Missing model is a supported audio-only fallback.

## Runtime and preparation

Native Vision, Core Graphics, AVFoundation and Core ML only; no app Python, third-party runtime,
network calls, training, uploads, model downloads or API charges. Exception to the original
computer-vision non-goal is limited to this ranking stage.

Frozen torchvision S3D KINETICS400_V1 features + existing train-standardized linear head,
converted with float32 precision. Threshold stays 0.7740465998649597. It is an evidence score,
not a calibrated probability. Checkpoint hashes and synthetic conversion parity are in
[the conversion record](../models/moment-verifier-conversion.json). Reproduce with
[scripts/models/convert_s3d.py](../../scripts/models/convert_s3d.py); inputs remain outside Git.
The retained research preparation was manually assisted and does not establish accuracy of
this automatic pipeline. No new 50% coverage, 80% precision or 75% accuracy claim is made.

Automatic preparation uses the retained locally adapted D-FINE ONNX detector, converted to
Core ML without further training. Rim-class confidence remains >= 0.65. Preparation version
`s3d-20261221-dfine2` searches the whole frame, four overlapping 62.5% views and a fixed 3×3 grid.
No reference coordinates, labels, scoreboard readings or verifier scores guide localization.
During renewal, views must contain the prior rim plus a one-rim-width margin. Across scales,
overlapping (IoU > 0.5) or near-concentric proposals are consolidated before association.
A visible elongated rim (width/height 2.5–8) with red/orange pixels is required: at least 15%
of its integer bounding patch has R > 65, R > 1.2G and R > 1.2B. This is a conservative new
appearance guard, not a change to either frozen model or its confidence threshold. Neutral
floor lines and near-square patches cannot anchor a track; non-red rims may abstain.

Two compatible consecutive detections establish the initial anchor. Frame-to-frame scale
ratio 0.7–1.4 and displacement <= one rim width prevent silent switches. A competing nearby
box within 0.15 confidence causes abstention. The strongest hypothesis does not necessarily
identify the active basket. Vision tracks a tighter static surround above the rim (4 rim
widths wide, 2.5 high), with unchanged confidence >= 0.7. Every fourth frame or on tracking
loss, fresh detector validation is mandatory: failure clears the anchor instead of retaining
a high-confidence visual track. Flat frames and dimension changes reset validation.

The 12-frame visibility gate remains an automated proxy, not human-confirmed hoop visibility.
A sequence that changes to an incompatible anchor is rejected before filling missing boxes.
Background locks remain possible: signs and uniforms can be red and elongated too. A local
Vision backboard-rectangle probe was unreliable on E01's transparent board and is not shipped.
The locator takes square 640 RGB/255 input and returns normalized cx/cy/width/height boxes.
Provenance and three-frame conversion parity are in [the locator record](../models/hoop-locator-conversion.json).
Sixteen frames at 10 Hz are sampled around fixed centers 1, 2.5 and 4 seconds
before each audio peak. At least 12 localized frames are required; up to four missing boxes
use the nearest valid box, matching the research visibility rule. Upright decoded images,
resolution-scaled square crops, RGB channel/time layout and frozen normalization feed S3D.
Video is decoded at up to 960 pixels on its long edge. Resize implementation and automatic
localization differ from the OpenCV research preparation and need footage validation.

Serial utility-priority work, at most 12 strongest audio candidates and three windows each,
with a 60-second cooperative deadline checked between detector views, frames and windows, and thermal checks
between candidates. A current decode/inference cannot be preempted; this is not a strict
60-second wall-clock guarantee. Bounded arrays are released between windows. Native runtime
uses CPU/GPU; iPhone latency, memory, heat and battery remain device acceptance gates.

## Persistence and data safety

Two optional SuggestedMoment fields hold score and pipeline version. Lightweight migration
leaves old suggestions with nil evidence. Unknown versions get no boost. Audio scores are never
rewritten. Research data, local signing configuration, user videos and library are untouched.
No project-file edits: folder-synchronized resources compile the Core ML package automatically.
Torchvision's BSD and the detector's retained Apache-2.0 notices are bundled. This private research build does not establish broader
pretrained-dataset rights or production-distribution readiness.

## Known limits

Camera pans, small hoops, multiple visible hoops, false detections and crowd delay can all cause abstention or incorrect crops. Max-over-three windows
changes the operating point relative to the single manually centered research experiment.
An earlier standalone geometric backboard/orange-rim prototype found 0/16 frames in each of three training sequences
and was replaced, not kept as a fallback. The current color check only validates learned detector proposals. No automatic scoring/statistics. No silent model replacement or retraining. Future models need
new provenance, pipeline version and separate evaluation before shipping.


## Refinement ownership and offline product boundary

Founder direction, 2026-12-22: all further refinement of basket tracking and other basketball
moves/actions belongs in Gemini. This repository workstream owns app integration and verification
of reviewed model versions. Detection must run on the user's phone/in the app without server
round trips. The current frozen model does not learn automatically from additional recordings.

Recommended future improvement cycle: reviewed/labelled footage → Gemini-led training and
separate evaluation → approved, versioned Core ML model → app delivery. This is an offline
training-and-release recommendation, not approval to upload recordings, spend money, train a
new model, or add on-device personalization now. Automatic on-device learning is a separate
future design decision requiring reliable correction labels, resource limits, validation and
rollback. Unreviewed predictions must not be treated as ground-truth training labels.
