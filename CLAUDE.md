# riscv-iommu-demo : notes pour Claude

- Point de reprise : `doc/REPRENDRE.md`, section 0, l'entrée la plus haute. En cours au
  2026-12-15 : **`doc/PLAN_OUTS_FIX.md`** (branche `outs-fix`), test sur carte de la
  correction du moniteur d'en-vol pour la révision JSA.
- L'article associé est dans le dépôt `article_jsa` (GitLab INSA), avec son propre `CLAUDE.md`.
  Le test OUTS_FIX **ne modifie pas l'article** : décision du 2026-12-15, l'article ne parle pas
  de la faille du moniteur d'en-vol.
- Chaque correctif du wrapper est derrière un bit de CTRL ; à 0, le comportement évalué
  (bitstream v19, `bc740f7`) doit rester identique au bit près. Vérifier la non-régression
  avec `armor/tb/run_sim.sh 3`, aval historique ET aval réaliste (voir `armor/tb/README.md`).
- Simulateur : xsim de Vivado 2022.2 seulement (ni verilator ni iverilog dans les scripts).
- Un bitstream se versionne avec `tools/bitstream.sh save bench` ; une campagne dont
  `vMAGIC`, `end=` ou `cfg=` ne correspond pas est à jeter (`tools/campagne.sh`).
- Ne pas écraser de modifications locales : regarder `git status` avant tout checkout.
