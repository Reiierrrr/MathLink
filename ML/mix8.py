"""Training-only augmentations. Compose digit runs and operators in context
from the same public training pools. These are never counted as human rows."""
import sys,json
from pathlib import Path
from collections import defaultdict
import numpy as np
from features8 import resample,vocab,encode_token
from train_row import abc,seeds
from train_glyph7 import split

def mix(d,harvest=False):
    rng=np.random.default_rng(80417)
    training,_,symbols,_=split(d)
    pool=defaultdict(list)
    if harvest:
        from harvest8 import collect
        natural=collect(d)
        print("training rows, matched glyphs", {k:len(natural[k]) for k in abc},flush=True)
    for c,p,_ in training+symbols:
        pool[c].append([resample(q) for q in p])
    templates=defaultdict(list)
    for desc in seeds:
        if desc[0] not in abc:continue
        pts=[np.array([[int(s[0]),int(s[1])] for s in l.split()],dtype=float) for l in desc[2:].split('|')]
        templates[desc[0]].append([resample(p) for p in pts])
    banned=set()
    for line in open(d/'raw8.jsonl'):
        _,label,tokens,part,_,_=json.loads(line)
        if part!='train':
            banned.add(''.join(c for c,_ in tokens))
    def digit():return str(rng.integers(0,10))
    def number():
        return ''.join(digit() for _ in range(int(rng.choice([1,1,1,2,2,3]))))
    def variable():return rng.choice(['x','y'])
    def atom():
        k=rng.integers(8)
        if k==0:return variable()
        if k==1:return digit()+variable()
        if k==2:return 'f('+variable()+')'
        return number()
    def side():
        a=atom()
        for _ in range(int(rng.choice([0,0,1,1,2,3]))):
            a+=rng.choice(['+','-','/'])+atom()
        return '('+a+')' if rng.random()<.24 else a
    data=[];meta=[];ys=[];rs=[]
    for _ in range(5000):
        text=side()
        if rng.random()<.32:text+='='+side()
        if text in banned or not (2<=len(text)<=18):continue
        cursor=0;strokes=[];slope=rng.uniform(-.035,.035)
        for c in text:
            sources=templates[c] if templates[c] and rng.random()<.20 else pool[c]
            if harvest and natural[c] and rng.random()<.78:sources=natural[c]
            source=sources[rng.integers(len(sources))]
            raw=np.stack(source).copy()
            lo=raw.min((0,1))
            size=raw.max((0,1))-lo
            s=22/max(.01,size.max())
            raw=(raw-lo)*s
            if c in 'xy':raw*=rng.uniform(.72,1.)
            shear=rng.uniform(-.14,.14)
            raw[:,:,0]+=raw[:,:,1]*shear
            raw[:,:,0]*=rng.uniform(.77,1.09)
            raw[:,:,1]*=rng.uniform(.86,1.12)
            if harvest and c in '/()':raw*=rng.uniform(1.0,1.36)
            raw[:,:,0]+=cursor-raw[:,:,0].min()
            raw[:,:,1]+=rng.normal(0,1.5)+slope*cursor-raw[:,:,1].max()*(.5 if c in '+-=' else 1)
            if c in '+-=':raw[:,:,1]-=10
            if harvest and c in '/()':raw[:,:,1]+=rng.uniform(0.,5.)
            cursor=raw[:,:,0].max()+rng.uniform(-1.,9.)
            strokes.extend(raw)
        if len(strokes)>64:continue
        meta.append(('',text,'assembled',False,len(strokes),len(text)))
        data.extend(strokes);ys.extend(encode_token(c) for c in text);rs.extend([0]*len(text))
    np.savez(d/'mix8.npz',ink=np.asarray(data,'f'),y=np.array(ys,'i'),r=np.array(rs,'i'))
    (d/'mixmeta.json').write_text(json.dumps(meta))
    print('assembled training rows',len(meta),'strokes',len(data))
if __name__=='__main__':mix(Path(sys.argv[1]),'--natural' in sys.argv)
