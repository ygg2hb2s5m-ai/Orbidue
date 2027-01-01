'use strict'
// Node VM harness. Run node Tools/verify-undo.cjs. The WebKit host,
// DOM, artwork renderer and durable store use deterministic test doubles.
// All transaction guards, handoff/teardown deadlines and restoration logic
// below are extracted intact from the application being tested.
const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict');
const code=fs.readFileSync(process.argv[2]||require('node:path').join(__dirname,'../Web/Orbidue.js'),'utf8');
function section(start,end){
 const i=code.indexOf(start),j=code.indexOf(end,i+start.length);
 assert(i>=0&&j>i,start+' ... '+end);return code.slice(i,j);
}
const methods=[
 section('function changed50()', 'function trySync50()'),
 section('function loadLibrary37()', '// Preferences belong to this app.'),
 section("window.addEventListener('focus',trySync50)", 'function switchVault50(').split('\n').slice(1).join('\n'),
 section('function changeCardSlot46(', 'function projectBooks37('),
 section('function positionUndo42(', 'function close()'),
 section('function cancelAfterglow48()', '// In the iPhone host only.'),
 section('function dustAway(', '// One confirmation and one commit path'),
 section('function deletionConflict67(', '// The regular layout already'),
 section('function restoreDeletion67()', '// Prepare one successor'),
 section('function commitDeletion67(', '// Normalized coordinates are shared')
].join('\n');
const poses=['standard','compact','regular','table'];
let checks=0;

class Node extends EventTarget{
 constructor(){super();this.isConnected=true;this.attrs=new Set();this.style={setProperty(k,v){this[k]=v},getPropertyValue(k){return this[k]||''},removeProperty(k){delete this[k]}};
 this.dataset={};this.classList={toggle:(c,b)=>b?this.attrs.add(c):this.attrs.delete(c),remove:(...keys)=>keys.forEach(k=>this.attrs.delete(k)),add:k=>this.attrs.add(k)}}
 getAnimations(){return []}
 append(...nodes){this.nodes=nodes}
 setAttribute(k,v){this.attrs.add(k)}
 removeAttribute(k){this.attrs.delete(k)}
 hasAttribute(k){return this.attrs.has(k)}
 replaceChildren(){this.innerHTML=''}
 replaceChild(){}
 closest(){return null}
 remove(){this.isConnected=false}
 querySelector(){return null}
 querySelectorAll(){return []}
}
function setup(pose,{native=false,quiet=false}={}){
 let at=0,sequence=0,key=0;
 const raf=new Map(),timers=new Map(),retired=[],history=[],focused=[],stages=[],writes=[];
 const content=new Node(),notice=new Node(),layer=new Node(),phone=new Node(),document=new Node(),view=new Node(),duoSide=new Node(),trigger=new Node(),thumb=new Node(),preview=new Node(),card=new Node();
 const messages=[];
 let html='';
 Object.defineProperty(notice,'innerHTML',{get(){return html},set(t){html=t;if(t)messages.push({t,at})}});
 notice.parentElement=content;notice.hidden=true;
 view.scrollTop=312;duoSide.scrollTop=87;
 phone.append=stage=>stages.push(stage);
 card.focus=opts=>{assert(opts.preventScroll);focused.push(env.selected)};
 preview.querySelector=()=>thumb;
 document.createElement=()=>new Node();
 const alpha={id:'a',name:'Alpha',bookId:'b1',paint:'hole3',history:[{value:8}]};
 const bravo={id:'b',name:'Bravo',bookId:'b1',paint:'moon3'};
 const hidden={id:'z',name:'Other',bookId:'b2',paint:'wine'};
 const receipt={id:'a',paid:30,refund:4};
 const money={bills:{dec:{paid:true}}};
 const items=[hidden,alpha,bravo],library37={books:[{id:'b1'},{id:'b2'}],full:{items,paid:[receipt]}};
 const data={hero:'a',tab:'deck',items:[alpha,bravo],family:{a:money},paid:[receipt]};
 const release=pose==='table'?1050:720;
 const n=()=>{};
 const env={console,document,window:new Node(),layer,view,duoSide,phone,content,notice,library37,data,duoPose:pose,isDuo:pose!=='standard',
  Date:{now:()=>at},performance:{now:()=>at},matchMedia:()=>new Node(),
  setTimeout(fn,ms){const id=++sequence;timers.set(id,{fn,end:at+ms,ms});return id},clearTimeout:id=>timers.delete(id),
  requestAnimationFrame(fn){const id=++sequence;raf.set(id,fn);return id},cancelAnimationFrame:id=>raf.delete(id),
  scopes37:{deck:'b1'},scope37:()=>env.scopes37.deck,isInScope39:(owner,id)=>owner.id===id,
  selected:'a',archived:false,searching:true,query:'Alpha',filter:'USD',detailScroll:271,duoAuto:'',duoQueued:null,
  afterglow48:null,toastTimer:0,testTimer:0,tabSize42:null,projection37:null,undoFade42:0,undo:null,busy:false,rail54:new Node(),tabs:{offsetHeight:58},
  reduced:()=>quiet,esc:x=>x,button:(a,s)=>a+':'+s,english51:()=>true,label59:x=>x,
  allItems37:()=>items,filtered:()=>data.items,find:id=>items.find(t=>t.id===id),
  flushBooks37:n,projectBooks37:()=>data.items=items.filter(x=>x.bookId==='b1'),
  changed50:()=>env.conflict,syncBook50:()=>history.push('sync'),
  restoreRail63:()=>false,restoreDetail69:()=>false,draw:()=>history.push('draw'),persist:()=>writes.push(items.map(x=>x.id).join()),
  activeCard54:()=>card,stopLive:n,playLive:n,mv:()=>undefined,close:()=>{layer.firstChild=null;notice.hidden=true},
  syncRight54:n,duoSetPose:p=>env.duoPose=p,
  deletionWords67:()=>({deleted:name=>'Deleted '+name,undo:'Restore'}),handoffs61:new WeakMap(),
  Orbital55:{deferScene:ms=>history.push('defer'+ms),sync:()=>history.push('resumed')},
  Space44:{plan:()=>({from:{height:153,width:291},box:{left:20,top:5,width:291,height:153},ctx:{},native,radius:20,
   face:new Node(),canvas:new Node(),reveal:n,s:{area:{height:321},family:pose==='table',clock:{release,end:1850,travel:240,sweep:850},p:{primary:0xabc123}},token:'op'+(++key)}),
   imprint:n,origin:()=>0,place:()=>.5,draw:n},
  metal63:n,native63:{postMessage:async ({token})=>retired.push(token)},
  rasterThread62:{prepare:n,start:p=>({canvas:p.canvas,last:at,id:p.token}),retire:j=>retired.push(j.id)}
 };
 vm.runInNewContext(methods,env);
 function open(item=alpha){
  env.selected=item.id;layer.dataset.delete=item.id;layer.firstElementChild=layer.firstChild=new Node();
  layer.querySelector=selector=>selector==='.del67-confirm'?trigger:selector==='.del67-preview'?preview:thumb;
  return env.confirmDeletion67(item,trigger);
 }
 function step(ms){
  const target=at+ms;let limit=1000;
  for(;;){assert(--limit>0,'runaway warning timer');
   const next=[...timers.entries()].sort((a,b)=>a[1].end-b[1].end)[0];
   if(!next||next[1].end>target)break;
   at=next[1].end;timers.delete(next[0]);next[1].fn();
  }
  at=target;
 }

 return {env,notice,open,step,items,alpha,bravo,hidden,money,receipt,timers,messages,release};
}
const outcomes={};
async function scenario(pose,quiet,kind,action){
 const h=setup(pose,{quiet,native:true}),e=h.env;
 let faulty=kind!=='ok';
 const userEvents=[];
 Object.assign(e,{guard37:kind==='guard',saveIssue:kind==='guard'?'Temporary':'',vaultKey37:'test',last37:null,
 localStorage:{getItem:()=>userEvents.at(-1)??null,setItem(_,v){if(faulty)throw Error(kind==='quota'?'QuotaExceededError':'SecurityError');userEvents.push(v)}},});
 const undoes=item=>!!e.undo&&e.undo.t===item&&!h.notice.hidden&&h.notice.innerHTML.includes('Restore');
 const warnings=()=>h.messages.filter(m=>m.t.includes('Temporary')||m.t.includes('Changes only'));
 async function drop(item){
  const p=h.open(item);if(!quiet)h.step(h.release);await p;
  assert(undoes(item),'missing undo at commit');
  assert(!h.items.includes(item),'delete failed');
 }
 await drop(h.alpha);
 if(action==='recovered'){
  h.step(45);faulty=false;e.guard37=false;e.persist();assert.equal(e.saveIssue,'');
  h.step(5555);assert(!warnings().length);assert.equal(h.messages.length,1,'stale delayed warning or empty toast');assert(userEvents.length);
  return;
 }
 h.step(120);
 assert(undoes(h.alpha),'lost undo after 120ms');
 if(action==='repeat'){
  h.step(350);await drop(h.bravo);
  h.step(4999);assert(undoes(h.bravo),'old deadline touched latest undo');
  assert.equal(e.restoreDeletion67(),true);assert.equal(e.restoreDeletion67(),false);
  assert.deepEqual(h.items,[h.hidden,h.bravo]);assert(!e.data.family.a);
  h.step(1300);assert(h.notice.innerHTML.includes('Card restored'),'stale timer overwrote restored state');
  h.step(5000);assert.equal(warnings().length,faulty?1:0,'coalesce warnings');
  return;
 }
 if(action==='restore'){
  h.step(4879);assert(undoes(h.alpha),'lost undo before expiry');
  assert(e.restoreDeletion67());assert(!e.restoreDeletion67());
  assert.deepEqual(h.items,[h.hidden,h.alpha,h.bravo]);assert.equal(e.data.family.a,h.money);assert.equal(e.data.paid[0],h.receipt);
  h.step(1350);assert(!h.notice.hidden&&h.notice.innerHTML.includes('Card restored'),'overwrote restored');
  h.step(5050);assert.equal(warnings().length,faulty?1:0,'must deliver outstanding warning only once');
  return;
 }
 if(action==='draft'){
  h.step(4650);e.toast('Draft','resume','Continue',2500);
  h.step(2449);assert(!h.notice.hidden&&h.notice.innerHTML.includes('Continue'),'covered draft action');
  h.step(4900);assert.equal(warnings().length,faulty?1:0,'deliver after draft');
  return;
 }
 h.step(4879);assert(undoes(h.alpha),'missing undo near expiry');
 h.step(1);assert(!e.restoreDeletion67(),'undo resurrected expired item');
 h.step(1000);assert.equal(warnings().length,faulty?1:0,'warning should follow expiry');
}
(async()=>{
 let n=0,stale=0;
 for(const mode of ['corrupt','external'])for(const pose of poses)for(const quiet of [true,false]){
 const h=setup(pose,{quiet,native:true}),e=h.env;
 let raw=null;
 Object.assign(e,{guard37:false,saveIssue:'',vaultKey37:'test',last37:null,localStorage:{setItem(_,v){raw=v},getItem(){return raw}},
  validateLibrary37:(v,r)=>{try{return JSON.parse(v)}catch{return null}},firstLibrary37:()=>null,repairView47:()=>{},installLibrary37:()=>{},
  widget28:{current:()=>{}}
 });
 const p=h.open();if(!quiet)h.step(h.release);await p;
 assert(e.undo);
 // Different window commits just before user activates Undo, storage event is not delivered yet.
 raw=mode==='corrupt'?'bad data':raw+' ';
 const earlier=raw;
 assert(!e.restoreDeletion67());assert(!e.undo);assert(!h.items.includes(h.alpha));assert.equal(earlier,raw);
 const dead=()=>!e.undo&&!h.notice.hidden&&h.notice.innerHTML.includes('Restore');
 const atClick=dead();h.step(500);const afterHalf=dead();
 const warning=!h.notice.hidden&&h.notice.innerHTML.includes(mode==='corrupt'?'Couldn’t open':'Another tab');
 h.step(4000);const afterFour=dead();
 h.step(1450);assert(!dead());assert.equal(earlier,raw);
 if(atClick||afterHalf||afterFour||!warning)stale++;
 n++;
 if(stale===1 && (atClick||afterHalf||afterFour||!warning)) console.log(mode,pose,quiet,'stale button at click, 500ms, 4500ms, warning delivered:',atClick,afterHalf,afterFour,warning)
 }
 assert.equal(stale,0,'Stale Undo action after an external update');
 checks+=n;outcomes.conflict=n;
 const errors=[];
 for(const action of ['expire','repeat','restore','draft','recovered'])for(const kind of ['ok','readonly','quota','guard'])for(const pose of poses)for(const quiet of [true,false]){
  if(action==='recovered'&&kind==='ok')continue;
  try{await scenario(pose,quiet,kind,action); outcomes[action]=(outcomes[action]||0)+1;checks++}
  catch(err){errors.push([action,kind,pose,quiet,err.message]);}
 }
 console.log(checks,'passes',outcomes,'failures:',errors.length);
 const reasons={};for(const e of errors)reasons[e[4]]=(reasons[e[4]]||0)+1;
 if(errors.length)console.log(reasons);
 if(errors.length){console.log(errors[0]);process.exitCode=1}
})().catch(e=>{console.error(e);process.exitCode=1});
