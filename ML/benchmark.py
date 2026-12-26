"""Unseen UCI writers, all 21 outputs compete. Does not measure layout or OCR."""
import sys,json,hashlib
from pathlib import Path
import numpy as np
from train_row import target,abc,S,root
from validate_row import read_net,forward

def test(path, data):
    net=read_net(path)
    x,y=data['x'],data['y']
    assert len(y)==3498
    # All slots but the first are blank for each isolated digit.
    w,b,o,c=net
    z=(np.maximum(x.astype('f')@w[:256]+b,0)@o[:,:len(abc)]+c[:len(abc)])
    pred=z.argmax(1)
    counts={}
    for k in range(10):
        actual=y==k
        counts[str(k)]=[int((pred[actual]==k).sum()),int(actual.sum())]
    wrong56=int(((y==5)&(pred==6)).sum())
    wrong65=int(((y==6)&(pred==5)).sum())
    # Disjoint pairs of unseen UCI digits. Fixed + mask, symbols pre-grouped.
    order=np.random.default_rng(971).permutation(len(y)).reshape(-1,2)
    pure=np.zeros((len(order),S,256),'f')
    pure[:,0]=x[order[:,0]]
    pure[:,2]=x[order[:,1]]
    pure[:,1,8*16:9*16]=1
    pure[:,1,8::16]=1
    expected=np.column_stack([y[order[:,0]],np.full(len(order),abc.index('+')),y[order[:,1]]])
    got=np.concatenate([forward(net,r.reshape(len(r),-1))[:,:3].argmax(2) for r in np.array_split(pure,6)])
    hits=int((got==expected).all(1).sum())
    return dict(sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                digits=[int((pred==y).sum()),len(y)],per_digit=counts,
                five_read_as_six=wrong56,six_read_as_five=wrong65,
                composed_additions=[hits,len(order)])
if __name__=='__main__':
    data=np.load(Path(sys.argv[1])/'test.npz')
    reports={}
    for tag,path in [('4.2',Path(sys.argv[2])),('5',target)]:
        reports[tag]=test(path,data)
        print(tag,reports[tag],flush=True)
    assert reports['4.2']['sha256']!=reports['5']['sha256']
    (root/'ML/handwriting.json').write_text(json.dumps(reports,indent=2))
