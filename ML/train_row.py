"""MathLink row network. Run from the project root with OPENBLAS_NUM_THREADS=6.
No downloads or personal samples. Neighbour weights are updated jointly by SGD.
"""
import re, time, pathlib, numpy as np, json, hashlib
from sklearn.neural_network import MLPClassifier
from scipy.special import softmax
from scipy.ndimage import maximum_filter
start=time.time()
def log(*args):print(round(time.time()-start,1),*args,flush=True)
root=pathlib.Path(__file__).resolve().parents[1]
source=root/'MathInk.swiftpm/Sources'
target=source/'Resources/RowNet.bin'
abc='0123456789xy+-=∫df()/'
K=len(abc)
S,H=12,2560
seeds=re.findall(r'"([^"\n]:[0-9 |]+)"',(source/'Math/PenSymbols.swift').read_text().split('private static let contourVariants')[0])
seeds+=['=:02 92|07 97','-:05 95','/:90 09','/:80 09','+:05 94|40 52 59','+:04 95|40 64 59','1:00 09','5:90 20 04 55 85 97 69 09','6:80 40 12 06 29 79 96 74 34 05']
seeds += ['0:92 60 21 04 17 49 78 95 91','0:70 30 03 07 29 68 96 91 60','2:13 20 50 71 73 15 46 99','2:02 30 60 72 55 16 99','3:01 50 80 92 54 85 97 69 19','y:00 04 34 71 90 98 79 39 17','y:00 04 24 65 90 99 49 07','=:03 91|08 97','=:03 92|09 97','+:04 95|40 59']
def examples(rng,n,noise):
    groups={k:[] for k in abc}
    for desc in seeds:
        label=desc[0]
        if label not in groups: continue
        lines=[np.array([[int(s[0]),int(s[1])] for s in l.split()]) for l in desc[2:].split('|')]
        a=np.concatenate(lines)
        pts=a[None]+rng.normal(0,noise,(n,len(a),2))
        pts[:,:,0]+=rng.normal(0,.075,(n,1))*(pts[:,:,1]-4)
        if label=='-':pts[:,:,1]=0
        if desc=='1:00 09':pts[:,:,0]=0
        pts-=pts.min(axis=1,keepdims=True)
        pts*=15/np.maximum(.01,pts.max(axis=1,keepdims=True))
        ras=np.zeros((n,256),'f')
        offset=0
        for l in lines:
            for i in range(offset+1,offset+len(l)):
                diff=pts[:,i]-pts[:,i-1]
                steps=np.maximum(np.ceil(np.abs(diff).max(1)),1)
                t=np.minimum(1,np.arange(17)[None]/steps[:,None])
                q=np.clip(np.floor(pts[:,i-1,None]+t[:,:,None]*diff[:,None]+.5),0,15).astype(int)
                ras[np.arange(n)[:,None],q[:,:,0]+16*q[:,:,1]]=1
            offset+=len(l)
        groups[label].append(ras)
    return [np.concatenate(groups[k]) for k in abc]
def rows(rng,pool,n):
    strings=[]
    while len(strings)<n:
        d=lambda:str(rng.integers(1,10))
        v=rng.choice(['x','y'])
        op=rng.choice(['+','-'])
        a,b,c=d(),d(),d()
        f=rng.choice([a+'x'+d()+op+b+'x+'+c,'x'+d(),a+'x+'+b,'('+a+'x+'+b+')'+d(),a+'x'+b+'+x+'+c])
        eq=rng.choice([a+v+op+b+'='+str(rng.integers(20)),v+'='+a,'y='+f,'f(x)='+f,'d/dx('+f+')','dy/dx','∫'+f+'dx',a+op+b,a+b+op+c,a+b,'('+a+op+b+')'+c,a+'/'+b,a+'x'+b, ''.join(rng.choice(list(abc),size=rng.integers(1,13)))])
        if len(eq)<=S:strings.append(str(eq))
    labels=np.array([[abc.index(c) for c in s]+[-1]*(S-len(s)) for s in strings])
    x=np.zeros((n,S,256),'f')
    for i,g in enumerate(pool):
        mask=labels==i
        x[mask]=g[rng.integers(len(g),size=mask.sum())]
    return x.reshape(n,-1),labels,strings
def metrics(y,z):
    mask=y>=0
    hit=z.argmax(2)==y
    return dict(tokens=int(mask.sum()),correct=int(hit[mask].sum()),rows=len(y),exact=int((hit|~mask).all(1).sum()))
def pack(w,b):
    # Store per-position scales for each input feature, then signed bytes.
    v=w.reshape(len(w),S,-1)
    scale=np.maximum(np.abs(v).max(axis=2)/127,1e-12).astype('<f4')
    q=np.rint(v/scale[:,:,None]).clip(-127,127).astype('i1')
    return [b.astype('<f4'),scale,q]
def train():
    rng=np.random.default_rng(144)
    pool=examples(rng,135,.44)
    # Alternate thin centerlines, small shifts, and wider noisy marks.
    for i,g in enumerate(pool):
        tile=g.reshape(-1,16,16)
        variants=[tile]
        for window in [(1,2,2),(1,1,2),(1,2,1),(1,3,3)]:
            wide=maximum_filter(tile,size=window,mode='constant')
            variants.append(wide*(rng.random(tile.shape)>.18))
        pool[i]=np.concatenate(variants).reshape(-1,256).astype('f')
    labels=np.repeat(np.arange(K),1500)
    x=np.concatenate([g[rng.integers(len(g),size=1500)] for g in pool])
    log('warmup',x.shape)
    model=MLPClassifier(hidden_layer_sizes=(H,),batch_size=512,random_state=144,max_iter=15,learning_rate_init=.002).fit(x,labels)
    log('warmup finished')
    w=np.zeros((256*S,H*S),'f')
    o=np.zeros((H*S,S*K),'f')
    b,c=[np.tile(t,S) for t in model.intercepts_]
    for i in range(S):
        w[i*256:(i+1)*256,i*H:(i+1)*H]=model.coefs_[0]
        o[i*H:(i+1)*H,i*K:(i+1)*K]=model.coefs_[1]
    log('parameters',sum(a.size for a in (w,b,o,c)))
    for i in range(64):
        x,y,_=rows(rng,pool,384)
        # Simulate missing ink and spurious dots. No padding target contributes to loss.
        x*=rng.random(x.shape,dtype='f')>.09
        x[rng.random(x.shape,dtype='f')<.007]=1
        h=np.maximum(x@w+b,0)
        p=softmax((h@o+c).reshape(-1,S,K),axis=2)
        if i%8==0:log('step',i,metrics(y,p))
        u,v=np.where(y>=0)
        p[u,v,y[u,v]]-=1
        p[y<0]=0
        dz=p.reshape(len(x),-1)/len(x)
        dh=dz@o.T
        dh[h<=0]=0
        lr=.024 if i<48 else .009
        o-=lr*(h.T@dz)
        c-=lr*dz.sum(0)
        w-=lr*(x.T@dh)
        b-=lr*dh.sum(0)
    target.parent.mkdir(exist_ok=True)
    with target.open('wb') as f:
        f.write(b'MLR4')
        for a in pack(w,b)+pack(o,c):a.tofile(f)
    del w,o
    log('export',target.stat().st_size)
    evaluate()
def evaluate():
    from validate_row import read_net, forward
    net=read_net(target)
    rng=np.random.default_rng(914)
    x,y,s=rows(rng,examples(rng,33,.61),1024)
    z=forward(net,x)
    r=metrics(y,z)
    r.update(vocabulary=abc,parameters=sum(a.size for a in net),sha256=hashlib.sha256(target.read_bytes()).hexdigest(),synthetic=True)
    log('held-out',r)
    (root/'ML/validation.json').write_text(json.dumps(r,indent=2,ensure_ascii=False))
    # Keep the built-in smoke-test masks stable across training runs.
    path=root/'ML/parity.json'
    case=json.loads(path.read_text())
    sample=np.zeros((S,256),'f')
    for i,px in enumerate(case['pixels']):sample[i,px]=1
    case['logits']=forward(net,sample.reshape(1,-1)).ravel().tolist()
    path.write_text(json.dumps(case,ensure_ascii=False))
if __name__=='__main__':
    raise SystemExit("This is the archived 4.2 baseline. Use finetune_ink.py for Prototype 5.")
