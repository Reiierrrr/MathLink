"""Independent inference check on exported bytes, including sparse accumulation."""
import numpy as np, pathlib, json, hashlib
S,H,K=12,2560,21
root=pathlib.Path(__file__).resolve().parents[1]
def read_net(path):
    arrays=[]
    with path.open('rb') as f:
        assert f.read(4) in (b'MLR4',b'MLR5')
        for a,b in ((256,H),(H,K)):
            bias=np.fromfile(f,'<f4',b*S)
            scale=np.fromfile(f,'<f4',a*S*S).reshape(a*S,S,1)
            q=np.fromfile(f,'i1',a*S*b*S).reshape(a*S,S,b)
            assert np.all(np.isfinite(bias)) and np.all(np.isfinite(scale)) and scale.min()>0
            arrays.extend([(q*scale).reshape(a*S,b*S),bias])
        assert f.read(1)==b''
    return arrays
def forward(net,x):
    w,b,o,c=net
    return ((np.maximum(x@w+b,0)@o)+c).reshape(len(x),S,K)
if __name__=='__main__':
    p=root/'MathInk.swiftpm/Sources/Resources/RowNet.bin'
    r=json.loads((root/'ML/validation.json').read_text())
    assert r['sha256']==hashlib.sha256(p.read_bytes()).hexdigest()
    net=read_net(p)
    assert sum(a.size for a in net)==r['parameters']>100_000_000
    case=json.loads((root/'ML/parity.json').read_text())
    x=np.zeros((S,256),'f')
    for i,px in enumerate(case['pixels']):x[i,px]=1
    h=x.ravel()
    for w,b in (net[:2],net[2:]):
        a=b.copy()
        for j in np.flatnonzero(h>0):a+=h[j]*w[j]
        h=a
    names=''.join(r['vocabulary'][j] for j in a.reshape(S,K).argmax(1)[:len(case['pixels'])])
    assert names==case['text']
    np.testing.assert_allclose(a,case['logits'],atol=0.001,rtol=0.0001)
    print('PASS',r['parameters'],'parameters and quantized row parity',case['text'])
