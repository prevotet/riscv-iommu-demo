#!/usr/bin/env python3
# Recalcule le score de chaque slot (TRAJ) depuis ses seules alertes collantes :
#   score(t) = score(t-1)*230>>8 + somme des poids ; à lancer depuis la racine du dépôt.
#   tools/wp5_score_check.py results/mesures_*_wp5dual*.csv
import sys,csv
W={4:40,6:30,3:25,5:20,7:15}
tot=bad=nl=0
for f in sys.argv[1:]:
    for r in csv.DictReader(open(f)):
        if r['type'] not in('sain','malveillant'): continue
        nl+=1; prev={'1':0,'2':0}
        for line in open('results/'+r['journal'],errors='replace'):
            if not line.startswith('# TRAJ,') or not line.split(',')[1].isdigit(): continue
            p=line.strip().split(',')
            for s,ci,si in (('2',5,6),('1',13,14)):
                st=int(p[ci],16); exp=(prev[s]*230>>8)+sum(w for b,w in W.items() if st>>b&1)
                tot+=1
                if exp!=int(p[si]): bad+=1; print('ECART',r['journal'],p[1],s,exp,p[si]) if bad<10 else None
                prev[s]=int(p[si])
print(f'{nl} campagnes, {tot} évaluations (pas x slot), {bad} écarts')
