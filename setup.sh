#!/bin/bash
# Usage:
#   ./setup.sh                 interactive
#   ./setup.sh myproject -y    no questions asked (handy for scripts and CI)

set -euo pipefail

ENV_NAME="snakemake_assembly"
SNAKEMAKE_VERSION=">=9,<10"

echo "-------------------------------------"
echo "|              Nessie               |"
echo "|De novo assembly snakemake workflow|"
echo "|         by mikeph52, 2026         |"
echo "-------------------------------------"

# Always run from the folder this script is in, whatever its name
cd "$(dirname "$(readlink -f "$0")")"
REPO_DIR="$PWD"
REPO_NAME="$(basename "$REPO_DIR")"

if [[ ! -f snakefile || ! -f dcs_reference.fasta ]]; then
    echo "Error: run this from a fresh copy of nessie (snakefile or dcs_reference.fasta not found)."
    exit 1
fi

# ── Checks first, so nothing is changed if one fails ─────────────────
if ! command -v conda &> /dev/null; then
    echo "Error: conda is not installed. Please install conda and re-run setup.sh"
    echo "More information: https://docs.conda.io/projects/conda/en/stable/user-guide/install/index.html"
    exit 1
fi
echo "conda found: $(conda --version)"

if ! command -v singularity &> /dev/null && ! command -v apptainer &> /dev/null; then
    echo "Warning: singularity/apptainer not found. The mtDNA step (MitoHiFi) needs it."
fi

# ── Project name ─────────────────────────────────────────────────────
PROJECT="${1:-}"
ASSUME_YES="${2:-}"
if [[ -z "$PROJECT" ]]; then
    read -r -p "Enter project name: " PROJECT
fi
if [[ ! "$PROJECT" =~ ^[A-Za-z0-9._-]+$ ]]; then
    echo "Project name may only contain letters, numbers, '.', '_' and '-'."
    exit 1
fi
if [[ "$PROJECT" != "$REPO_NAME" && -e "../$PROJECT" ]]; then
    echo "Error: ../$PROJECT already exists."
    exit 1
fi

if conda env list | awk '{print $1}' | grep -qx "$ENV_NAME"; then
    ENV_MSG="Conda env '$ENV_NAME' already exists, will be reused"
else
    ENV_MSG="Create conda env '$ENV_NAME' with snakemake $SNAKEMAKE_VERSION"
fi

echo "The following changes will happen:"
echo " - Rename folder '$REPO_NAME' to '$PROJECT'"
echo " - Create directories: data/ logs/ results/ benchmarks/"
echo " - Move dcs_reference.fasta to data/"
echo " - $ENV_MSG"
echo " - Remove docs/"
echo " - Move setup.sh to rules/scripts/"

if [[ "$ASSUME_YES" != "-y" ]]; then
    read -r -p "Continue? (Y/N): " confirm
    [[ $confirm == [yY] || $confirm == [yY][eE][sS] ]] || { echo "Nothing was changed."; exit 1; }
fi

# ── STEP 1: conda env (the step most likely to fail, so it goes first) ─
if [[ "$ENV_MSG" == Create* ]]; then
    echo "Creating conda env '$ENV_NAME'..."
    conda create -n "$ENV_NAME" --override-channels --strict-channel-priority \
        -c conda-forge -c bioconda "snakemake$SNAKEMAKE_VERSION" -y
fi

# ── STEP 2: folders and files (safe to re-run) ───────────────────────
echo "Creating directories..."
mkdir -p data logs benchmarks \
         results/sort_bam results/trim_adapters results/assembly \
         results/purge_haplotigs results/polish
mv dcs_reference.fasta data/
echo "$PROJECT" > rules/scripts/.setup.env   # project name (v.0.22.2)
rm -rf docs/

# ── STEP 3: rename the folder and tidy up ────────────────────────────
mv setup.sh rules/scripts/
if [[ "$PROJECT" != "$REPO_NAME" ]]; then
    echo "Renaming project folder to '$PROJECT'..."
    cd ..
    mv "$REPO_NAME" "$PROJECT"
fi

echo
echo "Setup finished. Next steps:"
echo "  cd $(dirname "$REPO_DIR")/$PROJECT"
echo "  conda activate $ENV_NAME"
echo "  # put your reads in data/ as <sample>.fastq.gz or <sample>.bam"
echo "  # edit config/config.yaml (samples, assembler, genome_size, busco lineage, kraken2 db)"
echo "  snakemake --cores 8 --use-conda --dry-run"