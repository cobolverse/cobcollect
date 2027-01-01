# SPDX-License-Identifier: MIT
"""TC-RECV-022, TC-PAGE-004. Record only public counters under synthetic load."""
from receiver import HTTPServer, BaseHTTPRequestHandler, Thread, time, serve, Path, tempfile, S, payload, request
import json, resource, sys, os

class Destination(BaseHTTPRequestHandler):
    delivered=0
    def log_message(self,*args):
        pass
    def do_POST(self):
        body=json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        Destination.delivered+=len(body['resourceSpans'][0]['scopeSpans'][0]['spans'])
        self.send_response(200)
        self.send_header("Content-Type","application/json")
        self.end_headers()
        self.wfile.write(b"{}")

def record(d):
    ledger=[]
    with HTTPServer(("127.0.0.1",0),Destination,bind_and_activate=False) as sink:
        sink.server_bind()
        opts=dict(MODE='forward',ENDPOINT=f"http://127.0.0.1:{sink.server_port}/v1/traces",SLOTS="4")
        with serve(d,**opts) as proc:
            start=time.monotonic()
            for t in range(180):
                if t==5:
                    sink.server_activate()
                    Thread(target=sink.serve_forever,daemon=True).start()
                code=200 if t<4 else 429
                offered=10 if t<5 else 0
                if offered:
                    request(payload(*([S]*offered)),code)
                m=request(path='/metrics')
                assert m["accepted"]==min(4,t+1)*10 and m['refusals']==int(t>=4)
                assert m["quarantined"]==0 and m["occupied"]<=4
                row=dict(tick=t,ms=round((time.monotonic()-start)*1000),
                         offered=offered,code=code if offered else 0,stats=m)
                ledger.append(row)
                if not m['occupied']: break
                time.sleep(max(0,start+(t+1)/10-time.monotonic()))
            assert Destination.delivered==40 and ledger[-1]['stats']['occupied']==0
            assert ledger[-1]['stats']['retries']>=4
            sink.shutdown()
    return ledger

if __name__=="__main__":
    with tempfile.TemporaryDirectory() as parent:
        d=Path(parent)/"spool"
        d.mkdir(mode=0o700)
        rows=record(str(d))
        Path("build/outage.json").write_text(json.dumps(rows,separators=(',',':'))+"\n")
        print(f"offered 50 accepted 40 refused 10 delivered 40 in {rows[-1]['ms']} ms")
