"""Train the P7 two-convolution glyph reader locally on the verified P6 data.
Run with OPENBLAS_NUM_THREADS=2 python3 ML/train_glyph7.py ../data.
Uses only NumPy and existing P6 dependencies. No private ink is loaded.
"""
from pathlib import Path
import base64, hashlib, json, math, sys, textwrap, time
import numpy as np
from scipy.special import softmax
from scipy.optimize import minimize_scalar
from sklearn.model_selection import train_test_split
from train_compact import pen, math_symbols
from train_row import root, abc, seeds
from prepare_ink import verify

rng = np.random.default_rng(71019)
start = time.monotonic()
def log(*args):
    print(round(time.monotonic()-start,1),*args,flush=True)

def features(paths):
    """28x28 antialiased centerlines plus pen direction and endpoint features."""
    raw=np.concatenate(paths)
    lo=raw.min(0)
    span=np.maximum(raw.max(0)-lo,.01)
    scale=max(span)
    p=(raw-lo)/span
    # Limit stretching of vertical 1, minus signs and narrow brackets.
    extent=22*span/np.maximum(span,.46*scale)
    pts=(p-.5)*extent+13
    i=np.arange(len(p))
    j=i+1
    j[np.cumsum([len(v) for v in paths])-1]-=1
    d=pts[j]-pts
    n=np.maximum(1,np.ceil(np.abs(d).max(1)*2-1e-8).astype(int))
    idx=np.repeat(i,n)
    f=(np.arange(len(idx))-np.repeat(n.cumsum()-n,n))/n[idx]
    q=pts[idx]+d[idx]*f[:,None]
    x,y=q.T
    a=x.astype(int); b=y.astype(int)
    pix=np.zeros(784)
    for dx in (0,1):
        for dy in (0,1):
            np.maximum.at(pix,(b+dy)*28+a+dx, (1-abs(x-a-dx))*(1-abs(y-b-dy)))
    # Soft orientation histogram and length-weighted direction per quadrant.
    length=np.sqrt((d*d).sum(1))
    total=max(length.sum(),1e-6)
    angle=(np.arctan2(d[:,1],d[:,0])*(4/np.pi))%8
    k=angle.astype(int)
    hist=np.bincount(k%8,length*(1-angle+k),minlength=8)
    hist+=np.bincount((k+1)%8,length*(angle-k),minlength=8)
    mid=(pts+pts[j])/2
    region=(mid[:,0]>=13-1e-8).astype(int)+2*(mid[:,1]>=13-1e-8)
    quad=np.zeros((4,2));np.add.at(quad,region,d)
    extra=[np.clip(np.log(span[0]/span[1])/3,-1,1),min(len(paths),4)/4,
           *p[0],*p[-1],min(1,np.linalg.norm(p[-1]-p[0])/math.sqrt(2)),min(1,total/176),
           *(hist/total*2),*(quad.ravel()/total*3)]
    return np.r_[pix,extra].astype('f')

def augment(paths):
    a=np.concatenate(paths)
    s=max(np.ptp(a,axis=0).max(),.01); lo=a.min(0)
    mat=np.array([[rng.uniform(.76,1.25),rng.uniform(-.12,.12)],[rng.uniform(-.22,.22),1.]])
    result=[]
    for line in paths:
        q=((line-lo)/s)@mat
        q+=rng.normal(0,.006,q.shape)+rng.normal(0,.018,(1,2))
        if rng.random()<.20:q=q[::-1]
        result.append(q)
    if rng.random()<.2:result.reverse()
    return result

def split(data):
    verify(data/'pen.zip','1e02bea023613c2b11c9492f6f34caf975420455934f3527d270cee9a1f03b64')
    verify(data/'mw.gz','2b4bcd8eb00e56af8b5cd35dd1c7bb510a8cd95a55d6fc2a9bfd167a8cb62c3a',167772160)
    writers=json.loads((root/'ML/compact_metrics.json').read_text())['validation_writers']
    train=pen(data,'tra')
    tr=[i for i in train if i[2] not in writers]
    val=[i for i in train if i[2] in writers]
    symbols=math_symbols(data)
    si,vi=train_test_split(np.arange(len(symbols)),test_size=.2,random_state=619,stratify=[k for k,p,w in symbols])
    return tr,val,[symbols[i] for i in si],[symbols[i] for i in vi]

def training(tr,st):
    samples=[]
    for k,p,_ in tr+st:
        samples.append((k,p))
        for _ in range(4 if k in '56' else 2 if k.isdigit() else 10):
            samples.append((k,augment(p)))
    seedlist=seeds+['5:20 05 34 74 95 87 59 09|20 90','5:90 10|10 05 34 74 95 87 59 09',
        '4:60 06 96|70 79','4:00 05 95|70 79','4:50 06 96|62 69']
    for k in abc:
        shapes=[[np.array([[int(s[0]),int(s[1])] for s in l.split()],dtype=float)
                 for l in desc[2:].split('|')] for desc in seedlist if desc[0]==k]
        for _ in range(450 if k.isdigit() else 850):
            samples.append((k,augment(shapes[rng.integers(len(shapes))])))
    return encode(samples)

def encode(rows):
    return np.stack([features(r[1]) for r in rows]),np.array([abc.index(r[0]) for r in rows])

# Pre-compute patch offsets. The first convolution uses 5x5 stride two, the
# second uses 4x4 stride two. All matrices are row-major, channels last.
def patches(n,c,k):
    m=(n-k)//2+1
    return np.array([[(y*n+x)*c+ch for y in range(i,i+k) for x in range(j,j+k)
                      for ch in range(c)] for i in range(0,m*2,2) for j in range(0,m*2,2)])
P=patches(28,1,5)
Q=patches(12,12,4)
SHAPES=[(25,12),(192,32),(824,192),(192,21)]

def forward(x,w,train=False):
    a,b,c,d,e,f,g,h=w
    n=len(x)
    x0=x[:,P.ravel()].copy()
    x0=x0.reshape(n*144,25)
    z=np.maximum(x0@a+b,0)
    x1=z.reshape(n,-1)[:,Q.ravel()].copy().reshape(n*25,192)
    u=np.maximum(x1@c+d,0)
    join=np.concatenate((u.reshape(n,-1),x[:,784:]),axis=1)
    v=np.maximum(join@e+f,0)
    mask=(rng.random(v.shape,dtype='f')>.22).astype('f')/.78 if train else 1.
    y=(v*mask)@g+h
    if not train:return y
    def back(dy):
        dv=(dy@g.T)*mask*(v>0)
        du=(dv@e[:800].T).reshape(-1,32)*(u>0)
        dx1=(du@c.T).reshape(n,5,5,4,4,12)
        dz=np.zeros((n,12,12,12),'f')
        for i in range(4):
            for j in range(4):
                dz[:,i:i+10:2,j:j+10:2]+=dx1[:,:,:,i,j]
        dz=dz.reshape(-1,12)*(z>0)
        return (x0.T@dz,dz.sum(0),x1.T@du,du.sum(0),join.T@dv,dv.sum(0),
                (v*mask).T@dy,dy.sum(0))
    return y,back

def batches(x,w):
    return np.concatenate([forward(x[i:i+256],w) for i in range(0,len(x),256)])

def train(x,y,vx,vy,boundary):
    w=[]
    for a,b in SHAPES:w.extend([(rng.standard_normal((a,b))*np.sqrt(2/a)).astype('f'),np.zeros(b,'f')])
    m=[np.zeros_like(t) for t in w];r=[np.zeros_like(t) for t in w]
    step=0;best=-1;checkpoint=None
    for epoch in range(21):
        lr=.0018 if epoch<12 else .0007 if epoch<17 else .00025
        ids=rng.permutation(len(y))
        for i in range(0,len(y),256):
            ii=ids[i:i+256]
            z,back=forward(x[ii],w,True)
            grad=softmax(z,axis=1)
            grad[np.arange(len(ii)),y[ii]]-=1
            grads=back(grad/len(ii))
            step+=1
            rate=lr*math.sqrt(1-.999**step)/(1-.9**step)
            for t,mm,rr,gg in zip(w,m,r,grads):
                mm*=.9;mm+=.1*gg
                rr*=.999;rr+=.001*gg**2
                t-=rate*mm/(np.sqrt(rr)+1.e-8)
        vz=batches(vx,w)
        ok=vz.argmax(1)==vy
        score=.76*ok[:boundary].mean()+.24*ok[boundary:].mean()
        if score>best:
            best=score;checkpoint=([v.copy() for v in w],epoch+1)
        log('epoch',epoch+1,'valid',ok[:boundary].sum(),ok[boundary:].sum())
    return checkpoint

def quantize(weights):
    payload=bytearray(b'GLY7');decoded=[]
    for a,b in zip(weights[::2],weights[1::2]):
        scale=np.maximum(abs(a).max(0)/127,1.e-9).astype('<f4')
        q=np.rint(a/scale).clip(-127,127).astype('i1')
        payload.extend(b.astype('<f4').tobytes()+scale.tobytes()+q.tobytes())
        decoded.extend([q.astype('f')*scale,b])
    return payload,decoded

def main(data):
    tr,va,st,sv=split(data)
    x,y=training(tr,st)
    vx,vy=encode(va+sv)
    log('training',len(x),'UCI train, validation, MathWriting train, validation',len(tr),len(va),len(st),len(sv))
    w,epoch=train(x,y,vx,vy,len(va))
    payload,decoded=quantize(w)
    vz=batches(vx,decoded)
    temp=float(minimize_scalar(lambda t:-np.log(softmax(vz/t,axis=1)[np.arange(len(vy)),vy]+1e-12).mean(),bounds=(.25,5),method='bounded').x)
    def metrics(z,y):
        p=softmax(z/temp,axis=1);pred=p.argmax(1);conf=p.max(1);ok=pred==y
        return dict(correct=int(ok.sum()),total=len(y),
             per_class={abc[k]:[int(ok[y==k].sum()),int((y==k).sum())] for k in sorted(set(y))},
             five_as_six=int(((y==5)&(pred==6)).sum()),six_as_five=int(((y==6)&(pred==5)).sum()),
             confidence={str(t):[int((conf>=t).sum()),int(((conf>=t)&~ok).sum())] for t in [.8,.9,.95,.98]})
    test=pen(data,'tes')
    tx,ty=encode(test)
    result=dict(shapes=SHAPES,parameters=sum(a.size for a in w),alphabet=abc,temperature=temp,
        epoch=epoch,bytes=len(payload),sha256=hashlib.sha256(payload).hexdigest(),training_total=len(y),
        uci_train=len(tr),math_train=len(st),uci_validation=metrics(vz[:len(va)],vy[:len(va)]),
        math_validation=metrics(vz[len(va):],vy[len(va):]),uci_test=metrics(batches(tx,decoded),ty))
    log(json.dumps(result))
    # Reuse the existing parity traces without embedding additional handwriting.
    old=json.loads((root/'ML/compact_metrics.json').read_text())['parity']
    fx=np.stack([features([np.array(p) for p in row['paths']]) for row in old])
    result['parity']=[dict(features=q.tolist(),logits=v.tolist()) for q,v in zip(fx,batches(fx,decoded))]
    (root/'ML/glyph7_metrics.json').write_text(json.dumps(result,indent=2))
    chunks=textwrap.wrap(base64.b64encode(payload).decode(),4000)
    out='// Generated by ML/train_glyph7.py. See ML/README.md for data credits.\nimport Foundation\n\nenum Glyph7Weights {\n    static let temperature: Double = '+str(temp)+'\n    static let data: Data? = Data(base64Encoded: [\n'+''.join('        "'+c+'",\n' for c in chunks)+'    ].joined())\n}\n'
    (root/'MathInk.swiftpm/Sources/Math/Glyph7Weights.swift').write_text(out)

if __name__=='__main__':main(Path(sys.argv[1]))
