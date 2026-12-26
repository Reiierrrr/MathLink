"""Compare quantized equation heads on validation rows, including full vocabulary.
Use installed Swift weights, loaders and forward paths identical to training."""
import base64, re, json, sys, ctypes
from pathlib import Path
import numpy as np
from scipy.special import softmax
import train8, train12
from train8 import root,offsets,K

def read(src,info):
    data=base64.b64decode(''.join(re.findall(r'"([A-Za-z0-9+/=]+)",',src)),validate=True)
    w=[];p=4
    for a,b in info['shapes']:
        bias=np.frombuffer(data,'<f',b,p);p+=4*b
        scale=np.frombuffer(data,'<f',b,p);p+=4*b
        q=np.frombuffer(data,'i1',a*b,p).reshape(a,b);p+=a*b
        w.extend([q*scale,bias])
    assert p==len(data)
    return w

def run(d):
    prev,new=(root/'MathInk.swiftpm/Sources/Math/EquationWeights.swift').read_text().split('// P12 model follows')
    meta=json.loads((d/'meta8.json').read_text())
    v=np.load(d/'strokes8.npz')
    ix=np.array([r[2]=='val' for r in meta])
    n=np.array([r[4] for r in meta],'i')
    m=np.array([r[5] for r in meta],'i')
    x=train8.feat(v['ink'][np.repeat(ix,n)],n[ix])
    y=v['y'][np.repeat(ix,m)];r=v['r'][np.repeat(ix,m)]
    n,m=n[ix],m[ix]
    align=ctypes.CDLL(str(d.resolve()/'align8.so')).align8
    align.argtypes=[ctypes.c_int]*2+[ctypes.c_void_p]*7+[ctypes.c_float]+[ctypes.c_void_p]*2
    align.restype=ctypes.c_double
    def check(z):
        p=softmax(z[:,:K],axis=1).copy(order='C')
        a=softmax(z[:,K:],axis=1).copy(order='C')
        prior=np.zeros(len(x),'f')
        t=np.zeros_like(p);q=np.zeros_like(a)
        loss=align(len(n),K,*(b.ctypes.data for b in [n,m,y,r,p,a,prior]),0.,t.ctypes.data,q.ctypes.data)
        tok=pos=0
        for i,j in zip(offsets(n),offsets(m)):
            keep=i[p[i].argmax(1)!=K-1]
            match=np.array_equal(p[keep].argmax(1),y[j])
            tok+=match;pos+=match and np.array_equal(a[keep].argmax(1),r[j])
        print('rows',len(n),'tokens exact',tok,'tokens+position exact',pos,'alignment loss/stroke',round(loss/len(x),6))
    out=[]
    for src,net,name in [(prev,train8,'8'),(new,train12,'12')]:
        info=json.loads((root/('ML/equation'+name+'_metrics.json')).read_text())
        w=read(src,info)
        z=net.network(x,n,w)[0]
        z[:,:K]/=info.get('temperature',1.20)
        out.append(z)
        print('P'+name,end=' ');check(z)
    for alpha in [.25,.5,.75]:
        print('P12 fraction',alpha,end=' ');check(out[0]*(1-alpha)+out[1]*alpha)
if __name__=='__main__':run(Path(sys.argv[1]))
