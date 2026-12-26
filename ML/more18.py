from prepare17 import *
d=Path(sys.argv[1])
records=json.loads(Path(__file__).with_name('records17.json').read_text())
blocked=set(sum(records.values(),[]))
held=set()
for split in ('valid','test'):
 held.update(np.load(d/(split+'17.npz'))['labels'])
rows=[];counts={}
with gzip.open(d/'mw17.gz') as g,tarfile.open(fileobj=g,mode='r|',bufsize=1<<20) as t:
 for item in t:
    if '/train/' not in item.name or not item.name.endswith('.inkml'):continue
    key=Path(item.name).stem
    if key in blocked:continue
    raw=t.extractfile(item).read().decode()
    tag=re.search('type="normalizedLabel">([^<]*)',raw)
    if not tag or 'type="inkCreationMethod">human<' not in raw:continue
    s=html.unescape(tag[1])
    tokens=parse(s)
    if not tokens:continue
    label=''.join((('^' if r==1 else '_') if r and tokens[i-1][1]!=r else '')+c for i,(c,r) in enumerate(tokens))
    if label in held or counts.get(label,0)>=5 or any(k not in alphabet for k in label):continue
    paths=traces(raw)
    if not 2<=len(paths)<=42 or len(tokens)>len(paths) or any(len(p)==0 for p in paths):continue
    x=extract(np.stack([resample(p) for p in paths]))[0]
    rows.append((key,label,x));counts[label]=counts.get(label,0)+1
    if len(rows)%2000==0:print(len(rows),flush=True)
print(len(rows))
Path(__file__).with_name('more18.json').write_text(json.dumps([r[0] for r in rows]))
np.savez(d/'more17.npz',x=np.concatenate([a[2] for a in rows]),n=[len(a[2]) for a in rows],labels=[a[1] for a in rows])
