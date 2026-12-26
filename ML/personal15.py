from train_compact import pen
from pathlib import Path
import sys,json
d=Path(sys.argv[1])
(d/'writers.json').write_text(json.dumps([dict(label=k,paths=[q.tolist() for q in p],writer=w) for k,p,w in pen(d,'tes')]))
