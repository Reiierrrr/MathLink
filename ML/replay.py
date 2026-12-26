"""Reproduce mask-level metrics and compare the exported candidate with its local blocks."""
from train_row import examples,rows,metrics,abc,H,K,S,root,target
from validate_row import read_net,forward
import numpy as np,json
net=read_net(target)
rng=np.random.default_rng(914)
x,y,_=rows(rng,examples(rng,33,.61),1024)
actual=metrics(y,forward(net,x))
saved=json.loads((root/'ML/validation.json').read_text())
print('RowNet',actual)
assert all(saved[k]==v for k,v in actual.items())
w,b,o,c=net
for i in range(S):
    w[i*256:(i+1)*256,:i*H]=0
    w[i*256:(i+1)*256,(i+1)*H:]=0
    o[i*H:(i+1)*H,:i*K]=0
    o[i*H:(i+1)*H,(i+1)*K:]=0
print('With links between positions disabled',metrics(y,forward(net,x)))
