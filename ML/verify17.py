"""Independent visual digit verifier. Fit and calibrate exclusively on training writers."""
from train_compact import pen
from pathlib import Path
import torch,numpy as np,sys,json,hashlib
from torch import nn
from scipy.special import softmax
from scipy.optimize import minimize_scalar
torch.set_num_threads(2);torch.manual_seed(1701)
d=Path(sys.argv[1]); root=Path(__file__).resolve().parents[1]
assert hashlib.sha256((d/'pen.zip').read_bytes()).hexdigest()=='1e02bea023613c2b11c9492f6f34caf975420455934f3527d270cee9a1f03b64'
def image(p):
    a=np.concatenate(p); lo=a.min(0); w=np.maximum(np.ptp(a,axis=0),1e-5)
    z=np.zeros((24,24),'f')
    for line in p:
        xy=(line-lo)/w*19+2
        u=xy;v=np.vstack([xy[1:],xy[-1:]])
        n=np.maximum(1,np.ceil(np.abs(v-u).max(1)*2-1e-8).astype(int))
        i=np.repeat(np.arange(len(n)),n)
        t=(np.arange(len(i))-np.repeat(n.cumsum()-n,n))/n[i]
        x,y=(u[i]+(v-u)[i]*t[:,None]).T
        for j in [0,1]:
            for k in [0,1]:
                r=x.astype(int)+j;c=y.astype(int)+k
                np.maximum.at(z,(c,r),(1-abs(r-x))*(1-abs(c-y)))
    return z
def dataset(part):
    r=pen(d,part)
    return torch.tensor(np.stack([image(p) for _,p,_ in r]))[:,None],torch.tensor([int(k) for k,_,_ in r]),torch.tensor([w for _,_,w in r])
x,y,w=dataset('tra');v=torch.isin(w,w.unique()[-5:]);ids=torch.where(~v)[0]
net=nn.Sequential(nn.Conv2d(1,16,5,stride=2),nn.ReLU(),nn.Conv2d(16,32,4,stride=2),nn.ReLU(),nn.Flatten(),nn.Linear(512,96),nn.ReLU(),nn.Dropout(.25),nn.Linear(96,10))
opt=torch.optim.AdamW(net.parameters(),lr=.003)
best=1e8
for e in range(32):
    net.train()
    if e==22:opt.param_groups[0]['lr']=.0007
    for j in ids[torch.randperm(len(ids))].split(128):
        inp=x[j]
        a=torch.eye(2,3)[None]+torch.randn(len(j),2,3)*.045
        inp=nn.functional.grid_sample(inp,nn.functional.affine_grid(a,inp.shape,align_corners=False),align_corners=False)
        loss=nn.functional.cross_entropy(net(inp),y[j])
        opt.zero_grad();loss.backward();opt.step()
    net.eval()
    with torch.no_grad():z=net(x[v]);loss=nn.functional.cross_entropy(z,y[v]).item()
    if loss<best:
        best=loss;pick=e+1;torch.save(net.state_dict(),d/'visual.pt')
net.load_state_dict(torch.load(d/'visual.pt',weights_only=True));net.eval()
with torch.no_grad():
    temp=float(minimize_scalar(lambda scale:nn.functional.cross_entropy(net(x[v])/scale,y[v]).item(),bounds=(.5,3),method='bounded').x)
    net[-1].weight.div_(temp);net[-1].bias.div_(temp)
    z=net(x[v]);test,t,_=dataset('tes');scores=net(test)
    payload=b''.join(p.numpy().astype('<f4').tobytes() for p in net.parameters())
    (root/'MathInk.swiftpm/Sources/Resources/Visual17.bin').write_bytes(payload)
    stats=dict(sha256=hashlib.sha256(payload).hexdigest(),parameters=len(payload)//4,train=len(ids),valid=int(v.sum()),validCorrect=int((z.argmax(1)==y[v]).sum()),epoch=pick,temperature=temp,test=len(t),correct=int((scores.argmax(1)==t).sum()))
    print(stats)
    (root/'ML/visual17.json').write_text(json.dumps(stats,indent=2))
    (root/'Tests/visual17.json').write_text(json.dumps(dict(logits=scores[:10].tolist())))
