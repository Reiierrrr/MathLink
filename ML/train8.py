"""P8 full-expression training. See ML/README.md for setup and data attribution."""
import numpy as np
import json,time,sys,ctypes,hashlib,base64,textwrap
from scipy.special import softmax
from pathlib import Path
from features8 import vocab,extract,F,abc
from train_row import root

K=len(vocab)
seed=80251
rng=np.random.default_rng(seed)
start=time.monotonic()
def log(*args):print(round(time.monotonic()-start,1),*args,flush=True)
shapes=[(128,160),(480,192),(576,128),(128,K+3)]

def feat(a,n,aug=False):
    """Batched equivalent of features8.extract, with optional training distortion."""
    groups=np.repeat(np.arange(len(n)),n)
    off=np.r_[0,n.cumsum()[:-1]]
    ii=np.arange(len(a))
    def sort(v):return np.lexsort((v,groups))
    def stat(v,q):return v[sort(v)[off+n*q//4]][groups]
    if aug:
        span=stat(np.maximum(np.ptp(a,axis=1).max(1),1e-5),3)
        mat=rng.uniform(-1,1,(len(n),2,2)).astype('f')*np.array([[.18,.06],[.15,.06]],'f')+np.eye(2,dtype='f')
        a=a@mat[groups]
        a+=rng.normal(0,.018,(len(a),1,2)).astype('f')*span[:,None,None]
        a+=rng.normal(0,.0035,a.shape).astype('f')*span[:,None,None]
        rev=rng.random(len(a))<.075
        a[rev]=a[rev,::-1]
    low=a.min(1);high=a.max(1);mid=(low+high)/2
    order=sort(mid[:,0]);low=low[order];high=high[order];mid=mid[order];a=a[order]
    size=high-low
    span=np.maximum(size.max(1),1e-5)
    u=np.maximum(.0001,stat(span,3))
    y=stat(mid[:,1],2)
    d=np.diff(a,axis=1);length=np.sqrt((d*d).sum(2))
    v=d/np.maximum(length[:,:,None],.007*span[:,None,None])
    v=np.concatenate([v,v[:,-1:]],axis=1)
    pos=(a-mid[:,None,:])/span[:,None,None]*2
    f=[pos.reshape(len(a),48),v.reshape(len(a),48),size/span[:,None],size/u[:,None],
       (mid[:,1]-y)/u,(low[:,1]-y)/u,(high[:,1]-y)/u,length.sum(1)/span*.4,
       np.linalg.norm(a[:,0]-a[:,-1],axis=1)/span,(span/u<.13).astype(float)]
    for diff in [-1,1]:
        j=(ii+diff).clip(0,len(a)-1)
        over=(np.minimum(high,high[j])-np.maximum(low,low[j]))/np.maximum(np.minimum(size,size[j]),.04*u[:,None])
        window=np.maximum(span,span[j])
        shape=np.c_[(mid[j]-mid)/u[:,None],(mid[j]-mid)/window[:,None],over,
                    (low[j,0]-high[:,0])/u,(high[j,0]-low[:,0])/u,
                    np.clip(order[j]-order,-3,3)/3,np.sign(order[j]-order),np.ones(len(a))]
        shape[(j==ii)|(groups[j]!=groups)]=0
        f.append(shape)
    x=np.column_stack(f).clip(-3,3).astype('f')
    assert x.shape==(len(a),F)
    return x

def shift(a,mask):
    h=np.zeros((len(a),3,a.shape[1]),'f')
    h[:,1]=a
    h[1:,0]=a[:-1]*mask
    h[:-1,2]=a[1:]*mask
    return h.reshape(len(a),-1)

def reverse(h,mask):
    h=h.reshape(len(h),3,-1)
    a=h[:,1].copy()
    a[:-1]+=h[1:,0]*mask
    a[1:]+=h[:-1,2]*mask
    return a

def network(x,n,w,train=False):
    mask=np.ones((len(x)-1,1),'f')
    mask[n.cumsum()[:-1]-1]=0
    cache=[]
    for i,drop in enumerate([.12,.22,.18,0]):
        if i==1 or i==2:x=shift(x,mask)
        z=x@w[i*2]+w[i*2+1]
        if i==3:
            cache.append((x,1));break
        d=np.where(z>=0,np.float32(1.),np.float32(.06))
        if train:d*=(rng.random(d.shape,dtype='f')>=drop)/(1-drop)
        cache.append((x,d))
        x=z*d
    def back(dz):
        out=[]
        for i in reversed(range(4)):
            x,d=cache[i]
            dz*=d
            out.extend([dz.sum(0),x.T@dz])
            if i:
                dz=dz@w[i*2].T
                if i==1 or i==2:dz=reverse(dz,mask)
        return list(reversed(out))
    return z,back

def offsets(n):
    end=n.cumsum()
    return [np.arange(a,b) for a,b in zip(np.r_[0,end[:-1]],end)]

def pack(w):
    payload=bytearray(b'EQN8');decoded=[]
    for a,b in zip(w[::2],w[1::2]):
        scale=np.maximum(np.abs(a).max(0)/127,1e-9).astype('<f4')
        q=np.rint(a/scale).clip(-127,127).astype('i1')
        payload.extend(b.astype('<f4').tobytes()+scale.tobytes()+q.tobytes())
        decoded.extend([q.astype('f')*scale,b])
    return payload,decoded

def run(data,mixed=False):
    meta=json.loads((data/'meta8.json').read_text())
    v=np.load(data/'strokes8.npz')
    ink,y,r=v['ink'],v['y'],v['r']
    if mixed:
        aux=np.load(data/'mix8.npz')
        meta.extend(json.loads((data/'mixmeta.json').read_text()))
        ink=np.concatenate([ink,aux['ink']]);y=np.concatenate([y,aux['y']]);r=np.concatenate([r,aux['r']])
    extra=np.array([i for i,s in enumerate(meta) if s[2]=='assembled'],dtype='i')
    output='refined8.npz' if mixed else 'best8.npz'
    n=np.array([s[4] for s in meta],'i');m=np.array([s[5] for s in meta],'i')
    sx=offsets(n);sy=offsets(m)
    def split(part):return np.array([i for i,s in enumerate(meta) if s[2]==part])
    tr,va,iso=map(split,['train','val','isolated'])
    align=ctypes.CDLL(str(data.resolve()/'align8.so')).align8
    align.argtypes=[ctypes.c_int]*2+[ctypes.c_void_p]*7+[ctypes.c_float]+[ctypes.c_void_p]*2
    align.restype=ctypes.c_double
    def loss(z,nb,mb,yy,rr,prior,warm):
        p=softmax(z[:,:K],axis=1).copy(order='C')
        a=softmax(z[:,K:],axis=1).copy(order='C')
        t=np.zeros_like(p);q=np.zeros_like(a)
        l=align(len(nb),K,*(b.ctypes.data for b in [nb,mb,yy,rr,p,a,prior]),warm,t.ctypes.data,q.ctypes.data)
        return l,np.column_stack([p-t,.5*(a*q.sum(1,keepdims=True)-q)])/len(z)
    x=feat(ink,n)
    for i in range(20):
        # identical preprocessing in batched and single-row paths
        assert np.max(abs(extract(ink[sx[i]].astype(float))[0]-x[sx[i]]))<.0005
    def batch(ids):
        return np.concatenate([sx[i] for i in ids]),np.concatenate([sy[i] for i in ids])
    vi,vj=batch(va)
    def validate(w):
        z=network(x[vi],n[va],w)[0]
        l,_=loss(z,n[va],m[va],y[vj],r[vj],np.zeros(len(vi),'f'),0.)
        pred=z[:,:K].argmax(1)
        role=z[:,K:].argmax(1)
        exact=char=0
        for i,j in zip(offsets(n[va]),offsets(m[va])):
            choice=i[pred[i]!=K-1]
            same=np.array_equal(pred[choice],y[vj[j]])
            char+=same;exact+=same and np.array_equal(role[choice],r[vj[j]])
        return l/len(vi),int(exact),int(char)
    w=[]
    for a,b in shapes:w.extend([(rng.standard_normal((a,b))*np.sqrt(2/a)).astype('f'),np.zeros(b,'f')])
    if mixed:
        old=np.load(data/'best8.npz')
        w=[old['arr_'+str(i)].copy() for i in range(8)]
    mom=[np.zeros_like(a) for a in w];var=[np.zeros_like(a) for a in w]
    step=0
    log('input',len(tr),'training rows',len(va),'validation',len(iso),'isolated',len(ink),'total strokes')
    best=1e9
    for epoch in range(12 if mixed else 38):
        lr=.0018 if epoch<15 else .001 if epoch<25 else .00048 if epoch<32 else .00021
        warm=max(0.,1-epoch/8)
        if mixed:
            lr=.00048 if epoch<7 else .00020
            warm=0.
        total=count=0
        aug=feat(ink,n,True)
        use=rng.random(len(meta))<.24
        keep=np.repeat(use,n)
        aug[keep]=x[keep]
        # Use isolated samples for shape support without drowning out full rows.
        if mixed:ids=rng.permutation(np.r_[tr,rng.choice(extra,2050,replace=False)])
        else:ids=rng.permutation(np.r_[tr,rng.choice(iso,1800,replace=False)])
        for start in range(0,len(ids),96):
            idx=ids[start:start+96];ii,jj=batch(idx);bx=aug[ii]
            # During warm-up only, bias the latent boundaries using overlap.
            prior=np.clip(2.25*bx[:,110]-.9-2*abs(bx[:,108]),-4.,1.8).astype('f')
            z,back=network(bx,n[idx],w,True)
            l,dz=loss(z,n[idx],m[idx],y[jj],r[jj],prior,warm)
            grads=back(dz)
            total+=l;count+=len(ii)
            step+=1
            rate=lr*np.sqrt(1-.999**step)/(1-.9**step)
            for t,mm,rr,gg in zip(w,mom,var,grads):
                mm*=.9;mm+=.1*gg
                rr*=.999;rr+=.001*gg**2
                t-=rate*mm/(np.sqrt(rr)+1.e-8)
        val,correct,noRole=validate(w)
        log('epoch',epoch+1,'train',round(total/count,4),'validation',round(val,4),'exact+roles',correct,'tokens only',noRole)
        if val<best:
            best=val
            np.savez(data/output,*w,epoch=epoch+1)
    saved=np.load(data/output)
    w=[saved['arr_'+str(i)] for i in range(8)]
    payload,decoded=pack(w)
    val,correct,noRole=validate(decoded)
    log('quantized',len(payload),'bytes',val,correct,noRole)
    # Parity uses generated polylines only.
    from features8 import resample
    sample=[[[1,5],[6,2],[10,6],[0,16],[11,16]],[[19,4],[19,16]],[[14,10],[24,10]],[[28,3],[37,3],[33,16]]]
    fx,order=extract(np.stack([resample(np.array(p,dtype=float)) for p in sample]))
    z=network(fx,np.array([len(fx)]),decoded)[0]
    info=dict(seed=seed,shapes=shapes,parameters=sum(a.size for a in w),epoch=int(saved['epoch']),vocabulary=vocab,
        real_rows=len(tr),equalities=sum('=' in meta[i][1] for i in tr),strokes=int(n[tr].sum()),symbols=int(m[tr].sum()),
        isolated_pool=len(iso),validation_rows=len(va),val_exact=correct,val_tokens=noRole,val_loss=val,
        bytes=len(payload),sha256=hashlib.sha256(payload).hexdigest(),
        parity=dict(ink=sample,features=fx.tolist(),output=z.tolist()))
    info["mixed"]=mixed
    info["assembled_pool"]=len(extra)
    dest = data if mixed else root/'ML'
    target = data if mixed else root/'MathInk.swiftpm/Sources/Math'
    (dest/'equation8_metrics.json').write_text(json.dumps(info,indent=2,ensure_ascii=False))
    chunks=textwrap.wrap(base64.b64encode(payload).decode(),4000)
    swift='// Generated by ML/train8.py. See ML/README.md for attribution.\nimport Foundation\n\nenum EquationWeights {\n    static let vocab = Array("'+vocab+'")\n    static let data: Data? = Data(base64Encoded:[\n'+''.join('        "'+c+'",\n' for c in chunks)+'    ].joined())\n}\n'
    (target/'EquationWeights.swift').write_text(swift)

if __name__=='__main__':run(Path(sys.argv[1]),'--mixed' in sys.argv)
