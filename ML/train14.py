from train_compact import pen
from pathlib import Path
import numpy as np
from sklearn.svm import SVC
import sys
def feat(paths):
 a=np.concatenate(paths);a=(a-a.min(0))/np.maximum(np.ptp(a,axis=0),.00001)
 t=np.r_[0,np.linalg.norm(np.diff(a,axis=0),axis=1).cumsum()]
 def path(t,n):
  p=np.stack([np.interp(np.linspace(0,t[-1],n),t,v) for v in a.T],axis=1)
  d=np.diff(p,axis=0)
  return np.r_[p.ravel(),(d/np.maximum(.06,np.linalg.norm(d,axis=1,keepdims=True))).ravel()*.24, min(len(paths),4)*.4]
 ix=np.cumsum(list(map(len,paths)))[:-1]-1
 d=np.diff(a,axis=0);d[ix]=0
 mid=(a[1:]+a[:-1])*.5
 loc=np.maximum(1-abs(mid[:,:,None]*4-np.arange(5)),0)
 hog=np.einsum('ij,ik,il->jkl',loc[:,0],loc[:,1],np.c_[d,abs(d)])
 return np.r_[path(t,32),path(np.arange(len(a)),32),hog.ravel(),np.log(len(a))]
def data(s):
 rows=pen(Path(sys.argv[1]),s)
 return np.stack([feat(p) for _,p,_ in rows]),np.array([int(k) for k,_,_ in rows])
import hashlib,base64,textwrap,json
from prepare_ink import verify
verify(Path(sys.argv[1])/'pen.zip','1e02bea023613c2b11c9492f6f34caf975420455934f3527d270cee9a1f03b64')
x,y=data('tra')
weights=np.repeat([1.,1.,3.,.65],[127,127,100,1])
gamma=.09/3.35
model=SVC(C=20,gamma=gamma).fit(x*weights,y)
sv=model.support_vectors_
# Matrix of the 45 one-vs-one decisions in sklearn's class order.
B=np.zeros((len(sv),45))
k=0
edges=np.r_[0,model.n_support_.cumsum()]
for i in range(10):
 for j in range(i+1,10):
  for label,col in [(i,j-1),(j,i)]:
   ids=slice(edges[label],edges[label+1])
   B[ids,k]=model.dual_coef_[col,ids]
  k+=1
payload=b'DG14'+np.r_[model.intercept_,sv.ravel(),B.ravel()].astype('<f4').tobytes()
dest=Path(__file__).resolve().parents[1]
f=dest/'MathInk.swiftpm/Sources/Math/Glyph7Weights.swift'
chunks=textwrap.wrap(base64.b64encode(payload).decode(),4000)
f.write_text(f.read_text().split('// Digit14 weights')[0].rstrip()+'\n\n// Digit14 weights\nenum Digit14Weights {\n    static let data = Data(base64Encoded: [\n'+''.join('        "'+s+'",\n' for s in chunks)+'    ].joined())\n}\n')
z,t=data('tes')
pred=model.predict(z*weights)
stats=dict(train=len(x),test=len(z),test_correct=int((pred==t).sum()),support=len(sv),gamma=gamma,sha256=hashlib.sha256(payload).hexdigest(),bytes=len(payload))
print(stats)
(dest/'ML/digit14.json').write_text(json.dumps(stats,indent=2))
