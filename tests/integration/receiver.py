# SPDX-License-Identifier: MIT
"""Drive the real process. No production endpoints or credentials."""
from pathlib import Path
import os, http.client, json, secrets, tempfile, subprocess, sys, time
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, HTTPServer
from threading import Thread
from copy import deepcopy

ROOT = Path(__file__).resolve().parents[2]
EXE = ROOT / "build/cobcollect"
TOKEN = secrets.token_hex(32)
OUT = secrets.token_hex(32)
S = dict(name="ARITH", traceId="AB"*16, spanId="CD"*8,
         startTimeUnixNano="9007199254740993", endTimeUnixNano=9223372036854775807,
         events=[dict(name="CANARY")], flags=4294967295, kind=5, status={"code":2})

def payload(*spans):
    a = [dict(key="service.name", value=dict(stringValue="bench"))]
    return dict(resourceSpans=[dict(resource=dict(attributes=a),
           scopeSpans=[dict(scope=dict(name="sdk"), spans=spans)])])

def request(data=None, status=200, path=None, token=TOKEN, mime='application/json', method=None):
    c = http.client.HTTPConnection("127.0.0.1",4318,timeout=5)
    try:
        body = data if isinstance(data,bytes) else None if data is None else json.dumps(data).encode()
        try:
            c.request(method or ('GET' if data is None else 'POST'),path or '/v1/traces',body,
                  {'Authorization': 'Bearer '+token,'Content-Type':mime})
        except BrokenPipeError:
            if status != 413: raise
        r = c.getresponse()
        response = r.read()
        assert r.status == status, (r.status,response[:240],status)
        if status in (429,503):
            assert r.getheader('Retry-After') == '1'
        return json.loads(response)
    finally:
        c.close()

def settings(d, **changes):
    p=Path(d)
    opts=dict(MODE='file', DIRECTORY=d, SLOTS="2")
    for n,data in dict(TOKEN_FILE=TOKEN, ALLOW_FILE="service=bench\nspan=ARITH\nscope=sdk\n",
                       DENY_FILE="scope=sdk\n",EXPORT_TOKEN_FILE=OUT).items():
        f=p.parent/(p.name+n)
        f.write_text(data)
        f.chmod(0o600)
        if n!="EXPORT_TOKEN_FILE" or changes.get('MODE')=='forward':
            opts[n]=str(f)
    opts.update(changes)
    env={k:v for k,v in os.environ.items() if not k.startswith("COBCOLLECT_")}
    return dict(env,**{'COBCOLLECT_'+k:v for k,v in opts.items()})

@contextmanager
def serve(d,**opts):
    p=subprocess.Popen([EXE], env=settings(d,**opts),stderr=subprocess.PIPE)
    try:
        for _ in range(150):
            assert p.poll() is None, p.stderr.read()
            try:
                request(path='/healthz',token='')
                break
            except ConnectionError:
                time.sleep(.02)
        else: raise AssertionError("not listening")
        yield p
    finally:
        p.terminate()
        log=p.communicate(timeout=6)[1]
        assert not p.returncode, (p.returncode, log)
        assert b"CANARY" not in log and TOKEN.encode() not in log

def files(p):return sorted(p.glob("*.json"))

def test_file(d):
    # TC-RECV-001 TC-RECV-002 TC-RECV-003 TC-RECV-004 TC-RECV-005
    # TC-RECV-006 TC-RECV-007 TC-RECV-008 TC-RECV-009 TC-RECV-010
    # TC-RECV-011 TC-RECV-012 TC-RECV-013 TC-RECV-014 TC-RECV-020
    p=Path(d)
    for value in ("0","4097","3.5"):
        assert subprocess.run([EXE],env=settings(d,SLOTS=value),capture_output=True).returncode == 2
    with serve(d):
        request({},401,token='wrong')
        request({},415,mime='application/x-protobuf')
        request(None,404,path='/none')
        request(None,405)
        for raw in (b'',b'{"a":1,"\\u0061":1}',b'{"a":"\\udc00"}',b'{"b":"\xff"}',b'{}{}',b'{"resourceSpans":{}}'):
            request(raw,400)
        request({})
        request(b'{}'+b' '*(1048576-2))
        request(b' '*1048577,413)
        request(payload(*([S]*129)),413)
        request({"foo":[[[[1]]]]})
        request(b'{"z":'+b'['*32+b'2'+b']'*32+b'}',413)
        for k,v in dict(traceId="0"*32,spanId="x"*16,name="",kind=6,
                flags=4294967296,status={"code":3},parentSpanId="cd"*8,
                startTimeUnixNano="0",endTimeUnixNano=1).items():
            request(payload(dict(S,**{k:v})),400)
        assert not files(p)
        assert request(payload(S))=={}
        f,=files(p)
        assert f.stat().st_mode&0o777==0o600
        data=f.read_text()
        assert not any(x in data for x in ('CANARY','sdk','events'))
        o=json.loads(data)["resourceSpans"][0]["scopeSpans"][0]
        assert o["scope"]["name"]=="redacted"
        assert o["spans"][0]["traceId"]=="ab"*16
        assert o["spans"][0]["startTimeUnixNano"]==S["startTimeUnixNano"]
        assert o["spans"][0]["endTimeUnixNano"]==str(S["endTimeUnixNano"])
        assert o['spans'][0]['name']=='ARITH'
        assert request(payload(S,dict(S,name=''),dict(S,name='ARITH ')))['partialSuccess']['rejectedSpans']=='1'
        assert 'ARITH ' not in files(p)[1].read_text()
        request(payload(S),429)
        request(path='/readyz',status=503)
        stats=request(path='/metrics')
        assert stats['accepted']==3 and stats['occupied']==2
        (ROOT/'build/collector-stats.json').write_text(json.dumps(stats))
        f.unlink()
        request(path='/readyz')
    with serve(d):
        request(payload(S))
        assert len(files(p))==2
    print("file, projection, limits, restart, backpressure: ok")


def test_forward(d):
    # TC-RECV-017 TC-RECV-018 TC-RECV-019 TC-RECV-025
    calls=[]
    replies=[(503,'text/html',b'CANARY'),(200,'application/json',b'{}'),
             (200,'application/json',b'{"partialSuccess":{"rejectedSpans":"1"}}'),
             (200,'application/json',b'{"partialSuccess":{"rejectedSpans":"2"}}'),
             (200,'application/json',b'{}'+b' '*65534),
             (400,'application/json',b'{}')]
    class Sink(BaseHTTPRequestHandler):
        def log_message(self,*args):
            pass
        def do_POST(self):
            assert self.headers['Authorization']=='Bearer '+OUT
            assert self.path=='/v1/traces'
            b=self.rfile.read(int(self.headers['Content-Length']))
            assert b'CANARY' not in b
            calls.append((time.monotonic(),b))
            code,mime,data=replies.pop(0)
            self.send_response(code)
            self.send_header('Content-Type',mime)
            if code==503:self.send_header('Retry-After','1')
            self.end_headers()
            self.wfile.write(data)
    def wait_for(field,n):
        for _ in range(180):
            m=request(path='/metrics')
            if m[field]==n: return
            time.sleep(.025)
        raise AssertionError((field,n,m))
    with HTTPServer(('127.0.0.1',0),Sink) as srv:
        opts=dict(MODE='forward',ENDPOINT=f'http://127.0.0.1:{srv.server_port}/v1/traces')
        Thread(target=srv.serve_forever,daemon=True).start()
        with serve(d,**opts):
            request(payload(S))
            wait_for('retries',1)
        with serve(d,**opts):
            wait_for('occupied',0)
            assert len(calls)==2 and calls[0][1]==calls[1][1]
            assert calls[1][0]-calls[0][0]>=.97
            request(payload(S))
            wait_for('downstreamRejected',1)
            request(payload(S))
            wait_for('quarantined',1)
            request(payload(S))
            wait_for('occupied',1)
            request(payload(S))
            wait_for('quarantined',2)
            request(payload(S),429)
        with serve(d,**opts):
            wait_for('quarantined',2)
        srv.shutdown()
        assert len(calls)==6
    print("forward, persistent retry, quarantine, partial success: ok")
if __name__=="__main__":
    with tempfile.TemporaryDirectory() as root:
        d=Path(root)/"queue"
        d.mkdir(mode=0o700)
        test_file(str(d))
        d=Path(root)/"forward"
        d.mkdir(mode=0o700)
        test_forward(str(d))
