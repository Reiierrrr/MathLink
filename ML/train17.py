import numpy as np,torch,sys,time,json,random,hashlib
from pathlib import Path
from torch import nn
from prepare17 import alphabet
from torch.nn import functional as F
d=Path(sys.argv[1]); out=Path(__file__).resolve().parents[1]
torch.set_num_threads(2);torch.manual_seed(1717);random.seed(1717)
N=len(alphabet); H=128
class Reader(nn.Module):
 def __init__(self):
    super().__init__()
    self.proj=nn.Linear(128,H)
    self.local=nn.Linear(3*H,H)
    self.qkv=nn.Linear(H,H*3)
    self.mix=nn.Linear(H*4,H)
    self.head=nn.Linear(H,N*2)
 def forward(self,x,n):
    mask=torch.arange(x.shape[1])[None,:]<n[:,None]
    def window(y):
        pad=F.pad(y*mask[:,:,None],(0,0,1,1))
        return torch.cat([pad[:,:-2],pad[:,1:-1],pad[:,2:]],-1)
    def drop(y):return F.dropout(y,.12,self.training)
    z=drop(F.relu(self.proj(x)))
    u=z+drop(F.relu(self.local(window(z))))
    q,k,v=self.qkv(u).chunk(3,-1)
    weights=(q@k.transpose(1,2)/H**.5).masked_fill(~mask[:,None,:],-1e6).softmax(-1)
    h=u+drop(F.relu(self.mix(torch.cat((window(u),weights@v),-1))))
    return self.head(h).view(x.shape[0],-1,N)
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
        if training:x=x+torch.randn_like(x)*.012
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
    (out/'MathInk.swiftpm/Sources/Resources/Sequence17.bin').write_bytes(payload)
    torch.save(m.state_dict(),d/'checkpoint.pt')
m=Reader();optimizer=torch.optim.AdamW(m.parameters(),lr=.002)
start=time.time()
while not (d/'train17.npz').exists() and not (d/'first17.npz').exists():time.sleep(2)
time.sleep(1)
train=load('train' if (d/'train17.npz').exists() else 'first')
best=1e10; chosen=0;val=None
for epoch in range(20):
    m.train()
    for g in optimizer.param_groups:g['lr']=.002 if epoch<11 else .00075 if epoch<17 else .00025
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
while not (d/'test17.json').exists():time.sleep(2)
m.load_state_dict(torch.load(d/'checkpoint.pt',weights_only=True));m.eval()
report=dict(train=len(train),validation=score(load('valid')),test=score(load('test')),epoch=chosen,alphabet=alphabet,parameters=sum(p.numel() for p in m.parameters()),sha256=hashlib.sha256((out/'MathInk.swiftpm/Sources/Resources/Sequence17.bin').read_bytes()).hexdigest())
print(report);(out/'ML/sequence17.json').write_text(json.dumps(report,indent=2))
sample=load('valid')[len(load('valid'))//2][0]
with torch.no_grad():z=m(sample[None],torch.tensor([len(sample)]))[0]
(out/'Tests/parity17.json').write_text(json.dumps(dict(features=sample.flatten().tolist(),logits=z.flatten().tolist(),text=decode(z.argmax(-1).tolist()))))
