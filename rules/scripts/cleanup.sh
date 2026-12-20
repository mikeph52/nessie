#!/bin/bash
# Remove intermediate files left by the Nessie workflow.
#
# Usage: rules/scripts/cleanup.sh [-n] [-y] [--all]
#   (no option)  list scratch files, show their size and ask before deleting
#   -n           only list, delete nothing
#   -y           delete without asking
#   --all        also delete the intermediate read files
#                (results/sort_bam/*.fastq.gz, results/trim_adapters/*_filtered.fastq.gz).
#                Snakemake tracks these: if you run the workflow again it will
#                re-create them and re-run every step after them.
#
# The default level only removes tool working files that no rule reads again,
# so running Snakemake afterwards does not trigger any re-runs. Final assemblies,
# QC reports, logs and benchmarks are never touched.

set -euo pipefail

DRY_RUN=false; ASSUME_YES=false; ALL=false
for arg in "$@"; do
    case "$arg" in
        -n) DRY_RUN=true ;;
        -y) ASSUME_YES=true ;;
        --all) ALL=true ;;
        -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
        *) echo "Unknown option: $arg (see --help)"; exit 1 ;;
    esac
done

# Work from the project root (this script lives in rules/scripts/)
cd "$(dirname "$(readlink -f "$0")")/../.."
if [[ ! -f snakefile ]]; then
    echo "Error: could not find the project root (no snakefile in $PWD)."
    exit 1
fi

if [[ -d .snakemake/locks ]] && [[ -n "$(ls -A .snakemake/locks)" ]]; then
    echo "Error: the workflow seems to be running (.snakemake/locks is not empty)."
    echo "Wait for it to finish. If no run is active, clear a stale lock with: snakemake --unlock"
    exit 1
fi

shopt -s nullglob
TARGETS=(
    # Flye working folders (00-assembly ... 40-polishing)
    results/assembly/flye/*/[0-9][0-9]-*
    # hifiasm read-overlap caches and unitig graphs
    results/assembly/hifiasm/*/*.bin
    results/assembly/hifiasm/*/*.r_utg.*
    results/assembly/hifiasm/*/*.p_utg.*
    # minimap2 index written next to the draft by medaka
    results/assembly/*/*.mmi
    # medaka read alignments and probabilities
    results/polish/medaka/*/calls_to_draft.bam*
    results/polish/medaka/*/consensus_probs.hdf
    # purge_haplotigs read alignment and temp files
    results/purge_haplotigs/*/aligned.bam
    results/purge_haplotigs/*/aligned.bam.bai
    tmp_purge_haplotigs
    aligned.bam.*
    # leftovers of an interrupted sort_bam
    results/sort_bam/*_sorted.bam
    # mtDNA read selection and draft assembly (final mitogenome is kept)
    results/mtdna/*/mito.paf
    results/mtdna/*/mito_reads.fastq.gz
    results/mtdna/*/flye_mito
    # BUSCO gene-search working files (summaries and full_table.tsv are kept)
    results/qc/busco/*/run_*/hmmer_output
    results/qc/busco/*/run_*/metaeuk_output
    results/qc/busco/*/run_*/miniprot_output
)
if $ALL; then
    TARGETS+=(
        results/sort_bam/*.fastq.gz
        results/trim_adapters/*_filtered.fastq.gz
    )
fi
shopt -u nullglob

# keep only paths that exist (plain names stay in the list even when missing)
EXISTING=()
for t in "${TARGETS[@]}"; do
    [[ -e "$t" ]] && EXISTING+=("$t")
done
TARGETS=("${EXISTING[@]+"${EXISTING[@]}"}")

if [[ ${#TARGETS[@]} -eq 0 ]]; then
    echo "Nothing to clean."
    exit 0
fi

echo "These intermediate files will be deleted:"
du -sh "${TARGETS[@]}" | sed 's/^/  /'
echo "  -------"
echo "  $(du -shc "${TARGETS[@]}" | tail -1 | cut -f1) in total"
if $ALL; then
    echo
    echo "Note: --all deletes read files that Snakemake tracks. Running the workflow"
    echo "again will re-create them and re-run every step after them."
fi

if $DRY_RUN; then
    echo; echo "Dry run (-n): nothing was deleted."
    exit 0
fi
if ! $ASSUME_YES; then
    read -r -p "Delete them? (Y/N): " confirm
    [[ $confirm == [yY] || $confirm == [yY][eE][sS] ]] || { echo "Nothing was deleted."; exit 1; }
fi

rm -rf -- "${TARGETS[@]}"
echo "Cleanup finished."