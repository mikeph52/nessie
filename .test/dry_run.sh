#!/usr/bin/env bash
# Dry-run the whole workflow for every combination of input type, assembler,
# polishing and mtDNA assembly. Catches syntax errors, broken rule wiring and missing
# inputs without installing any bioinformatics tools.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
failed=0

# number of jobs of a rule in a dry-run log (0 if the rule does not run)
count_jobs() {
  awk -v r="$2" '$1 == r {print $2; found=1; exit} END {if (!found) print 0}' "$1"
}

for inputs in fastq bam mixed; do
  for assembler in flye hifiasm; do
    for polish in true false; do
      for mtdna in true false; do
        work="$(mktemp -d)"
        cp -r "$REPO"/. "$work"/
        rm -rf "$work/data" "$work/.snakemake" && mkdir "$work/data"

        case "$inputs" in
          fastq) touch "$work/data/sample1.fastq.gz" "$work/data/sample2.fastq.gz" ;;
          bam)   touch "$work/data/sample1.bam"      "$work/data/sample2.bam" ;;
          mixed) touch "$work/data/sample1.fastq.gz" "$work/data/sample2.bam" ;;
        esac

        label="inputs=$inputs assembler=$assembler polish=$polish mtdna=$mtdna"
        log="$work/dry_run.log"
        if ! (cd "$work" && snakemake --dry-run --quiet rules \
              --configfile .test/config.yaml \
              --config assembler="$assembler" polish="$polish" mtdna="$mtdna" > "$log" 2>&1); then
          echo "FAIL  $label"
          cat "$log"
          failed=1
          rm -rf "$work"
          continue
        fi

        # check that the on/off switches really change the jobs (2 test samples)
        want_medaka=0; [[ "$polish" == true ]] && want_medaka=2
        want_mtdna=0;  [[ "$mtdna"  == true ]] && want_mtdna=2
        got_medaka="$(count_jobs "$log" medaka)"
        got_mtdna="$(count_jobs "$log" mtdna_asm)"
        if [[ "$got_medaka" == "$want_medaka" && "$got_mtdna" == "$want_mtdna" ]]; then
          echo "PASS  $label"
        else
          echo "FAIL  $label: medaka jobs $got_medaka (expected $want_medaka), mtdna_asm jobs $got_mtdna (expected $want_mtdna)"
          failed=1
        fi
        rm -rf "$work"
      done
    done
  done
done

exit "$failed"