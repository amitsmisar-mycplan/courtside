"""Convert retained adapted D-FINE ONNX weights, with no training/downloads.
Python 3.9: coremltools 8.3, torch 2.7, onnx 1.19.1, onnx2torch 1.5.15.
Arguments: trusted local adapted.onnx, destination .mlpackage, at least 3 RGB input .npy files.
Conversion rewrites equivalent operators to work around static-shape converter limitations.
Always verify logits/boxes against ONNX Runtime on separate retained inputs before use.
"""
import sys, pathlib, hashlib
source, destination, *samples = sys.argv[1:]
assert len(samples) >= 3, "At least three retained parity inputs are required"
assert hashlib.sha256(pathlib.Path(source).read_bytes()).hexdigest() == '9a2492ee2019a0a7c1bbb1bf6f42d02e6ee7a5ebd38c41a6a9c941465b1f0b7b'
import onnx
from onnx2torch import convert
import torch
import coremltools as ct
from onnx2torch.node_converters.registry import add_converter
from onnx2torch.utils.common import OperationConverterResult, onnx_mapping_from_node
class GridSample(torch.nn.Module):
    def __init__(self, attrs):
        super().__init__(); self.attrs = attrs
    def forward(self, x, grid):
        return torch.nn.functional.grid_sample(x, grid, mode=self.attrs.get('mode','bilinear'), padding_mode=self.attrs.get('padding_mode','zeros'), align_corners=bool(self.attrs.get('align_corners',0)))
@add_converter(operation_type='GridSample', version=16)
def grid_sample(node, graph):
    return OperationConverterResult(torch_module=GridSample(node.attributes), onnx_mapping=onnx_mapping_from_node(node))
model = onnx.load(source)
# Materialize constant parameters and remove identity aliases for ONNX-to-Torch.
aliases = {}
kept = []
initializers = {t.name: t for t in model.graph.initializer}
for node in model.graph.node:
    for i, name in enumerate(node.input):
        node.input[i] = aliases.get(name, name)
    if node.op_type == 'Constant' and len(node.attribute) == 1 and node.attribute[0].name == 'value':
        tensor = onnx.TensorProto(); tensor.CopyFrom(node.attribute[0].t); tensor.name = node.output[0]
        model.graph.initializer.append(tensor)
    elif node.op_type == 'Cast' and node.input[0] in initializers:
        arr = onnx.numpy_helper.to_array(initializers[node.input[0]])
        arr = arr.astype(onnx.helper.tensor_dtype_to_np_dtype(node.attribute[0].i))
        tensor = onnx.numpy_helper.from_array(arr, name=node.output[0])
        model.graph.initializer.append(tensor); initializers[tensor.name] = tensor
    elif node.op_type == 'Identity':
        aliases[node.output[0]] = node.input[0]
    else:
        kept.append(node)
del model.graph.node[:]; model.graph.node.extend(kept)
print('simplified', len(model.graph.node), flush=True)
import numpy as np
for node in model.graph.node:
    if node.op_type == 'Clip':
        for i in range(1, len(node.input)):
            if not node.input[i]:
                name = 'clip_default_' + str(i)
                node.input[i] = name
                if name not in initializers:
                    tensor = onnx.numpy_helper.from_array(np.array(-3.4e38 if i == 1 else 3.4e38, dtype=np.float32), name=name)
                    model.graph.initializer.append(tensor); initializers[name] = tensor
from onnx2torch.node_converters.matmul import OnnxMatMul
def matmul(self, x, y):
    if y.dim() == 1:
        return (x * y).sum(dim=-1)
    return torch.matmul(x, y)
OnnxMatMul.forward = matmul
torch_model=convert(model).eval()
for module in torch_model.modules():
    if hasattr(module, 'compare_function'):
        module.compare_function = {'greater': torch.gt, 'less': torch.lt, 'less_equal': torch.le, 'greater_equal': torch.ge}.get(module.compare_function.__name__, module.compare_function)
    if isinstance(module, torch.nn.LayerNorm) and not module.normalized_shape:
        module.normalized_shape = tuple(module.weight.shape)
x=torch.zeros(1,3,640,640)
with torch.no_grad():
 print([v.shape for v in torch_model(x)],flush=True)
 traced=torch.jit.trace(torch_model,x)
converted=ct.convert(traced,inputs=[ct.TensorType(name='pixels',shape=x.shape)],outputs=[ct.TensorType(name='logits'),ct.TensorType(name='boxes')],minimum_deployment_target=ct.target.iOS17,compute_precision=ct.precision.FLOAT32)
converted.save(destination)

# Recheck the actual saved package against the original runtime, not just the traced graph.
import onnxruntime as ort, json
original = ort.InferenceSession(source, providers=['CPUExecutionProvider'])
converted = ct.models.MLModel(destination, compute_units=ct.ComputeUnit.CPU_AND_GPU)
checks = []
for index, sample in enumerate(samples):
    pixels = np.load(sample)
    logits, boxes = original.run(None, {'pixel_values': pixels})
    actual = converted.predict({'pixels': pixels})
    check = dict(input=index + 1,
        logits_max_error=float(np.max(np.abs(logits - actual['logits']))),
        boxes_max_error=float(np.max(np.abs(boxes - actual['boxes']))))
    assert check['logits_max_error'] < 0.01 and check['boxes_max_error'] < 0.001, check
    checks.append(check)
pathlib.Path(destination).with_suffix('.parity.json').write_text(json.dumps(checks, indent=2) + '\n')
