# SPDX-License-Identifier: MIT
"""TC-RECV-002 TC-RECV-007 TC-RECV-010 TC-RECV-011 TC-RECV-012 TC-RECV-014"""
from receiver import *

def post(body,status,headers=(),chunked=False):
    c=http.client.HTTPConnection("127.0.0.1",4318,timeout=3)
    c.putrequest("POST","/v1/traces")
    c.putheader("Authorization","Bearer "+TOKEN)
    c.putheader("Content-Type","application/json; charset=UTF-8")
    for k,v in headers:c.putheader(k,v)
    if chunked:c.putheader("Transfer-Encoding","chunked")
    else:c.putheader("Content-Length",str(len(body)))
    c.endheaders()
    if chunked:
        for i in range(0,len(body),8192):
            part=body[i:i+8192]
            c.send(("%x\r\n"%len(part)).encode()+part+b"\r\n")
        c.send(b"0\r\n\r\n")
    else:c.send(body)
    r=c.getresponse()
    assert r.status==status,(r.status,status)
    if status==401:assert r.getheader("WWW-Authenticate")=="Bearer"
    r.read()
    c.close()

def groups(d):
    with serve(str(d),SLOTS='4'):
        request({str(i):0 for i in range(128)})
        request({str(i):0 for i in range(129)},413)
        request({'x'*128:[]})
        request({'x'*129:[]},413)
        post(b"{}",401,[("Authorization","Bearer "+TOKEN)])
        post(b"{}",415,[("Content-Encoding","gzip")])
        post(b"{}"+b" "*1048574,200,chunked=True)
        post(b"{}"+b" "*1048575,413,chunked=True)
        bad=payload(S)
        attrs=bad['resourceSpans'][0]['resource']['attributes']
        attrs.append(deepcopy(attrs[0]))
        request(bad,400)
        attrs.clear()
        request(bad,400)
        request(payload(dict(S,name='x'*129)),400)
        request(payload(*([dict(S,name='x'*128)]*128)))
        batch=payload(dict(S,parentSpanId='AA'*8))
        res=batch['resourceSpans'][0]
        res['scopeSpans'].insert(0,{'spans':[]})
        res['scopeSpans'].append({'scope':{'version':'1.2.3'},'spans':[dict(S,spanId='AA'*8)]})
        next_res=deepcopy(res)
        next_res['resource']['attributes'][0]['value']['stringValue']='other'
        batch['resourceSpans'].extend([{},next_res])
        request(batch)
        rows=json.loads(files(d)[1].read_bytes())['resourceSpans']
        assert len(rows)==2
        assert [r['resource']['attributes'][0]['value']['stringValue'] for r in rows]==['bench','redacted']
        for r in rows:
            first,second=r['scopeSpans']
            assert first['spans'][0]['parentSpanId']==second['spans'][0]['spanId']=='aa'*8
            assert second['scope']=={'version':'redacted'}
        print('groups, descendants, key limits, chunked size, repeated authorization: ok')

if __name__=='__main__':
    with tempfile.TemporaryDirectory() as root:
        d=Path(root)/'groups'
        d.mkdir(mode=0o700)
        groups(d)
        with serve(str(d),SLOTS='4'):
            start=time.monotonic()
            for _ in range(100):request({})
            if time.monotonic()-start<.9:request({},429)
            time.sleep(1.01)
            request({})
