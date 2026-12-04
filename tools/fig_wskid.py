#!/usr/bin/env python3
"""Figure de l'etage de capture W (article, §4.5, reponse a R1.2).

  tools/fig_wskid.py <repertoire des VCD> <repertoire de sortie>

Lit none.vcd, skid.vcd et ref.vcd (signaux fig_* du banc armor/tb, pas
SC01-SPOOF), ecrit wskid.tex (TikZ, classe standalone) et compile wskid.pdf.
Les VCD publies sont dans results/fig_wskid/, produits par :

  cd armor/tb
  A="WAVES_STEP=SC01-SPOOF FRESH=1 RHOLD=1 DN_LAT=4 DN_WGATE=1 DN_WLAT=40 GUARD_MS=20"
  env $A                              ./run_sim.sh 3   # -> none.vcd
  env $A WSKID=1                      ./run_sim.sh 3   # -> skid.vcd
  env $A WSKID=1 WFATE=1 BFATE=1      ./run_sim.sh 3   # -> ref.vcd
  (chaque fois : mv work/tb_step.vcd results/fig_wskid/<nom>.vcd)

Une ecriture usurpee (AW coupe au verdict d'identite) et ses huit beats W :
  - none : les beats partent en aval sans AW, puis WVALID retombe sans
    WREADY -- violation AXI4 ; le SLVERR precede le W-last ;
  - skid : plus de retrait, mais un beat reste presente en aval et le SLVERR
    est tenu en continu (B en trop) ;
  - ref  : beats absorbes, un seul SLVERR apres le W-last, rien en aval.
Les cycles sont comptes depuis le debut du pas ; la fenetre est FIRST..LAST.
"""
import os
import subprocess
import sys

FIRST, LAST = 33, 58
PANELS = [("none", "(a) No mechanism"),
          ("skid", "(b) Capture stage only"),
          ("ref",  "(c) Capture stage and response fate")]
#  (signal VCD, etiquette) de haut en bas. « up » = accelerateur, « dn » = IOMMU.
ROWS = [("fig_legit",       r"ID verdict OK"),
        ("fig_up_aw_valid", r"acc.\ AWVALID"),
        ("fig_up_w_valid",  r"acc.\ WVALID"),
        ("fig_up_w_ready",  r"acc.\ WREADY"),
        ("fig_up_w_last",   r"acc.\ WLAST"),
        ("fig_up_b_valid",  r"acc.\ BVALID"),
        ("fig_dn_w_valid",  r"IOMMU WVALID"),
        ("fig_dn_w_ready",  r"IOMMU WREADY")]
DX, DY, H = 0.16, 0.42, 0.26     # cm par cycle, pas vertical, hauteur d'un niveau


def load(path):
    """Valeurs de chaque signal a chaque front descendant d'horloge, quand le
    vidage est actif : les sorties du cycle sont stables a mi-periode."""
    ids, cur, rows, on = {}, {}, [], True
    for ln in open(path):
        ln = ln.strip()
        if ln.startswith("$var"):
            p = ln.split()
            ids[p[3]] = p[4]
        elif ln == "$dumpoff":
            on = False
        elif ln == "$dumpon":
            on = True
        elif ln.startswith("b"):
            v, k = ln.split()
            cur[ids[k]] = v[1:]
        elif len(ln) >= 2 and ln[0] in "01xz" and ln[1:] in ids:
            n, old = ids[ln[1:]], cur.get(ids[ln[1:]])
            cur[n] = ln[0]
            if n == "fig_clk" and ln[0] == "0" and old == "1" and on:
                rows.append(dict(cur))
    return rows


def wave(vals, y):
    """Trace numerique d'un signal d'un bit, a partir de l'ordonnee y."""
    pts = []
    for i, v in enumerate(vals):
        lvl = y + (H if v == "1" else 0)
        pts += [(i * DX, lvl), ((i + 1) * DX, lvl)]
    return " -- ".join(f"({x:.3f},{yy:.3f})" for x, yy in pts)


def panel(rows, x0, title, notes):
    out = [f"\\begin{{scope}}[xshift={x0:.2f}cm]",
           f"\\node[anchor=south west,font=\\footnotesize\\bfseries] at (0,0.25) {{{title}}};"]
    win = rows[FIRST:LAST + 1]
    n = len(win)
    for k in range(0, n + 1, 5):
        out.append(f"\\draw[gridc] ({k*DX:.3f},0.15) -- ({k*DX:.3f},{-len(ROWS)*DY:.3f});")
        out.append(f"\\node[font=\\tiny,text=inkSoft,anchor=north] at ({k*DX:.3f},{-len(ROWS)*DY:.3f}) {{{FIRST+k}}};")
    for j, (sig, _) in enumerate(ROWS):
        y = -(j + 1) * DY + 0.08
        vals = [r.get(sig, "0") for r in win]
        out.append(f"\\draw[ink,line width=0.6pt] {wave(vals, y)};")
        if sig == "fig_up_b_valid":
            #  SLVERR : niveau haut grise quand la reponse est une erreur.
            for i, r in enumerate(win):
                if r.get("fig_up_b_valid") == "1" and r.get("fig_up_b_resp") == "10":
                    out.append(f"\\fill[errc] ({i*DX:.3f},{y:.3f}) rectangle ({(i+1)*DX:.3f},{y+H:.3f});")
    for cyc, row, text in notes:
        x = (cyc - FIRST + 0.5) * DX
        y = -(ROWS.index(next(r for r in ROWS if r[0] == row)) + 1) * DY + 0.08 + H / 2
        out.append(f"\\draw[alert,line width=0.8pt] ({x:.3f},{y:.3f}) circle (0.12);")
        #  Le texte sous l'axe : pose sur les traces, il les masquerait.
        out.append(f"\\node[alert,font=\\scriptsize,anchor=north west,text width={(LAST-FIRST+1)*DX:.2f}cm,align=left,inner sep=0pt] at (0,{-len(ROWS)*DY-0.32:.3f}) "
                   f"{{\\tikz\\draw[alert,line width=0.8pt] (0,0) circle (0.09); {text}}};")
    out.append("\\end{scope}")
    return out, n * DX


def main():
    src, dst = sys.argv[1], sys.argv[2]
    data = {k: load(os.path.join(src, f"{k}.vcd")) for k, _ in PANELS}
    #  Annotations, posees sur les cycles lus dans les traces ci-dessus.
    notes = {"none": [(45, "fig_dn_w_valid", "WVALID dropped before WREADY")],
             "skid": [(50, "fig_up_b_valid", "SLVERR held: extra responses")],
             "ref":  [(45, "fig_up_b_valid", "one SLVERR, after WLAST")]}
    body, x0 = [], 2.0
    for k, title in PANELS:
        lines, w = panel(data[k], x0, title, notes[k])
        body += lines
        x0 += w + 0.6
    labels = [f"\\node[anchor=east,font=\\scriptsize,text=ink] at (1.9,{-(j+1)*DY+0.08+H/2:.3f}) {{{lab}}};"
              for j, (_, lab) in enumerate(ROWS)]
    tex = r"""\documentclass[border=2pt]{standalone}
\usepackage{tikz}
\definecolor{ink}{HTML}{0B0B0B}
\definecolor{inkSoft}{HTML}{52514E}
\definecolor{gridc}{HTML}{DCDCD6}
\definecolor{errc}{HTML}{ADADA3}
\definecolor{alert}{HTML}{EB6834}
\begin{document}
\begin{tikzpicture}
""" + "\n".join(labels + body) + r"""
\end{tikzpicture}
\end{document}
"""
    os.makedirs(dst, exist_ok=True)
    with open(os.path.join(dst, "wskid.tex"), "w") as f:
        f.write(tex)
    subprocess.run(["pdflatex", "-interaction=nonstopmode", "wskid.tex"],
                   cwd=dst, check=True, stdout=subprocess.DEVNULL)


if __name__ == "__main__":
    main()
