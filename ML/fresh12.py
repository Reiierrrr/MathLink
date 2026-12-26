"""Build a separate evaluation cohort from the next human MathWriting records.
Run after preparing the P8 data and assembled rows. No writer ID filtering."""
from pathlib import Path
import json,sys,gzip,tarfile,hashlib,re,html
from prepare8 import parse,traces,abc

def fresh(d):
    prompts=set()
    used=set()
    for line in open(d/'raw8.jsonl'):
        key,label,tokens,part,target,paths=json.loads(line)
        prompts.add(tuple(map(tuple,tokens)))
        used.add(key)
    mixed={r[1] for r in json.loads((d/'mixmeta.json').read_text())}
    mixed.update(r[1] for r in json.loads((d/'mixmeta_natural.json').read_text()))
    parents=set()
    n=0
    pool=[]; unseen=[]; seen=set()
    with gzip.open(d/'new12.gz') as g,tarfile.open(fileobj=g,mode='r|',bufsize=1<<20) as t:
        for item in t:
            if item.name.endswith('/symbols.jsonl'):
                parents.update(json.loads(x)['sourceSampleId'] for x in t.extractfile(item))
            if not item.name.endswith('.inkml') or '/train/' not in item.name:continue
            n+=1
            if n<=75000:continue
            if n>150000:break
            key=Path(item.name).stem
            if key in parents or key in used:continue
            raw=t.extractfile(item).read().decode()
            if 'type="inkCreationMethod">human<' not in raw:continue
            label=html.unescape(re.search('type="normalizedLabel">([^<]*)',raw)[1]).replace(' ','')
            tokens=parse(label)
            if not tokens:continue
            flat=''.join(c for c,r in tokens)
            if not (set(flat)<=set(abc) and all(r==0 or (r==1 and c.isdigit()) for c,r in tokens)
                    and any(c.isdigit() for c in flat)):continue
            assert key not in seen
            seen.add(key)
            text=''.join(('^' if r==1 and not tokens[i-1][1] else '')+c for i,(c,r) in enumerate(tokens))
            row=[text,[p.tolist() for p in traces(raw)]]
            pool.append(row)
            if tuple(tokens) not in prompts and flat not in mixed:unseen.append(row)
    assert parents and n==150001
    for name,rows in [('fresh12',pool),('novel12',unseen)]:
        b=json.dumps(rows,separators=(',',':')).encode()
        (d/(name+'.json')).write_bytes(b)
        print(name,len(rows),'rows',len(set(r[0] for r in rows)),'prompts',hashlib.sha256(b).hexdigest())
if __name__=='__main__':fresh(Path(sys.argv[1]))
