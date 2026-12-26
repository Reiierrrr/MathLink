"""Whole human rows. Reuse the exact P8 geometry shared with the Swift runtime."""
from prepare8 import parse,traces
from features8 import extract,resample
from pathlib import Path
import sys,hashlib,html,re,tarfile,gzip,json,numpy as np
alphabet='~0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ+-=∫()/<>|[]!.,:×·÷π∞≤≥≠±→αβθγλδ^_'
def convert(raw):
    tag=re.search('type="normalizedLabel">([^<]*)',raw)
    if not tag or 'type="inkCreationMethod">human<' not in raw:return
    tokens=parse(html.unescape(tag[1]))
    if not tokens:return
    if any(c not in alphabet or (r and not c.isdigit()) for c,r in tokens):return
    label=''.join((('^' if r==1 else '_') if r and tokens[i-1][1]!=r else '')+c for i,(c,r) in enumerate(tokens))
    paths=traces(raw)
    if not 2<=len(paths)<=36 or len(tokens)>len(paths) or any(len(p)==0 for p in paths):return
    x=extract(np.stack([resample(p) for p in paths]))[0]
    return label,x,paths
if __name__=='__main__':
    d=Path(sys.argv[1]); archive=d/'mw17.gz'
    partitions=dict(train=[],valid=[],test=[]); seen={}; parents=set()
    with gzip.open(archive) as g, tarfile.open(fileobj=g,mode='r|',bufsize=1<<20) as t:
        for item in t:
            if item.name.endswith('/symbols.jsonl'):
                parents.update(json.loads(x)['sourceSampleId'] for x in t.extractfile(item))
            part=Path(item.name).parent.name
            if part not in partitions or not item.name.endswith('.inkml'):continue
            target=part=='train'
            rows=partitions[part]
            if len(rows)>=(18000 if target else 900):continue
            key=Path(item.name).stem
            if key in parents:continue
            example=convert(t.extractfile(item).read().decode())
            if not example:continue
            label,x,p=example
            if label in seen and (seen[label][0]!=part or seen[label][1]>=(4 if target else 2)):continue
            seen.setdefault(label,[part,0])[1]+=1
            rows.append((key,label,x,None if target else [v.tolist() for v in p]))
            if len(rows)%1000==0:print(part,len(rows),flush=True)
            if len(rows)==18000:
                np.savez(d/'first17.npz',x=np.concatenate([a[2] for a in rows]),n=[len(a[2]) for a in rows],labels=[a[1] for a in rows])
    manifest={}
    for part,rows in partitions.items():
        print(part,len(rows),flush=True)
        manifest[part]=[a[0] for a in rows]
        np.savez(d/(part+'17.npz'),x=np.concatenate([a[2] for a in rows]),n=[len(a[2]) for a in rows],labels=[a[1] for a in rows])
        if part!='train':(d/(part+'17.json')).write_text(json.dumps([[a[1],a[3]] for a in rows]))
    Path(__file__).with_name('records17.json').write_text(json.dumps(manifest))
