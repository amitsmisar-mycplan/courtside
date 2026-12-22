# Local video-ranking models

Private review prototype for decision [0049](../decisions/0049-audio-first-video-ranking.md).
The app bundles about 70 MiB of model packages. It does not download models or call an API.
No research environment, weights, labels, video or app-library data were changed to build them.

- `MomentVerifier`: frozen torchvision S3D features and the retained local linear head.
  [Conversion record](moment-verifier-conversion.json). Three synthetic inputs agree with
  Torch to a maximum score error of 0.000000077. This is numerical parity, not accuracy.
- `HoopLocator`: retained locally adapted D-FINE detector, rim-class output only.
  [Conversion record](hoop-locator-conversion.json). Three training-frame inputs agree
  with the original ONNX runtime within 0.000245 logits / 0.000128 normalized box coordinates.
- BSD/Apache notices accompany the packages in app resources. Retained research provenance
  does not establish general production-distribution or pretrained-dataset rights.

## Reproduction

Use a separate conversion environment, not the retained research environment. Verified tooling:
Python 3.9, torch 2.7.0, torchvision 0.22.0, coremltools 8.3, numpy 1.26.4; for the detector,
onnx 1.19.1, onnx2torch 1.5.15 and onnxruntime 1.19.2. The converter warns that torch 2.7 is newer
than its tested version. Unsupported ONNX operators were expressed as equivalent native
operations; parity was checked after saving the resulting package. No retraining occurred.

`convert_s3d.py` takes a local research directory and destination package. `convert_hoop.py`
takes a local retained ONNX file, destination package and at least three local RGB/255
`[1,3,640,640]` float32 `.npy` inputs. Both scripts pin source hashes and perform parity checks.
Run scripts from [scripts/models](../../scripts/models/). Python dependencies are developer
conversion tools only, not app dependencies. Never add source video or input tensors to Git.

`smoke_runtime.swift` compiles together with the two app processing files and accepts the
retained development manifest, locator package and verifier package. It reads the first
sequence in each of three distinct training clips, without changing media or labels.

## Initial 2026-12-22 native runtime smoke check (before anchoring revision)

| Training sequence | Frames localized/tracked | Verifier score | Outcome |
|---|---:|---:|---|
| E01_dec03_184410, first sequence | 16/16 | 0.000402831 | No boost |
| E02_dec05_124727, first sequence | 16/16 | 0.000000815 | No boost |
| E03_dec05_125502, first sequence | 11/16 | Not run | Audio-only fallback |

The retained development-manifest timestamps were supplied for this smoke check; it does not
test the production audio-relative window selection. This checks the Mac-hosted native decode → automatic detector/track → crop → normalized tensor
→ Core ML verifier path. It does not establish correct hoop selection, event coverage, ranking
precision, improvement over audio, or iPhone performance. No positive ranking was produced in
these three sequences. Frozen S3D was trained with manually assisted crops and centered times;
automatic crops, resizing and audio-relative timing introduce an unmeasured distribution change.
Do not interpret eligibility or historical 75% conditional precision as product accuracy.

## Corrected anchoring regression

The subsequent `s3d-20261221-dfine2` preparation retains both model packages unchanged.
Using production CPU/GPU configuration and ±0.04-second decode tolerance, the same E01/E02/E03
sequences each localized 15/16 frames (the first waits for confirmation, then is filled).
Automatic scores were **0.7831873298 / 0.0008679586 / 0.0006258269** respectively: E01 receives
a narrow boost, E02/E03 do not. All final crops were visually checked against reference crops.
See [the regression evidence and limits](../testing/video-ranking-review.md#hoop-anchoring-regression--2026-12-22).
The smoke script now explicitly uses those production settings and rejects off-time decoding.
The initial table above used default decode tolerance and model compute units; it remains a
historical record, not a directly controlled score comparison. No held-out accuracy claim.
