"""Summaries for run-a7.ps1 results: python -I analyze2.py <runs_dir> [tag-prefix,...] [--slow]"""
import json,glob,os,sys,math,statistics as st,collections
root=sys.argv[1]; tags=sys.argv[2].split(',') if len(sys.argv)>2 and not sys.argv[2].startswith('--') else None
SLOW='--slow' in sys.argv
def q(v,p):
    v=sorted(v); return v[math.ceil(len(v)*p)-1]
def bins(f,w=5000.0):
    out=[];t=0;cur=[]
    for m in f:
        t+=m; cur.append(m)
        if t>=w: out.append(cur); cur=[]; t=0
    return out
def consec(f,th=40):
    best=0;run=0;n=0
    for m in f:
        if m>th: run+=1
        else:
            if run: n+=1
            best=max(best,run); run=0
    return best
def window(s,label):
    f=s['frame_ms']; n=len(f)
    b=[round(q(x,.95),1) for x in bins(f) if len(x)>20]
    print(f"{label:58} {s['view']:8}{'P' if s['probes'] else ('S' if 'series' in s else ' ')} n={n} mean {st.mean(f):5.1f} p50 {q(f,.5):5.1f} P95 {q(f,.95):5.1f} P99 {q(f,.99):5.1f} max {max(f):5.0f} >40 {100*sum(x>40 for x in f)/n:4.1f}% >50 {sum(x>50 for x in f)} maxrun>40 {consec(f)} veh {s['vehicles_moving']}/{s['vehicles']} dist {s['vehicle_distance']:.0f} sig {s.get('signal_changes',0)} ped {s.get('ped_changes',0)} walk {s.get('walker_distance',0):.0f} 5sP95 {b}")
    if 'series' in s:
        se=s['series']; 
        def m(k): return st.mean(se[k]) if k in se and se[k] else float('nan')
        sub=se['substeps']; 
        print(f"{'':58}   series: substeps/frame {st.mean(sub):.2f} (max {max(sub)}) proc {m('process_ms'):.1f} phys {m('physics_ms'):.1f} vp_cpu {m('vp_cpu_ms'):.1f} vp_gpu {m('vp_gpu_ms'):.1f} draws {m('draws'):.0f} obj {m('objects'):.0f}")
        if SLOW or True:
            thr=q(f,.95); idx=[i for i,x in enumerate(f) if x>=thr]
            hi=[i for i,x in enumerate(f) if x>45]
            def avg(k,ix): 
                v=[se[k][i] for i in ix if i<len(se[k])]; return st.mean(v) if v else float('nan')
            rev=se['revision']; chg=[i for i in range(1,len(rev)) if rev[i]!=rev[i-1]]
            near=sum(1 for i in hi if any(0<=i-c<=2 for c in chg))
            allf=list(range(n))
            print(f"{'':58}   slow>45 n={len(hi)} substeps {avg('substeps',hi):.2f} vs all {avg('substeps',allf):.2f} | vp_cpu {avg('vp_cpu_ms',hi):.1f} vs {avg('vp_cpu_ms',allf):.1f} | vp_gpu {avg('vp_gpu_ms',hi):.1f} vs {avg('vp_gpu_ms',allf):.1f} | proc {avg('process_ms',hi):.1f} vs {avg('process_ms',allf):.1f} | phys {avg('physics_ms',hi):.1f} vs {avg('physics_ms',allf):.1f} | with light-revision change within 0-2 frames: {near}/{len(hi)} (changes {len(chg)})")
            if 'traffic' in ''.join(se.keys()) or 'advance' in se:
                for k in ('process','signals','advance','train','controller','sync','lights'):
                    if k in se: print(f"{'':58}     {k}: all {avg(k,allf)/1000:.2f} ms slow {avg(k,hi)/1000:.2f} ms")
for f in sorted(glob.glob(root+'/*/result.json')):
    run=os.path.basename(os.path.dirname(f))
    if tags and not any(run.startswith(t) for t in tags): continue
    d=json.load(open(f,encoding='utf-8'))
    for s in d['segments']: window(s,run)
