"""Pure geometry for the P8 stroke sequence. Mirrored in EquationNet.swift."""
import numpy as np, json, sys
from pathlib import Path
from train_row import abc
F=128
# Additional categories help the network learn from equations outside the
# solver's vocabulary. They remain detectable and must never be dropped.
vocab=abc+"abcdefghijklmnopqrstuvwxyz".translate(str.maketrans('','','xyfd'))+"ABCDEFGHIJKLMNOPQRSTUVWXYZ.,:[]|!<>×·π∞αβγλθδ±?~"
assert len(set(vocab))==len(vocab)
def encode_token(c):
    return vocab.index(c) if c in vocab else vocab.index('?')

def resample(path):
    d=np.linalg.norm(np.diff(path,axis=0),axis=1)
    ok=np.r_[True,d>1e-7]
    z=np.r_[0,d.cumsum()][ok];v=path[ok]
    t=np.linspace(0,z[-1],24)
    return np.stack([np.interp(t,z,q) for q in v.T],axis=1)

def extract(paths):
    a=np.asarray(paths,dtype=float)
    low=a.min(1)
    high=a.max(1)
    mid=(low+high)/2
    order=np.argsort(mid[:,0],kind='stable')
    low=low[order];high=high[order];mid=mid[order];a=a[order]
    size=high-low
    span=np.maximum(size.max(1),1e-5)
    u=max(.0001,np.sort(span)[len(a)*3//4])
    y=np.sort(mid[:,1])[len(a)//2]
    d=np.diff(a,axis=1)
    length=np.sqrt((d*d).sum(2))
    v=d/np.maximum(length[:,:,None],.007*span[:,None,None])
    v=np.concatenate([v,v[:,-1:]],axis=1)
    pos=(a-mid[:,None,:])/span[:,None,None]*2
    w,h=size.T
    f=[pos.reshape(len(a),48),v.reshape(len(a),48),size/span[:,None],size/u,
       (mid[:,1]-y)/u,(low[:,1]-y)/u,(high[:,1]-y)/u,length.sum(1)/span*.4,
       np.linalg.norm(a[:,0]-a[:,-1],axis=1)/span,(span/u<.13).astype(float)]
    for diff in [-1,1]:
        i=np.arange(len(a));j=(i+diff).clip(0,len(a)-1)
        over=(np.minimum(high,high[j])-np.maximum(low,low[j]))/np.maximum(np.minimum(size,size[j]),.04*u)
        window=np.maximum(span,span[j])
        shape=np.c_[(mid[j]-mid)/u,(mid[j]-mid)/window[:,None],over,
                    (low[j,0]-high[:,0])/u,(high[j,0]-low[:,0])/u,
                    np.clip(order[j]-order,-3,3)/3,np.sign(order[j]-order),np.ones(len(a))]
        shape[j==i]=0
        f.append(shape)
    x=np.column_stack(f).clip(-3,3).astype('f')
    assert x.shape==(len(a),F)
    return x,order

def prepare(data):
    from train_glyph7 import split
    train,_,symbols,_=split(data)
    ink=[];y=[];r=[];meta=[];examples=[]
    def add(key,label,tokens,split,target,paths):
        if not 1<=len(tokens)<=len(paths)<=64 or any(len(p)<1 for p in paths):return
        sample=np.stack([resample(np.asarray(p,float)) for p in paths])
        ink.append(sample)
        y.extend([encode_token(c) for c,_ in tokens])
        r.extend([role for c,role in tokens])
        meta.append((key,label,split,target,len(paths),len(tokens)))
    for line in open(data/'raw8.jsonl'):
        key,label,tokens,part,target,paths=json.loads(line)
        if part in ('train','val'):
            add(key,label,tokens,part,target,paths)
        if part=='test' and target:
            # Keep complete test rows even when impossible under the model.
            text=''
            for i,(c,role) in enumerate(tokens):
                if role==1 and (not i or tokens[i-1][1]!=role):text+='^'
                text+=c
            examples.append([text,paths])
    for k,p,w in train+symbols:add('',k,[(k,0)],'isolated',False,p)
    np.savez(data/'strokes8.npz',ink=np.concatenate(ink).astype('f'),y=np.array(y,'i'),r=np.array(r,'i'))
    (data/'meta8.json').write_text(json.dumps(meta))
    (data/'holdout8.json').write_text(json.dumps(examples))
    print('vocabulary',vocab,len(vocab))
    for split in ['train','val','isolated']:
        z=[s for s in meta if s[2]==split]
        print(split,len(z),sum('=' in s[1] for s in z),'equalities',sum(s[4] for s in z),'strokes',sum(s[5] for s in z),'symbols')
    print('holdout',len(examples))
if __name__=='__main__':prepare(Path(sys.argv[1]))
