// SPDX-License-Identifier: MIT
const check=(ok,message)=>{if(!ok)throw Error(message)}
async function bytes(path){
  const response=await fetch(path,{cache:'no-store'})
  check(response.ok,'Missing '+path)
  const reader=response.body.getReader(),chunks=[]
  let size=0
  while(true){
    const {value,done}=await reader.read()
    if(done)break
    size+=value.byteLength
    if(size>4194304){await reader.cancel();throw Error('Recording exceeds 4 MiB')}
    chunks.push(value)
  }
  return new Uint8Array(await new Blob(chunks).arrayBuffer())
}
export async function load(){
  const decoder=new TextDecoder('utf-8',{fatal:true})
  const m=JSON.parse(decoder.decode(await bytes('./manifest.json')))
  check(m.schema===1&&m.project==='cobcollect'&&m.synthetic===true&&/^[a-f0-9]{40}$/.test(m.producer)
    &&m.batch===10&&m.slots===4&&m.assets?.length===1,'Invalid recording manifest')
  const asset=m.assets[0]
  check(asset.path==='data/outage.json','Unexpected recording path')
  const data=await bytes('./'+asset.path)
  const digest=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',data)),n=>n.toString(16).padStart(2,'0')).join('')
  check(data.length===asset.length&&asset.sha256===digest,'Recording digest or length mismatch')
  const rows=JSON.parse(decoder.decode(data))
  check(Array.isArray(rows)&&rows.length>5&&rows.length<=180,'Invalid recording length')
  for(const [i,row] of rows.entries()){
    const s=row.stats
    check(row.tick===i&&Number.isInteger(row.ms)&&row.ms>=0&&row.ms<60000&&
      row.offered===(i<5?10:0)&&row.code===(i<4?200:i===4?429:0)&&s?.slots===4&&
      ['accepted','redacted','rejected','retries','quarantined','occupied','downstreamRejected','refusals'].every(
        key=>Number.isSafeInteger(s[key])&&s[key]>=0)&&s.occupied<=4&&s.refusals===Number(i>=4)&&
      s.accepted===Math.min(i+1,4)*10&&s.quarantined===0,'Invalid snapshot '+i)
  }
  check(rows.at(-1).stats.occupied===0,'Missing recovery')
  return {rows,revision:m.producer}
}
