"""ReLU MLP with minibatch momentum, validation checkpointing and temperature scaling."""
import numpy as np,sys,json,time,hashlib
from scipy.special import expit
from scipy.optimize import minimize_scalar
from pathlib import Path
from layout15 import names
d=Path(sys.argv[1])
out=Path(__file__).resolve().parents[1]
rng=np.random.default_rng(1516)
splits=[np.load(d/(k+'15.npz')) for k in ('train','valid','test')]
assert len(set(np.concatenate([r['h'] for r in splits])))==sum(len(r['ids']) for r in splits)
(x,y),(v,w),(t,u)=[(r['X'],r['Y']) for r in splits]
dims=[2304,2048,256,len(names)]
params=[]
for a,b in zip(dims,dims[1:]):
    params.extend([rng.standard_normal((a,b),dtype='f')*np.float32((2/a)**.5),np.zeros(b,'f')])
params[-1][:]=np.log(y.mean(0)/(1-y.mean(0)))
def forward(x,p):
    a,b,c,d,e,f=p
    l=np.maximum(0,x@a+b)
    h=np.maximum(0,l@c+d)
    return l,h,h@e+f
def loss(logits,y):return float(np.mean(np.logaddexp(0,logits)-logits*y))
vel=[np.zeros_like(p) for p in params]
best=np.inf
start=time.time()
for epoch in range(16):
    idx=rng.permutation(len(x))
    lr=[.026,.022,.014,.006][epoch//4]
    for j in range(0,len(x),512):
        i=idx[j:j+512]; a=x[i].copy()
        a*=((rng.random(a.shape,dtype='f')>.08)/np.float32(.92))
        b,c,z=forward(a,params)
        dz=(expit(z)-y[i])/np.float32(len(i))
        dc=(dz@params[4].T)*(c>0)
        db=(dc@params[2].T)*(b>0)
        for P,V,G in zip(params,vel,[a.T@db,db.sum(0),b.T@dc,dc.sum(0),c.T@dz,dz.sum(0)]):
            V*=.88; V+=G; P*=1-lr*.00035; P-=lr*V
    score=loss(forward(v,params)[2],w)
    print(epoch+1,score,round(time.time()-start,2),flush=True)
    if score<best:
        best=score; weights=[p.copy() for p in params]; pick=epoch+1
val=forward(v,weights)[2]
temp=float(minimize_scalar(lambda r:loss(val/r,w),bounds=(.6,3),method='bounded').x)
weights[-2]/=temp; weights[-1]/=temp
payload=b''.join(p.T.astype('<f4').tobytes() for p in weights)
(out/'MathInk.swiftpm/Sources/Resources/Layout15.bin').write_bytes(payload)
test=forward(t,weights)[2]
pred=test>0
report=dict(parameters=len(payload)//4,sha256=hashlib.sha256(payload).hexdigest(),split_sizes=list(map(len,[x,v,t])),epoch=pick,temperature=temp,valid_loss_before=best,valid_loss_after=loss(val/temp,w),test_logloss=loss(test,u),joint=int((pred==u).all(1).sum()),always_absent_joint=int((u==0).all(1).sum()),labels={})
for k,name in enumerate(names):
    actual=u[:,k]==1; guess=pred[:,k]
    report['labels'][name]=dict(positives=int(actual.sum()),tp=int((actual&guess).sum()),fp=int((~actual&guess).sum()),fn=int((actual&~guess).sum()))
print(report)
(out/'ML/layout15_metrics.json').write_text(json.dumps(report,indent=2))
(out/'ML/layout15_manifest.json').write_text(json.dumps({k:r['ids'].tolist() for k,r in zip(['train','valid','test'],splits)}))
(out/'Tests/layout_parity.json').write_text(json.dumps(dict(paths=json.loads((d/'trainfixture.json').read_text()),expected=expit(forward(x[:1],weights)[2])[0].tolist())))
