#!/usr/bin/env python3
"""Check the outputs of the CI integration run (see .github/workflows/ci.yaml)."""
import gzip
import hashlib
import sys
from pathlib import Path

GENOME_LEN = 30_000          # must match make_test_data.py
N_READS, N_DCS_READS = 300, 10
SAMPLES = ["sample1", "sample2"]

errors = []


def check(cond, msg):
    print(("ok    " if cond else "FAIL  ") + msg)
    if not cond:
        errors.append(msg)


def fastq_names(path):
    with gzip.open(path, "rt") as fh:
        return [line[1:].split()[0] for i, line in enumerate(fh) if i % 4 == 0]


def fasta_length(path):
    with open(path) as fh:
        return sum(len(l.strip()) for l in fh if not l.startswith(">"))


for s in SAMPLES:
    # checksum
    sha = Path(f"results/checksums/{s}.sha256")
    check(Path(f"results/checksums/{s}_integrity.ok").exists(), f"{s}: integrity flag written")
    if sha.exists():
        digest, fname = sha.read_text().split()
        check(digest == hashlib.sha256(Path(fname).read_bytes()).hexdigest(), f"{s}: sha256 matches input")
    else:
        check(False, f"{s}: sha256 file exists")

    # DCS filtering
    reads = fastq_names(f"results/trim_adapters/{s}_filtered.fastq.gz")
    check(not any("_dcs" in r for r in reads), f"{s}: all DCS reads removed")
    check(len(reads) == N_READS, f"{s}: {len(reads)} reads kept after DCS filter (expected {N_READS})")

    # NanoStat
    for stage in ("raw", "filtered"):
        stats = Path(f"results/qc/nanostat/{s}_{stage}/NanoStats.txt")
        check(stats.exists() and "Read length N50" in stats.read_text(), f"{s}: NanoStat {stage} report")

# BAM -> FASTQ conversion for sample2
check(len(fastq_names("results/sort_bam/sample2.fastq.gz")) == N_READS + N_DCS_READS,
      "sample2: BAM converted to FASTQ with all reads")

# assemblies of the 30 kb test genome
for asm in ("flye", "hifiasm"):
    fa = Path(f"results/assembly/{asm}/sample1_assembly.fasta")
    length = fasta_length(fa) if fa.exists() else 0
    check(0.9 * GENOME_LEN <= length <= 1.1 * GENOME_LEN,
          f"{asm}: assembly length {length:,} bp is within 10% of {GENOME_LEN:,} bp")

if errors:
    sys.exit(f"\n{len(errors)} check(s) failed")
print("\nAll output checks passed")