# Contraintes de relecture — article ARMOR–ASOS

État au **2026-09-17**. Ce fichier est fait pour être ouvert sur l'autre PC, à côté du
`.tex`, pendant la relecture. Il ne contient que des **règles** et le **protocole** ;
l'état d'avancement et les corrections à appliquer vivent dans l'artefact
(https://claude.ai/artifact/84VmBeb5agszoVD2KTif7m), la chronologie dans
[REPRENDRE.md](REPRENDRE.md).

---

## 0. Le protocole

1. La passe en cours va du **titre à §6.3.2 « False-positive Analysis » incluse**, et
   s'arrête là. Rien au-delà n'est modifié, même si un défaut y est visible : il est
   noté, pas corrigé. Ce qui a déjà été trouvé au-delà est gelé dans l'artefact.
2. On avance **une sous-section à la fois**, dans l'ordre du manuscrit. À chaque
   sous-section : les défauts, le LaTeX de remplacement, puis **validation explicite**
   avant de passer à la suivante.
3. Une sous-section est close quand elle est *lisible seule* : tout ce qu'elle affirme
   est soit mesuré et cité chez elle, soit déjà défini plus haut.
4. Après chaque tour de corrections : **deux compilations**, puis les contrôles du §3.

---

## 1. Les règles de rédaction

### R1 — Aucun renvoi vers une section postérieure
Dans une sous-section donnée, on ne renvoie pas à une section ou sous-section située
**plus loin** dans le document. Les renvois arrière sont libres.

**Seules exceptions** : l'abstract, et §1.2 (contributions et feuille de route), dont
c'est précisément le rôle d'annoncer la suite.

Au lieu d'un renvoi en avant : écrire « further below », ou **énoncer le fait sans
renvoi** — s'il a besoin d'un renvoi pour être compris, il est au mauvais endroit.

### R2 — Aucun renvoi vers une table, une figure ou une équation postérieure
Même règle, appliquée aux flottants : une table ne se cite que **depuis sa propre
sous-section ou une postérieure**. Citer une table quelques lignes avant son flottant,
*dans la même sous-section*, est normal — c'est le premier renvoi qui attire le
flottant.

Corollaire pratique : **le flottant vit dans la sous-section qui le cite en premier**.
Si §6.2.1 cite la Table 5 et §6.2.2 aussi, la Table 5 se déclare dans §6.2.1.

### R3 — Tout flottant est cité
Aucune figure, table ou équation ne doit apparaître sans qu'une phrase la désigne.
Contrôle : pour chaque `\label` de flottant, au moins un `\ref`.

### R4 — Un chiffre, un domicile
Une valeur mesurée est publiée dans **une seule** sous-section. Les autres y renvoient
en arrière (R1 l'autorise) ou s'en passent. Une valeur reproduite à deux endroits
finit par diverger : c'est ce qui a produit le « 5,4 millions » périmé et le pic du
fond légitime en double.

Quand un chiffre doit vraiment reparaître plus loin, la sous-section postérieure dit
qu'elle le reprend (« already reported in Table 6 ») — jamais l'inverse.

### R5 — Définir au premier usage
Un terme technique se définit là où il apparaît pour la première fois, et se rappelle
en une incise là où il travaille. Déjà appliqué à « synthesised bound » (défini en
§6.2, rappelé en §6.3.1) et à l'occupation de fenêtre (§6.3.2).

### R6 — Jamais « 100 % », jamais « aucun faux positif » : dire la portée, et la marge

Un zéro observé ne se publie jamais nu. Trois cas, à ne pas confondre.

**(a) Une proportion sur des essais étiquetés** — évasions par injection, blocages à tort par
transaction bénigne. 0 sur *N* donne un taux vrai inférieur à *3/N* à 95 % (règle de trois).
La borne dépend de la taille du lot : **si le lot change, la borne change** (2 750 injections
→ 0,11 % ; 2 250 → 0,13 %). Le *N* annoncé est le nombre d'essais **réellement distincts** :
rejouer la même injection dans six campagnes ne donne pas six essais indépendants, sauf si
quelque chose varie d'une campagne à l'autre — et alors on dit quoi.

**(b) Un taux dans le temps** — alertes par heure sous trafic légitime. 0 événement en *T*
donne λ < 3/*T* à 95 %, mais **seulement** si les événements sont indépendants et la charge
stationnaire. Un firmware déterministe qui rejoue un motif synthétique ne remplit pas cette
condition. Dans ce cas : publier la durée, le nombre d'évaluations et le zéro observé ; si une
borne est donnée quand même, elle est annoncée **comme un ordre de grandeur** et l'hypothèse
est écrite à côté.

**(c) Une marge mesurée** — pic d'occupation contre borne, score atteint contre seuil. C'est le
cas le plus fort, et il n'est pas statistique : il dit **pourquoi** le zéro n'est pas un coup de
chance. Quand la marge est mesurable, elle se publie, et elle prime sur (a) et (b). Exemple déjà
en place : le fond légitime culmine à quatre requêtes par fenêtre pour une borne de huit.

**Dans tous les cas**, un zéro porte sa portée : quelle charge, quelles bornes, combien de slots,
combien de temps. « Aucun faux positif » sans ces quatre éléments est une phrase interdite.

### R7 — La convention des intervalles
Convention annoncée en §6.2.2 et donc **opposable partout dans la section 6** : une
valeur citée **sans** intervalle de confiance était *identique dans toutes les
campagnes de son lot*. Une valeur qui varie d'une campagne à l'autre porte son
intervalle, sans exception — y compris dans les tables.

### R8 — Traçabilité de chaque chiffre
Toute valeur publiée nomme, au moins dans le dossier de révision :
le **bitstream** (tout doit venir du v18), le **lot** (combien de campagnes, quel
groupe), et la **configuration** (bornes de synthèse ou écrites au runtime, générateur
de fond actif ou non, `-O0`/`-O2` pour tout chiffre logiciel).

Deux mesures ne se comparent que si ces trois-là concordent.

### R9 — Une unité par colonne
Dans une table, une colonne ne mélange pas les comptages et les pourcentages, ni les
verdicts d'un moniteur et les verdicts de tous. Si une ligne change de définition,
elle change de colonne ou elle porte sa note.

---

## 2. Les pièges déjà payés

- **Une légende recopiée vers le bas** au lieu d'être substituée a contaminé quatre
  tables ; celle qui a résisté à la correction était **en double**, et le remplacement
  s'arrêtait à la première occurrence.
- **Corriger un renvoi en dur vers `\ref` crée un `??`** si l'étiquette n'a jamais été
  posée. D'où la double compilation.
- **Insérer une table décale toute la série** : un renvoi en dur (« Table 7 ») devient
  faux sans qu'aucun `??` n'apparaisse. C'est invisible à la compilation — d'où R2 et
  le contrôle 3.
- **`OPT_LEVEL = 0` par défaut** (`bao-baremetal-guest/Makefile`) : tout chiffre
  logiciel mesuré sans `OPT_LEVEL=2` est ~5× trop grand. Contrôle : la ligne `# CALIB`
  doit annoncer une lecture de `cycle` à **2 cycles** (26 à −O0).
- **Le pic d'occupation de fenêtre est écrêté par le seuil** auquel il est comparé (le
  verdict remet le compteur à zéro) : la vraie occupation exige `ARMOR_ENFORCE=0`.
- **Le champ FP du résumé ne voit pas le générateur de fond**, qui n'est pas un
  scénario noté. Les faux positifs sur le fond se lisent sur le compteur du wrapper LHA.
- **Deux familles de compteurs cohabitent** : le compteur de verdicts du wrapper
  (`ARMORCNT ... storm=/outs=`) et la classification par injection
  (`STATUS_final ... STORM= OUTS= ERR=`). Ils diffèrent de quelques unités. **Publier
  la classification par injection** — c'est elle qui répond à « combien d'injections
  ont été contenues ».
- **65 685 cycles n'est pas une latence de détection** : c'est le timeout du maître.

---

## 3. Les contrôles mécaniques

À rejouer après chaque tour, dans le répertoire du `.tex` :

```sh
# 1. aucun renvoi cassé (après DEUX compilations)
grep -n '??' *.log *.aux | head

# 2. aucun renvoi en dur : tout passe par une etiquette
grep -nE 'Table~?[0-9]|Figure~?[0-9]|Section~?[0-9]|Equation~?[0-9]' *.tex

# 3. tout flottant est cite au moins une fois
for l in $(grep -ho '\\label{[^}]*}' *.tex | sed 's/\\label{//;s/}//'); do
    n=$(grep -c "\\\\ref{$l}" *.tex); [ "$n" = 0 ] && echo "JAMAIS CITE : $l"
done

# 4. aucun passage duplique mot pour mot (phrases de plus de 60 caracteres)
# 5. aucune legende de plus de deux lignes
# 6. aucun « 100 % » ni « no false negatives » la ou une borne est voulue
grep -niE '100 ?%|no false negative|perfect detection' *.tex
```

Et deux contrôles qui ne se grepent pas, mais qui ont chacun trouvé une erreur :

7. **Les chiffres de l'abstract se recalculent depuis les tables** — un par un.
8. **Aucun chiffre de la section 6 ne vient d'un autre bitstream que le v18.**

---

## 4. Où sont les pièces

| Pièce | Chemin |
|---|---|
| Manuscrit compilé | `/media/sf_Partage/Papier_JSA_JC.pdf` |
| Sources LaTeX | sur l'autre PC, à côté du PDF |
| Dossier de révision | https://claude.ai/artifact/84VmBeb5agszoVD2KTif7m |
| Chronologie, reprise | `doc/REPRENDRE.md` |
| Campagnes du 15/09 | `results/mesures_2026-09-15_v18.csv` + `results/bench_2026-09-15_*.log` |
| Réaction ASOS (16/09) | `results/bench_2026-09-16_120430.log` |
| RTL des bornes | `armor/SRC/wrapper.sv` (profil `BENCH_PROFILE`) |

Le manuscrit est en **rouge** (`\add{}`) là où il a été ajouté depuis la version
soumise ; garder cette discipline tant que la révision n'est pas close.
