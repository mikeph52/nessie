#!/usr/bin/env bash
# Dry-run the whole workflow for every combination of input type, assembler
# and polishing. Catches syntax errors, broken rule wiring and missing
# inputs without installing any bioinformatics tools.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
failed=0

for inputs in fastq bam mixed; do
  for assembler in flye hifiasm; do
    for polish in true false; do
      work="$(mktemp -d)"
      cp -r "$REPO"/. "$work"/
      rm -rf "$work/data" "$work/.snakemake" && mkdir "$work/data"

      case "$inputs" in
        fastq) touch "$work/data/sample1.fastq.gz" "$work/data/sample2.fastq.gz" ;;
        bam)   touch "$work/data/sample1.bam"      "$work/data/sample2.bam" ;;
        mixed) touch "$work/data/sample1.fastq.gz" "$work/data/sample2.bam" ;;
      esac

      label="inputs=$inputs assembler=$assembler polish=$polish"
      if (cd "$work" && snakemake --dry-run --quiet rules \
            --configfile .test/config.yaml \
            --config assembler="$assembler" polish="$polish" > dry_run.log 2>&1); then
        echo "PASS  $label"
      else
        echo "FAIL  $label"
        cat "$work/dry_run.log"
        failed=1
      fi
      rm -rf "$work"
    done
  done
done

exit "$failed"