"""Validate user-confirmed MathLink exports; keep session splits separate.
No upload, network access, or automatic transcription. Only use with consent.
"""
import argparse, json, math, hashlib
from pathlib import Path

def read(folder):
    out=[]
    for p in sorted(Path(folder).rglob('*.json')):
        d=json.loads(p.read_text(encoding='utf-8'))
        if d.get('schema')!='mathlink-ink-v1':raise ValueError(f'{p}: wrong schema')
        label=d['label'].strip(); paths=d['strokes']
        if not label or len(label)>160 or '\n' in label or '?' in label:raise ValueError(f'{p}: confirm label')
        if not isinstance(paths,list) or not 1<=len(paths)<=220:raise ValueError(f'{p}: invalid strokes')
        for line in paths:
            if not isinstance(line,list) or not 1<=len(line)<=10000:raise ValueError(f'{p}: invalid trace')
            for xy in line:
                if not isinstance(xy,list) or len(xy)!=2 or any(not isinstance(n,(int,float)) or not math.isfinite(n) or abs(n)>1e6 for n in xy):
                    raise ValueError(f'{p}: invalid coordinate')
        digest=hashlib.sha256(json.dumps(paths,separators=(',',':')).encode()).hexdigest()
        out.append((label,paths,digest))
    return out

def validate(train,valid,test):
    groups=[read(p) for p in (train,valid,test)]
    seen=set()
    for g in groups:
        if not g:raise ValueError('Each split needs at least one export.')
        ids={v[2] for v in g}
        if len(ids)!=len(g) or ids & seen:raise ValueError('Duplicate strokes within/across splits.')
        seen|=ids
    return groups

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('train','validation','test','output'):p.add_argument('--'+name,required=True,type=Path)
    a=p.parse_args()
    groups=validate(a.train,a.validation,a.test)
    a.output.mkdir(parents=True,exist_ok=True)
    for name,g in zip(('train','validation','test'),groups):
        (a.output/(name+'.json')).write_text(json.dumps([[k,p] for k,p,_ in g],ensure_ascii=False))
        print(name,len(g),'rows;',sum(len(k)==1 for k,_,_ in g),'single-character labels')
    print('Keep these private. Split by whole writing session/page before copying files.')
if __name__=='__main__':main()
