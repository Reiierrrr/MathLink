"""Make private local fixtures: genuine held-out UCI pen strokes arranged in
synthetic arithmetic layouts. The expression layouts/operators are synthetic.
No raw dataset examples are shipped. Never use these fixtures for fitting.
"""
import sys,json,random
from pathlib import Path
import numpy as np
from train_compact import pen

def shape(paths,x,y,w,h):
    p=np.concatenate(paths);a=p.min(0);b=np.maximum(p.max(0)-a,.001)
    return [((q-a)/b*[w,h]+[x,y]).tolist() for q in paths]
def main(data):
    rng=random.Random(6201)
    items=pen(data,'tes')
    glyphs={k:[p for label,p,_ in items if label==k] for k in '0123456789'}
    def digit(k,x,y,w,h):return shape(rng.choice(glyphs[k]),x,y,w,h)
    def plus(x,y):return [[[x,y+7],[x+12,y+7]],[[x+6,y],[x+6,y+14]]]
    rows=[]
    for i in range(75):
        a=rng.choice('0123456789');b=rng.choice('0123456789')
        ink=digit(a,0,10,14,22)+plus(20,14)+digit(b,38,10,14,22)
        label=a+'+'+b+'='
        rows.append(dict(kind='addition',label=label,answer='= '+str(int(a)+int(b)),paths=ink,heads=[]))
    for i in range(75):
        a=rng.choice('23456789');b=rng.choice('234')
        ink=digit(a,0,13,15,24)+digit(b,18,3,10,13)
        rows.append(dict(kind='power',label=a+'^'+b+'=',answer='= '+str(int(a)**int(b)),paths=ink,heads=[]))
    for i in range(50):
        a=rng.choice('123456789')
        ink=digit(a,12,0,12,16)+[[[3,20],[33,20]]]+digit(a,12,25,12,16)
        rows.append(dict(kind='fraction',label='('+a+')/('+a+')=',answer='= 1',paths=ink,heads=[]))
    # Known contradictory OCR primary heads; wrong auto result must never win
    # purely because both OCR passes repeat the wrong number.
    for i in range(30):
        a=rng.choice('56'); b='6' if a=='5' else '5'
        ink=digit(a,0,10,14,22)+plus(20,14)+digit(a,38,10,14,22)
        rows.append(dict(kind='conflicting OCR',label=a+'+'+a+'=',answer='= '+str(2*int(a)),paths=ink,heads=[b+'+'+b,b+'+'+b]))
    out=data/'p6_replay.json';out.write_text(json.dumps(rows));print('Saved',len(rows),'controlled assembled rows',out)
if __name__=='__main__':main(Path(sys.argv[1]))
