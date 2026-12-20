#!/bin/bash
# Undo setup.sh and return the project to a fresh copy of Nessie.
#
# Usage: rules/scripts/reset.sh [-y] [--delete-data]
#   -y              do not ask (your reads in data/ are still kept)
#   --delete-data   also delete your read files in data/
#
# What it does:
#   - deletes results/ logs/ benchmarks/ .snakemake/ (incl. the rule conda envs)
#   - moves dcs_reference.fasta and setup.sh back to the project root
#   - restores docs/ from git, if this is a git clone
#   - removes the 'snakemake_assembly' conda env
#   - renames the project folder back to 'nessie'

set -euo pipefail

ENV_NAME="snakemake_assembly"
ASSUME_YES=false; DELETE_DATA=false
for arg in "$@"; do
    case "$arg" in
        -y) ASSUME_YES=true ;;
        --delete-data) DELETE_DATA=true ;;
        -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
        *) echo "Unknown option: $arg (see --help)"; exit 1 ;;
    esac
done

ask() {  # ask "question" -> 0 for yes
    $ASSUME_YES && return 0
    read -r -p "$1 (Y/N): " reply
    [[ $reply == [yY] || $reply == [yY][eE][sS] ]]
}

echo "-------------------------------------"
echo "|              Nessie               |"
echo "|De novo assembly snakemake workflow|"
echo "|         by mikeph52, 2026         |"
echo "-------------------------------------"
echo "          Reset project              "

# Work from the project root (this script lives in rules/scripts/)
cd "$(dirname "$(readlink -f "$0")")/../.."
ROOT="$PWD"
FOLDER="$(basename "$ROOT")"
if [[ ! -f snakefile ]]; then
    echo "Error: could not find the project root (no snakefile in $ROOT)."
    exit 1
fi

# ── Checks first, so nothing is changed if one fails ─────────────────
if [[ -d .snakemake/locks ]] && [[ -n "$(ls -A .snakemake/locks)" ]]; then
    echo "Error: the workflow seems to be running (.snakemake/locks is not empty)."
    echo "Wait for it to finish. If no run is active, clear a stale lock with: snakemake --unlock"
    exit 1
fi
if [[ "${CONDA_DEFAULT_ENV:-}" == "$ENV_NAME" ]]; then
    echo "Error: the '$ENV_NAME' env is active. Run 'conda deactivate' first."
    exit 1
fi

REMOVE_ENV=false
if command -v conda &> /dev/null && conda env list | awk '{print $1}' | grep -qx "$ENV_NAME"; then
    REMOVE_ENV=true
fi

RENAME=false
if [[ "$FOLDER" != "nessie" ]]; then
    if [[ -e "../nessie" ]]; then
        echo "Warning: ../nessie already exists, the folder will keep the name '$FOLDER'."
    else
        RENAME=true
    fi
fi

# Your own files in data/ (everything except dcs_reference.fasta)
USER_DATA=()
if [[ -d data ]]; then
    while IFS= read -r -d '' f; do USER_DATA+=("$f"); done \
        < <(find data -mindepth 1 -maxdepth 1 ! -name dcs_reference.fasta -print0)
fi

# ── Plan ─────────────────────────────────────────────────────────────
echo "The following changes will happen:"
for d in results logs benchmarks .snakemake tmp_purge_haplotigs; do
    [[ -e "$d" ]] && echo " - Delete $d/ ($(du -sh "$d" | cut -f1))"
done
[[ -f data/dcs_reference.fasta ]] && echo " - Move data/dcs_reference.fasta back to the project root"
[[ -f rules/scripts/setup.sh ]]   && echo " - Move setup.sh back to the project root"
[[ ! -d docs ]] && echo " - Restore docs/ from git"
$REMOVE_ENV && echo " - Remove the '$ENV_NAME' conda env"
$RENAME && echo " - Rename folder '$FOLDER' to 'nessie'"
if [[ ${#USER_DATA[@]} -gt 0 ]]; then
    SIZE="$(du -shc "${USER_DATA[@]}" | tail -1 | cut -f1)"
    if $DELETE_DATA; then
        echo " - DELETE your ${#USER_DATA[@]} file(s) in data/ ($SIZE)"
    else
        echo " - Keep your ${#USER_DATA[@]} file(s) in data/ ($SIZE)"
    fi
fi
echo

ask "Continue?" || { echo "Nothing was changed."; exit 1; }

if [[ ${#USER_DATA[@]} -gt 0 ]] && ! $DELETE_DATA && ! $ASSUME_YES; then
    if ask "Also delete your ${#USER_DATA[@]} file(s) in data/ ($SIZE)? This cannot be undone."; then
        DELETE_DATA=true
    fi
fi

# ── STEP 1: put the original files back ──────────────────────────────
if [[ -f data/dcs_reference.fasta ]]; then
    mv data/dcs_reference.fasta .
fi
if [[ -f rules/scripts/setup.sh ]]; then
    mv rules/scripts/setup.sh .
fi
rm -f rules/scripts/.setup.env
if [[ ! -d docs ]]; then
    if git -C "$ROOT" checkout -- docs 2> /dev/null; then
        echo "Restored docs/ from git."
    else
        echo "Warning: could not restore docs/ (not a git clone?)."
    fi
fi

# ── STEP 2: delete outputs ───────────────────────────────────────────
echo "Deleting workflow outputs..."
rm -rf results logs benchmarks .snakemake tmp_purge_haplotigs
if $DELETE_DATA; then
    rm -rf data
elif [[ -d data ]] && [[ -z "$(ls -A data)" ]]; then
    rmdir data
fi

# ── STEP 3: conda env ────────────────────────────────────────────────
if $REMOVE_ENV; then
    echo "Removing conda env '$ENV_NAME'..."
    conda env remove -n "$ENV_NAME" -y
fi

# ── STEP 4: rename the folder ────────────────────────────────────────
if $RENAME; then
    cd ..
    mv "$FOLDER" nessie
    ROOT="$PWD/nessie"
fi

echo
echo "Reset finished. The project is at: $ROOT"
[[ -d "$ROOT/data" ]] && echo "Your reads are still in $ROOT/data/"
echo "Run 'cd $ROOT' to refresh your shell's location."