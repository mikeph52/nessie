"""Unit tests for the Python scripts in rules/scripts/.

The scripts expect the `snakemake` object that Snakemake injects at run time,
so each test builds a small stand-in and runs the script with runpy.
"""
import gzip
import hashlib
import runpy
from pathlib import Path
from types import SimpleNamespace

import pytest

SCRIPTS = Path(__file__).resolve().parents[2] / "rules" / "scripts"


def run_script(name, **smk):
    return runpy.run_path(str(SCRIPTS / name), init_globals={"snakemake": SimpleNamespace(**smk)})


# ── checksum.py ──────────────────────────────────────────────────────

def checksum_job(tmp_path, infile):
    return dict(
        input=SimpleNamespace(fastq=str(infile)),
        output=SimpleNamespace(sha=str(tmp_path / "out.sha256")),
        log=[str(tmp_path / "out.log")],
    )


def test_checksum_valid_fastq_gz(tmp_path):
    fq = tmp_path / "s.fastq.gz"
    with gzip.open(fq, "wt") as fh:
        fh.write("@r1\nACGT\n+\n5555\n")
    run_script("checksum.py", **checksum_job(tmp_path, fq))

    expected = hashlib.sha256(fq.read_bytes()).hexdigest()
    assert (tmp_path / "out.sha256").read_text() == f"{expected}  {fq}\n"
    assert "gzip [OK]" in (tmp_path / "out.log").read_text()


def test_checksum_truncated_gz_fails(tmp_path):
    fq = tmp_path / "s.fastq.gz"
    with gzip.open(fq, "wt") as fh:
        fh.write("@r1\nACGT\n+\n5555\n" * 1000)
    data = fq.read_bytes()
    fq.write_bytes(data[: len(data) // 2])  # cut the file in half

    with pytest.raises(ValueError, match="Corrupt or truncated"):
        run_script("checksum.py", **checksum_job(tmp_path, fq))


def test_checksum_bam_skips_gzip_check(tmp_path):
    bam = tmp_path / "s.bam"
    bam.write_bytes(b"not really a bam")
    run_script("checksum.py", **checksum_job(tmp_path, bam))

    assert "Skipping gzip check" in (tmp_path / "out.log").read_text()
    assert (tmp_path / "out.sha256").exists()


# ── plots.py ─────────────────────────────────────────────────────────

QUAST = """Assembly\t{s}_dec
# contigs\t{contigs}
Total length\t{length}
N50\t{n50}
GC (%)\t41.2
"""

BUSCO = """# BUSCO version is: 5.8.0
	***** Results: *****

	C:92.5%[S:90.1%,D:2.4%],F:3.1%,M:4.4%,n:13335
"""

# Format as written by NanoStat 1.6
NANOSTAT = """General summary:
Mean read length:             3,223.5
Mean read quality:               20.0
Median read length:           3,297.0
Number of reads:                310.0
Read length N50:             25,000.0
Total bases:                999,297.0
"""


def test_plots_writes_png(tmp_path):
    pytest.importorskip("matplotlib")
    import matplotlib
    matplotlib.use("Agg")

    samples = ["sample1", "sample2"]
    quast, busco, nanostat = [], [], []
    for i, s in enumerate(samples):
        q = tmp_path / f"{s}_report.tsv"
        q.write_text(QUAST.format(s=s, contigs=100 + i, length=2_500_000_000, n50=15_000_000))
        b = tmp_path / f"{s}_busco.txt"
        b.write_text(BUSCO)
        n = tmp_path / f"{s}_NanoStats.txt"
        n.write_text(NANOSTAT)
        quast.append(str(q)); busco.append(str(b)); nanostat.append(str(n))

    out = tmp_path / "assembly_stats.png"
    result = run_script(
        "plots.py",
        input=SimpleNamespace(quast=quast, busco=busco, nanostat=nanostat),
        output=SimpleNamespace(plot=str(out)),
        config={"samples": samples},
    )
    assert out.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert result["read_n50_vals"] == [25.0, 25.0]      # kb, parsed from NanoStat
    assert result["n50_vals"] == [15.0, 15.0]           # Mb, parsed from QUAST
    assert result["busco_data"]["sample1"]["Complete"] == 92.5