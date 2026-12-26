"""Independently check the arithmetic in the strict controlled replay."""
from fractions import Fraction
from pathlib import Path
import re,sys,math
def term(x):
    if x.isdigit():return Fraction(int(x))
    if m:=re.fullmatch(r'\((\d+)\)/\((\d+)\)',x):return Fraction(int(m[1]),int(m[2]))
    base,power=x.split('^')
    return Fraction(int(base)**int(power))
count=0
for line in Path(sys.argv[1]).read_text().splitlines():
    if not line.startswith('RESULT '): continue
    _,target,transcript,eq,value=line.split()
    assert target==transcript and eq=='='
    expected=sum(term(s) for s in target.rstrip('=').split('+'))
    assert math.isclose(float(expected),float(value),rel_tol=1e-9,abs_tol=1e-10),line
    count+=1
assert count>=520,count
print(count,'automatic transcripts and values independently checked')
