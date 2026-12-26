"""Recover symbol examples for arithmetic augmentation from training rows only.
A predicted division is retained only if all resulting glyphs exactly match
the human transcript. Never read ink from a validation or testing split.
"""
from train8 import feat, offsets, network, vocab, np, K
from pathlib import Path
from collections import defaultdict
from scipy.special import softmax
import json

def collect(d):
    v=np.load(d/'strokes8.npz')
    meta=json.loads((d/'meta8.json').read_text())
    data=np.load(d/'best8.npz')
    w=[data['arr_'+str(i)] for i in range(8)]
    n=np.array([s[4] for s in meta],'i')
    m=np.array([s[5] for s in meta],'i')
    sx,sy=offsets(n),offsets(m)
    tr=np.array([i for i,s in enumerate(meta) if s[2]=='train'])
    ink=v['ink'][np.concatenate([sx[i] for i in tr])]
    labels=v['y']
    ranges=offsets(n[tr])
    x=feat(ink,n[tr])
    z=network(x,n[tr],w)[0]
    prob=softmax(z[:,:K],axis=1)
    top=prob.argmax(1)
    pool=defaultdict(list)
    for i,seq in zip(tr,ranges):
        paths=ink[seq].astype(float)
        order=np.argsort(paths[:,:,0].max(1)+paths[:,:,0].min(1),kind='stable')
        boundaries=np.where(top[seq]!=K-1)[0]
        if not np.array_equal(top[seq[boundaries]],labels[sy[i]]) or boundaries[0]!=0:continue
        for start,end in zip(boundaries,np.r_[boundaries[1:],len(seq)]):
            if prob[seq[start:end]].max(1).min()<.65:continue
            c=vocab[top[seq[start]]]
            if end-start>3:continue
            sample=paths[order[start:end]]
            if np.ptp(sample,axis=(0,1)).max()<=.01:continue
            pool[c].append(sample)
    return pool
