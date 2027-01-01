// SPDX-License-Identifier: MIT
import {createCast,createEngine,loadSources,turns} from './engine/src/cob3d.js'

// A single cube mesh. Stretched beams, bracing and cargo use instanced draws.
function cube(){
  const vertices=Array.from({length:8},(_,i)=>[1,2,4].map(bit=>(i&bit)?.5:-.5))
  return [[0,4,6,2],[1,3,7,5],[2,6,7,3],[0,1,5,4],[0,2,3,1],[4,5,7,6]]
    .flatMap(([a,b,c,d])=>[[a,b,c],[a,c,d]].map(tri=>[...tri.map(i=>vertices[i]),1,1]))
}

export async function mill(canvas,labels,select) {
  const sources=await loadSources()
  const engine=await createEngine(canvas,{sources,ground:false,sky:false,pixelRatio:1.25})
  const cast=createCast({1:cube()},[{name:'MILL',shape:1,cap:900},{name:'LOAD',shape:1,cap:72}],{forms:true})
  const orange=[.98,.34,.075], navy=[.08,.16,.23], steel=[.27,.36,.44], pale=[.65,.78,.82],
    blue=[.07,.42,.89], green=[.14,.88,.57], red=[.96,.12,.2], gold=[1,.68,.13]
  function box(x,y,z,w,h,d,tint,glow=0,angle=0,id=null){
    cast.put(id===null?'MILL':'LOAD',[x,y,z],{stretch:[w,h,d],turn:turns.about([0,0,1],angle),tint,glow,id})
  }
  function gantry(x){
    for(const z of [-3.1,3.1]){
      box(x,1.7,z,.28,3.4,.32,orange)
      box(x,.35,z,.58,.7,.57,steel)
      box(x,3.45,z,.43,.1,.4,gold,.7)
      box(x,1.8,z,.36,.17,.36,pale)
    }
    box(x,3.28,0,.5,.37,6.6,orange)
    box(x,3.54,0,.24,.14,6.6,steel)
    box(x,3.02,0,.6,.13,4.7,gold,.35)
  }
  function factory(s){
    box(0,-.81,0,220,.28,220,[.055,.105,.16])
    for(let k=-20;k<=20;k++){
      box(k,-.659,0,.018,.01,40,navy)
      box(0,-.659,k,40,.01,.018,navy)
    }
    box(0,-.35,0,19,.54,9.4,steel)
    box(0,-.03,0,18.7,.13,9.1,navy)
    for(const z of [-4.38,4.38]){
      box(0,.04,z,18.5,.05,.09,pale)
      for(let j=-9;j<=9;j++)box(j,-.35,z*1.08,.36,.2,.07,j%2?orange:steel)
    }
    // Three illuminated conveyor lanes and the buffer floor.
    for(const z of [-1.75,0,1.75]){
      box(0,.35,z,18.4,.55,1.47,steel)
      box(0,.64,z,18.4,.09,1.35,navy)
      for(let j=-22;j<=22;j++)box(j*.4,.7,z,.095,.09,1.15,steel)
      for(const a of [-.67,.67])box(0,.73,z+a,18.45,.1,.1,blue,.3)
      if(s.flow)for(let k=0;k<3;k++){
        const x=-9.2+((s.tick*.3+k*1.6)%4.8)
        box(x,.9,z,.66,.32,.64,orange)
        box(x,1.07,z,.18,.035,.65,pale)
      }
    }
    for(const x of [-5.1,5.15])gantry(x)
    for(const z of [-3.1,3.1]){
      for(const h of [3.1,3.55])box(.02,h,z,10.4,.12,.17,orange)
      for(let j=0;j<16;j++)box(-4.8+j*.64,3.34,z,.77,.078,.09,orange,0,j%2?.58:-.58)
      for(const x of [-8,-6,6,8]){
        box(x,.56,z,1.48,1.1,.86,steel)
        box(x,1.15,z,1.5,.12,.95,pale)
        for(let j=0;j<4;j++)box(x-.45+j*.3,.54,z+.44,.13,.67,.06,navy)
      }
    }
    // A bank of furnaces, chimney bands and catwalks.
    for(let i=0;i<5;i++){
      const x=-7.8+i*3.65,h=1.45+i%3*.46
      box(x,h/2,-3.83,2.55,h,1.32,steel)
      box(x,h,-3.83,2.75,.14,1.44,pale)
      box(x,h-.43,-3.14,2.1,.33,.065,blue,.48)
      for(const v of [-.54,.54]){
        box(x+v,h+.82,-3.83,.44,1.65,.48,navy)
        for(const y of [1,1.45])box(x+v,h+y,-3.83,.47,.23,.5,orange)
        box(x+v,h+1.7,-3.83,.5,.06,.52,gold,.8)
      }
    }
    for(const x of [-6.7,7.15]){
      for(const z of [-2.6,2.6])box(x,1.05,z,.54,2.1,.3,pale)
      box(x,2.1,0,1.16,.56,5.75,steel)
      box(x,2.43,0,.55,.14,5.4,x>0&&s.down?red:green,.62)
    }
    // Active shipment travels the departure lane. Waiting slots use three
    // rows and a second tier when the configured buffer exceeds 32.
    const pins=[]
    let floor=0
    for(const row of s.rows){
      const i=floor, k=i%32, active=row.mode==='In flight'
      if(!active)floor++
      const x=active?5.95+row.progress*2.68:-4.35+k%8*1.23
      const z=active?0:-1.98+Math.floor(k/8)*1.32
      const y=active?1.16:1.17+Math.floor(i/32)*.95
      const tint=row.mode==='Held'?red:row.mode==='Retry'?gold:active?green:blue
      box(x,y,z,1.01,.84,.99,tint,row.id===s.select?.4:.05,0,row.id)
      box(x,y-.38,z,1.08,.1,1.05,pale)
      box(x,y+.43,z,.22,.04,1.02,pale)
      if(row.id===s.select || active)pins.push([x,y+.6,z,'#'+row.id+' · '+row.count])
    }
    return pins
  }
  engine.stage.hold(cast.held())
  engine.build(cast.passes(sources))
  let last
  function draw(s,event=null){
    last=s
    cast.clear()
    const tags=factory(s)
    const aspect=canvas.clientWidth/canvas.clientHeight
    engine.camera({lookAt:[0,1,0],distance:Math.max(22.1,30/aspect),yaw:26,pitch:33,fov:44,drift:0,near:.3,far:120,now:true})
    engine.setLights([{kind:'sun',at:[-.4,1,.55],tint:[1,.93,.82],power:1.5},
      {kind:'point',at:[5,5,-4],tint:[.31,.56,1],power:54,reach:16},
      {kind:'point',at:[-5,4,2],tint:[1,.5,.22],power:18,reach:10}])
    engine.begin(s.tick*.1)
    labels.replaceChildren()
    for(const [x,y,z,text] of [[-7.3,2.8,0,'01 INTAKE'],[7,3,0,'03 EXPORT'],...tags]){
      const pin=engine.pin([x,y,z])
      if(!pin.inside)continue
      const el=document.createElement('span')
      el.textContent=text
      el.style.left=pin.x+'px'
      el.style.top=pin.y+'px'
      labels.append(el)
    }
    const hit=event&&engine.pick(cast,event.offsetX,event.offsetY,{slack:4})
    engine.end(cast.values())
    if(hit?.id!=null)select(hit.id)
  }
  canvas.onclick=e=>draw(last,e)
  return draw
}
