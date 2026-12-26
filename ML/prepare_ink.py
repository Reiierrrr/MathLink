"""Create 16x16 centerline masks and unseen-row fixtures. See ML/README.md."""
import gzip, hashlib, json, math, os, re, subprocess, sys, tarfile, zipfile
from pathlib import Path
import numpy as np
from train_row import abc

def verify(p, digest, n=None):
    with p.open("rb") as f:
        assert hashlib.sha256(f.read(n)).hexdigest()==digest, p

def pen_digits(archive, split):
    with zipfile.ZipFile(archive) as z:
        raw=z.read('pendigits-orig.'+split+'.Z')
    text=subprocess.run(['gzip','-dc'],input=raw,stdout=subprocess.PIPE,check=True).stdout.decode('ascii')
    for item in text.split('.SEGMENT DIGIT')[1:]:
        label=re.search(r'"(\d)"',item)[1]
        # UNIPEN increases y upwards. Preserve individual pen lifts.
        traces=[]
        for path in re.findall(r'\.PEN_DOWN(.*?)\.PEN_UP',item,re.S):
            pts=np.fromstring(path,sep=' ').reshape(-1,2)
            if len(pts):
                pts[:,1]*=-1
                traces.append(pts)
        assert traces
        yield label,traces

def traces(s):
    return [np.fromstring(x.replace(',', ' '),sep=' ').reshape(-1,3)[:,:2]
            for x in re.findall(r'<trace [^>]*>(.*?)</trace>',s,re.S)]

def math_ink(archive, dest, limit=25000):
    seen=set()
    count=0
    rows=[]
    with gzip.open(archive) as stream,tarfile.open(fileobj=stream,mode='r:') as t:
        for item in t:
            if item.name.endswith('/symbols.jsonl'):
                seen={json.loads(x)['sourceSampleId'] for x in t.extractfile(item)}
                continue
            if not item.isfile() or not item.name.endswith('.inkml'):continue
            s=t.extractfile(item).read().decode()
            if '/symbols/' in item.name:
                k=re.search('type="label">([^<]+)',s)[1].replace(r'\int','∫')
                if len(k)==1 and k in abc: yield k,traces(s)
            elif '/train/' in item.name:
                count+=1
                key=Path(item.name).stem
                expr=re.search('type="normalizedLabel">([^<]*)',s)[1].replace(" ","")
                # Evaluation only. Exclude every source of a training symbol.
                if (limit==25000 or count>25000) and key not in seen and 2<=len(expr)<=12 and set(expr)<=set(abc) and any(c.isdigit() for c in expr):
                    rows.append([expr,[p.tolist() for p in traces(s)]])
                if count==limit:break
    assert count==limit and seen
    print('MW independent flat rows',len(rows))
    (dest/('expressions.json' if limit==25000 else 'independent.json')).write_text(json.dumps(rows))

def raster(label, paths):
    allpts=np.concatenate(paths)
    a=allpts.min(0)
    width,height=span=allpts.max(0)-a
    pix=np.zeros((16,16),np.uint8)
    # Same canonical masks as PenLine.jointCandidate, using grouped input.
    if label=='=' and len(paths)==2:pix[[0,15],:]=1
    elif len(paths)==1 and width>3*height:pix[0,:]=1
    elif len(paths)==1 and height>4*width:pix[:,0]=1
    else:
        scale=15/np.maximum(span,.01)
        for path in paths:
            pts=(path-a)*scale
            x,y=pts[0]
            pix[int(y+.5),int(x+.5)]=1
            for u,v in pts[1:]:
                dx,dy=u-x,v-y
                n=max(1,math.ceil(max(abs(dx),abs(dy))))
                for j in range(1,n+1):
                    pix[int(y+dy*(j/n)+.5),int(x+dx*(j/n)+.5)]=1
                x,y=u,v
    return pix.ravel()

def main(dest):
    pen=dest/'pen.zip'
    mw=dest/'mw.gz'
    verify(pen,'1e02bea023613c2b11c9492f6f34caf975420455934f3527d270cee9a1f03b64')
    verify(mw,'2b4bcd8eb00e56af8b5cd35dd1c7bb510a8cd95a55d6fc2a9bfd167a8cb62c3a',167772160)
    for name,iterator in [('train',pen_digits(pen,'tra')),('test',pen_digits(pen,'tes')),('symbols',math_ink(mw,dest))]:
        items=list(iterator)
        x=np.stack([raster(k,p) for k,p in items])
        y=np.array([abc.index(k) for k,_ in items])
        print(name,len(x),np.bincount(y))
        np.savez(dest/(name+'.npz'),x=x,y=y)
if __name__=='__main__':main(Path(sys.argv[1]))
