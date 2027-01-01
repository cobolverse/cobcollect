# SPDX-License-Identifier: MIT
"""TC-PAGE-011. Verify the static release, assembling only public inputs."""
import hashlib
import json
from pathlib import Path
import shutil

def require(condition, message):
    if not condition:
        raise SystemExit(message)

def package(destination):
    public = ['index.html','app.js','factory.css','mill.js','fixture.js',
              'model/FACTORY.cbl','model/factory.js','manifest.json','data/outage.json']
    for line in Path('scripts/engine.sha256').read_text().splitlines():
        digest, name = line.split(None,1)
        source = Path(name)
        require(source.is_relative_to('site/engine') and '..' not in source.parts and
                hashlib.sha256(source.read_bytes()).hexdigest()==digest,'engine revision mismatch')
        public.append(str(source.relative_to('site')))
    meta=json.loads(Path('site/manifest.json').read_bytes())
    require(meta['project']=='cobcollect' and meta['schema']==1 and meta['synthetic'] is True and
            len(meta['producer'])==40 and meta['slots']==4 and meta['batch']==10,'bad provenance')
    data=Path('site/data/outage.json').read_bytes()
    require(len(data)<=4194304 and meta['assets']==[dict(path='data/outage.json', length=len(data),
            sha256=hashlib.sha256(data).hexdigest())],'bad recording integrity')
    rows=json.loads(data)
    fields=set('accepted rejected redacted retries downstreamRejected quarantined refusals occupied slots'.split())
    for i,row in enumerate(rows):
        stats=row['stats']
        require(set(row)=={'tick','ms','offered','code','stats'} and set(stats)==fields and
                all(type(n) is int and n>=0 for n in [row['ms'],*stats.values()]) and
                row['tick']==i and row['offered']==(10 if i<5 else 0) and
                row['code']==(200 if i<4 else 429 if i==4 else 0) and
                stats['accepted']==min(i+1,4)*10 and stats['refusals']==int(i>=4) and
                stats['slots']==4 and stats['occupied']<=4,'unexpected data in fixture')
    require(5<len(rows)<=180 and rows[-1]['stats']['occupied']==0,'incomplete recovery')
    if destination.exists():
        shutil.rmtree(destination)
    for name in public:
        source=Path('site')/name
        require(source.resolve().is_relative_to(Path('site').resolve()),'unsafe public path')
        target=destination/name
        target.parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(source,target)
    return public

if __name__=='__main__':
    print('Verified release assets',len(package(Path('build/pages'))))
