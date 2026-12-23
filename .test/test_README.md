# Tests

These run automatically on every pull request and every push to `main`
(see `.github/workflows/ci.yaml`).

| Job | What it checks |
|---|---|
| Dry run | The workflow parses and the DAG builds for all 24 combinations of input (fastq / bam / mixed), assembler (flye / hifiasm), `polish` and `mtdna` true/false. It also checks that turning `polish` or `mtdna` off really removes those jobs. Runs `snakemake --lint` as advice only. |
| Unit tests | `rules/scripts/checksum.py` and `rules/scripts/plots.py`. |
| Integration | Runs the real tools on a tiny synthetic dataset (30 kb genome, one FASTQ and one BAM sample): checksums, BAM→FASTQ, DCS filtering, NanoStat, Flye and hifiasm, then checks the outputs. |

Medaka, purge_haplotigs, Kraken2, BUSCO, QUAST, MultiQC and MitoHiFi are only dry-run:
they need large databases, models or containers.

## Run locally

```bash
bash .test/dry_run.sh
pytest .test/unit
```