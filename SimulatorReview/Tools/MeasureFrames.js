// Debug iPhone Simulator only. Inject before Boot.js into a disposable WKWebsiteDataStore.
// Sample real callback intervals. No virtual time, animation replacement or per-frame layout.
(()=> {
  'use strict';
  const {pose,cover} = window.orbidueMeasure;
  const out = {pose,cover,ok:false};
  let finished=false;
  function finish(error){
    if(finished)return;
    finished=true;
    out.error=error?String(error):'';
    out.ok=!error;
    window.webkit.messageHandlers.frameReport.postMessage(out);
  }
  const wait=ms=>new Promise(r=>setTimeout(r,ms));
  const expect=(ok,msg)=>{if(!ok)throw Error(msg)};
  const q=s=>document.querySelector(s);
  const action=id=>q('[data-do="'+id+'"],[data-r54="'+id+'"]');
  const key='orbidue.simulator.1.29.books.v1';
  const items=()=>JSON.parse(localStorage.getItem(key)).full.items;
  const round=x=>Math.round(x*100)/100;
  const after=async(fn,label)=>{
    const limit=performance.now()+4500;
    while(!fn()){
      if(performance.now()>limit)throw Error('Missing '+label);
      await wait(40);
    }
    return fn();
  };
  function seed(){
    const books=[{id:'probe',type:cover,customName:'Frames',included:true,budget:{USD:45000}}];
    const entries=['Alpha','Bravo'].map((name,i)=>({
      id:'item'+i,name,bookId:'probe',price:995+i*100,unit:'USD',group:'生活服务',paint:cover+(3+i),
      period:'m',first:'2024-01-0'+(i+1),note:'note '+i,lead:-1
    }));
    const full={ver:3,mode:'dark',tab:'deck',order:'manual',hero:'item0',leadTime:'09:00',
      reduced:false,hidden:false,budget:{},family:{},items:entries,paid:[]};
    localStorage.setItem(key,JSON.stringify({v:1,books,deck:'all',full}));
    localStorage.setItem('orbidue.simulator.preferences.v2',JSON.stringify({appLanguage:'en'}));
  }
  async function run(){
    await after(()=>window.orbidueHost?.readiness()?.pose===pose,'layout '+pose);
    await wait(1450);
    expect(!document.hidden,'WKWebView not in foreground');
    expect(!matchMedia('(prefers-reduced-motion: reduce)').matches,'Disable Reduce Motion in Simulator');
    if(!action('remove')){
      const open=await after(()=>action('open:item0')||action('duo-pick:item0'),'first card');
      open.click();
      await wait(550);
    }
    const remove=await after(()=>action('remove'),'delete button');
    remove.scrollIntoView({block:'center'});
    await wait(120);
    remove.click();
    const confirm=await after(()=>q('.del67-confirm'),'confirmation');
    expect(q('#del67-name').textContent==='Alpha','Wrong entry');
    await wait(500);
    confirm.dispatchEvent(new PointerEvent('pointerdown',{button:0,isPrimary:true,bubbles:true,pointerType:'touch'}));
    await wait(60);
    const phone=q('#dc-phone');
    const stamps=[];
    const nextSelector=pose==='regular'?'#dc-view .dc-ticket':pose==='table'?'#duo-side .dc-ticket':'#dc-view .dc-ticket';
    let t0=0,stage;
    const observe=()=>{
      if(!stage)stage=q('.del67-stage');
      if(stage&&!out.engine){
        const canvas=stage.querySelector('canvas[data-tide-dust]');
        if(canvas)out.engine=canvas.dataset.engine;
      }
      if(out.handoffMs==null){
        const button=action('undo');
        if(button&&!button.disabled&&!button.closest('[hidden],[inert]')&&!q('#dc-content').inert){
          out.handoffMs=round(performance.now()-t0);
        }
      }
    };
    const monitor=new MutationObserver(observe);
    monitor.observe(phone,{childList:true,subtree:true,attributes:true,attributeFilter:['inert','hidden','data-afterglow']});
    const started=performance.now();
    t0=started;
    confirm.click();
    observe();
    await new Promise((resolve,reject)=>{
      function sample(timestamp){
        const now=performance.now()-t0;
        if(now>5500||document.hidden)return reject(Error('Stalled or backgrounded'));
        if(!stage&&now>600)return reject(Error('No active deletion stage'));
        if(stage){
          if(timestamp>=started)stamps.push(timestamp);
          if(out.nextMs==null&&out.handoffMs!=null&&q(nextSelector)?.textContent.includes('Bravo')){
            out.nextMs=round(now);
          }
          if(!stage.isConnected){out.endMs=round(now);return resolve()}
        }
        requestAnimationFrame(sample);
      }
      requestAnimationFrame(sample);
    });
    monitor.disconnect();
    const gaps=stamps.slice(1).map((v,i)=>v-stamps[i]);
    out.frames=stamps.length;
    const handoff=pose==='table'?1050:720;
    out.handoffGapMs=round(Math.max(0,...gaps.filter((g,i)=>
      stamps[i+1]-started>=handoff-50&&stamps[i]-started<=out.nextMs+16)));
    out.spanMs=round(stamps.at(-1)-stamps[0]);
    expect(gaps.length>=5,'Insufficient active rAF samples');
    const sorted=[...gaps].sort((a,b)=>a-b);
    out.intervalsMs=gaps.map(round);
    out.firstMs=round(stamps[0]-started);
    out.fps=round(1000*gaps.length/(stamps.at(-1)-stamps[0]));
    out.p95Ms=round(sorted[Math.ceil(sorted.length*.95)-1]);
    out.maxMs=round(sorted.at(-1));
    // Estimate missed opportunities against a fixed 60 Hz target, not GPU presentation.
    out.dropped60=gaps.reduce((n,g)=>n+Math.max(0,Math.round(g*60/1000)-1),0);
    out.slowFrames=gaps.filter(g=>g>25).length;
    expect(out.engine,'Missing particle renderer');
    expect(out.handoffMs>0&&out.nextMs>0,'Missing next card or interactive undo');
    expect(out.endMs>=1450&&out.endMs<4000,'Unexpected animation duration');
    expect(items().length===1&&items()[0].name==='Bravo','Deletion failed');
    action('undo').click();
    await after(()=>items().length===2,'restored entry');
    expect(items()[0].name==='Alpha','Undo restored wrong card');
    finish();
  }
  setTimeout(()=>finish('Timeout waiting for Simulator'),30000);
  try{seed();addEventListener('load',()=>run().catch(finish),{once:true})}catch(e){finish(e)}
})();
