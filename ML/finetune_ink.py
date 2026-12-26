"""Fine-tune the 4.2 quantized network. Usage in ML/README.md."""
import json,sys,hashlib
from pathlib import Path
from train_row import abc,H,K,S,target,pack,log,root,rows,examples,metrics,evaluate
from validate_row import read_net
import numpy as np
from scipy.special import softmax
from scipy.ndimage import maximum_filter

def pool_for(data,rng):
    digits=np.load(data/'train.npz')
    symbols=np.load(data/'symbols.npz')
    assert len(digits['y'])==7494 and len(symbols['y'])==632
    real=np.concatenate([digits['x'],symbols['x']]).astype('f')
    labels=np.concatenate([digits['y'],symbols['y']])
    base=examples(rng,120,.49)
    # Include every human sample on each pass. Supplement thin classes
    # without letting 25 originals drown out the existing synthetic priors.
    pool=[]
    for i,s in enumerate(base):
        g=real[labels==i]
        n=1100 if i<10 else 480
        g=np.concatenate([g,g[rng.integers(len(g),size=n-len(g))]])
        h=s[rng.integers(len(s),size=1800-n)]
        pool.append(np.concatenate([g,h]))
    return pool

def noise(x,rng):
    # Vary stroke width and slant, leaving the frame tightly cropped.
    z=x.reshape(-1,16,16).copy()
    j=np.arange(16)
    shear=rng.uniform(-.13,.13,(len(z),1,1))
    col=np.rint(j+(j[:,None]-7.5)*shear).astype(int)
    col[rng.random(len(z))<.53]=j
    z=np.take_along_axis(z,col.clip(0,15),axis=2)
    for size in [(1,2,1),(1,1,2)]:
        use=rng.random(len(z))<.17
        z[use]=maximum_filter(z[use],size=size,mode='constant')
    z*=rng.random(z.shape,dtype='f')>.055
    z[rng.random(z.shape,dtype='f')<.002]=1
    return z.reshape(x.shape)

def shared(w,b,o,c,pool,rng):
    # Tie the gradient across slots before allowing joint adaptation.
    def avg(a,di,do):
        return np.mean([a[i*di:(i+1)*di,i*do:(i+1)*do] for i in range(S)],axis=0)
    old=[avg(w,256,H),b.reshape(S,H).mean(0),avg(o,H,K),c.reshape(S,K).mean(0)]
    a,d,e,f=par=[u.copy() for u in old]
    m,v=[[np.zeros_like(u) for u in par] for _ in range(2)]
    x=np.concatenate(pool)
    y=np.repeat(np.arange(K),len(pool[0]))
    steps=0
    for ep in range(9):
        correct=0
        for ids in np.array_split(rng.permutation(len(y)),90):
            z=noise(x[ids],rng)
            h=np.maximum(z@a+d,0)
            g=softmax(h@e+f,axis=1)
            correct+=(g.argmax(1)==y[ids]).sum()
            g[np.arange(len(ids)),y[ids]]-=1
            g/=len(ids)
            dh=g@e.T
            dh[h<=0]=0
            grads=[z.T@dh,dh.sum(0),h.T@g,g.sum(0)]
            steps+=1
            lr=(.00060 if ep<6 else .00018)*np.sqrt(1-.999**steps)/(1-.9**steps)
            for t,grad,mu,nu in zip(par,grads,m,v):
                mu*=.9
                mu+=.1*grad
                nu*=.999
                nu+=.001*grad*grad
                t-=lr*mu/(np.sqrt(nu)+1e-8)
        log('shared epoch',ep+1,'training hits',correct,'of',len(y))
    for i in range(S):
        w[i*256:(i+1)*256,i*H:(i+1)*H]+=a-old[0]
        b[i*H:(i+1)*H]+=d-old[1]
        o[i*H:(i+1)*H,i*K:(i+1)*K]+=e-old[2]
        c[i*K:(i+1)*K]+=f-old[3]

def train(data,original):
    assert hashlib.sha256(original.read_bytes()).hexdigest()=='a51684b8f9f47e7b4eb80442d8ac0d94bcd07600f8d5907073006362b46bacda'
    rng=np.random.default_rng(507)
    pool=pool_for(data,rng)
    w,b,o,c=read_net(original)
    log('102M fine-tune from 4.2, 8126 real samples plus synthetic replay')
    shared(w,b,o,c,pool,rng)
    for step in range(48):
        x,y,_=rows(rng,pool,384)
        active=y.ravel()>=0
        glyphs=x.reshape(-1,256)
        glyphs[active]=noise(glyphs[active],rng)
        h=np.maximum(x@w+b,0)
        p=softmax((h@o+c).reshape(-1,S,K),axis=2)
        if step%8==0:log('joint training batch',step,metrics(y,p))
        u,v=np.where(y>=0)
        p[u,v,y[u,v]]-=1
        p[y<0]=0
        dz=p.reshape(len(x),-1)/len(x)
        dh=dz@o.T
        dh[h<=0]=0
        lr=.018 if step<36 else .007
        o-=lr*(h.T@dz)
        c-=lr*dz.sum(0)
        w-=lr*(x.T@dh)
        b-=lr*dh.sum(0)
    out=target.with_suffix('.tmp')
    with out.open('wb') as f:
        f.write(b'MLR5')
        for a in pack(w,b)+pack(o,c):a.tofile(f)
    del w,b,o,c
    assert out.stat().st_size==103859188
    out.replace(target)
    evaluate()
if __name__=='__main__':train(Path(sys.argv[1]),Path(sys.argv[2]))
