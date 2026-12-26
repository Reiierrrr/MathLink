from pathlib import Path
from zipfile import ZipFile
from xml.etree import ElementTree
import hashlib, json, sys, re, ast, base64
root=Path(__file__).resolve().parents[1]
out=Path(sys.argv[1]) if len(sys.argv)>1 else root/'dist'
app=root/'MathInk.swiftpm'
model=app/'Sources/Resources/RowNet.bin'
pbx=(root/'MathInk.xcodeproj/project.pbxproj').read_text()
manifest=(app/'Package.swift').read_text()
ElementTree.parse(next(root.rglob('*.xcscheme')))
assert '.copy("Resources/RowNet.bin")' in manifest
assert 'displayVersion: "0.20.1"' in manifest and 'com.mathink.study02' in manifest
for f in (root/'Assets.xcassets').rglob('*.json'):
    json.loads(f.read_text())
for f in root.rglob('*.py'):
    ast.parse(f.read_text())
def model_bytes(p):
    if p.is_file():return p.read_bytes()
    return b"".join(x.read_bytes() for x in sorted(p.glob(p.stem+".[0-9][0-9]")))
layout=model.with_name("Layout15.bin")
assert hashlib.sha256(model_bytes(layout)).hexdigest()==json.loads((root/'ML/layout15_metrics.json').read_text())['sha256']
assert '.copy("Resources/Layout15.bin")' in manifest
new_models=[model.with_name(key+'.bin') for key in ('Sequence17','Visual17','Sequence18')]
for path in new_models:
    assert hashlib.sha256(path.read_bytes()).hexdigest()==json.loads((root/'ML'/(path.stem.lower()+'.json')).read_text())['sha256']
    assert '.copy("Resources/'+path.name+'")' in manifest
for f in [model,layout]+new_models+list((app/'Sources').rglob('*.swift')):
    assert pbx.count(str(f.relative_to(root)))==1
    ref=re.search(r'(\w{24}) = \{ isa = PBXFileReference; .*?path = "'+re.escape(str(f.relative_to(root)))+'"',pbx)[1]
    assert pbx.count(ref)==3
    buildID=re.search(r'(\w{24}) = \{ isa = PBXBuildFile; fileRef = '+ref,pbx)[1]
    assert pbx.count(buildID)==2
assert all('Bundle.module' not in f.read_text() for f in (app/'Sources').rglob('*.swift'))
assert 'Load RowNet from folder' in (app/'Sources/UI/NotebookEditor.swift').read_text()
validation=json.loads((root/'ML/validation.json').read_text())
assert len(model_bytes(model))==103859188
assert model_bytes(model)[:4]==b"MLR5"
assert validation['parameters']==102144252
real=json.loads((root/'ML/handwriting.json').read_text())
assert real['5']['sha256']==validation['sha256'] and real['4.2']['sha256']!=validation['sha256']
assert real['5']['digits'][1]==3498
assert sum(v[0] for v in real['5']['per_digit'].values())==real['5']['digits'][0]
assert hashlib.sha256(model_bytes(model)).hexdigest()==validation['sha256']
assert json.loads((root/'ML/parity.json').read_text())['text']=='5y+5=0'
compact=json.loads((root/'ML/compact_metrics.json').read_text())
weight_source=(app/'Sources/Math/CompactGlyphWeights.swift').read_text()
payload=base64.b64decode(''.join(re.findall(r'"([A-Za-z0-9+/=]+)",', weight_source)))
assert len(payload)==compact['bytes']==73612 and payload[:4]==b'MLG6'
assert hashlib.sha256(payload).hexdigest()==compact['sha256']
cnn=json.loads((root/'ML/glyph7_metrics.json').read_text())
source,digits=(app/'Sources/Math/Glyph7Weights.swift').read_text().split('// Digit14 weights')
model14=json.loads((root/'ML/digit14.json').read_text())
raw=base64.b64decode(''.join(re.findall(r'"([A-Za-z0-9+/=]+)",',digits)),validate=True)
assert raw[:4]==b'DG14' and hashlib.sha256(raw).hexdigest()==model14['sha256']
assert len(raw)==184+1600*model14['support']
blob=base64.b64decode(''.join(re.findall(r'"([A-Za-z0-9+/=]+)",',source)),validate=True)
assert len(blob)==cnn['bytes']==170744 and blob[:4]==b'GLY7'
assert hashlib.sha256(blob).hexdigest()==cnn['sha256']
assert cnn['alphabet']=='0123456789xy+-=∫df()/'
assert cnn['parameters']==sum((a+1)*b for a,b in cnn['shapes'])==168941
assert str(cnn['temperature']) in source
assert 'bundleVersion: "34"' in manifest
assert pbx.count('CURRENT_PROJECT_VERSION = 34;')==2
assert pbx.count('MARKETING_VERSION = 0.20.1;')==2
equation=json.loads((root/'ML/equation8_metrics.json').read_text())
source,expanded=(app/'Sources/Math/EquationWeights.swift').read_text().split('// P12 model follows')
large=json.loads((root/'ML/equation12_metrics.json').read_text())
packed=base64.b64decode(''.join(re.findall(r'"([A-Za-z0-9+/=]+)",',expanded)),validate=True)
assert len(packed)==large['bytes']==4+sum((a+8)*b for a,b in large['shapes'])
assert packed[:4]==b'EQ12' and hashlib.sha256(packed).hexdigest()==large['sha256']
assert large['parameters']==sum((a+1)*b for a,b in large['shapes'])==666270
assert large['vocabulary']==equation['vocabulary'] and str(large['temperature']) in expanded
assert large['vocabulary'] in expanded
blob=base64.b64decode(''.join(re.findall(r'"([A-Za-z0-9+/=]+)",',source)),validate=True)
assert len(blob)==equation['bytes']==202996 and blob[:4]==b'EQN8'
assert hashlib.sha256(blob).hexdigest()==equation['sha256']
assert equation['parameters']==sum((a+1)*b for a,b in equation['shapes'])==198974
assert equation['vocabulary'].startswith(cnn['alphabet']) and equation['vocabulary'].endswith('~')
assert equation['real_rows']==6019 and equation['equalities']==2740
assert equation['vocabulary'] in source
with ZipFile(out/'MathLink-Prototype18.zip') as z:
    assert z.testzip() is None
    base='MathLink-Prototype18/'
    for f in app.rglob('*'):
        if f.is_file():assert z.read(base+f.relative_to(root).as_posix())==f.read_bytes()
    assert not any(n.endswith(('.npz','.inkml','.gz','pen.zip','stress7.json','p6_replay.json','holdout8.json','.jsonl','.so','meta8.json','mixmeta.json')) for n in z.namelist())
    assert sum(z.read(n).count(b'@main') for n in z.namelist() if '/Sources/' in n and n.endswith('.swift'))==1
    assert not any('..' in Path(n).parts or n.startswith('/') or '__pycache__' in n for n in z.namelist())
print('PASS archive, sources, model hash, resource references and manifest')
