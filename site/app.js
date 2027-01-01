// SPDX-License-Identifier: MIT
import {factory} from './model/factory.js'
import {load} from './fixture.js'
import {mill} from './mill.js'
const get=id=>document.getElementById(id),text=(id,value)=>{get(id).textContent=value}
const motion=matchMedia('(prefers-reduced-motion: reduce)')
const settings=[['RATE_N','Intake',0,1000,100,'/s'],['CAP_N','Capacity',1,64,8,' batches'],
  ['BATCH_N','Batch size',1,128,10,' spans'],['SAMPLE_N','Sampling',0,100,100,'%'],
  ['DELAY_N','Latency',1,20,2,' ticks']]
let maker,sim,recorded=false,recording,index=0,selection=null,playing=false,timer,draw,failed=false
for(const [key,label,min,max,value,unit] of settings){
  const el=document.createElement('label'),range=document.createElement('input'),out=document.createElement('output')
  Object.assign(range,{id:key,type:'range',min,max,value})
  el.append(label,out,range)
  get('inputs').append(el)
  const update=()=>{out.value=range.value+unit;range.setAttribute('aria-valuetext',out.value)}
  update()
  range.oninput=()=>{update();reset()}
}
const params=()=>Object.fromEntries(settings.map(([key])=>[key,+get(key).value]))
function controls(){
  for(const [key] of settings)get(key).disabled=recorded||playing||failed
  get('down').disabled=recorded||failed
  get('run').disabled=motion.matches||failed
  get('step').disabled=playing||failed
  text('run',playing?'Pause':'Run')
  text('advice',motion.matches?'Reduced motion is on. Use Step for each observation.':recorded?
    'Replay uses recorded timing. Controls are locked.':'Pause to adjust the line. Changing a setting restarts the run.')
  get('sim').setAttribute('aria-pressed',String(!recorded))
  get('replay').setAttribute('aria-pressed',String(recorded))
}
function stop(){
  playing=false
  clearTimeout(timer)
  controls()
}
function reset(){
  stop()
  if(!maker||failed)return
  sim=maker(params())
  index=0;selection=null
  paint()
}
function select(id){selection=id;paint()}
function snapshot(){
  if(recorded){
    const row=recording.rows[index],s=row.stats
    return {tick:index,ms:row.ms,down:index<5,flow:!!row.offered,slots:4,sent:s.accepted-10*s.occupied,
      offered:Math.min(index+1,5)*10,refused:10*s.refusals,retries:s.retries,held:s.quarantined,
      rows:Array.from({length:s.occupied},(_,i)=>({id:i+1,count:10,mode:'Occupied'}))}
  }
  const l=sim.L,rows=[]
  for(let i=0;i<l.CAP_N;i++){
    if(!l.ID_N[i])continue
    rows.push({id:l.ID_N[i],count:l.BATCH_N,attempts:l.TRIES_N[i],age:l.TICK_N-l.ARRIVED_N[i],
      mode:i+1===l.ACTIVE_N?'In flight':l.DUE_N[i]===99999?'Held':l.DUE_N[i]>l.TICK_N?'Retry':'Queued',
      progress:1-(l.DUE_N[i]-l.TICK_N)/l.DELAY_N,due:l.DUE_N[i]})
  }
  return {tick:l.TICK_N,ms:l.TICK_N*100,flow:l.RATE_N>0,slots:l.CAP_N,offered:l.OFFERED_N,
    sent:l.SHIPPED_N,refused:l.REFUSED_N,retries:l.RETRIES_N,held:l.HELD_N,rows:rows.sort((a,b)=>a.id-b.id),
    down:get('down').checked,loading:l.LOADING_N}
}
function paint(){
  if(!sim||failed)return
  const s=snapshot(),chosen=s.rows.find(row=>row.id===selection)||s.rows[0]
  s.select=selection=chosen?.id??null
  for(const key of ['sent','refused','retries','held'])text(key,s[key])
  text('queue',s.rows.length+' / '+s.slots)
  text('clock',(s.ms/1000).toFixed(recorded?3:1)+' s')
  text('live',s.down?'● Endpoint offline':s.rows.some(b=>b.mode==='In flight')?'● Exporting':'● Endpoint ready')
  text('state',recorded?'Replay':playing?'Running':'Paused')
  text('origin',recorded?'Synthetic HTTP run · 4 slots · 10 spans per batch · revision '+recording.revision.slice(0,9):
    'Deterministic simulation · synthetic spans · 100 ms ticks · educational sampling and batch formation')
  text('summary',s.offered+' offered'+(recorded?'':' · '+s.loading+' loading'))
  const list=get('batches'),fallback=get('fallback')
  const focused=document.activeElement?.dataset?.batch
  list.replaceChildren()
  fallback.replaceChildren()
  fallback.append('Text view · Intake → buffer → export',document.createElement('br'))
  for(const b of s.rows){
    const button=document.createElement('button')
    button.textContent=(recorded?'Slot ':'#')+b.id+' · '+b.count+' spans · '+b.mode
    button.onclick=()=>select(b.id)
    button.dataset.batch=b.id
    button.setAttribute('aria-pressed',String(selection===b.id))
    list.append(button)
    const tag=document.createElement('b')
    tag.textContent=button.textContent
    fallback.append(tag)
    if(String(b.id)===focused)button.focus({preventScroll:true})
  }
  if(!s.rows.length)fallback.append('No pallets waiting')
  if(focused&&!list.contains(document.activeElement))get('step').focus({preventScroll:true})
  text('detail',recorded?'Response '+(recording.rows[index].code||'—')+' · Positions represent aggregate occupancy. Per-pallet IDs were not recorded.':
    chosen?'Batch '+chosen.id+' · '+chosen.age+' ticks since admission · '+chosen.attempts+' attempts · '+
      (chosen.mode==='Held'?'offline review required':chosen.due>s.tick?'deadline at tick '+chosen.due:'eligible now'):
      'The queue is empty. Step forward or run the line to admit a batch.')
  if(draw)draw(s)
}
function next(){
  if(failed||!sim)return
  if(recorded)index=Math.min(recording.rows.length-1,index+1)
  else{sim.L.DOWN_N=Number(get('down').checked);sim.tick()}
  if(recorded?index===recording.rows.length-1:sim.L.TICK_N===36000)stop()
  paint()
}
function play(){
  if(playing){stop();paint();return}
  if(failed||motion.matches)return
  if(recorded?index===recording.rows.length-1:sim.L.TICK_N===36000)reset()
  playing=true
  controls()
  const advance=()=>{
    next()
    if(playing)timer=setTimeout(advance,recorded?
      Math.max(1,recording.rows[index+1].ms-recording.rows[index].ms):100)
  }
  advance()
}
function fail(error){
  failed=true
  stop()
  get('view').hidden=true
  get('fallback').hidden=true
  for(const id of ['pins','batches','detail','summary','origin','queue','sent','refused','retries','held','clock','result'])get(id).replaceChildren()
  text('live','Unavailable')
  get('error').hidden=false
  get('error').querySelector('span').textContent='Cannot load the factory. '+error.message
}
async function start(){
  try{
    recording=await load()
    const code=await fetch('./model/FACTORY.cbl')
    if(!code.ok)throw Error('Missing FACTORY.cbl')
    maker=factory(await code.text())
    const last=recording.rows.at(-1)
    text('result','Linux x86-64, WSL · GnuCOBOL 3.2 · '+recording.revision+
      ' · Five requests over loopback. The receiver accepted 40 spans, refused 10 and recovered after '+
      last.stats.retries+' retries. The final snapshot at '+last.ms+' ms showed zero occupied slots.')
  }catch(e){fail(e);return}
  get('run').onclick=play
  get('step').onclick=next
  get('reset').onclick=reset
  get('down').onchange=paint
  get('sim').onclick=()=>{recorded=false;reset()}
  get('replay').onclick=()=>{recorded=true;reset()}
  motion.onchange=()=>{stop();paint()}
  const canvas=get('view')
  function fallback(){
    draw=null
    window.sceneReady=false
    canvas.hidden=true
    get('pins').replaceChildren()
    get('fallback').hidden=false
    paint()
  }
  canvas.addEventListener('webglcontextlost',e=>{e.preventDefault();fallback()})
  async function render(){
    try{
      if(!canvas.getContext('webgl2'))return fallback()
      canvas.hidden=false
      draw=await mill(canvas,get('pins'),select)
      get('fallback').hidden=true
      paint();window.sceneReady=true
    }catch(e){console.warn(e);fallback()}
  }
  canvas.addEventListener('webglcontextrestored',render)
  addEventListener('resize',paint)
  reset()
  await render()
  if(!motion.matches)play()
}
get('retry').onclick=()=>location.reload()
start()
