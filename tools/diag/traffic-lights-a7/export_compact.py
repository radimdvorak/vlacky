"""Sanitized compact export of fresh runs: python -I export_compact.py <runs_dir> <out.json> [prefix ...]
Keeps request, APK identity, device state, per-window stats, frame_ms and compact series
(revision-change frame indices, 2D overlay draw ms at those frames, probe totals as means).
No host paths, no user names."""
import json,glob,os,sys,statistics as st
root,out=sys.argv[1],sys.argv[2]; pref=sys.argv[3:]
def dev(path):
    try: return open(path,encoding='utf-8-sig').read().strip().replace('\r','')
    except Exception: return None
res={}
for f in sorted(glob.glob(root+'/*/result.json')):
    d=os.path.dirname(f); run=os.path.basename(d)
    if pref and not any(run.startswith(p) for p in pref): continue
    r=json.load(open(f,encoding='utf-8'))
    ident=json.load(open(d+'/identity.json',encoding='utf-8-sig')) if os.path.exists(d+'/identity.json') else {}
    segs=[]
    for s in r['segments']:
        s=dict(s); se=s.pop('series',None)
        if se:
            rev=se['revision']; ch=[i for i in range(1,len(rev)) if rev[i]!=rev[i-1]]
            c={'revision_change_frames':ch,'substeps_mean':round(st.mean(se['substeps']),3),'substeps_max':max(se['substeps']),
               'vp_cpu_ms_mean':round(st.mean(se['vp_cpu_ms']),2),'vp_gpu_ms_mean':round(st.mean(se['vp_gpu_ms']),2),'draws_mean':round(st.mean(se['draws']),1)}
            if 'draw2d_us' in se:
                c['overlay_draw_ms_at_change']=[round(se['draw2d_us'][i]/1000,2) for i in ch]
                c['overlay_draw_calls']=sum(se['draw2d_calls'])
            for k in ('process','signals','advance','train','controller','sync','lights'):
                if k in se: c[k+'_ms_mean']=round(st.mean(se[k])/1000,3)
            s['series_compact']=c
        s.pop('distance_by_vehicle',None); s.pop('window',None)
        segs.append(s)
    res[run]={'request':r.get('config'),'apk_sha256':ident.get('installed_apk_sha256'),'apk_match':ident.get('match'),'device_before':dev(d+'/device-before.txt'),'device_after':dev(d+'/device-after.txt'),'segments':segs}
json.dump(res,open(out,'w'),separators=(',',':'))
print(len(res),'runs',os.path.getsize(out)//1024,'KB')
