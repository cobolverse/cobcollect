// SPDX-License-Identifier: MIT
// TC-PAGE-001, TC-PAGE-002, TC-PAGE-003. The same COBOL program, two runtimes.
import {factory} from '../../site/model/factory.js'
import {readFileSync,writeFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import assert from 'node:assert/strict'
const source=readFileSync('site/model/FACTORY.cbl','utf8')
const make=factory(source)
const opts={RATE_N:100,BATCH_N:10,CAP_N:1,SAMPLE_N:100,DELAY_N:2,DOWN_N:0}
const q=make(opts)
for(const expected of [[1,0,0],[1,10,0],[1,10,10]]) {
  const l=q.tick()
  assert.deepEqual([l.OCCUPIED_N,l.REFUSED_N,l.SHIPPED_N],expected)
}
const o=make({...opts,DOWN_N:1})
for(let i=0;i<1500;i++)o.tick()
assert.equal(o.L.HELD_N,1)
assert.equal(o.L.RETRIES_N,7)
o.L.DOWN_N=0
o.tick()
assert.equal(o.L.HELD_N,1)
assert.equal(make({...opts,SAMPLE_N:0}).tick().OCCUPIED_N,0)
const slow=make({...opts,RATE_N:1})
for(let i=0;i<9;i++)assert.equal(slow.tick().OFFERED_N,0)
assert.equal(slow.tick().OFFERED_N,1)
const copy=source.split('       LINKAGE SECTION.\n')[1].split('       PROCEDURE DIVISION')[0]
const file='build/FPROBE.cbl'
writeFileSync(file,'       IDENTIFICATION DIVISION.\n       PROGRAM-ID. FPROBE.\n       DATA DIVISION.\n       WORKING-STORAGE SECTION.\n'+copy+
'       01 N PIC 9(5).\n       01 K PIC 9(3).\n       PROCEDURE DIVISION.\n           PERFORM 5000 TIMES\n               INITIALIZE DATA-REC\n'+
Object.keys(opts).map(k=>'               ACCEPT '+k.replace('_','-')+'\n').join('')+
'               ACCEPT N\n               PERFORM N TIMES\n                   CALL "FACTORY" USING DATA-REC\n               END-PERFORM\n               DISPLAY OFFERED-N REFUSED-N SHIPPED-N OCCUPIED-N\n                   RETRIES-N HELD-N LOADING-N ACTIVE-N SERIAL-N\n               PERFORM VARYING K FROM 1 BY 1 UNTIL K > CAP-N\n                   DISPLAY ID-N(K) DUE-N(K) TRIES-N(K) ARRIVED-N(K)\n               END-PERFORM\n           END-PERFORM\n           STOP RUN.\n')
execFileSync('cobc',['-x','--debug','-Wall','-Werror','-o','build/probe',file,'site/model/FACTORY.cbl'])
let seed=173, draw=n=>((seed=Math.imul(seed,1664525)+1013904223>>>0)%n)
const lines=[], expected=[]
for(let i=0;i<5000;i++){
  const data={RATE_N:draw(1001),BATCH_N:draw(128)+1,CAP_N:draw(64)+1,
              SAMPLE_N:draw(101),DELAY_N:draw(20)+1,DOWN_N:draw(9)%2}
  const steps=draw(28)+1
  lines.push(...Object.values(data),steps)
  const batch=make(data)
  for(let j=0;j<steps;j++)batch.tick()
  const l=batch.L
  expected.push(l.OFFERED_N,l.REFUSED_N,l.SHIPPED_N,l.OCCUPIED_N,l.RETRIES_N,l.HELD_N,l.LOADING_N,l.ACTIVE_N,l.SERIAL_N)
  for(let k=0;k<data.CAP_N;k++)expected.push(l.ID_N[k],l.DUE_N[k],l.TRIES_N[k],l.ARRIVED_N[k])
}
const native=execFileSync('build/probe',{input:lines.join('\n')+'\n',maxBuffer:15000000}).toString().match(/[+-]\d+/g)
assert.equal(native.length,expected.length)
for(const [i,num] of native.entries())assert.equal(Number(num),expected[i],String(i))
console.log('5000 settings, queue decisions and pallet IDs match GnuCOBOL')
