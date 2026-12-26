"""Compare the optimized forward/backward loss with enumeration on toy ink.
Run after building align8.so. No dataset is needed.
"""
from itertools import combinations
from pathlib import Path
import ctypes,sys
import numpy as np

lib=ctypes.CDLL(str(Path(sys.argv[1]).resolve()/'align8.so'))
fn=lib.align8
fn.restype=ctypes.c_double
fn.argtypes=[ctypes.c_int]*2+[ctypes.c_void_p]*7+[ctypes.c_float]+[ctypes.c_void_p]*2
rng=np.random.default_rng(881)
K=5
n=np.array([1,4,3,6,5],'i')
m=np.array([1,2,3,4,1],'i')
y=np.array([0,1,1,2,1,3,2,1,0,2,3],'i')
role=rng.integers(3,size=sum(m),dtype='i')
p=rng.dirichlet(np.ones(K),sum(n)).astype('f')
r=rng.dirichlet(np.ones(3),sum(n)).astype('f')
priors=rng.normal(size=sum(n)).astype('f')
for warm in [0.,.75]:
    automatic=np.zeros_like(p)
    layout=np.zeros_like(r)
    result=fn(len(n),K,*(a.ctypes.data for a in [n,m,y,role,p,r,priors]),warm,automatic.ctypes.data,layout.ctypes.data)
    correct=np.zeros_like(p,dtype=float)
    roles=np.zeros_like(r,dtype=float)
    loss=0.
    t=u=0
    for length,count in zip(n,m):
        total=0.
        for rest in combinations(range(1,length),count-1):
            starts=[0,*rest]
            symbols=[K-1]*length
            prob=1.
            for j in range(length):
                if j in starts:
                    idx=u+starts.index(j)
                    symbols[j]=y[idx]
                    prob*=float(r[t+j,role[idx]])**.5
                else:prob*=np.exp(float(priors[t+j])*warm)
                prob*=float(p[t+j,symbols[j]])
            total+=prob
            for j,s in enumerate(symbols):correct[t+j,s]+=prob
            for j,k in enumerate(starts):roles[t+k,role[u+j]]+=prob
        correct[t:t+length]/=total
        roles[t:t+length]/=total
        loss-=np.log(total)
        t+=length
        u+=count
    assert abs(loss-result)<1e-6
    assert abs(correct-automatic).max()<1e-6 and abs(roles-layout).max()<1e-6
print('PASS alignment likelihood, start/continuation and role targets with repeated symbols and prior')
