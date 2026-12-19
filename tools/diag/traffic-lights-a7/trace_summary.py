"""Perfetto summary of a benchmark trace: python -I trace_summary.py <trace.pftrace> <pylib_dir>
Per-thread CPU time, main-thread (app) scheduler states, CPU frequency, big/little residency, thermal."""
import sys,json
sys.path.insert(0,sys.argv[2])
from perfetto.trace_processor import TraceProcessor
tp=TraceProcessor(trace=sys.argv[1])
def q(sql): return list(tp.query(sql))
print('trace span ms',q("select (end_ts-start_ts)/1e6 as ms from trace_bounds")[0].ms)
proc=q("select upid,pid,name from process where name='cz.vlacky.hra.benchmark'")
print('app processes',[(p.pid,p.name) for p in proc])
upid=proc[0].upid
print('--- app thread CPU time (ms) and runnable-wait (ms)')
for r in q(f"""select t.tid,t.name, sum(case when s.state='Running' then s.dur else 0 end)/1e6 run, sum(case when s.state in ('R','R+') then s.dur else 0 end)/1e6 runnable, sum(case when s.state in ('D','DK') then s.dur else 0 end)/1e6 uninterr
 from thread t join thread_state s using(utid) where t.upid={upid} group by t.utid order by run desc limit 12"""):
    print(f"{r.tid:6} {str(r.name):22} run {r.run:8.0f} runnable {r.runnable:7.0f} D {r.uninterr:6.0f}")
print('--- game thread (GLThread) CPU placement (ms by cpu) and frequency while running')
mt=q(f"select utid from thread where upid={upid} and name like 'GLThread%'")[0].utid
for r in q(f"select cpu, sum(dur)/1e6 ms from sched where utid={mt} group by cpu order by cpu"): print(' cpu',r.cpu,round(r.ms))
print('--- cpu frequency (avg MHz, time-weighted) per cpu')
for r in q("""select c.name,t.cpu, sum(v.value*(lead(v.ts,1,(select end_ts from trace_bounds)) over (partition by v.track_id order by v.ts)-v.ts))/1e6/ (select (end_ts-start_ts)/1e9 from trace_bounds) /1e3 as mhz from counter v join cpu_counter_track t on v.track_id=t.id join counter_track c on c.id=t.id where c.name like '%freq%' group by t.cpu""") if False else []: pass
rows=q("select t.cpu as cpu, v.ts as ts, v.value as val from counter v join cpu_counter_track t on v.track_id=t.id where t.name='cpufreq' order by t.cpu, v.ts") if False else []
try:
    rows=q("select t.name as n, t.cpu as cpu, v.ts as ts, v.value as val from counter v join cpu_counter_track t on v.track_id=t.id order by t.cpu, v.ts")
    end=q("select end_ts as e from trace_bounds")[0].e
    from collections import defaultdict
    acc=defaultdict(lambda:[0.0,0.0,1e18,0]); last={}
    for r in rows:
        k=(r.n,r.cpu)
        if k in last:
            ts,val=last[k]; dt=r.ts-ts; a=acc[k]; a[0]+=val*dt; a[1]+=dt; a[2]=min(a[2],val); a[3]=max(a[3],val)
        last[k]=(r.ts,r.val)
    for k,a in sorted(acc.items(),key=lambda x:(x[0][1],x[0][0])):
        if a[1]>0: print(f" {k[0]} cpu{k[1]} avg {a[0]/a[1]/1e3 if a[0]/a[1]>1e5 else a[0]/a[1]:.0f} (min {a[2]:.0f} max {a[3]:.0f})")
except Exception as e: print('freq query failed',e)
print('--- thermal / other counters present')
for r in q("select distinct name from counter_track limit 40"): print(' ',r.name)
print('--- atrace/slice names (top 15 by total ms) in app')
for r in q(f"select s.name, count(*) n, sum(s.dur)/1e6 ms, max(s.dur)/1e6 mx from slice s join thread_track tt on s.track_id=tt.id join thread t using(utid) where t.upid={upid} group by s.name order by ms desc limit 15"): print(f"  {r.name[:50]:50} n={r.n} total {r.ms:.0f} max {r.mx:.1f}")

rows=q(f"""select s.cpu as cpu, s.ts as ts, s.dur as dur from sched s where s.utid={mt}""")
fr={}
for r in q("select t.cpu as cpu, v.ts as ts, v.value as val from counter v join cpu_counter_track t on v.track_id=t.id where t.name='cpufreq' order by t.cpu, v.ts"):
    fr.setdefault(r.cpu,[]).append((r.ts,r.val))
import bisect
tot=0;w=0;by={}
for r in rows:
    l=fr.get(r.cpu)
    if not l: continue
    i=bisect.bisect_right([x[0] for x in l],r.ts)-1
    if i<0: continue
    v=l[i][1]; tot+=v*r.dur; w+=r.dur; by.setdefault(round(v/1e3),0); by[round(v/1e3)]+=r.dur
print('time-weighted freq of cores while game thread runs (MHz):',round(tot/w/1e3) if w else None, {k:round(v/1e6) for k,v in sorted(by.items())})
