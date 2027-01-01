// Debug iPhone Simulator only. Inject before Boot.js into a disposable WKWebsiteDataStore.
// Sample real callback intervals. No virtual time, animation replacement or per-frame layout.
(()=> {
  'use strict';
  const {pose,cover} = window.orbidueMeasure;
  const entryPoint = location.pathname.split('/').pop();
  let out = {pose,cover,entryPoint,ok:false};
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
  // Exercise actual WKWebView event handlers after the timed region. The probe's
  // in-memory website data store is discarded after this simulator launch.
  async function checkNavigation(){
    const checks=out.checks=[];
    const click=selector=>{
      const el=q(selector);
      expect(el&&!el.disabled,'Missing control: '+selector);
      el.click();
    };
    const nav=async name=>{
      const selector='#dc-tabs button[data-tab="'+name+'"]';
      const target=q(selector);
      expect(target&&target.offsetWidth>=44&&target.offsetHeight>=44,'Small tab: '+name);
      click(selector);
      await after(()=>{
        const lens=q('#dc-tabs .orb-lens');
        if(!lens||lens.dataset.icon!==name||target.getAttribute('aria-current')!=='page')return false;
        const a=lens.getBoundingClientRect(),b=target.getBoundingClientRect();
        return Math.abs(a.x+a.width/2-b.x-b.width/2)<2 && Math.abs(a.y+a.height/2-b.y-b.height/2)<2;
      },'lens alignment: '+name);
      checks.push('lens-'+name);
    };
    await nav('home');
    expect(q('[data-book-trigger=home]'),'Missing overview scope');
    await nav('deck');
    click('[data-book-trigger=deck]');
    click('#bk37-picker [data-book-pick=probe]');
    click('[data-do=gotoHome]');
    expect(q('[data-book-trigger=home]')?.textContent.includes('Frames'),'Wrong ledger in overview');
    checks.push('ledger-overview');
    await nav('month');
    const date=q('.cl50 [data-do^="date:"]:not(.dc-picked)');
    expect(date,'Calendar not rendered');
    date.click();
    expect(action(date.dataset.do)?.getAttribute('aria-pressed')==='true','Calendar selection');
    click('[data-do="cal-mode:timeline"]');
    expect(action('cal-mode:timeline')?.getAttribute('aria-pressed')==='true','Timeline selection');
    checks.push('calendar-timeline');
    await nav('stats');
    for(const name of ['annual','year','future']){
      const standard=pose==='standard';
      if(standard||(pose==='compact'&&name==='annual'))click('#dc-view [data-do="'+name+'"]');
      else click('[data-ds-panel="'+name+'"]');
      if(standard){
        const css={year:'.yr-dial',annual:'.ar-sheet',future:'.future-sheet'};
        await after(()=>q('#dc-layers '+css[name]),'iPhone analytics: '+name);
      }else{
        const css={year:'.yr-dial',annual:'.ds-annual',future:'[data-ds-year]'};
        expect(q('[data-ds-panel="'+name+'"][aria-pressed=true]')&&q(css[name]),'Duo analytics: '+name);
      }
      if(name==='year'){
        const months=document.querySelectorAll('.yr-dial button.yr-month');
        expect(months.length===12,'Expected 12 months');
        months[3].click();
        expect(document.querySelectorAll('.yr-dial button.yr-month')[3]?.getAttribute('aria-pressed')==='true','Year dial interaction');
      }
      if(standard)click('#dc-layers [data-do=close]');
      checks.push('analytics-'+name);
    }
    await nav('prefs');
    click('[data-do="dp-group:ledger"]');
    expect(action('export50'),'Missing ledger settings');
    checks.push('settings-export');
    await nav('deck');
    click('[data-do=add]');
    const form=q('form[data-form^="editor:"]');
    expect(form,'Missing new entry form');
    const choose=(field,value)=>{
      form.elements[field].closest('.p56-row').querySelector('.p56-trigger').click();
      click('#p56-active [data-p56-option="'+value+'"]');
    };
    const original=form.elements.date.value;
    choose('trialDuration','14');
    const trial=form.elements.trial.value;
    expect(trial>original&&form.elements.date.value===trial,'Charge did not follow trial');
    choose('period','once');
    expect(form.elements.date.value===original&&!new FormData(form).has('trial'),'One-off retained trial');
    choose('period','m');
    expect(form.elements.trial.value===trial&&form.elements.date.value===trial,'Trial was lost');
    click('form [data-do=close]');
    click('[data-draft71=discard]');
    expect(items().length===2,'Draft mutated the ledger');
    checks.push('trial-once-monthly');
  }
  // rAF supplies a timeline timestamp, which can precede callback delivery
  // under load. Keep both series and use only callback entry times on the
  // performance.now() clock when bracketing the actual Undo observation.
  // All calculations run after the sampler has stopped.
  function measureDelivery(out,stamps,started,arrivals,handoffAt,split,next){
    out.timestampMs=stamps.map(t=>round(t-started));
    out.callbackTimesMs=arrivals.map(round);
    out.firstCallbackMs=out.callbackTimesMs[0];
    const elapsed=arrivals.at(-1);
    // Comparable with older reports via frames/endMs and max(firstMs,maxMs).
    // The final callback is the one that observes removal of the stage.
    out.windowFps=round(1000*out.frames/elapsed);
    out.firstInclusiveRafMaxMs=Math.max(out.firstRafMs,out.maxMs);
    // A stale first rAF timestamp can fall before confirmation. Its callback
    // still ran and belongs in delivery diagnostics, but not in legacy fps.
    out.callbackWindowFps=round(1000*arrivals.length/elapsed);
    out.maxWithFirstMs=round(Math.max(...arrivals.map((t,i)=>t-(i?arrivals[i-1]:0))));
    // Capture event order as well as time for ties on a quantized clock.
    out.beforeHandoffMs=split>0?round(handoffAt-arrivals[split-1]):null;
    out.afterHandoffMs=split>=0&&split<arrivals.length?round(arrivals[split]-handoffAt):null;
    out.crossHandoffMs=split>0&&split<arrivals.length?round(arrivals[split]-arrivals[split-1]):null;
    out.nextDelayMs=next>=0?round(arrivals[next]-handoffAt):null;
    out.nextGapMs=next>=0&&next+1<arrivals.length?round(arrivals[next+1]-arrivals[next]):null;
  }
  // Posted once from the first frame, without geometry or style reads.
  // This is an event-loop checkpoint only, not a display timestamp.
  function checkpoint(record,key,start){
    setTimeout(()=>{record[key]=round(performance.now()-start)},0);
  }
  function panelWitness(){
    if(pose!=='table'&&pose!=='regular')return ()=>null;
    const panel=q('#dc-view');
    const before=Array.from(panel.children);
    return ()=>({total:before.length,kept:before.filter(el=>el.parentNode===panel).length});
  }
  // DOM readiness is observable without forcing layout. It does not imply
  // that the frame has been composited or presented by the display.
  function restoredDOM(selector){
    const face=q(selector),button=action('remove'),notice=q('#dc-notice');
    return !!(face?.dataset.id==='item0'&&face.dataset.paint===cover+'3'&&
      !face.closest('[hidden],[inert]')&&button&&!button.disabled&&
      !button.closest('[hidden],[inert]')&&notice?.classList.contains('restored70')&&
      !notice.hidden&&!action('undo'));
  }
  // Geometric diagnostics only. Undo intentionally restores the original
  // scroll offset, so the card or its Delete button can be offscreen.
  function inPort(el){
    if(!el||el.closest('[hidden]'))return false;
    const port=el.closest('#dc-view,#duo-side,#dc-phone');
    if(!port)return false;
    const a=el.getBoundingClientRect(),b=port.getBoundingClientRect();
    return Math.min(a.right,b.right,innerWidth)>Math.max(a.left,b.left,0)&&
      Math.min(a.bottom,b.bottom,innerHeight)>Math.max(a.top,b.top,0)&&
      (el.checkVisibility?.({opacityProperty:true,visibilityProperty:true})??true);
  }
  // Separate from the full-duration measurements. Hit-test the actual pill
  // during the last particle phase, while the overlay is still mounted.
  async function interruptTail(selector){
    window.webkit.messageHandlers.frameReport.postMessage({checkpoint:'beforeInterrupt'});
    await wait(450);
    const remove=await after(()=>action('remove'),'restored delete button');
    // Check identity, not just the paint key. A fresh DOM node with the
    // right key would hide a broken reuse path in a functional test.
    const outgoing=q(selector),art=outgoing?.querySelector('orbidue-cover');
    const surface=art?.querySelector('canvas.orb54-body');
    remove.scrollIntoView({block:'center'});
    await wait(120);
    remove.click();
    const confirm=await after(()=>q('.del67-confirm'),'early undo decision');
    await wait(325);
    const start=performance.now();
    confirm.click();
    const undo=await after(()=>action('undo'),'early undo button');
    const stage=q('.del67-stage[data-afterglow]');
    const box=undo.getBoundingClientRect();
    const hit=document.elementFromPoint(box.left+box.width/2,box.top+box.height/2);
    // Reuse the clean layout from the existing button hit test.
    const next=q(selector),beforeCardInView=inPort(next),undoInView=inPort(undo);
    const restoredPanels=panelWitness();
    const t=performance.now();
    const test=out.interrupt={inTail:!!stage,hit:!!hit&&undo.contains(hit),tapMs:round(t-start),
      beforeCardInView,undoInView,beforeId:next?.dataset.id||''};
    expect(test.inTail&&test.hit,'Undo not hittable during afterglow');
    hit.click();
    const returned=performance.now();
    test.syncMs=round(returned-t);
    expect(!stage.isConnected&&!action('undo')&&!q('#dc-content').inert,'Undo did not release stage');
    // Capture callback delivery on the same monotonic clock as click().
    // rAF timestamps can precede dispatch on a busy web process.
    let first;
    await new Promise(r=>requestAnimationFrame(()=>{
      first=performance.now();
      requestAnimationFrame(r);
      checkpoint(test,'afterFirstTaskMs',first);
      test.firstReady=restoredDOM(selector);
    }));
    const second=performance.now();
    test.twoFramesMs=round(second-t);
    test.firstFrameMs=round(first-t);
    test.afterClickMs=round(first-returned);
    test.frameGapMs=round(second-first);
    test.secondReady=restoredDOM(selector);
    test.panels=restoredPanels();
    test.reusedFace=!!outgoing&&outgoing===q(selector);
    test.reusedArt=!!art&&art===q(selector)?.querySelector('orbidue-cover');
    test.reusedSurface=surface?surface===q(selector)?.querySelector('canvas.orb54-body'):null;
    test.restoredCardInView=inPort(q(selector));
    test.deleteInView=inPort(action('remove'));
    test.feedbackInView=inPort(q('#dc-notice'));
    // Cross the old teardown deadline before checking the data again.
    await wait(Math.max(100,2200-(performance.now()-start)));
    const restored=items(),face=q(selector);
    expect(restored.length===2&&restored[0].name==='Alpha'&&restored[1].name==='Bravo'&&
      face?.dataset.id==='item0'&&face.dataset.paint===cover+'3'&&
      !q('.del67-stage')&&!q('#dc-phone').hasAttribute('data-dissolving')&&
      !action('undo')&&action('remove')&&!action('remove').closest('[inert]'),
      'Stale teardown, duplicate or wrong cover after early undo');
    if(pose==='table'){
      const pane=q('#duo-side');
      expect(pane.querySelectorAll('.dc-ticket').length===1&&
        !pane.querySelector(':scope > .orbit-ghost')&&
        face.querySelectorAll('canvas.orb54-body').length<=1,'Tabletop left an old plate or duplicate canvas');
    }
    test.ok=true;
  }
  // Synthetic Tab exercises the dialog's own focus trap. Untrusted Enter
  // cannot activate a button, so explicitly deliver its zero-detail click.
  async function checkKeyboardUndo(selector){
    window.webkit.messageHandlers.frameReport.postMessage({checkpoint:'afterInterrupt'});
    const remove=await after(()=>action('remove'),'keyboard delete button');
    remove.click();
    const cancel=await after(()=>q('.del67-cancel'),'keyboard dialog');
    await wait(325);
    const keydown=(button,key)=>button.dispatchEvent(new KeyboardEvent('keydown',
      {key,bubbles:true,cancelable:true}));
    cancel.focus({preventScroll:true});
    keydown(cancel,'Tab');
    const confirm=q('.del67-confirm');
    expect(confirm&&document.activeElement===confirm,'Tab missed Confirm');
    keydown(confirm,'Enter');
    confirm.click();
    const undo=await after(()=>action('undo'),'keyboard Undo');
    expect(document.activeElement===undo,'Keyboard focus lost before Undo');
    undo.click();
    const restored=items();
    expect(restored.length===2&&restored[0].id==='item0'&&q(selector)?.dataset.id==='item0'&&
      !q('.del67-stage')&&!action('undo'),'Keyboard Undo left a stale card');
    out.keyUndo=true;
    await wait(350);
  }
  async function run(repeated=false){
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
    const idle=[];
    let pending=true;
    function baseline(t){if(pending){idle.push(t);requestAnimationFrame(baseline)}}
    requestAnimationFrame(baseline);
    await wait(500);
    pending=false;
    out.idleFrames=idle.length;
    if(idle.length>1)out.idleFps=round(1000*(idle.length-1)/(idle.at(-1)-idle[0]));
    confirm.dispatchEvent(new PointerEvent('pointerdown',{button:0,isPrimary:true,bubbles:true,pointerType:'touch'}));
    await wait(60);
    const phone=q('#dc-phone');
    const stamps=[],arrivals=[];
    let handoffAt=0,split=-1,next=-1;
    const nextSelector=pose==='regular'?'#dc-view .dc-ticket':pose==='table'?'#duo-side .dc-ticket':'#dc-view .dc-ticket';
    let t0=0,stage,surface;
    const observe=()=>{
      if(out.prepaintMs==null&&phone.hasAttribute('data-prepaint'))out.prepaintMs=round(performance.now()-t0);
      if(!stage)stage=q('.del67-stage');
      if(stage&&!out.bounds){
        out.bounds={width:stage.offsetWidth,height:stage.offsetHeight,screen:stage.dataset.screen||'full',
          viewport:[phone.clientWidth,phone.clientHeight]};
      }
      if(stage&&!out.engine){
        const canvas=stage.querySelector('canvas[data-tide-dust]');
        if(canvas){
          surface=canvas;
          out.engine=canvas.dataset.engine;
          out.samples=Number(canvas.dataset.samples);
          out.buffer=canvas.width+'x'+canvas.height;
        }
      }
      if(surface&&out.faceTransferMs==null&&surface.dataset.engine==='metal-fused'){
        out.faceTransferMs=round(performance.now()-t0);
      }
      if(out.handoffMs==null){
        const button=action('undo');
        if(button&&!button.disabled&&!button.closest('[hidden],[inert]')&&!q('#dc-content').inert){
          handoffAt=performance.now()-t0;
          split=arrivals.length;
          out.handoffMs=round(handoffAt);
        }
      }
    };
    const monitor=new MutationObserver(observe);
    monitor.observe(phone,{childList:true,subtree:true,attributes:true,attributeFilter:['inert','hidden','data-afterglow','data-prepaint','data-engine']});
    const incomingPanels=panelWitness();
    const started=performance.now();
    t0=started;
    confirm.click();
    out.confirmMs=round(performance.now()-t0);
    observe();
    await new Promise((resolve,reject)=>{
      function sample(timestamp){
        const now=performance.now()-t0;
        if(now>5500||document.hidden){
          out.stall={elapsedMs:round(now),visibility:document.visibilityState,callbacks:arrivals.length,
            lastMs:round(arrivals.at(-1)||0),connected:!!stage?.isConnected,engine:surface?.dataset?.engine||'not-created'};
          return reject(Error(document.hidden?'WKWebView backgrounded':'No completed deletion within 5500 ms'));
        }
        if(!stage&&now>600)return reject(Error('No active deletion stage'));
        if(stage){
          arrivals.push(now);
          if(timestamp>=started)stamps.push(timestamp);
          if(out.nextMs==null&&out.handoffMs!=null&&q(nextSelector)?.textContent.includes('Bravo')){
            next=arrivals.length-1;
            out.nextMs=round(now);
            checkpoint(out,'nextTaskMs',t0+now);
          }
          if(surface&&!surface.parentNode&&stage.isConnected&&!out.fallbackMs){
            out.fallbackMs=round(now);
          }
          if(!stage.isConnected){out.endMs=round(now);return resolve()}
        }
        requestAnimationFrame(sample);
      }
      requestAnimationFrame(sample);
    });
    monitor.disconnect();
    out.panels=incomingPanels();
    const gaps=stamps.slice(1).map((v,i)=>v-stamps[i]);
    out.frames=stamps.length;
    out.firstRafMs=round(stamps[0]-t0);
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
    measureDelivery(out,stamps,started,arrivals,handoffAt,split,next);
    // Estimate missed opportunities against a fixed 60 Hz target, not GPU presentation.
    out.dropped60=gaps.reduce((n,g)=>n+Math.max(0,Math.round(g*60/1000)-1),0);
    out.slowFrames=gaps.filter(g=>g>25).length;
    // A worker can continue painting while the main thread is blocked.
    // Keep its *completed* particle draws separate from UI frame callbacks.
    if(surface?.drawTimes62){
      const draws=surface.drawTimes62.filter(t=>t>=(pose==='table'?240:0));
      out.dustFrames=draws.length;
      if(draws.length>1){
        const ds=draws.slice(1).map((v,i)=>v-draws[i]);
        const span=draws.at(-1)-draws[0];
        out.dustSpanMs=round(span);
        out.dustIntervalsMs=ds.map(round);
        out.dustFirst=round(draws[0]);
        out.dustLast=round(draws.at(-1));
        if(span>0)out.dustFps=round(1000*ds.length/span);
        out.dustP95Ms=round([...ds].sort((a,b)=>a-b)[Math.ceil(.95*ds.length)-1]);
        out.dustMaxMs=round(Math.max(...ds));
        out.dustSlowFrames=ds.filter(d=>d>25).length;
      }
      expect(draws.length>=6||out.fallbackMs,'Insufficient particle samples');
    }
    expect(out.engine,'Missing particle renderer');
    const bounds=out.bounds;
    const h=bounds.height/bounds.viewport[1];
    expect(Math.abs(bounds.width-bounds.viewport[0])<=2,'Wrong deletion width');
    expect(pose==='table'?bounds.screen==='upper'&&h>.44&&h<.5:
      bounds.screen==='full'&&Math.abs(h-1)<.01,'Wrong deletion height');
    expect(!q('.del67-stage')&&!phone.hasAttribute('data-dissolving'),'Deletion stage leaked');
    expect(out.handoffMs>0&&out.nextMs>0,'Missing next card or interactive undo');
    expect(out.endMs>=1450&&out.endMs<4000,'Unexpected animation duration');
    expect(items().length===1&&items()[0].name==='Bravo','Deletion failed');
    const restoreStart=performance.now();
    action('undo').click();
    out.restoreSyncMs=round(performance.now()-restoreStart);
    await after(()=>items().length===2,'restored entry');
    expect(items()[0].name==='Alpha','Undo restored wrong card');
    out.restoreMs=round(performance.now()-restoreStart);
    const back=q(nextSelector);
    expect(back?.dataset.id==='item0' && back.dataset.paint===cover+'3' &&
      back.textContent.includes('Alpha') && !back.closest('[inert]'),'Undo restored stale cover or detail');
    await new Promise(r=>requestAnimationFrame(()=>{
      const first=performance.now();
      out.restoreFirstFrameMs=round(first-restoreStart);
      checkpoint(out,'restoreTaskMs',first);
      requestAnimationFrame(r);
    }));
    out.restoreTwoFramesMs=round(performance.now()-restoreStart);
    expect(!action('undo')&&q('#dc-notice')?.classList.contains('restored70')&&
      !q('#dc-notice').hidden,'Restore feedback not in floating status slot');
    out.nativeMode=surface?.dataset?.engine;
    if(out.engine==='pending')out.engine=out.nativeMode;
    await wait(160);
    if(!repeated){
      // Preserve the cold sample exactly as recorded. Repeat on the
      // restored entry without relaunching WebKit or changing the seed.
      window.webkit.messageHandlers.frameReport.postMessage({...out,ok:true,phase:'first'});
      out={pose,cover,entryPoint,ok:false,phase:'repeat'};
      return run(true);
    }
    await interruptTail(nextSelector);
    if(cover==='hole'){
      await checkKeyboardUndo(nextSelector);
      await checkNavigation();
    }
    finish();
  }
  setTimeout(()=>finish('Timeout waiting for Simulator'),50000);
  try{seed();addEventListener('load',()=>run(false).catch(finish),{once:true})}catch(e){finish(e)}
})();
