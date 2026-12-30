#!/usr/bin/env bash
# Full pipeline: bash run_all.sh <config> <name>   (name = synthetic | adni)
set -euo pipefail
CFG=${1:-configs/adni.yaml}
NAME=${2:-adni}
OUT=$(python -c "import yaml,sys;print(yaml.safe_load(open('$CFG'))['output_dir'])")

if [ "$NAME" = "synthetic" ] && [ ! -f data/synthetic/manifest.csv ]; then
  python scripts/make_synthetic.py --out data/synthetic
fi
ATLAS=data/$NAME/atlas_masks.npz

CKPT=$(python -c "import yaml;print(yaml.safe_load(open('$CFG'))['encoder']['ckpt'])")
[ -f "$CKPT" ] || python scripts/pretrain_encoder.py --config "$CFG"

python scripts/run_grid.py --config "$CFG"
python scripts/make_tables.py --config "$CFG"
python scripts/cohort_table.py --config "$CFG"
python scripts/plot_convergence.py --config "$CFG" --methods fbexai fedavg_cnn --attack none

SEED0=$(python -c "import yaml;print(yaml.safe_load(open('$CFG'))['grid']['seeds'][0])")
ATL=""; [ -f "$ATLAS" ] && ATL="--atlas $ATLAS"
python scripts/explain.py --config "$CFG" $ATL \
  --runs "fbexai__none__rho0.0__seed$SEED0" "fedavg_cnn__none__rho0.0__seed$SEED0"

DSEL=$(OUT="$OUT" python -c 'import json,glob,os;fs=sorted(f for f in glob.glob(os.environ["OUT"]+"/results/fbexai__*.json") if not f.endswith(".ledger.json"));print(json.load(open(fs[0]))["lgoa"]["n_selected"])')
K=$(python -c "import yaml;print(yaml.safe_load(open('$CFG'))['data']['n_sites'])")
python scripts/benchmark_overhead.py --d-sel "$DSEL" --sites "$K" --out "$OUT/tables/benchmark_overhead.json"

for f in "$OUT"/results/fbexai__*seed$SEED0.updates.pt; do
  [ -e "$f" ] && python scripts/audit_ledger.py --run "${f%.updates.pt}"
done
# tamper demonstration: 20% of updates modified in transit; ledger must reject all of them
python scripts/run_experiment.py --config "$CFG" --method fbexai --attack none --seed "$SEED0" \
  --out "$OUT/results_tamper" fl.tamper_prob=0.2 > /dev/null
GEN=paper/generated; [ "$NAME" = "synthetic" ] && GEN="$OUT/paper_generated"  # test numbers never reach the paper
python scripts/export_to_paper.py --config "$CFG" --paper-dir "$GEN"
echo "Done. Tables: $OUT/tables  Figures: $OUT/figures"
