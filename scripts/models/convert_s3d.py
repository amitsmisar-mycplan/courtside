"""Convert the frozen research verifier; never trains or downloads weights.
Run in Python 3.9 with torch 2.7.0, torchvision 0.22.0, coremltools 8.3, numpy 1.26.
Arguments: research directory, destination .mlpackage. Local trusted checkpoints only.
"""
import hashlib
import json
import pathlib
import sys
import numpy as np
import torch
from torchvision.models.video import s3d
import coremltools as ct

root, output = map(pathlib.Path, sys.argv[1:])
backbone = root / 'model_provenance/torch_cache/checkpoints/s3d-d76dad2f.pth'
head_path = root / 'training/frozen_linear_head.pt'
assert hashlib.sha256(backbone.read_bytes()).hexdigest() == 'd76dad2f4b2a6701ad7f64e85b294b2d1989f1ea0d3f8b240446ed2152850bbb'
assert hashlib.sha256(head_path.read_bytes()).hexdigest() == 'a60c8c98a0b2876dbcb383e42d702bdeea9378ab0481197a0bbbb8a87b0fe7c4'
head = torch.load(head_path, map_location='cpu', weights_only=False)

class Verifier(torch.nn.Module):
    def __init__(self):
        super().__init__()
        self.backbone = s3d(weights=None).eval()
        self.backbone.load_state_dict(torch.load(backbone, map_location='cpu', weights_only=True))
        self.head = torch.nn.Linear(1024, 1)
        self.head.load_state_dict(head['head_state_dict'])
        self.register_buffer('mean', torch.as_tensor(head['mean_train']).float())
        self.register_buffer('std', torch.as_tensor(head['std_train']).float())
    def forward(self, frames):
        features = self.backbone.avgpool(self.backbone.features(frames)).flatten(1)
        return torch.sigmoid(self.head((features - self.mean) / (self.std + 1e-6)))

torch.set_num_threads(4)
torch.manual_seed(49)
model = Verifier().eval()
x = torch.randn(1, 3, 16, 224, 224)
with torch.no_grad():
    traced = torch.jit.trace(model, x)
converted = ct.convert(traced, inputs=[ct.TensorType(name='frames', shape=x.shape)],
    outputs=[ct.TensorType(name='evidence')], convert_to='mlprogram',
    minimum_deployment_target=ct.target.iOS17, compute_precision=ct.precision.FLOAT32)
converted.short_description = 'Frozen S3D + local linear head; optional moment ranking, not basket confirmation.'
converted.user_defined_metadata['threshold'] = str(head['tau_star'])
converted.save(str(output))
checks = []
for name, sample in [('zero', torch.zeros_like(x)), ('seed49', x), ('constant', torch.ones_like(x) * 0.25)]:
    with torch.no_grad():
        reference = float(model(sample).item())
    actual = float(converted.predict({'frames': sample.numpy()})['evidence'].flatten()[0])
    checks.append(dict(input=name, torch=reference, coreml=actual, error=abs(actual-reference)))
assert max(r['error'] for r in checks) < 0.001, checks
report = dict(backbone_sha256=hashlib.sha256(backbone.read_bytes()).hexdigest(),
    head_sha256=hashlib.sha256(head_path.read_bytes()).hexdigest(), threshold=float(head['tau_star']),
    parity=checks, scope='Synthetic conversion parity only; not detection accuracy or device performance.')
output.with_suffix('.json').write_text(json.dumps(report, indent=2) + '\n')
print(json.dumps(report, indent=2))
