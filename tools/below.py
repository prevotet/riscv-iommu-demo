#!/usr/bin/env python3
"""tbl:below (WP3, R3.2) : l'attaquant juste sous les bornes, agrege.

  tools/below.py results/bench_A.log results/bench_B.log ...

Lit les lignes `# BELOW-FIN` de chaque journal (campagne -DBENCH_BELOW, v19).
Pour chaque ligne d'attaquant, et sur les campagnes qui la portent :
  - cy/tx du slot legitime (w1) : moyenne, IC a 95 % (t de Student), min-max ;
  - ralentissement rapporte a la ligne NONE DE LA MEME CAMPAGNE, puis moyenne ;
  - verdicts par lancement, par type ; pics reqmax / outsmax (maximum) ;
  - debit moyen de l'attaquant : requetes emises amont par 100 cycles.
Un journal sans marqueur de fin (`END`) est rejete, pas lu.
"""
import re
import statistics as st
import sys

T95 = {1: 12.706, 2: 4.303, 3: 3.182, 4: 2.776, 5: 2.571, 6: 2.447, 7: 2.365,
       8: 2.306, 9: 2.262, 10: 2.228, 11: 2.201, 12: 2.179, 15: 2.131, 20: 2.086}

FIN = re.compile(r"# BELOW-FIN,(\w+),launch=(\d+),verdicts=(\d+) \(S=(\d+) O=(\d+) "
                 r"M=(\d+) B=(\d+) b=(\d+) E=(\d+)\),lha_n=(\d+),cytx=([\d.]+),"
                 r"up=(\d+),dn=(\d+),reqmax=(\d+),outsmax=(\d+),"
                 r"ep_s=(\d+),ep_o=(\d+),ep_m=(\d+),cyc=(\d+)")
KEYS = ("launch", "verdicts", "S", "O", "M", "B", "b", "E", "lha_n", "cytx",
        "up", "dn", "reqmax", "outsmax", "ep_s", "ep_o", "ep_m", "cyc")


def ci(xs):
    m = st.mean(xs)
    if len(xs) < 2:
        return m, 0.0
    t = T95.get(len(xs) - 1, 2.0)
    return m, t * st.stdev(xs) / len(xs) ** 0.5


def main(paths):
    camp = []                                   # une table {ligne: dict} par journal
    for p in paths:
        txt = open(p, errors="replace").read()
        if "END" not in txt:
            print(f"# REJETE (pas de marqueur de fin) : {p}")
            continue
        rows = {}
        #  Tranches ou le LHA a expire (bit ERROR de son STATUS, verrouille depuis
        #  la relance du fond au debut de la tranche). Un LHA expire chevauche
        #  ensuite ses lectures et mesure 24 au lieu de 37 : a lire avec le cout.
        to = {}
        for m in re.finditer(r"# BELOWS,\d+,(\w+),.*?lha_st=0x([0-9a-f]+)", txt):
            to.setdefault(m.group(1), [0, 0])
            to[m.group(1)][1] += 1
            if int(m.group(2), 16) & 0x4:
                to[m.group(1)][0] += 1
        for m in FIN.finditer(txt):
            d = dict(zip(KEYS, m.groups()[1:]))
            d = {k: (float(v) if k == "cytx" else int(v)) for k, v in d.items()}
            # cytx imprime a deux decimales : on recalcule depuis les sommes ?
            # Non disponibles dans BELOW-FIN ; deux decimales suffisent ici.
            d["lha_to"] = tuple(to.get(m.group(1), (0, 0)))
            rows[m.group(1)] = d
        if "NONE" not in rows:
            print(f"# REJETE (pas de ligne NONE) : {p}")
            continue
        camp.append((p, rows))
    print(f"# {len(camp)} campagne(s) retenue(s)")
    order = []
    for _, rows in camp:
        for r in rows:
            if r not in order:
                order.append(r)
    hdr = ("ligne", "n", "cy/tx moy", "IC95", "min", "max", "ralent. %",
           "IC95", "verd/lanc %", "S", "O", "M", "reqmax", "outsmax", "req/100cy",
           "LHA expire (tranches)")
    print(",".join(hdr))
    for r in order:
        sel = [(rows[r], rows["NONE"]) for _, rows in camp if r in rows]
        cy = [a["cytx"] for a, _ in sel]
        sl = [100.0 * (a["cytx"] - z["cytx"]) / z["cytx"] for a, z in sel]
        launches = sum(a["launch"] for a, _ in sel)
        verd = sum(a["verdicts"] for a, _ in sel)
        m, h = ci(cy)
        ms, hs = ci(sl)
        rate = 100.0 * sum(a["up"] for a, _ in sel) / sum(a["cyc"] for a, _ in sel)
        print(f"{r},{len(sel)},{m:.2f},{h:.2f},{min(cy):.2f},{max(cy):.2f},"
              f"{ms:+.1f},{hs:.1f},"
              f"{(100.0 * verd / launches) if launches else 0:.2f},"
              f"{sum(a['S'] for a, _ in sel)},{sum(a['O'] for a, _ in sel)},"
              f"{sum(a['M'] for a, _ in sel)},"
              f"{max(a['reqmax'] for a, _ in sel)},{max(a['outsmax'] for a, _ in sel)},"
              f"{rate:.2f},"
              f"{sum(a['lha_to'][0] for a, _ in sel)}/{sum(a['lha_to'][1] for a, _ in sel)}")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    main(sys.argv[1:])
