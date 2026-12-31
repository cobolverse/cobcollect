# SPDX-License-Identifier: MIT
"""TC-RECV-021. External run with JSON exported by each independent producer.
Supply one synthetic request from each, separate OTLP receiver/store URLs and
private bearer files. Never print trace bodies. Run only on a private network.
"""
from receiver import *
from urllib.request import Request, urlopen
import argparse

def linked(data):
    return sorted((span["traceId"].lower(),span["spanId"].lower(),
                   span.get("parentSpanId","").lower(),int(span["startTimeUnixNano"]),
                   int(span["endTimeUnixNano"])) for res in data['resourceSpans']
                   for scope in res['scopeSpans'] for span in scope['spans'])

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fixtures",type=Path,nargs=3,metavar='PRODUCER')
    parser.add_argument('--otlp',required=True)
    parser.add_argument('--store',required=True)
    parser.add_argument('--store-token',type=Path,required=True)
    args=parser.parse_args()
    with tempfile.TemporaryDirectory() as root:
        d=Path(root)/'queue'
        d.mkdir(mode=0o700)
        with serve(str(d),SLOTS="3"):
            for source in args.fixtures:
                data=json.loads(source.read_bytes())
                assert linked(data) and request(data)=={}
                body=files(d)[-1].read_bytes()
                assert linked(data)==linked(json.loads(body))
                for dest in [args.otlp,args.store]:
                    if not dest.startswith("http://127.0.0.1:"):raise ValueError("use local targets")
                    headers={'Content-Type':'application/json'}
                    if dest==args.store:headers['Authorization']='Bearer '+args.store_token.read_text().strip()
                    with urlopen(Request(dest,body,headers),timeout=5) as response:
                        assert response.status==200
                        assert not int(json.load(response).get('partialSuccess',{}).get('rejectedSpans',0))
