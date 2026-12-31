# SPDX-License-Identifier: MIT
"""TC-RECV-002/004/005/007. TC-RECV-023 replayable skipped trees.
TC-RECV-024 check consecutive calls including bad counts and lengths."""
import json, os, random, subprocess, sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"integration"))
from receiver import S, payload
seed=int(os.getenv("PROP_SEED","19121"))
rng=random.Random(seed)
total=int(os.getenv("PROP_CASES","5000"))
print("projection seed",seed,"cases",total)
with subprocess.Popen(['build/bin/ccprop'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True) as p:
    def invoke(data):
        raw=data if isinstance(data,str) else json.dumps(data,separators=(',',':'))
        print(raw,file=p.stdin,flush=True)
        line=p.stdout.readline().rstrip('\n')
        status,accepted,rejected,redacted,result=line.split(':',4)
        return status,int(accepted),int(rejected),int(redacted),result
    for i in range(total):
        start=rng.randrange(1,2**63)
        span=dict(S,startTimeUnixNano=rng.choice([start,str(start)]),
                  name=rng.choice(["ARITH","CANARY","雪","👩"]),endTimeUnixNano=start)
        span=dict(rng.sample(list(span.items()),len(span)))
        invalid=[dict(S,startTimeUnixNano=rng.choice([0,2**63,-1,1.1,"1e2","1 "]))] * (i%3)
        data=payload(span,*invalid)
        data["ignore"]=[{'escape':'\\\n"','sequence':[False,True,None]},rng.random()]
        code,accepted,rejected,redacted,out=invoke(data)
        assert (code,accepted,rejected)==("01" if invalid else "00",1,len(invalid)),(i,data,out)
        row=json.loads(out)["resourceSpans"][0]["scopeSpans"][0]["spans"][0]
        assert row["startTimeUnixNano"]==row["endTimeUnixNano"]==str(start)
        assert row["name"]==("ARITH" if span["name"]=="ARITH" else "redacted")
        assert invoke(out)[-1]==out
        if i%10==0:
            span['name']="ARITH" if span['name']=="ARITH" else "another"
            assert invoke(payload(dict(sorted(span.items()))))[-1]==out
        if i%5==0:
            raw=json.dumps(data)
            position=rng.randrange(1,len(raw))
            mutated=raw[:position]+rng.choice('[]"{}:,e\\')+raw[position:]
            try:json.loads(mutated)
            except ValueError:assert invoke(mutated)[0] in ('40','41')
    for control in ['ROWS','OVERSIZE']:
        assert invoke(control)==('41',0,0,0,'')
    print('',file=p.stdin,flush=True)
    assert p.wait(timeout=5)==0
