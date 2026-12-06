#!/usr/bin/env python3
# Tableau graine par graine restr/ban du MHA, TEM/DUAL par tour (A, B, 05 = 05/12).
#   tools/wp5_ana.py results/mesures_2026-12-06_wp5dual_A.csv ..._B.csv results/mesures_2026-12-05_wp5dual.csv
import csv,sys,glob,collections
R=collections.defaultdict(dict)   # (seed) -> {cond_tour: row}
for f in sys.argv[1:]:
    tour=f.split('wp5dual')[1].strip('_.csv') or '05'
    for r in csv.DictReader(open(f)):
        if r['type'] not in('sain','malveillant'): print('ECHEC',f,r); continue
        R[int(r['graine'])][r['cond']+tour]=r
cols=['TEMA','TEMB','DUALA','DUALB','TEM05','DUAL05']
def g(r,k): return r[k] if r else ''
print('graine t0 | restr '+' '.join(cols)+' | ban '+' '.join(cols))
st=collections.Counter()
for s in sorted(R):
    d=R[s]; t0=next(iter(d.values()))['t0']
    re=[g(d.get(c),'restr') for c in cols]; ba=[g(d.get(c),'ban') for c in cols]
    print(s,t0,'|',' '.join(f'{x:>4}' for x in re),'|',' '.join(f'{x:>4}' for x in ba))
    tem=set(x for c,x in zip(cols,ba) if c.startswith('TEM') and x); du=set(x for c,x in zip(cols,ba) if c.startswith('DUAL') and x)
    temr=set(x for c,x in zip(cols,re) if c.startswith('TEM') and x); dur=set(x for c,x in zip(cols,re) if c.startswith('DUAL') and x)
    st['restr_tem_stable' if len(temr)==1 else 'restr_tem_varie']+=1
    st['restr_tem=dual' if temr==dur else 'restr_differe']+=1
    st['ban_tem_stable' if len(tem)==1 else 'ban_tem_varie']+=1
    st['ban_dual_stable' if len(du)==1 else 'ban_dual_varie']+=1
    st['ban_tem=dual' if tem==du else 'ban_differe']+=1
    for c in cols:
        r=d.get(c)
        if r and c.startswith('DUAL'): st['lha_restr1='+r['restr1']+'_ban1='+r['ban1']]+=1; st['eval1max']=max(st['eval1max'],int(r['eval1_max'] or 0)); st['eval2max']=max(st['eval2max'],int(r['eval2_max'] or 0))
        if r and r['type']=='sain': st[c[:3]+'_sain_resserres='+r['resserres']]+=1
for k,v in sorted(st.items()): print(k,v)
