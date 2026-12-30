# FBEXAI-AD

**Blockchain-verified federated learning for Alzheimer's disease staging from structural MRI, with a test of visual explanations**

Reference implementation of the manuscript *"FBEXAI-AD: Blockchain-Verified Federated Learning for Alzheimer's Disease Staging from Structural MRI, with a Test of Visual Explanations"* (S. El Khediri, T. Moulahi, S. Zeadally).

This is research code. It is not a medical device and must not be used for diagnosis. **No ADNI data are included.**

Three-class staging (CN / MCI / AD) from T1-weighted MRI across simulated hospital sites:

| Component | File |
|---|---|
| Preprocessing (N4, MNI152 registration, brain extraction, 3 coronal hippocampal slices) | `scripts/preprocess_adni.py` |
| Frozen capsule-network encoder (margin-loss pre-training on a subject-disjoint split) | `fbexai/models/capsnet.py`, `scripts/pretrain_encoder.py` |
| Shared Lévy-flight grasshopper (LGOA) feature mask, majority vote of site masks | `fbexai/features/lgoa.py` |
| Entropy-regularised DBN, federated layer-wise RBM pre-training | `fbexai/models/edbn.py`, `fbexai/pipeline.py` |
| BLAKE3 commitments on a permissioned ledger (Ed25519, PBFT-style 2f+1 quorum) | `fbexai/ledger/ledger.py` |
| Verified aggregation over HTTP, Algorithm 1 | `fbexai/fl/simulation.py`, `fbexai/fl/transport.py` |
| Poisoning attacks: noise, label flipping, STAT-OPT, DYN-OPT | `fbexai/fl/attacks.py` |
| Baselines: FedAvg, secure aggregation (FL-MPC), Krum, median, trimmed mean, FLTrust | `fbexai/fl/aggregators.py` |
| Grad-CAM, saliency, deletion curves, atlas overlap | `fbexai/xai/explain.py`, `scripts/explain.py` |
| Independent ledger audit and replay of every aggregation round | `scripts/audit_ledger.py` |

## Installation

```bash
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
# for MRI preprocessing and atlas masks only:
pip install antspyx nilearn        # optional: antspynet for deep-learning brain extraction
```

Tested with Python 3.10–3.13 and PyTorch ≥ 2.1 on CPU; a GPU is not required.

## Quick check on synthetic data (≈ 10 min on a laptop CPU)

```bash
python -m pytest -q tests
bash run_all.sh configs/synthetic.yaml synthetic
```

Synthetic numbers only show that the pipeline runs. **Never report them.**

## Reproducing the paper on ADNI

**Step-by-step guide for Windows: `docs/ADNI_GUIDE.md`.** On any system, `python run_all.py` runs the full pipeline in one command.

ADNI data cannot be redistributed. Request access at <https://adni.loni.usc.edu>, download the T1-weighted (MPRAGE / IR-SPGR) NIfTI images of the phases you use, the IDA image-collection CSV and `ADNIMERGE.csv`.

```bash
# 1. preprocess (MNI152 2009a template + brain mask, e.g. from templateflow)
python scripts/preprocess_adni.py --nifti-dir ADNI/ --out data/adni/npy \
    --template tpl-MNI152NLin2009cAsym_res-01_T1w.nii.gz --template-mask tpl-MNI152NLin2009cAsym_res-01_desc-brain_mask.nii.gz
python scripts/make_atlas_masks.py --template ... --template-mask ... --out data/adni/atlas_masks.npz
# 2. manifest (one row per scan with subject, diagnosis, ADNI site, phase, age, sex, MMSE)
python scripts/build_manifest_adni.py --collection idaSearch.csv --adnimerge ADNIMERGE.csv \
    --npy-dir data/adni/npy --phases ADNI1 ADNIGO ADNI2
# 3. everything else: encoder pre-training, full grid, tables, figures, audit
python run_all.py --nifti-dir ADNI/ --collection idaSearch.csv --adnimerge ADNIMERGE.csv   # Windows/Linux/macOS; see docs/ADNI_GUIDE.md
```

Edit `configs/adni.yaml` first (number of sites `K`, partition, malicious fraction, attack strengths, seeds). Any value can also be overridden on the command line, e.g. `python scripts/run_experiment.py --config configs/adni.yaml --method fbexai --attack dyn_opt --rho 0.2 --seed 0 data.n_sites=6`.

## Outputs

`runs/<name>/`
- `splits.json`: subject IDs in every split (pretrain / test / each site's train and val), checked for leakage
- `results/<method>__<attack>__rho<ρ>__seed<s>.json`: metrics, per-class recall, ECE, confusion matrix, per-round losses, timing breakdown, ledger statistics, test predictions
- `results/*.pt`: final global model; `*.ledger.json`: the full ledger; `*.updates.pt`: stored updates for replay
- `tables/*.tex`: LaTeX rows for Tables 1–6 plus per-attack, no-attack, significance and explanation tables; `tables/summary.md`
- `figures/`: convergence (training and validation loss) and explanation figures

`configs/adni_pc.yaml` holds the settings of the paper. After the runs, `scripts/export_to_paper.py` and `tools/make_figures.py` write the numbers, tables and figures of the paper to `paper/generated/`.

The files in `runs/` and `paper/generated/explanations.pdf` hold participant-level ADNI data. Do not share them; `.gitignore` excludes them.

## Methods available (`--method`)

| name | model | aggregation | ledger |
|---|---|---|---|
| `fbexai` | CapsNet + LGOA + EDBN | FedAvg over verified updates | yes |
| `fedavg` | same | FedAvg | no |
| `fl_mpc` | same | FedAvg with pairwise-masked secure aggregation | no |
| `krum`, `median`, `trimmed_mean`, `fltrust` | same | Byzantine-robust | no |
| `fedavg_cnn` | 2D CNN trained end to end | FedAvg | no |
| `fbexai_fltrust` | CapsNet + LGOA + EDBN | FLTrust over verified updates | yes |
| `abl_no_ledger`, `abl_lambda0`, `abl_no_lgoa`, `abl_cnn` | ablations | | |

## What the ledger does and does not guarantee

The ledger detects any change to an update between site and server (tested with `fl.tamper_prob>0`). It makes each contribution non-repudiable and lets any site replay the provenance of the deployed model (`scripts/audit_ledger.py`). It **cannot** reject an update that a malicious site poisoned before hashing. With FedAvg aggregation, `fbexai` and `fedavg` therefore reach the same accuracy under attack. Robustness to poisoning comes from the aggregation rule (`fbexai_fltrust`).

## Citation

See `CITATION.cff`. Please also acknowledge ADNI as required by the ADNI Data Use Agreement.

## License

MIT (code only; no data are included).
