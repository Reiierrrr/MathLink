"""Independent arrangement test. Exclude every stroke used in both original
replays by normalized coordinates, even within a multistroke glyph."""
import sys,json,random,numpy as np
from pathlib import Path
from train_compact import pen
from replay_p6 import shape
def signature(path):
    p=np.asarray(path)
    return tuple(np.round((p-p.min(0))/np.maximum(np.ptp(p,axis=0),.00001),5).ravel())
def make(d):
    used={signature(p) for f in ['p6_replay','stress7'] for r in json.loads((d/(f+'.json')).read_text()) for p in r['paths'] if len(p)>=4}
    pool=[(k,p) for k,p,w in pen(d,'tes') if all(len(q)<4 or signature(q) not in used for q in p)]
    rand=random.Random(140462)
    rand.shuffle(pool)
    rows=[]
    def digit(x,y,h):
        k,p=pool.pop()
        return k,shape(p,x,y+rand.uniform(-1,1),h*rand.uniform(.4,.94),h)
    for i in range(200):
        a,p=digit(0,5,25);b,q=digit(45,5,25)
        plus=[[[26,16],[40,17]],[[33,9],[32,25]]]
        rows.append(dict(kind='sum',label=a+'+'+b+'=',paths=p+plus+q,heads=[]))
        a,p=digit(0,16,22);b,q=digit(23,5,14)
        rows.append(dict(kind='power',label=a+'^'+b+'=',paths=p+q,heads=[]))
        a,p=digit(8,1,18);b,q=digit(8,29,18)
        while b=='0':b,q=digit(8,29,18)
        rows.append(dict(kind='fraction',label=f'({a})/({b})=',paths=p+[[[0,24],[35,23]]]+q,heads=[]))
    (d/'extra14.json').write_text(json.dumps(rows))
if __name__=='__main__': make(Path(sys.argv[1]))
