"""MathWriting 2024 human ink → multi-label whole-row layout model.
Noncommercial CC BY-NC-SA 4.0. See Layout.md. Use a separate scratch directory."""
from pathlib import Path
import tarfile,gzip,json,sys,hashlib,html,re
import numpy as np
from prepare_ink import traces
names=['fraction','radical','superscript','subscript','integral','equals','summation','parentheses']
tags=[r'\frac',r'\sqrt','^','_',r'\int','=',r'\sum','(']
def features(paths):
    p=np.concatenate(paths)
    lo=p.min(0); span=np.maximum(p.max(0)-lo,.01)
    q=(p-lo)/span
    x,y=np.floor(q*31+.500000001).astype(int).T
    order=np.repeat(np.arange(1,len(paths)+1)/len(paths),list(map(len,paths)))
    f=np.zeros(2304,np.float32)
    f[y*32+x]=1
    np.maximum.at(f,1024+y*32+x,order)
    start=0
    for i,path in enumerate(paths[:32]):
        a=q[start:start+len(path)]
        f[2048+8*i:2056+8*i]=np.r_[a[0],a[-1],a.min(0),a.max(0)]
        start+=len(path)
    return f
def prepare(d):
    counts=dict(test=2500,valid=2500,train=32000)
    used=set(); rows={k:[] for k in counts}; parents=set()
    with open(d/'full.gz','rb') as f:
        assert hashlib.file_digest(f,'sha256').hexdigest()=='f1977f120b0efa8abf715ac544b0596b213b099133da99b5e64f946730929269'
    with gzip.open(d/'full.gz') as g,tarfile.open(fileobj=g,mode='r|',bufsize=1<<20) as t:
        for item in t:
            if item.name.endswith('/symbols.jsonl'):
                parents.update(json.loads(x)['sourceSampleId'] for x in t.extractfile(item))
            part=Path(item.name).parent.name
            if part not in counts or len(rows[part])>=counts[part] or not item.name.endswith('.inkml'):continue
            key=Path(item.name).stem
            if key in parents:continue
            raw=t.extractfile(item).read().decode()
            if 'type="inkCreationMethod">human<' not in raw:continue
            label=html.unescape(re.search('type="normalizedLabel">([^<]*)',raw)[1]).replace(' ','')
            if label in used:continue
            paths=traces(raw)
            if not 2<=len(paths)<=64 or not all(len(p) for p in paths):continue
            used.add(label)
            y=[float(t in label) for t in tags]
            rows[part].append((key,hashlib.sha256(label.encode()).hexdigest(),features(paths),y))
            if len(rows[part])==1:
                (d/(part+'fixture.json')).write_text(json.dumps([p.tolist() for p in paths]))
            if len(rows[part])%1000==0:print(part,len(rows[part]),flush=True)
            if all(len(rows[k])>=counts[k] for k in rows):break
    for k,r in rows.items():
        print(k,len(r),flush=True)
        ids,h,x,y=zip(*r)
        np.savez(d/(k+'15.npz'),X=np.array(x),Y=np.array(y,dtype='f'),ids=ids,h=h)
if __name__=='__main__':prepare(Path(sys.argv[1]))
