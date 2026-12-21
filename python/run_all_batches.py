"""
Script d'orchestration des campagnes batch GAMA 2025.6.4 en mode headless.
Usage :
    python python/run_all_batches.py --batches Batch_S2_LLM Batch_S3_Choc Batch_S4_SONAGESS Batch_Sensibilite
"""

from __future__ import annotations

import argparse
import os
import subprocess
import tempfile
import time
from pathlib import Path

GAMA_HEADLESS_DIR = Path(
    os.getenv(
        "GAMA_HEADLESS_DIR",
        str(Path(os.getenv("LOCALAPPDATA", "")) / "Programs" / "Gama" / "headless"),
    )
).expanduser()
GAMA_TEMP_ROOT = Path(tempfile.gettempdir()) / "MarcheMaisGamaHeadless"
GAMA_CONFIG_DIR = GAMA_TEMP_ROOT / "configuration"
GAMA_WORKSPACE_DIR = GAMA_TEMP_ROOT / "workspace"
GAMA_MEMORY = os.getenv("GAMA_MEMORY", "4G")
PROJECT_ROOT = Path(__file__).resolve().parents[1]
GAML_FILE = PROJECT_ROOT / "gama" / "models" / "MarcheMais.gaml"

DEFAULT_BATCHES = [
    "Batch_S0_S1",
    "Batch_S2_LLM",
    "Batch_S3_Choc",
    "Batch_S4_SONAGESS",
    "Batch_Sensibilite",
]


def run_batch(exp_name: str) -> None:
    print(f"\n=== Lancement {exp_name} ===")
    if not (GAMA_HEADLESS_DIR / "gama-headless.bat").is_file():
        raise FileNotFoundError(
            "GAMA headless introuvable : "
            f"{GAMA_HEADLESS_DIR}. Définissez GAMA_HEADLESS_DIR vers le dossier contenant gama-headless.bat."
        )
    t0 = time.time()
    GAMA_CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    GAMA_WORKSPACE_DIR.mkdir(parents=True, exist_ok=True)
    cmd = [
        "cmd", "/c", "gama-headless.bat", "-m", GAMA_MEMORY,
        "-ws", str(GAMA_WORKSPACE_DIR),
        "-configuration", str(GAMA_CONFIG_DIR),
        "-batch", exp_name, str(GAML_FILE),
    ]
    res = subprocess.run(cmd, cwd=GAMA_HEADLESS_DIR, check=False)
    dt = time.time() - t0
    print(f"=== Fin {exp_name} (code={res.returncode}, durée={dt:.1f}s) ===")
    if res.returncode != 0:
        raise RuntimeError(f"Échec sur {exp_name} (code {res.returncode})")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--batches", nargs="+", default=DEFAULT_BATCHES)
    args = parser.parse_args()
    for b in args.batches:
        run_batch(b)


if __name__ == "__main__":
    main()
