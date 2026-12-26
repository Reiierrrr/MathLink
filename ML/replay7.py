"""Additional controlled stress cases. No model training. Do not tune on this set.
Genuine UCI test digits with synthetic page positions, marks and OCR conflicts.
Run from the source root with python3 ML/replay7.py ../data.
"""
from pathlib import Path
from train_compact import pen
from prepare_ink import verify
from replay_p6 import shape
import sys,random,json

def make(data):
    verify(data/'pen.zip','1e02bea023613c2b11c9492f6f34caf975420455934f3527d270cee9a1f03b64')
    rng=random.Random(772105)
    samples=pen(data,'tes')
    pool={k:[p for label,p,_ in samples if label==k] for k in '0123456789'}
    for group in pool.values():rng.shuffle(group)
    def digit(k,x,y,h):
        return shape(pool[str(k)].pop(),x+rng.uniform(-1,1),y+rng.uniform(-2,2),h*rng.uniform(.48,.77),h)
    def bar(x,y,w):
        return [[[x,y],[x+w,y+rng.uniform(-1,1)]]]
    def plus(x,y):
        return bar(x,y,13)+[[[x+6,y-7],[x+rng.uniform(5,8),y+7]]]
    def stack(a,b,x):
        return digit(a,x+8,0,16)+bar(x,20,29)+digit(b,x+8,25,16)
    rows=[]
    for n in range(60):
        a,b=rng.sample(range(1,10),2)
        rows.append(('unequal',f'({a})/({b})=',stack(a,b,0),[]))
        c,d=rng.sample(range(1,10),2)
        rows.append(('two bars',f'({a})/({b})+({c})/({d})=',stack(a,b,0)+plus(35,20)+stack(c,d,55),[]))
        rows.append(('prefix',f'{a}+({c})/({d})=',digit(a,0,10,20)+plus(22,20)+stack(c,d,43),[]))
        high=rng.choice([2,3,4])
        rows.append(('raised',f'{b}^{high}=',digit(b,0,14,24)+digit(high,21,3,13),[f'{b}{high}']))
        # A wrong transcript that evaluates to the same result must still be detected.
        ink=digit(a,0,9,23)+plus(23,21)+digit(b,42,10,23)
        rows.append(('same sum conflict',f'{a}+{b}=',ink,[f'{b}+{a}']*2))
    out=[dict(kind=k,label=l,paths=p,heads=h) for k,l,p,h in rows]
    (data/'stress7.json').write_text(json.dumps(out))
    print(len(out),'assembled stress rows')

if __name__=='__main__':make(Path(sys.argv[1]))
