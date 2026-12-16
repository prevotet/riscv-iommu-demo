# Plan : tester sur carte la correction du moniteur d'en-vol (OUTS_FIX)

Rédigé le 2026-12-15, branche `outs-fix` (issue de `revision`, `e1eb6ce`). Ce document se
suffit à lui-même : il est écrit pour être repris sur le PC relié à la carte Genesys 2, par
une personne ou par une session Claude qui n'a pas le contexte de la conversation d'origine.

Dépôts concernés :
- **RTL, firmware, bancs** : `riscv-iommu-demo` (GitHub `prevotet/riscv-iommu-demo`), branche
  **`outs-fix`**.
- **Article et lettre de réponse** : `article_jsa` (GitLab INSA, `trust_gw/article_jsa`),
  branche `main`. Voir son `CLAUDE.md` et `etat_revision.md`.

## 0. Mode de travail (mis à jour le 2026-12-15 au soir)

- **Décision : l'article et la lettre de réponse ne parlent pas de cette faille**, la version
  soumise n'en parlait pas. Le test sur carte **ne modifie pas `article_jsa`** : ne toucher ni
  à `article_corrected.tex` ni à `answers.tex` à partir de ses résultats.
- Le test se fait **en parallèle** sur le PC de la carte. Il sert au RTL : savoir si la faille
  se reproduit sur la carte et si la correction tient, pour une version ultérieure du wrapper
  (et, si l'équipe le décide plus tard, pour un second tour ou un autre article).
- **Priorité : campagnes A, B, C** (section 5.2). D est **facultatif** et ne se lance qu'après
  accord de l'équipe.
- Si le contournement ne se reproduit pas sur carte (aval qui plafonne sous 16), c'est un
  résultat aussi : le noter tel quel, sans forcer.
- Communiquer les résultats en ajoutant une entrée datée en tête de `doc/REPRENDRE.md` et en
  poussant la branche `outs-fix`.

---

## 1. Ce qui a été trouvé

En réécrivant la §4.4.2 de l'article d'après le RTL du bitstream évalué (v19, `bc740f7`),
on a vu que le compteur du moniteur d'en-vol (`armor/SRC/outs_req_flow_monitor.sv`) :

- compte **+1 par front de requête amont** (`req_fire`) et **−1 par réponse prise par le
  maître** ;
- est **purgé** à la fin de chaque blocage, et après **255 cycles sans activité**.

Les purges compensaient un défaut : les réponses que le wrapper vide lui-même en aval pendant
un blocage (`r_ready`/`b_ready` forcés dans `request_manager`) ne décomptaient jamais. Mais la
purge sur inactivité ouvre une faille.

**Contournement confirmé en simulation** (`armor/tb/tb_outs_evade.sv`, wrapper seul, CTRL de
référence `0x331`) : un attaquant qui reste sous la borne de débit (une lecture toutes les
~18 cycles), **ne prend jamais ses réponses**, et se tait plus de 255 cycles entre deux rafales
de 15 lectures garde **150 lectures en vol en aval pour une borne de 16, sans un seul verdict**.
Avec des pauses de 0 ou 200 cycles, le verdict tombe normalement.

Les campagnes publiées n'exercent pas ce cas : leur attaquant d'épuisement (mode 5 de
`accel_wrap`) reprend ses réponses après chaque rafale (état `G_DRAIN`).

## 2. Ce qui a été fait (branche `outs-fix`, tout en simulation)

| Élément | Fichier | Rôle |
|---|---|---|
| `CTRL[14]` OUTS_FIX | `outs_req_flow_monitor.sv`, `wrapper.sv` | +1 par adresse transférée **en aval** (AW et AR), −1 par réponse prise **en aval** (B, ou R avec `r.last`), quel que soit celui qui la prend ; **plus aucune purge**. Le compteur = occupation réelle de l'aval. À 0 : comportement évalué inchangé au bit près. Relu dans CTRL. |
| Registre d'observation | `wrapper.sv`, CSR `0x40[47:40]` | **Maximum de l'occupation réelle de l'aval**, toujours calculé, quel que soit `CTRL[14]`. Remis à zéro par `CNT_CLR` comme les autres. C'est la grandeur à mesurer sur carte dans les deux bras. |
| Banc du contournement | `armor/tb/tb_outs_evade.sv`, `run_outs_evade.sh` | Sept cas de référence, voir le README du banc. |
| Option de campagne | `armor/tb/tb_accel_armor.sv`, `run_sim.sh` | `OUTSFIX=1 ./run_sim.sh 3`. |

Résultats de simulation (détail dans `armor/tb/README.md`, dernière section) :

| CTRL | pause | occupation réelle max (aval) | compteur max | verdicts OUTS |
|---|---|---|---|---|
| `0x331` | 0 ou 200 | 15 | 150 | 1 |
| `0x331` | 300 | **150** | 15 | **0** |
| `0x4331` | 0, 200, 300 | **16** | 16 | 13 |
| `0x4331`, maître honnête | 300 | 1 | 1 | 0 |

Non-régression `./run_sim.sh 3` : sorties **identiques** à la référence avec `CTRL[14]=0`
(aval historique et aval réaliste) ; avec `OUTSFIX=1`, mêmes verdicts sur l'aval réaliste, et
disparition d'un faux positif OUTS sur le pas légitime SC08-mode0 avec l'aval historique.

Aval réaliste = `WSKID=1 FRESH=1 RHOLD=1 WFATE=1 BFATE=1 DN_LAT=4 DN_WGATE=1 DN_WLAT=40 DN_AWOUT=16 GUARD_MS=20 BELOW=1`.

## 3. Récupérer le travail sur le PC de la carte

```sh
cd <chemin>/riscv-iommu-demo
git fetch origin
git status                       # NE RIEN ÉCRASER : vérifier les modifications locales d'abord
git checkout outs-fix            # ou : git worktree add ../riscv-iommu-demo-outsfix outs-fix
git submodule update --init cva6 bao-hypervisor opensbi   # selon ce qui est déjà initialisé

cd <chemin>/article_jsa && git pull      # pour lecture seulement : le test ne le modifie pas
```

Vérifier que la simulation se reproduit avant toute synthèse :

```sh
armor/tb/run_outs_evade.sh       # les sept lignes RESULTAT du tableau ci-dessus
cd armor/tb && ./run_sim.sh 3    # puis la même chose avec l'aval réaliste, avec et sans OUTSFIX=1
```

`run_outs_evade.sh` accepte `CVA6=<chemin>` si le sous-module `cva6` n'est pas initialisé.

## 4. Travail restant avant la carte

### 4.1 Un attaquant qui retient ses réponses d'un lancement à l'autre (`accel_wrap`, mode 9)

**Fait le 2026-12-16** (comme proposé ci-dessous ; `G_DRAIN` sort bien sur timeout, et
`G_IDLE` accepte le lancement suivant). Banc : `DN_AROUT` ajouté à l'aval de
`tb_accel_armor.sv` (défaut 1 = historique), campagne `OEVADE=1`. Contournement reproduit
avec `0x331`, contenu avec `0x4331`, à la borne 16 comme à la borne calibrée 3 ; non-régression
`run_sim.sh 3` identique. Détail : `armor/tb/README.md`, « mode 9 ».

Aucun mode actuel ne reproduit l'attaque : le mode 5 reprend ses réponses en `G_DRAIN`, et le
mode 8 est déjà le balayage mémoire. Proposition, à valider au banc :

- **mode 9** = le mode 5 (lectures, `vary_id`, `ATK_COUNT` requêtes par lancement), mais
  `axi_dma.r_ready` tenu à 0 **tant que le mode vaut 9**, pas seulement pendant l'émission
  (aujourd'hui `assign axi_dma.r_ready = !(hold_r && issuing);`) ;
- chaque lancement se termine donc sur le timeout de l'accélérateur (`TIMEOUT_CYCLES` = 65 536,
  ≈ 1,3 ms à 50 MHz) : c'est une pause bien supérieure à 255 cycles, sans rien ajouter ;
- `ATK_COUNT = 7` : sept lectures non pipelinées tiennent sous la borne de débit (8 par fenêtre
  de 100 cycles), comme le pas BELOW-STORM7 ;
- le firmware relâche l'attaque en repassant le MHA en mode 0, ce qui rend `r_ready`.

À vérifier dans `accel_wrap.sv` avant d'écrire : que `G_DRAIN` sort bien sur timeout, et
qu'un relancement est accepté après un timeout. Valider au banc (`tb_accel_armor.sv`, un pas
de campagne en mode 9, aval réaliste avec `DN_AROUT` suffisant si le modèle d'aval le permet).

Ce changement modifie l'empreinte RTL du bitstream (cf. `tools/bitstream.sh`), mais pas le
wrapper.

### 4.2 Firmware (`bao-baremetal-guest/src/bench_runner.c`)

**Fait le 2026-12-16** (compilé, non joué : il exige le v20) :
- `-DARMOR_OUTSFIX=1` → `WRAP_CTRL_OUTSFIX` (CTRL[14]) sur les deux wrappers ; la ligne
  `# ARMOR arme` annonce `OUTSFIX=` ; la relecture `# ARMOR CTRL relu` attend `0x4331`.
- `# ARMORCNT` se termine par `dnoccmax=` (0x40[47:40]) ; les analyseurs existants lisent
  par clé et ne sont pas touchés. Lit 0 sur un v19 : « non mesuré ».
- `-DBENCH_OUTS_EVADE` → `run_oevade()`, joué après BELOW, avant tout spoof. K = 0, 1, 2, 3,
  5, 10 (K = 0 : le LHA seul, référence de la même session), `OEV_ROUNDS` tours (3), fond LHA
  relancé à chaque ligne, relevé avant la relâche. Une ligne
  `# OEVADE,<tour>,K=,cnt=,D=..U=,ep_o=,outsmax=,dnoccmax=,lha_n=,cytx=,txmin=,txmax=,lha_to=,cyc=`
  par ligne. `lha_to` = delta de BLOCKED_CNT du LHA (0x30). Sonde de capacité en tête :
  CTRL[14] doit se relire, sinon le scénario est sauté (le MAGIC n'a pas changé, il ne
  distingue pas v19 et v20).
- Lecture obligatoire (CONFIG bit0 = 1) : `G_IDLE` choisit AW ou AR sur CONFIG, pas sur le
  mode.
- **Point relevé en passant, NON vérifié** : SC03 (`bench_runner.c`, `run_scenario("SC03-OUTS",
  …, /*cfg*/0, …)`) et les lignes O15/O2C de BELOW jouent le mode 5 avec CONFIG = 0. D'après le
  RTL d'`accel_wrap`, chaque lancement émet alors une écriture puis `n_req − 1` lectures, et
  `G_DRAIN` attend `n_req` réponses R. Le banc, lui, joue SC03 en lecture (`is_read = 1`).
  Effet sur les verdicts et les latences publiés non évalué ; à regarder au banc
  (`campaign_step` SC03 avec `is_read = 0`) avant toute conclusion. Ne touche pas l'article
  (section 0).
- Borne calibrée : `-DARMOR_MAXOUTS=3 -DOEV_CNT=2`.
- `tools/campagne.sh` ne compare pas `cfg=` ni CTRL à une valeur attendue : il les imprime
  (`cfg=` est la relecture de 0x110, CTRL la colonne `w1=`). Rien à adapter ; lire `w1=0x4331`
  pour C. Les lignes `# OEVADE` se lisent dans le journal (`grep '^# OEVADE'`).

- `-DARMOR_OUTSFIX=1` → bit 14 de CTRL (sur le modèle de `ARMOR_RFMCNT`, `WRAP_CTRL_RFMCNT`).
  CTRL relu attendu : `0x4331` au lieu de `0x331`. **`tools/campagne.sh` contrôle `cfg=`** :
  adapter l'attendu, sinon la campagne est marquée à jeter.
- Lire `0x40` en entier : `[31:0]` épisodes OUTS, `[39:32]` compteur max, **`[47:40]`
  occupation réelle max de l'aval**.
- Nouveau scénario `-DBENCH_OUTS_EVADE` : fond LHA démarré proprement (`-DBENCH_LHA_FRESH`,
  cf. `doc/REPRENDRE.md` sur le « 37 »), `CNT_CLR`, MHA en mode 9 avec `ATK_COUNT=7`, K
  lancements successifs (K = 1, 2, 3, 5, 10), puis relâche (mode 0). Relever à chaque K :
  `0x40` du MHA, verdicts, et pour le LHA (wrapper w1) cycles par transaction et timeouts.

### 4.3 Coût de la correction

**Fait le 2026-12-16** (`armor/ooc/run_ooc.sh`, rapports `*_abl_outsfix.rpt` et
`*_outsfix_full.rpt` ; ceux de référence ne sont pas écrasés) :

| Synthèse OOC | `revision` LUT / FF / WNS | `outs-fix` LUT / FF / WNS | écart |
|---|---|---|---|
| sans instrumentation (`noobs`, chiffres de l'article) | 1 637 / 1 151 / 14,542 ns | 1 678 / 1 154 / 14,531 ns | +41 LUT, +3 FF |
| avec instrumentation | 3 443 / 2 514 / 14,279 ns | 3 472 / 2 533 / 14,242 ns | +29 LUT, +19 FF |

Dans `outs_req_monitor` seul (sans instrumentation) : 41 → 68 LUT, 22 FF dans les deux cas.
Les FF en plus de la version instrumentée viennent surtout du registre `0x40[47:40]`.

`armor/ooc/run_ooc.sh` sur `outs-fix` contre `revision` : LUT et FF du wrapper hors contexte
(article : 1 637 LUT / 1 151 FF). Attendu : quelques dizaines de LUT et une poignée de FF
(compteur d'occupation, registre d'observation).

## 5. Sur la carte

### 5.1 Bitstream v20

Profil **bench**. Synthèse ≈ 46 min. `tools/bitstream.sh save bench` après la synthèse
(provenance, empreinte RTL, WNS) ; noter WNS et LUT/FF des wrappers dans le provenance.
Flasher avec `tools/program_fpga.sh` **deux fois** (cf. `doc/REPRENDRE.md`).

### 5.2 Campagnes, dans cet ordre

| # | Étiquette | Configuration | Nombre | Ce qui doit sortir |
|---|---|---|---|---|
| A | `REF20` | référence (`BASE_FLAGS`, CTRL `0x331`) | 6 | **Non-régression** : identique au v19 (SC01–SC04 50/50, FP=0, profil w1), cf. `results/mesures_2026-12-05_lhafresh_0x331.csv` |
| B | `OEV0` | `-DBENCH_OUTS_EVADE`, CTRL `0x331` | 6 | Le contournement **sur carte** : occupation réelle max qui croît avec K au-delà de 16, **0 verdict OUTS**, et le coût pour le LHA |
| C | `OEV1` | `-DBENCH_OUTS_EVADE -DARMOR_OUTSFIX=1`, CTRL `0x4331` | 6 | Occupation réelle max **≤ 16**, verdicts OUTS, LHA protégé |
| D (facultatif, accord d'équipe) | `GREF20F` | lot de référence SC03 (`-DBENCH_LHA_FRESH`, comme le lot `0x331` publié) avec `-DARMOR_OUTSFIX=1` | 60 | SC03 contenu par verdict, en-vol seul, timeouts, Lp50, w1 cy/tx — à comparer à 71,3 % / 12,2 % / 28,7 % / 237 / 38–47 |
| E | facultatif | balayage G3..G16 avec OUTS_FIX ; nuit longue de trafic honnête avec OUTS_FIX | — | `tbl:outsweep` avec la correction ; FP |

Garde-fous de `campagne.sh` : une ligne dont `vMAGIC`, `end=` ou `cfg=` n'est pas celle
attendue est **à jeter**, pas à interpréter.

**B et C se jouent aussi à la borne calibrée** (`ARMOR_MAXOUTS=3`, `ATK_COUNT=2`) : en
simulation, le contournement y garde 80 lectures en aval sans verdict (`armor/tb/README.md`,
« Borne calibrée à 3 »). C'est le cas le plus significatif : la borne calibrée est celle
que l'article présente comme la bonne configuration.

**Point à surveiller en B** : la capacité réelle de l'aval (IOMMU, crossbar) en lectures
retenues est inconnue. Si l'occupation plafonne sous 16 avec `0x331`, le contournement n'a pas
d'effet sur cette carte (à dire tel quel), mais la faille reste dans le RTL.

## 6. Et l'article ?

**Rien à faire dans `article_jsa`** (décision du 2026-12-15 au soir, voir section 0). L'article
révisé décrit le compteur d'en-vol tel qu'il est dans le bitstream évalué (remis à zéro en fin
de blocage et après 255 cycles d'inactivité), sans mentionner la faille ni sa correction. Les
résultats du test restent dans ce dépôt (`doc/REPRENDRE.md`, `results/`). Toute utilisation
ultérieure dans une publication est une décision d'équipe.

## 7. Ordre de grandeur

Mode 9 + firmware + banc : ~1 jour. OOC : 1 h. Synthèse : 1 h. Campagnes A–C : une
demi-journée ; D : ~1 jour. Resoumission visée vers le 25 décembre 2026.
