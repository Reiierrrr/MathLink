"""Fetch only the public data necessary to reproduce this build. Run outside the app."""
import sys, urllib.request
from pathlib import Path
from prepare_ink import main, verify, math_ink

def fetch(url, dest, size=None):
    if dest.exists():
        return
    headers={} if size is None else {'Range':f'bytes=0-{size-1}'}
    tmp=dest.with_suffix('.partial')
    req=urllib.request.Request(url,headers=headers)
    with urllib.request.urlopen(req,timeout=180) as resp, tmp.open('wb') as f:
        while True:
            block=resp.read(1<<20 if size is None else min(1<<20,size-f.tell()))
            if not block: break
            f.write(block)
    if size and tmp.stat().st_size!=size:
        raise ValueError('Short MathWriting download')
    tmp.replace(dest)
if __name__=='__main__':
    d=Path(sys.argv[1])
    d.mkdir(parents=True,exist_ok=True)
    fetch('https://archive.ics.uci.edu/static/public/81/pen+based+recognition+of+handwritten+digits.zip',d/'pen.zip')
    fetch('https://storage.googleapis.com/mathwriting_data/mathwriting-2024.tgz',d/'mw.gz',167772160)
    main(d)
    if '--extra-rows' in sys.argv:
        size=369098752
        larger=d/'mw2.gz'
        fetch('https://storage.googleapis.com/mathwriting_data/mathwriting-2024.tgz',larger,size)
        verify(larger,'8304e14e35b26b00a91990bba86ecb36e4938ead1ecf06d656da2eef2c956b01',size)
        list(math_ink(larger,d,75000))
