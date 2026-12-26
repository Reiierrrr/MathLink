"""Prototype 6 compact hybrid raster/stroke classifier. CPU-only, reproducible.
Run: OPENBLAS_NUM_THREADS=4 python ML/train_compact.py ../data
Inputs: verified pen.zip and mw.gz (download_ink.py, or exact 160 MiB prefix).
No P5 weight is altered. Official UCI test writers are never used for fitting.
"""
import hashlib, json, math, re, subprocess, tarfile, gzip, zipfile, sys, time, warnings
from pathlib import Path
import numpy as np
from scipy.special import softmax
from scipy.optimize import minimize_scalar
from sklearn.neural_network import MLPClassifier
from sklearn.model_selection import train_test_split
from train_row import abc, seeds, root
from prepare_ink import verify, traces, raster
from validate_row import read_net

D=264; H=(192,96); rng=np.random.default_rng(6126)
def pen(data,split):
    with zipfile.ZipFile(data/'pen.zip') as z:
        s=subprocess.run(['gzip','-dc'],input=z.read('pendigits-orig.'+split+'.Z'),stdout=subprocess.PIPE,check=True).stdout.decode()
    out=[]
    for item in s.split('.SEGMENT DIGIT')[1:]:
        label=re.search(r'"(\d)"',item)[1]
        writer=int(re.search(r'\.COMMENT\s+\d\s+(\d+)',item)[1])
        paths=[np.fromstring(p,sep=' ').reshape(-1,2)*[1,-1] for p in re.findall(r'\.PEN_DOWN(.*?)\.PEN_UP',item,re.S)]
        out.append((label,paths,writer))
    return out

def math_symbols(data):
    out=[]
    with gzip.open(data/'mw.gz') as g,tarfile.open(fileobj=g,mode='r|') as t:
        for item in t:
            if '/train/' in item.name:break
            if '/symbols/' not in item.name or not item.name.endswith('.inkml'):continue
            s=t.extractfile(item).read().decode()
            k=re.search('type="label">([^<]+)',s)[1].replace(r'\int','∫')
            if len(k)==1 and k in abc:out.append((k,traces(s),Path(item.name).stem))
    return out

def features(paths):
    allp=np.concatenate(paths); lo=allp.min(0); span=allp.max(0)-lo
    p=[(v-lo)/np.maximum(span,.01) for v in paths]
    # Raster uses real centerline geometry, no label-dependent shortcuts.
    pix=np.zeros((16,16),np.float32)
    for line in p:
        line=line*15
        for a,b in zip(line,np.vstack([line[1:],line[-1:]])):
            n=max(1,math.ceil(np.abs(b-a).max()))
            q=np.clip(np.floor(a+(b-a)*np.arange(n+1)[:,None]/n+.500000001).astype(int),0,15)
            pix[q[:,1],q[:,0]]=1
    a,b=p[0][0],p[-1][-1]
    length=sum(np.linalg.norm(np.diff(v,axis=0),axis=1).sum() for v in p)
    extra=[np.clip(np.log(max(span[0],.01)/max(span[1],.01))/3,-1,1), min(len(p),4)/4,
           *a,*b,min(np.linalg.norm(a-b)/math.sqrt(2),1),min(length/8,1)]
    return np.r_[pix.ravel(),extra].astype('f')

def augment(p):
    a=np.concatenate(p); span=max(np.ptp(a,axis=0).max(),.01); lo=a.min(0)
    shear=rng.uniform(-.13,.13)
    result=[]
    for line in p:
        q=(line-lo)/span
        q=q.copy();q[:,0]+=shear*q[:,1]
        q+=rng.normal(0,.008,q.shape)
        if rng.random()<.25:q=q[::-1]
        result.append(q)
    if rng.random()<.15:result.reverse()
    return result

def encode(items):
    return np.stack([features(p) for k,p,_ in items]),np.array([abc.index(k) for k,p,_ in items])

def train(data, personal_train=None):
    verify(data/'pen.zip','1e02bea023613c2b11c9492f6f34caf975420455934f3527d270cee9a1f03b64')
    verify(data/'mw.gz','2b4bcd8eb00e56af8b5cd35dd1c7bb510a8cd95a55d6fc2a9bfd167a8cb62c3a',167772160)
    train0=pen(data,'tra'); test=pen(data,'tes')
    writers=sorted(set(i[2] for i in train0)); valwriters=set(rng.choice(writers,5,replace=False).tolist())
    tr=[i for i in train0 if i[2] not in valwriters]; va=[i for i in train0 if i[2] in valwriters]
    sy=math_symbols(data)
    # Symbol record IDs disjoint; parent/writer identity not recoverable from excerpt.
    sit,siv=train_test_split(np.arange(len(sy)),test_size=.2,random_state=619,stratify=[i[0] for i in sy])
    st=[sy[i] for i in sit]; sv=[sy[i] for i in siv]
    personal=[]
    if personal_train is not None:
        rows=json.loads(Path(personal_train).read_text())
        personal=[(k,[np.asarray(q,dtype=float) for q in p],'personal') for k,p in rows if len(k)==1 and k in abc]
        if not personal:raise ValueError("No supported isolated glyphs in personal training split")
    trainreal=tr+st+personal
    samples=[(k,features(p)) for k,p,_ in trainreal]
    for k,p,_ in trainreal:
        for j in range(2 if k.isdigit() else 7):samples.append((k,features(augment(p))))
    # Synthetic support for rare classes, explicitly separated from real data.
    patterns={k:[] for k in abc}
    for desc in seeds:
        if desc[0] not in patterns:continue
        lines=[np.array([[int(s[0]),int(s[1])] for s in l.split()],dtype=float) for l in desc[2:].split('|')]
        patterns[desc[0]].append(lines)
    for k,ps in patterns.items():
        if not ps:continue
        for j in range(550 if k.isdigit() else 950):
            samples.append((k,features(augment(ps[int(rng.integers(len(ps)))]))))
    x=np.stack([p for k,p in samples]); y=np.array([abc.index(k) for k,p in samples])
    vx,vy=encode(va+sv); tx,ty=encode(test)
    print('split',len(tr),len(va),len(test),len(st),len(sv),'training examples',len(x),flush=True)
    model=MLPClassifier(hidden_layer_sizes=H,activation='relu',batch_size=256,alpha=.00025,learning_rate_init=.0015,max_iter=1,random_state=6126)
    best=0; bestpar=None
    for i in range(25):
        ids=rng.permutation(len(x)); model.partial_fit(x[ids],y[ids],classes=np.arange(len(abc)))
        p=model.predict(vx); score=(p==vy).mean()
        if score>best:
            best=score;bestpar=([v.copy() for v in model.coefs_],[v.copy() for v in model.intercepts_])
        print(i+1,round(float(model.loss_),4),round(score,4),flush=True)
    w,b=bestpar
    # Per output channel int8 quantization; Swift uses identical decoded arrays.
    payload=bytearray(b'MLG6')
    decoded=[]
    for wi,bi in zip(w,b):
        scale=np.maximum(np.abs(wi).max(0)/127,1e-9).astype('<f4')
        q=np.rint(wi/scale).clip(-127,127).astype('i1')
        payload.extend(bi.astype('<f4').tobytes());payload.extend(scale.tobytes());payload.extend(q.tobytes())
        decoded.append((q.astype('f')*scale,bi.astype('f')))
    def logits(x):
        for i,(w,b) in enumerate(decoded):
            x=x@w+b
            if i<2:x=np.maximum(x,0)
        return x
    vz=logits(vx)
    temp=float(minimize_scalar(lambda t:-np.log(softmax(vz/t,axis=1)[np.arange(len(vy)),vy]+1e-12).mean(),bounds=(.25,5),method='bounded').x)
    def metrics(z,y,temperature=temp):
        p=softmax(z/temperature,axis=1); pred=p.argmax(1); conf=p.max(1); match=pred==y
        return {'correct':int(match.sum()),'total':len(y),'per_class':{abc[k]:[int(match[y==k].sum()),int((y==k).sum())] for k in sorted(set(y))},
          '5_as_6':int(((y==5)&(pred==6)).sum()),'6_as_5':int(((y==6)&(pred==5)).sum()),
          'confidence':{str(t):{'accepted':int((conf>=t).sum()),'wrong':int(((conf>=t)&~match).sum())} for t in [.75,.85,.90,.95,.98]}}
    res={'architecture':[D,*H,len(abc)],'parameters':sum(a.size for a in w+b),'bytes':len(payload),
         'sha256':hashlib.sha256(payload).hexdigest(),'temperature':temp,'validation_writers':sorted(valwriters),
         'training_real':len(trainreal),'personal_train':len(personal),'pen_train':len(tr),'pen_validation':len(va),'symbol_train':len(st),'symbol_validation':len(sv),'training_augmented_total':len(x),
         'pen_validation_metrics':metrics(vz[:len(va)],vy[:len(va)]),'symbol_validation_metrics':metrics(vz[len(va):],vy[len(va):]),
         'official_pen_test':metrics(logits(tx),ty)}
    order=np.random.default_rng(971).permutation(len(ty)).reshape(-1,2); pred=logits(tx).argmax(1)
    plus=features([np.array([[0,5],[10,5]]),np.array([[5,0],[5,10]])])
    res['composed_additions']=[int(((pred[order]==ty[order]).all(1)).sum()) if logits(plus[None]).argmax()==abc.index('+') else 0,len(order)]
    # Same independent UCI test masks and published P5 architecture, actual comparison.
    old=read_net(root/'MathInk.swiftpm/Sources/Resources/RowNet.bin')
    oldx=np.stack([raster(k,p) for k,p,_ in test]).astype('f')
    ow,ob,oo,oc=old; oldz=np.maximum(oldx@ow[:256]+ob,0)@oo[:,:21]+oc[:21]
    res['rownet_v5_same_test']=metrics(oldz,ty,1.0)
    cases=[test[i] for i in [0,1,2,3,4,5,6,7,8,9]]
    fx,fy=encode(cases)
    res['parity']=[{'paths':[p.tolist() for p in z[1]],'features':f.tolist(),'logits':l.tolist(),'label':z[0]} for z,f,l in zip(cases,fx,logits(fx))]
    out=root/'ML/compact_metrics.json';out.write_text(json.dumps(res,indent=2))
    import base64,textwrap
    chunks=textwrap.wrap(base64.b64encode(payload).decode(),4000)
    swift='// Generated by ML/train_compact.py; do not edit.\nimport Foundation\n\nenum CompactGlyphWeights {\n    static let temperature: Double = '+str(temp)+'\n    static let data: Data? = Data(base64Encoded: [\n'+''.join('        "'+c+'",\n' for c in chunks)+'    ].joined())\n}\n'
    (root/'MathInk.swiftpm/Sources/Math/CompactGlyphWeights.swift').write_text(swift)
    print('RESULT',json.dumps({k:v for k,v in res.items() if k!='parity'}),flush=True)
if __name__=='__main__':
    import argparse
    ap=argparse.ArgumentParser()
    ap.add_argument('data',type=Path)
    ap.add_argument('--personal-train',type=Path,help='Validated train.json only; do not pass validation or test')
    args=ap.parse_args()
    train(args.data,args.personal_train)
