"""Revision/slow-frame coincidence: python -I revision_offsets.py <runs_dir> [run-prefix...]
Frame i is 'changed' when series.revision differs from frame i-1. Reports P(change|slow),
P(slow|change) by offset, and the baseline P(change) over all frames."""
import json,glob,os,sys,statistics as st
root=sys.argv[1]; pref=sys.argv[2:]
for f in sorted(glob.glob(root+'/*/result.json')):
    run=os.path.basename(os.path.dirname(f))
    if pref and not any(run.startswith(p) for p in pref): continue
    for s in json.load(open(f,encoding='utf-8'))['segments']:
        se=s.get('series'); 
        if not se: continue
        t=s['frame_ms']; n=len(t); rev=se['revision']
        chg=[i for i in range(1,n) if rev[i]!=rev[i-1]]
        if not chg: print(f"{run} {s['view']}: no revision changes"); continue
        cs=set(chg); base=len(chg)/n
        slow=[i for i in range(n) if t[i]>45]
        out=[f"{run} {s['view']} n={n} changes={len(chg)} base P(change)/frame={base:.3f}",
             f"  slow>45={len(slow)}: P(change same frame)={sum(i in cs for i in slow)/max(1,len(slow)):.2f}, within -1..+1={sum(any(i+k in cs for k in (-1,0,1)) for i in slow)/max(1,len(slow)):.2f}"]
        for k in (-2,-1,0,1,2,3):
            fr=[t[c+k] for c in chg if 0<=c+k<n]
            out.append(f"  offset {k:+d}: mean {st.mean(fr):5.1f} ms, P(>45) {sum(x>45 for x in fr)/len(fr):.2f}, P(>40) {sum(x>40 for x in fr)/len(fr):.2f}")
        nc=[t[i] for i in range(n) if i not in cs and (i-1) not in cs]
        out.append(f"  frames not at/after a change: mean {st.mean(nc):.1f}, P(>45) {sum(x>45 for x in nc)/len(nc):.3f}")
        if 'draw2d_us' in se:
            d=se['draw2d_us']; calls=se['draw2d_calls']
            on=[d[c] for c in chg]; 
            out.append(f"  2D overlay draw: calls in {sum(calls)} frames, at change frame mean {st.mean(on)/1000:.2f} ms (offset+1 {st.mean(d[c+1] for c in chg if c+1<n)/1000:.2f}); all-frame mean {st.mean(d)/1000:.3f} ms")
        if 'lights' in se:
            out.append(f"  view.traffic_lights at change frame: {st.mean(se['lights'][c] for c in chg)/1000:.2f} ms vs others {st.mean(se['lights'][i] for i in range(n) if i not in cs)/1000:.3f}")
        print('\n'.join(out))
