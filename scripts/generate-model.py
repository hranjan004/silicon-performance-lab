"""Create a deterministic, locally generated convolution workload; no downloaded model."""
import json
from pathlib import Path
import numpy as np
import coremltools as ct
from coremltools.converters.mil import Builder as mb
ROOT = Path(__file__).resolve().parents[1]
rng = np.random.default_rng(142)
weights = [rng.normal(0, (32*9)**-.5, (32,32,3,3)).astype(np.float32) for _ in range(4)]
@mb.program(input_specs=[mb.TensorSpec(shape=(1,32,64,64))], opset_version=ct.target.macOS13)
def workload(x):
    for i,w in enumerate(weights):
        x = mb.conv(x=x, weight=w, pad_type='same', name=f'conv_{i}')
        x = mb.relu(x=x, name=f'relu_{i}')
    return x
model = ct.convert(workload, convert_to='mlprogram', minimum_deployment_target=ct.target.macOS13,
                   compute_precision=ct.precision.FLOAT16,
                   inputs=[ct.TensorType(name='x',shape=(1,32,64,64),dtype=np.float32)],
                   outputs=[ct.TensorType(name='output',dtype=np.float32)], skip_model_load=True)
model.short_description = 'CSE142 extension: deterministic four-layer convolution benchmark, not a trained model'
path=ROOT/'models/ConvWorkload.mlpackage'
model.save(str(path))
(ROOT/'models/model-info.json').write_text(json.dumps({'seed':142,'input_shape':[1,32,64,64],
 'layers':4,'channels':32,'kernel':[3,3],'precision':'FP16 internal / FP32 I/O',
 'nominal_flop_per_prediction':4*2*64*64*32*32*9,
 'note':'Nominal convolution work includes padded positions; not measured device instruction count.',
 'coremltools':ct.__version__,'numpy':np.__version__},indent=2)+'\n')
print(path)
