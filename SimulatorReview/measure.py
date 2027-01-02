"""Run in the foreground, one launch at a time. Capture real WKWebView rAF intervals."""
from pathlib import Path
import json, os, subprocess, time, plistlib
# Verify the JavaScript transaction during normal and denied storage writes.
subprocess.run(['node','Tools/verify-undo.cjs'], check=True)
device=os.environ['SIM_ID']
bundle='app.orbidue.interactive'
sim=['xcrun','simctl']
container=Path(subprocess.check_output(sim+['get_app_container',device,bundle,'data'],text=True).strip())
dest=Path('captures')
app=Path(subprocess.check_output(sim+['get_app_container',device,bundle,'app'],text=True).strip())
info=plistlib.loads((app/'Info.plist').read_bytes())
assert info['CFBundleShortVersionString']=='1.0.0' and info['UIDeviceFamily']==[1], 'Check version and iPhone-only target'
print('Installed iPhone build',info['CFBundleShortVersionString'])
reports=[]
errors=[]
poses=os.getenv('POSES','standard,compact,regular,table').split(',')
assert poses and set(poses)<={'standard','compact','regular','table'}
# Each cover runs back to back in the same Simulator, in opposite order
# for the two covers in each layout. Each launch gets a fresh WK data store.
reference_reports=[]
for index,pose in enumerate(poses):
    for cover,reference in [('hole', True),('hole', False),('moon',False),('moon',True)]:
        if index%2:
            reference=not reference
        group=reference_reports if reference else reports
        arm='reference' if reference else 'candidate'
        path=container/'Documents'/('frames-'+pose+'-'+cover+'.json')
        cmd=sim+['launch','--terminate-running-process',device,bundle,'-MeasureFrames','-pose-'+pose,'-cover-'+cover]
        if reference: cmd.append('-ReferenceMotion73')
        if pose!='standard':
            cmd.append('-Duo')
        # The first launch on a newly booted runner can block simctl for
        # over 50s. Only retry launch faults, never a reported test failure.
        for attempt in range(2):
            path.unlink(missing_ok=True)
            print("Starting",arm,pose,cover,"attempt",attempt+1)
            try:
                subprocess.run(cmd,check=True,timeout=150 if not reports else 85)
                limit=time.monotonic()+75
            except (subprocess.CalledProcessError,subprocess.TimeoutExpired) as err:
                print("Launch command failed:",err)
                # simctl can time out after successfully starting the app.
                limit=time.monotonic()+15
            while not path.is_file() and time.monotonic()<limit:
                time.sleep(.4)
            if path.is_file():
                break
            if not attempt:
                print("Checking SpringBoard before retry",pose,cover)
                try:
                    subprocess.run(sim+["bootstatus",device,"-b"],check=True,timeout=65)
                except (subprocess.CalledProcessError,subprocess.TimeoutExpired) as err:
                    print("Simulator unavailable",err)
        if not path.is_file():
            errors.append((pose,cover,'Report timeout'))
            print('Missing frame report',pose,cover)
            subprocess.run(sim+['io',device,'screenshot',str(dest/(pose+'.png'))],timeout=12)
            if len(errors)>=2 and not reports:
                break
            continue
        data=json.loads(path.read_text())
        name='before-'+path.name if reference else path.name
        (dest/name).write_bytes(path.read_bytes())
        entry='Reference73.html' if reference else 'index.html'
        if data.get('entryPoint')!=entry:errors.append((pose,cover,arm,'Wrong entry page'))
        repeated=data.get('repeat',{})
        for record in [data, repeated]:
            if record.get('entryPoint')!=entry:
                errors.append((pose,cover,arm,'Unexpected sample page',record.get('phase')))
            if record.get('nativeMode','').startswith('metal'):
                trace=record.get('metal',{})
                if trace.get('liftPath') != 'signal' or trace.get('returnMode') != ('hybrid78' if reference else 'hybrid79'):
                    errors.append((pose, cover, arm, 'Unexpected restore path'))
                expected_gate='drawable'
                if trace.get('frameGate')!=expected_gate:
                    errors.append((pose,cover,arm,'Unexpected queue mode'))
                if trace.get('completed',{}).get('frames',0)<4 or trace.get('errors'):
                    errors.append((pose,cover,arm,'Incomplete paired Metal pass'))
            print('FRAMES',json.dumps({k:v for k,v in record.items() if k not in ['intervalsMs','metal','repeat']},sort_keys=True))
            print('METAL',json.dumps({k:({a:b for a,b in v.items() if a!='intervalsMs'} if isinstance(v,dict) else v) for k,v in record.get('metal',{}).items() if not isinstance(v,list)}))
        if not repeated.get('ok') or (repeated.get('pose'),repeated.get('cover'))!=(pose,cover):
            errors.append((pose,cover,'Repeat failed',repeated.get('error')))
        if not data.get('ok') or (data['pose'],data['cover'])!=(pose,cover):
            errors.append((pose,cover,data.get('error')))
        elif cover=='hole' and len(data.get('checks',[]))!=13:
            errors.append((pose,cover,'Interaction checks not run'))
        else:
            group.append(data)
    if len(errors)>=2 and not reports:
        break
with open(os.environ['GITHUB_STEP_SUMMARY'],'a') as summary:
    print('## Paired renderer check',file=summary)
    print('Same iPhone, alternating reference and current builds. One row per launch. Completions/s are Metal command completions, not display refreshes. Drops count CPU gate refusals only.',file=summary)
    print('| Layout | Cover | Build | Cold completions/s | Repeat completions/s | Gate drops | No drawable | Undo to 2nd web callback (ms) |',file=summary)
    print('|---|---|---|---:|---:|---:|---:|---:|',file=summary)
    for row in reference_reports+reports:
        again=row.get('repeat',{})
        passes=[r.get('metal',{}) for r in (row,again)]
        columns=[row['pose'],row['cover'],'reference' if any(row is v for v in reference_reports) else 'candidate']
        columns.extend(round(m.get('completed',{}).get('fps',0),1) for m in passes)
        columns.extend(sum(m.get(k,0) for m in passes) for k in ['callbackGateDrops','drawableMisses'])
        columns.append(again.get('interrupt',{}).get('twoFramesMs','–'))
        print('| '+' | '.join(map(str,columns))+' |',file=summary)
    print(file=summary)
    print('## WKWebView deletion timing\n\n'+(dest/'device.txt').read_text(),file=summary)
    print('Callback cadence during the live particle stage, not physical display presentation. Handoff is measured from the confirm click to interactive Undo.\n',file=summary)
    print('| Layout | Cover | Engine | FPS | P95 ms | Max ms | >25 ms | Undo ms | Next ms |\n|---|---|---|---:|---:|---:|---:|---:|---:|---:|',file=summary)
    for r in reports:
        print('| {pose} | {cover} | {engine} | {fps} | {p95Ms} | {maxMs} | {slowFrames} | {handoffMs} | {nextMs} |'.format(**r),file=summary)
    print('\n### Post-restore interactions',file=summary)
    for row in reports:
        if row.get('checks'):
            print('-',row['pose'],len(row['checks']),'checks:',', '.join(row['checks']),file=summary)
for row in reference_reports:
    again=row.get('repeat',{})
    test=again.get('interrupt',{})
    if not all(test.get(k) for k in ('ok','hit','inTail','secondReady')) or (row['cover']=='hole' and not again.get('keyUndo')):
        errors.append((row['pose'],row['cover'],'reference checks incomplete'))
    for sample in (row,again):
        if sample.get('metal',{}).get('errors',0):
            errors.append((row['pose'],row['cover'],'reference Metal failure'))
if errors or len(reports)!=2*len(poses) or len(reference_reports)!=len(reports):
    raise SystemExit(str(errors))
def intervals(row):
    stamps = sorted(row.get('intervalsMs', []))
    if len(stamps)<2:
        return 'n/a'
    return f"{row['fps']:.1f} / {stamps[int(.95*(len(stamps)-1))]:.1f}"
with open(os.environ['GITHUB_STEP_SUMMARY'],'a') as summary:
    print('\n## Native render path and restore\n',file=summary)
    print('FPS / P95 interval in milliseconds. Presentation uses drawable.presentedTime if available. Completed uses command buffer callbacks only. Restore measures synchronous work through the first restored ledger state. Results are from a virtual device.\n', file=summary)
    print('| Layout | Cover | Renderer | Samples | Presented | Completed | Simulator CPU commits | Restore ms |\n|---|---|---|---:|---:|---:|---:|---:|',file=summary)
    for row in reports + [r['repeat'] for r in reports if 'repeat' in r]:
        metal = row.get('metal',{})
        print('|',row['pose'],row.get('phase',''),'|',row['cover'],'|',row.get('nativeMode'),'|',row.get('samples'),'|',intervals(metal.get('presented',{})),'|',intervals(metal.get('completed',{})),'|',intervals(metal.get('simulatorCommits',{})),'|',row.get('restoreMs'),'|', file=summary)
        mode=row.get('nativeMode','')
        metric='simulatorCommits' if mode.startswith('sim-cpu') else 'completed'
        if not mode.startswith(('metal','sim-cpu')) or metal.get('errors') or metal.get(metric,{}).get('frames',0)<4:
            errors.append((row['pose'],row['cover'],'Native renderer did not complete the draw'))
    print('\n### Repeat in the same process after Undo\n', file=summary)
    print('| Layout | Cover | Cold WK callbacks/s | Repeat WK callbacks/s | Cold max ms | Repeat max ms | Cold next ms | Repeat next ms |\n|---|---|---:|---:|---:|---:|---:|---:|',file=summary)
    for row in reports:
        again=row.get('repeat', {})
        print('|',row['pose'],'|',row['cover'],'|',row['fps'],'|',again.get('fps'),'|',row['maxMs'],'|',again.get('maxMs'),'|',row['nextMs'],'|',again.get('nextMs'),'|',file=summary)
    # A command completion must include the card as well as the particles.
    # A busy snapshot may still select the CA fallback on individual taps.
    print("\n### Card composition and first-frame-inclusive timing\n", file=summary)
    print("| Layout | Cover | Cycle | Face | Fused draws | First Metal ms | First WK callback ms | WK / full window | Next delay ms | Post-next gap ms |", file=summary)
    print("|---|---|---|---|---:|---:|---:|---:|---:|---:|", file=summary)
    for root in reports:
        for row in (root, root.get('repeat',{})):
            m = row.get("metal",{})
            fields = [row.get("pose"), row.get("cover"), row.get("phase"), m.get("cardPreparation"),
                      m.get("fusedFrames"), round(m.get("firstMetalMs",0),1), row.get("firstCallbackMs"),
                      row.get("windowFps"), row.get("nextDelayMs"), row.get("nextGapMs")]
            print("| " + " | ".join(map(str,fields)) + " |",file=summary)
            if m.get('fusedCard') and not m.get('fusedFrames'):
                errors.append((row.get('pose'),row.get('cover'),"Card pass did not complete"))


    print("\n### Undo during live afterglow (ms)\n", file=summary)
    print("Times start at the actual Undo click. The first and second WebKit callbacks measure delivery, not presentation. Native cleanup uses a separate clock and can overlap them. A dash indicates no sample.\n", file=summary)
    print("| Layout | Cover | Click | Wait after click | First | Second | Ready on first | Native stop | Reused plate |",file=summary)
    print("|---|---|---:|---:|---:|---:|---|---:|---|",file=summary)
    for row in reports:
        again=row.get("repeat",{})
        if row["cover"]=="hole" and not again.get("keyUndo"):
            errors.append((row["pose"],"Keyboard Undo did not complete",again.get("error")))
        test=again.get("interrupt",{})
        native=again.get("interruptMetal",{})
        end=native.get("nativeStopMs",-1)
        cols=[row["pose"],row["cover"],test.get("syncMs"),test.get("afterClickMs"),
              test.get("firstFrameMs"),test.get("twoFramesMs"),test.get("firstReady"),
              round(end,3) if end>=0 else None,test.get("reusedArt")]
        print("| " + " | ".join(str(v) if v is not None else "-" for v in cols) + " |",file=summary)
        if not all(test.get(k) for k in ("ok","hit","inTail","secondReady")) or native.get("errors",0):
            errors.append((row["pose"],row["cover"],"Interrupt did not restore live controls",test))

    for layout in poses:
        group = [r for r in reports if r["pose"] == layout]
        reasons = [r["metal"].get("cardPreparation", "unavailable") for r in group]
        print("-", layout, "card preparation:", ", ".join(reasons), file=summary)
        if not any(r["metal"].get("coreAnimationCard") or r["metal"].get("fusedFrames") for r in group):
            errors.append((layout, "Native card never attached", reasons))
if errors:
    raise SystemExit(str(errors))

with open(os.environ['GITHUB_STEP_SUMMARY'],'a') as summary:
    print('\n### Same simulator comparison · reference → candidate (ms)\n',file=summary)
    print('First callback after the new card, then interval to the next callback. Undo is measured up to the second WebKit callback.\n',file=summary)
    print('|Layout|Cover|Next delay (cold, repeat)|Next gap (cold, repeat)|Undo during tail|',file=summary)
    print('|---|---|---|---|---|',file=summary)
    ref={(x['pose'],x['cover']):x for x in reference_reports}
    for row in reports:
        key=(row['pose'],row['cover'])
        old=ref[key]
        def pair(k):
            return ' → '.join(str(v[k])+', '+str(v['repeat'][k]) for v in (old,row))
        undo=' → '.join(str(v['repeat']['interrupt']['twoFramesMs']) for v in (old,row))
        print('|','|'.join([*key,pair('nextDelayMs'),pair('nextGapMs'),undo]),'|',file=summary)
