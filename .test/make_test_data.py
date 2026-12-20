#!/usr/bin/env python3
"""Generate a tiny, deterministic long-read dataset for CI.

Writes:
  data/sample1.fastq.gz   reads sampled from a random 30 kb "genome"
  data/sample2.fastq      same kind of reads (CI turns it into an unaligned BAM)
  data/dcs_reference.fasta copied from the repo root

A few reads in each sample are the DCS control sequence, so the CI run can
check that filter_dcs really removes them.
"""
import gzip
import random
import shutil
import sys
from pathlib import Path

SEED = 52
GENOME_LEN = 30_000
N_READS = 300
N_DCS_READS = 10


def read_fasta(path):
    seq = []
    with open(path) as fh:
        for line in fh:
            if not line.startswith(">"):
                seq.append(line.strip())
    return "".join(seq)


def revcomp(s):
    return s[::-1].translate(str.maketrans("ACGTacgt", "TGCAtgca"))


def make_reads(rng, genome, dcs, prefix):
    reads = []
    for i in range(N_READS):
        length = rng.randint(1_500, 5_000)
        start = rng.randint(0, len(genome) - length)
        seq = genome[start:start + length]
        if rng.random() < 0.5:
            seq = revcomp(seq)
        reads.append((f"{prefix}_read{i}", seq))
    for i in range(N_DCS_READS):
        reads.append((f"{prefix}_dcs{i}", dcs))
    rng.shuffle(reads)
    return reads


def write_fastq(handle, reads):
    for name, seq in reads:
        handle.write(f"@{name}\n{seq}\n+\n{'5' * len(seq)}\n")


def main(repo_root="."):
    root = Path(repo_root)
    data = root / "data"
    data.mkdir(exist_ok=True)
    shutil.copy(root / "dcs_reference.fasta", data / "dcs_reference.fasta")

    rng = random.Random(SEED)
    genome = "".join(rng.choice("ACGT") for _ in range(GENOME_LEN))
    dcs = read_fasta(root / "dcs_reference.fasta")

    with gzip.open(data / "sample1.fastq.gz", "wt") as fh:
        write_fastq(fh, make_reads(rng, genome, dcs, "s1"))
    with open(data / "sample2.fastq", "w") as fh:
        write_fastq(fh, make_reads(rng, genome, dcs, "s2"))

    print(f"Wrote test data to {data}/")


if __name__ == "__main__":
    main(*sys.argv[1:])