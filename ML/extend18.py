"""Continue from the best validation loss of the first fourteen baseline epochs."""
from pathlib import Path
src=Path(__file__).with_name('train18.py').read_text()
exec(src[:src.index('m=Reader();')])
torch.set_num_threads(2)
m=Reader()
m.load_state_dict(torch.load(d/'seed18.pt',weights_only=True))
optimizer=torch.optim.AdamW(m.parameters(),lr=.001)
original=load('train'); additional=load('more')
train=sorted(original+additional,key=lambda r:len(r[0]))
val=load('valid')
assert not ({r[2] for r in train} & {r[2] for r in val})
print(len(train),len(additional))
start=time.time()
best=(-1,-1)
for epoch in range(18):
    m.train()
    for g in optimizer.param_groups:g['lr']=.001 if epoch<9 else .0004 if epoch<14 else .00015
    for x,n,y,b,s in batches(train if epoch<16 else original,True):
        z=m(x,n)
        loss=F.ctc_loss(z.log_softmax(-1).transpose(0,1),y,2*n,b)
        optimizer.zero_grad();loss.backward();nn.utils.clip_grad_norm_(m.parameters(),5);optimizer.step()
    stats=score(val)
    print(epoch+1,stats,round(time.time()-start,1),flush=True)
    key=(stats['exact'],-stats['loss'])
    if key>best:
        best=key
        torch.save(m.state_dict(),d/'extended18.pt')
