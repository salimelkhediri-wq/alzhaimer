"""One-command pipeline for ADNI (works on Windows, Linux and macOS).

    python run_all.py --nifti-dir D:/ADNI/NIfTI --collection D:/ADNI/idaSearch.csv \
                      --adnimerge D:/ADNI/ADNIMERGE.csv

Steps (each is skipped if its output already exists, so the command can be re-run after an
interruption): MNI template download (templateflow) -> preprocessing -> atlas masks ->
manifest -> encoder pre-training -> full experiment grid -> tamper run -> tables, cohort,
convergence figure, explanations, overhead benchmark, ledger audit -> paper/generated/.

Use --config configs/synthetic.yaml --skip-data to test the analysis steps on synthetic data.
"""
import argparse
import glob
import json
import os
from datetime import datetime
import subprocess
import sys
import time

import yaml

HERE = os.path.dirname(os.path.abspath(__file__))
PY = sys.executable


def note(text):
    """progress.txt: step names and times only, no file names or identifiers."""
    with open(os.path.join(HERE, "progress.txt"), "a", encoding="utf-8") as f:
        f.write(f"{datetime.now():%Y-%m-%d %H:%M}  {text}\n")


def step(title, args, optional=False):
    print(f"\n=== {title}", flush=True)
    t0 = time.time()
    note(f"start: {title}")
    r = subprocess.run([PY, *args], cwd=HERE, env={**os.environ, "PYTHONUTF8": "1"})
    if r.returncode != 0:
        note(f"FAILED: {title}")
        if optional:
            print(f"{title} failed; going on without it", flush=True)
            return
        sys.exit(f"step failed: {title} (exit code {r.returncode})")
    print(f"=== done in {(time.time() - t0) / 60:.1f} min", flush=True)
    note(f"done:  {title}")


def get_template():
    try:
        from templateflow import api
    except ImportError:
        sys.exit("pip install templateflow   (or pass --template and --template-mask)")
    t1 = api.get("MNI152NLin2009cAsym", resolution=1, suffix="T1w", desc=None, extension=".nii.gz")
    mask = api.get("MNI152NLin2009cAsym", resolution=1, suffix="mask", desc="brain", extension=".nii.gz")
    return str(t1), str(mask)


ap = argparse.ArgumentParser()
ap.add_argument("--config", default="configs/adni.yaml")
ap.add_argument("--nifti-dir", nargs="+"); ap.add_argument("--collection"); ap.add_argument("--adnimerge")
ap.add_argument("--template"); ap.add_argument("--template-mask")
ap.add_argument("--phases", nargs="*", default=["ADNI1", "ADNIGO", "ADNI2"])
ap.add_argument("--skip-data", action="store_true", help="manifest already exists (or synthetic data)")
a = ap.parse_args()
cfg = yaml.safe_load(open(os.path.join(HERE, a.config)))
out = os.path.join(HERE, cfg["output_dir"])
data_dir = os.path.dirname(os.path.join(HERE, cfg["data"]["manifest"]))
os.makedirs(data_dir, exist_ok=True)

if not a.skip_data:
    if not (a.nifti_dir and a.collection and a.adnimerge):
        sys.exit("give --nifti-dir, --collection and --adnimerge (see docs/ADNI_GUIDE.md)")
    tpl, tmask = (a.template, a.template_mask) if a.template else get_template()
    npy = os.path.join(data_dir, "npy")
    ids = os.path.join(data_dir, "needed_images.txt")
    tables = ["--collection", a.collection, "--adnimerge", a.adnimerge, "--phases", *a.phases]
    if cfg["data"].get("first_scan_only"):
        tables.append("--first-scan-only")
    step("choosing the scans to preprocess", ["scripts/build_manifest_adni.py", "--nifti-dir", *a.nifti_dir,
                                              "--select-only", ids, *tables])
    step("1/4 preprocessing T1 scans (N4, MNI registration, brain mask, hippocampal slices)",
         ["scripts/preprocess_adni.py", "--nifti-dir", *a.nifti_dir, "--ids", ids, "--out", npy, "--template", tpl, "--template-mask", tmask])
    atlas = os.path.join(data_dir, "atlas_masks.npz")
    if not os.path.exists(atlas):
        step("2/4 atlas masks", ["scripts/make_atlas_masks.py", "--template", tpl, "--template-mask", tmask, "--out", atlas], optional=True)
    step("3/4 manifest", ["scripts/build_manifest_adni.py", "--npy-dir", npy, "--out", os.path.join(HERE, cfg["data"]["manifest"]), *tables])
elif "synthetic" in a.config and not os.path.exists(os.path.join(HERE, cfg["data"]["manifest"])):
    step("synthetic data", ["scripts/make_synthetic.py", "--out", data_dir])

if not os.path.exists(os.path.join(HERE, cfg["encoder"]["ckpt"])):
    step("encoder pre-training", ["scripts/pretrain_encoder.py", "--config", a.config])
seed0 = cfg["grid"]["seeds"][0]
atlas = os.path.join(data_dir, "atlas_masks.npz")
# only a real ADNI run may write into the paper; test numbers stay in the test output folder
real = "synthetic" not in a.config
gen = os.path.join(HERE, "paper", "generated") if real else os.path.join(out, "paper_generated")


def write_paper(methods):
    """Tables, figures, checks and export from the runs finished so far. methods: for the figures."""
    step("tables", ["scripts/make_tables.py", "--config", a.config])
    step("cohort table", ["scripts/cohort_table.py", "--config", a.config])
    step("convergence figure", ["scripts/plot_convergence.py", "--config", a.config, "--methods", *methods])
    step("explanations", ["scripts/explain.py", "--config", a.config, *(["--atlas", atlas] if os.path.exists(atlas) else []),
                          "--runs", *[f"{m}__none__rho0.0__seed{seed0}" for m in methods]])
    fb = sorted(f for f in glob.glob(os.path.join(out, "results", "fbexai__*.json")) if not f.endswith(".ledger.json"))
    dsel = json.load(open(fb[0]))["lgoa"]["n_selected"]
    step("overhead benchmark", ["scripts/benchmark_overhead.py", "--d-sel", str(dsel), "--sites", str(cfg["data"]["n_sites"]),
                                "--out", os.path.join(out, "tables", "benchmark_overhead.json")])
    for f in glob.glob(os.path.join(out, "results", f"fbexai__*seed{seed0}.updates.pt")):
        step("ledger audit", ["scripts/audit_ledger.py", "--run", f[:-len(".updates.pt")]])
    step("export to paper", ["scripts/export_to_paper.py", "--config", a.config, "--paper-dir", gen])
    subprocess.run([PY, "tools/paper_agent.py", "report", "--tex", "paper/main.tex", "--generated", gen], cwd=HERE)


# The quick runs come first, so real results reach the paper long before the slow CNN runs end.
step("experiments, part 1: all methods except the CNN (resumable)", ["scripts/run_grid.py", "--config", a.config, "--stage", "fast"])
if not glob.glob(os.path.join(out, "results_tamper", "*.json")):
    step("tamper demonstration", ["scripts/run_experiment.py", "--config", a.config, "--method", "fbexai", "--seed",
                                  str(seed0), "--out", os.path.join(out, "results_tamper"), "fl.tamper_prob=0.2"])
write_paper(["fbexai"])
note("FIRST RESULTS READY: everything except the CNN comparison")
step("CNN learning rate, chosen on validation subjects (resumable)", ["scripts/tune_cnn.py", "--config", a.config])
if os.path.exists(os.path.join(out, "cnn_lr.json")):
    note(f"                  CNN learning rate: {json.load(open(os.path.join(out, 'cnn_lr.json'))).get('lr', 'NONE WORKED, old CNN results kept')}")
step("experiments, part 2: end-to-end CNN (resumable)", ["scripts/run_grid.py", "--config", a.config])
write_paper(["fbexai", "fedavg_cnn"])
note("ALL FINISHED")
print("\nAll done. " + ("Recompile paper/main.tex: the numbers come from paper/generated/." if real else
      f"This was a test on synthetic data; nothing was written to the paper ({gen})."))
