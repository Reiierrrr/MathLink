import numpy as np,torch,sys,time,json,random,hashlib
from pathlib import Path
from torch import nn
from prepare17 import alphabet
from torch.nn import functional as F
d=Path(sys.argv[1]); out=Path(__file__).resolve().parents[1]
torch.set_num_threads(4);torch.manual_seed(1717);random.seed(1717)
N=len(alphabet); H=128
class Reader(nn.Module):
 def __init__(self):
    super().__init__()
    self.proj=nn.Linear(128,H)
    self.layers=nn.ModuleList([nn.Sequential(nn.Linear(3*H,H),nn.LayerNorm(H),nn.SiLU(),nn.Dropout(.18)) for _ in range(5)])
    self.head=nn.Linear(H,N*2)
 def forward(self,x,n):
    mask=torch.arange(x.shape[1])[None,:]<n[:,None]
    z=F.silu(self.proj(x))
    for layer in self.layers:
        pad=F.pad(z*mask[:,:,None],(0,0,1,1))
        z=z+layer(torch.cat([pad[:,:-2],pad[:,1:-1],pad[:,2:]],-1))
    return self.head(z).view(x.shape[0],-1,N)
def load(name):
    a=np.load(d/(name+'17.npz')); rows=[]
    for x,y in zip(np.split(a['x'],np.cumsum(a['n'])[:-1]),a['labels']):
        rows.append((torch.from_numpy(x),torch.tensor([alphabet.index(k) for k in y]),str(y)))
    return sorted(rows,key=lambda r:len(r[0]))
def batches(rows,training=False):
    groups=[rows[i:i+128] for i in range(0,len(rows),128)]
    if training:random.shuffle(groups)
    for group in groups:
        x,y,s=zip(*group)
        n=torch.tensor(list(map(len,x)))
        x=nn.utils.rnn.pad_sequence(x,batch_first=True)
        if training:x=x+torch.randn_like(x)*.028
        yield x,n,torch.cat(y),torch.tensor(list(map(len,y))),s
def decode(ids):
    return ''.join(alphabet[v] for i,v in enumerate(ids) if v and (not i or ids[i-1]!=v))
def score(rows):
    m.eval(); good=0; loss=0
    with torch.no_grad():
        for x,n,y,b,s in batches(rows):
            logits=m(x,n)
            loss+=len(s)*F.ctc_loss(logits.log_softmax(-1).transpose(0,1),y,2*n,b).item()
            for pred,l,label in zip(logits.argmax(-1).tolist(),n.tolist(),s):
                good+=decode(pred[:2*l])==label
    return dict(total=len(rows),exact=good,loss=loss/len(rows))
def save():
    payload=b''.join(p.detach().numpy().astype('<f4').tobytes() for p in m.parameters())
    (out/'MathInk.swiftpm/Sources/Resources/Sequence18.bin').write_bytes(payload)
    torch.save(m.state_dict(),d/'checkpoint18.pt')
m=Reader();optimizer=torch.optim.AdamW(m.parameters(),lr=.002)
start=time.time()
while not (d/'train17.npz').exists() and not (d/'first17.npz').exists():time.sleep(2)
time.sleep(1)
train=load('train' if (d/'train17.npz').exists() else 'first')
best=1e10; chosen=0;val=None
for epoch in range(42):
    m.train()
    for g in optimizer.param_groups:g['lr']=.0015 if epoch<22 else .00055 if epoch<34 else .00015
    for x,n,y,b,s in batches(train,True):
        z=m(x,n)
        loss=F.ctc_loss(z.log_softmax(-1).transpose(0,1),y,2*n,b)
        optimizer.zero_grad();loss.backward();nn.utils.clip_grad_norm_(m.parameters(),5);optimizer.step()
    if (d/'valid17.json').exists() and val is None:val=load('valid')
    stats=score(val) if val else {}
    print(epoch+1,loss.item(),stats,round(time.time()-start,1),flush=True)
    if not val or stats['loss']<best:
        if val:best=stats['loss']
        chosen=epoch+1;save()
    if epoch==13: (d/"seed18.pt").write_bytes((d/"checkpoint18.pt").read_bytes())
while not (d/'test17.json').exists():time.sleep(2)
m.load_state_dict(torch.load(d/'checkpoint18.pt',weights_only=True));m.eval()
report=dict(train=len(train),validation=score(load('valid')),test=score(load('test')) if "--test" in sys.argv else None,epoch=chosen,alphabet=alphabet,parameters=sum(p.numel() for p in m.parameters()),sha256=hashlib.sha256((out/'MathInk.swiftpm/Sources/Resources/Sequence18.bin').read_bytes()).hexdigest())
print(report);(out/'ML/sequence18.json').write_text(json.dumps(report,indent=2))
sample=load('valid')[len(load('valid'))//2][0]
with torch.no_grad():z=m(sample[None],torch.tensor([len(sample)]))[0]
(out/'Tests/parity18.json').write_text(json.dumps(dict(features=sample.flatten().tolist(),logits=z.flatten().tolist(),text=decode(z.argmax(-1).tolist()))))
