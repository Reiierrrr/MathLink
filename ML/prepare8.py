"""Extract real handwritten rows only from the verified MathWriting 2024 training prefix.
Temporary data stays outside the app. Keep the P7 diagnostic, parents of
isolated symbols, and identical prompts separate from the new training split.
"""
from pathlib import Path
import sys, hashlib, re, json, gzip, tarfile, html
from collections import Counter
from prepare_ink import verify, traces
from train_row import abc

def parse(label):
    s=label.replace(' ','')
    for a,b in [(r'\int','∫'),(r'\times','×'),(r'\cdot','·'),(r'\div','÷'),(r'\pi','π'),(r'\infty','∞'),(r'\leq','≤'),(r'\geq','≥'),(r'\neq','≠'),(r'\pm','±'),(r'\to','→'),(r'\sin','sin'),(r'\cos','cos'),(r'\tan','tan'),(r'\log','log'),(r'\ln','ln'),(r'\alpha','α'),(r'\beta','β'),(r'\theta','θ'),(r'\gamma','γ'),(r'\lambda','λ'),(r'\delta','δ')]:
        s=s.replace(a,b)
    if not set(s)<=set('0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ+-=∫()/<>^_{}|[]!.,:×·÷π∞≤≥≠±→αβθγλδ'):return None
    # Only single-level scripts can safely follow the same left-to-right order.
    tokens=[]
    while s:
        if s[0] in '^_':
            m=re.match(r'([\^_])\{([^{}\^_]+)\}',s)
            if not m or not tokens or tokens[-1][1]!=0:return None
            tokens += [(c,1 if m[1]=='^' else 2) for c in m[2]]
            s=s[len(m[0]):]
        elif s[0] in '{}':return None
        else:
            tokens.append((s[0],0))
            s=s[1:]
    return tokens if 2<=len(tokens)<=40 else None

def extract(data):
    archive=data/'mw2.gz'
    verify(archive,'8304e14e35b26b00a91990bba86ecb36e4938ead1ecf06d656da2eef2c956b01',369098752)
    parents=set()
    rows=[]
    n=0
    hist=Counter()
    with gzip.open(archive) as g,tarfile.open(fileobj=g,mode='r|') as t:
        for item in t:
            if item.name.endswith('/symbols.jsonl'):
                parents.update(json.loads(x)['sourceSampleId'] for x in t.extractfile(item))
            if not item.name.endswith('.inkml') or '/train/' not in item.name:continue
            n+=1
            key=Path(item.name).stem
            raw=t.extractfile(item).read().decode()
            if 'type="inkCreationMethod">human<' in raw:
                label=html.unescape(re.search('type="normalizedLabel">([^<]*)',raw)[1]).replace(' ','')
                tokens=parse(label)
                if tokens and key not in parents:
                    paths=traces(raw)
                    text=''.join(c for c,r in tokens)
                    orig=len(label)<=12 and set(label)<=set(abc) and any(c.isdigit() for c in label)
                    eligible=set(text)<=set(abc) and all(r==0 or (r==1 and c.isdigit()) for c,r in tokens) and any(c.isdigit() for c in text)
                    hist['P7' if orig else 'target' if eligible else 'aux']+=1
                    rows.append((key,label,tokens,orig,eligible,paths))
            if n%10000==0:print(n,hist,flush=True)
            if n==75000:break
    assert n==75000 and hist['P7']==97 and parents
    frozen={label for _,label,_,orig,_,_ in rows if orig}
    def bucket(label):
        return int(hashlib.sha256(('P8-split/'+label).encode()).hexdigest()[:8],16)%100
    def tag(label,orig):
        if orig:return 'p7'
        if label in frozen:return 'excluded'
        h=bucket(label)
        return 'train' if h<80 else 'val' if h<90 else 'test'
    stats=Counter()
    with (data/'raw8.jsonl').open('w') as f:
        for key,label,tokens,orig,eligible,paths in rows:
            split=tag(label,orig)
            stats[(split,eligible)]+=1
            f.write(json.dumps([key,label,tokens,split,eligible,[p.tolist() for p in paths]],separators=(',',':'),ensure_ascii=False)+'\n')
    print(n,hist,stats,flush=True)
if __name__=='__main__':extract(Path(sys.argv[1]))
