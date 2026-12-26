"""Audit the training/dev/test separation and rebuild P7 development JSON.
Raw inputs and the serialized rows all stay in the local data directory.
"""
import json,sys,hashlib
from collections import defaultdict
from pathlib import Path

def audit(d):
    ids=defaultdict(set)
    prompts=defaultdict(set)
    train=json.loads((d/'meta8.json').read_text())
    train_ids={r[0] for r in train if r[2]=='train'}
    primary=[]
    held=[]
    for line in open(d/'raw8.jsonl'):
        key,label,tokens,split,eligible,ink=json.loads(line)
        if split=='train' and key not in train_ids:continue
        if split=='test' and not eligible:continue
        prompt=tuple((c,role) for c,role in tokens)
        prompts[split].add(prompt)
        ids[split].add(key)
        if split=='p7':
            primary.append([label,ink])
        elif split=='test':
            held.append([''.join(('^' if r==1 and not tokens[i-1][1] else '')+c for i,(c,r) in enumerate(tokens)),ink])
    assert len(primary)==97 and len(held)==66
    assert train_ids==ids['train'] and len(train_ids)==6019
    assert held==json.loads((d/'holdout8.json').read_text())
    for part in ['p7','val','test']:
        assert not (ids['train'] & ids[part])
        assert not (prompts['train'] & prompts[part])
    assert not (prompts['test'] & prompts['p7'])
    assert not (prompts['test'] & prompts['val'])
    mixed={r[1] for r in json.loads((d/'mixmeta.json').read_text())}
    for part in ['p7','val','test']:
        assert not (mixed & {''.join(c for c,r in a) for a in prompts[part]})
    for file,rows in [('expressions.json',primary[:37]),('independent.json',primary[37:])]:
        path=d/file
        if path.exists():assert json.loads(path.read_text())==rows
        else:path.write_text(json.dumps(rows))
    print('PASS disjoint training IDs and token/position prompts, generated text exclusions')
    print('Full-row training prompts',len(prompts['train']),'P7 prompts',len(prompts['p7']),'test prompts',len(prompts['test']))
    for name,rows in [('P7',primary),('held',held)]:
        print(name,len(rows),'ordered rows SHA256',hashlib.sha256(json.dumps(rows,separators=(',',':')).encode()).hexdigest())

if __name__=='__main__':audit(Path(sys.argv[1]))
