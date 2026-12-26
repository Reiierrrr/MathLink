"""Official MathWriting test split only, human rows, original order. No OCR."""
from pathlib import Path
import sys,re,tarfile,json,gzip,html
from prepare8 import parse,traces
d=Path(sys.argv[1])
rows=[]; prompts=set()
with gzip.open(d/'full.gz') as g,tarfile.open(fileobj=g,mode='r|',bufsize=1<<20) as t:
    for item in t:
        if '/test/' not in item.name or not item.name.endswith('.inkml'):continue
        raw=t.extractfile(item).read().decode()
        if 'type="inkCreationMethod">human<' not in raw:continue
        label=html.unescape(re.search('type="normalizedLabel">([^<]*)',raw)[1]).replace(' ','')
        tokens=parse(label)
        if not tokens or not any(k.isdigit() for k,_ in tokens):continue
        if not all(k in '0123456789xy+-=()/df∫' and (r==0 or r==1 and k.isdigit()) for k,r in tokens):continue
        target=''.join(('^' if r==1 and tokens[i-1][1]==0 else '')+k for i,(k,r) in enumerate(tokens))
        rows.append([target,[p.tolist() for p in traces(raw)]])
        prompts.add(target)
print(len(rows),len(prompts))
(d/'unseen.json').write_text(json.dumps(rows))
