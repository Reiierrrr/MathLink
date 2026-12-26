"""Freeze candidate and high-confidence cutoff on validation before test."""
from pathlib import Path
src=Path(__file__).with_name('train18.py').read_text()
exec(src[:src.index('m=Reader();')])
torch.set_num_threads(2)
m=Reader()
def evaluate(rows):
    m.eval()
    out=[]
    with torch.no_grad():
        for x,n,y,b,s in batches(rows):
            z=m(x,n).log_softmax(-1)
            peak,ids=z.max(-1)
            for a,l,label,q in zip(ids.tolist(),n.tolist(),s,peak.tolist()):
                text=decode(a[:2*l])
                out.append((sum(q[:2*l]),text==label,len(label),text))
    return out
val=load('valid')
class Pair(nn.Module):
    def __init__(self):
        super().__init__()
        self.a=Reader();self.b=Reader()
        self.a.load_state_dict(torch.load(d/'checkpoint18.pt',weights_only=True))
        self.b.load_state_dict(torch.load(d/'extended18.pt',weights_only=True))
    def forward(self,x,n):return (self.a(x,n)+self.b(x,n))*.5
plan={}
for name in ['checkpoint18','extended18']:
    m.load_state_dict(torch.load(d/(name+'.pt'),weights_only=True))
    plan[name]=score(val)
m=Pair();plan["mean"]=score(val)
print(plan)
chosen=max(plan,key=lambda name:(plan[name]['exact'],-plan[name]['loss']))
if chosen!="mean":m=Reader();m.load_state_dict(torch.load(d/(chosen+'.pt'),weights_only=True))
v=sorted(evaluate(val),reverse=True,key=lambda a:a[0])
cut=1.
for i in range(30,len(v)):
    if sum(a[1] for a in v[:i])>=.9*i and v[i-1][0]>v[i][0]:cut=(v[i-1][0]+v[i][0])/2
def stats(rows):
    high=[a for a in rows if a[0]>=cut]
    return dict(total=len(rows),exact=sum(a[1] for a in rows),strong=len(high),strongExact=sum(a[1] for a in high))
payload=b''.join(p.detach().numpy().astype('<f4').tobytes() for p in m.parameters())
(out/'MathInk.swiftpm/Sources/Resources/Sequence18.bin').write_bytes(payload)
sample=val[len(val)//2][0]
with torch.no_grad():z=m(sample[None],torch.tensor([len(sample)]))[0]
(out/'Tests/parity18.json').write_text(json.dumps(dict(features=sample.flatten().tolist(),logits=z.flatten().tolist(),text=decode(z.argmax(-1).tolist()))))
train=load('train')+load('more')
test=load('test')
assert not ({r[2] for r in train} & {r[2] for r in val+test})
t=evaluate(test)
report=dict(trainingPool=len(train),validationCandidates=plan,chosen=chosen,validation=stats(v),cutoff=cut,test=stats(t),parameters=sum(p.numel() for p in m.parameters()),sha256=hashlib.sha256(payload).hexdigest())
print(report)
(out/'ML/sequence18.json').write_text(json.dumps(report,indent=2))
