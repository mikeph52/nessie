# Nessie: A de novo genome assembly workflow for animal species using long reads
[![Tests](https://github.com/mikeph52/nessie/actions/workflows/ci.yaml/badge.svg)](https://github.com/mikeph52/nessie/actions/workflows/ci.yaml)
[![Snakemake](https://img.shields.io/badge/snakemake-≥5.6.0-brightgreen.svg?style=flat)](https://snakemake.readthedocs.io)
[![Anaconda](https://img.shields.io/badge/Anaconda-44A833?logo=anaconda&logoColor=fff)](#)
[![Python](https://img.shields.io/badge/Python-3776AB?logo=python&logoColor=fff)](#)

## Introduction
This workflow supports sequecing data from both Oxford Nanopore and Pacbio HiFi sequencers, built with snakemake for maximum compatibility.
The pipeline is based on the one used in _De Novo Genome Assembly for an Endangered Lemur Using Portable Nanopore Sequencing in Rural Madagascar_ (Hauff et. all, 2025).

## Workflow
### Pipeline structure

```mermaid
flowchart TB
    subgraph PRE["Read preparation"]
        direction LR
        BAM(["BAM<br/>basecalled reads"]):::input
        FQ(["FASTQ.gz<br/>basecalled reads"]):::input
        CHK["Integrity check<br/><i>gzip -t, SHA-256</i>"]:::step
        SORT["BAM → FASTQ.gz<br/><i>samtools</i>"]:::step
        DCS["Remove DCS control reads<br/><i>minimap2, samtools</i>"]:::step
        RQC["Read QC<br/><i>NanoStat</i>"]:::qc
        BAM --> CHK
        FQ --> CHK
        CHK -- BAM --> SORT --> DCS
        CHK -- FASTQ --> DCS
        DCS --> RQC
    end

    subgraph NUC["Nuclear genome"]
        direction LR
        FLYE["Assembly<br/><i>Flye</i><br/>Nanopore"]:::step
        HIFI["Assembly<br/><i>hifiasm</i><br/>PacBio HiFi"]:::step
        MED["Polish<br/><i>Medaka</i>"]:::step
        PURGE["Remove haplotigs<br/><i>purge_haplotigs</i>"]:::step
        DEC["Decontamination<br/><i>Kraken2</i>"]:::step
        QC["Assembly QC<br/><i>QUAST, BUSCO,<br/>MultiQC, plots</i>"]:::qc
        GEN(["Genome assembly<br/><i>FASTA</i>"]):::output
        FLYE -- "polish: true" --> MED --> PURGE
        FLYE -- "polish: false" --> PURGE
        HIFI --> PURGE --> DEC --> QC --> GEN
    end

    subgraph MT["Mitochondrial genome (optional)"]
        direction LR
        REF["Fetch closest reference<br/>mitogenome<br/><i>MitoHiFi, NCBI</i>"]:::step
        PICK["Select mito reads<br/><i>minimap2, seqkit</i>"]:::step
        MTASM["Assemble<br/><i>Flye</i>"]:::step
        CIRC["Circularise and annotate<br/><i>MitoHiFi</i>"]:::step
        MTOUT(["mtDNA assembly<br/><i>FASTA + GenBank</i>"]):::output
        REF --> PICK --> MTASM --> CIRC --> MTOUT
    end

    subgraph K2["Custom Kraken2 database (optional)"]
        direction LR
        TAXA(["taxa.txt"]):::input
        BUILD["Download genomes and build database<br/><i>NCBI datasets, kraken2-build</i>"]:::step
        TAXA --> BUILD
    end

    PRE -- "filtered reads" --> NUC
    PRE -- "filtered reads" --> MT
    K2 -. "Kraken2 database" .-> NUC
    NUC ~~~ MT

    classDef input  fill:#DC5C4B,stroke:#B5473A,color:#ffffff
    classDef step   fill:#F0CF60,stroke:#C9A93F,color:#000000
    classDef qc     fill:#F6E3A1,stroke:#C9A93F,color:#000000
    classDef output fill:#7CC46F,stroke:#5A9A4F,color:#000000
    style PRE fill:#fafafa,stroke:#bbbbbb
    style NUC fill:#fafafa,stroke:#bbbbbb
    style MT  fill:#fafafa,stroke:#bbbbbb
    style K2  fill:#fafafa,stroke:#bbbbbb,stroke-dasharray: 5 5
```

### Project structure
```bash
.
├── config
│   └── config.yaml
├── dcs_reference.fasta
├── docs
│   ├── benchmarks.md
│   ├── CITATION.cff
│   ├── guide.md
│   ├── nessie_flowchart_no_label.png
│   └── nessie_flowchart.png
├── kraken2_db.sh
├── LICENSE
├── README.md
├── rules
│   ├── assembly.smk
│   ├── checksum.smk
│   ├── custom_k2_db.smk
│   ├── decontamination.smk
│   ├── envs
│   │   ├── assembly.yaml
│   │   ├── decontamination.yaml
│   │   ├── mtdna.yaml
│   │   ├── plots.yaml
│   │   ├── polish.yaml
│   │   ├── qc.yaml
│   │   ├── rm_haplotigs.yaml
│   │   └── trim_adapters.yaml
│   ├── mtdna.smk
│   ├── plots.smk
│   ├── polish.smk
│   ├── qc.smk
│   ├── rm_haplotigs.smk
│   ├── scripts
│   │   ├── checksum.py
│   │   ├── cleanup.sh
│   │   ├── plots.py
│   │   └── reset.sh
│   └── trim_adapters.smk
├── setup.sh
├── snakefile
└── workflow.sh
```	
## Quick start guide

### 1. Install conda

In order to run the workflow, conda must be installed. You can download conda from the [official site](https://docs.conda.io/projects/conda/en/stable/user-guide/install/index.html#regular-installation).

_For more information, visit [Setup & usage guide](https://github.com/mikeph52/nessie/blob/main/docs/guide.md#1-conda)_

### 2. Clone workflow

Clone the repository or download from [releases](https://github.com/mikeph52/nessie/releases).

```bash
git clone https://github.com/mikeph52/nessie.git
```
### 3. Run setup.sh 

Run `setup.sh` and follow instructions.

```bash
./setup.sh
# or
bash setup.sh
```

### 4. Configure workflow

Configure workflow settings in `config.yaml`:

**Workflow parameters:**

| Parameter | Description |
|---|---|
| assembler | Select assembler |
| polish | Enable polishing (only for ONT reads) |
| genome_size | Estimated genome size (exact number) |
| threads | Number of threads used by tools |
| flye.read_type | Sequencer type for Flye |
| busco.lineage | Lineage from OrthoDB for BUSCO |
| busco.mode | BUSCO mode |
| medaka.model | Basecaller model |
| kraken2.db | Kraken 2 DB destination |
| mtdna | Enable mtDNA assembly with MitoHiFi (`true`/`false`, default `true`) |

### 5. Run workflow

Run workflow directly with snakemake or with the Slurm workflow manager, in a HPC System setting, _see more [here](https://github.com/mikeph52/nessie/blob/main/docs/guide.md#execution-with-slurm)_:

```bash
# run directly
snakemake -j 20
# run with SLURM
sbatch workflow.sh
```

_For more information, visit [Setup & usage guide](docs/guide.md)_

## Changelog
_Changelog starts from the first public version (v.0.18.1, 1/6/2026)_
### Version 0.27.1 (23/12/2026)
- Add `mtdna` flag in config.yaml to turn the mtDNA assembly on or off.
- `polish` and `mtdna` now accept true/false/yes/no in any case, also with `--config`.
- Fix issue (https://github.com/mikeph52/nessie/issues/36).
- Minor bugs fixed.

### Version 0.26.1 (20/12/2026)
- Fix issue (https://github.com/mikeph52/nessie/issues/32).
- Fix issue (https://github.com/mikeph52/nessie/issues/30).
- Fix issue (https://github.com/mikeph52/nessie/issues/33).
- Add testing, issue (https://github.com/mikeph52/nessie/issues/25).
- Fix conda depedencies issues.
- Fix setup.sh critical bug.
- Fix reset.sh and cleanup.sh.
- Minor bugs fixed.

### Version 0.25.1 (5/12/2026)
- Add mtDNA assembly workflow.
- Fix bug in trim_adapters.smk.
- Fix issue (https://github.com/mikeph52/nessie/issues/24).
- Fix issue (https://github.com/mikeph52/nessie/issues/26).
- Fix issue (https://github.com/mikeph52/nessie/issues/27).
- Fix issue (https://github.com/mikeph52/nessie/issues/28).
- Fix issue (https://github.com/mikeph52/nessie/issues/30).

### Version 0.24.1 (27/9/2026)
- Add SHA-256 checksum integrity check (https://github.com/mikeph52/nessie/issues/20).
- Add polish flag in config.yaml.
- Remove unused rules.
- Minor bugs fixed.

### Version 0.23.1 (5/9/2026)
- Fix issue (https://github.com/mikeph52/nessie/issues/17).
- Fix issue (https://github.com/mikeph52/nessie/issues/18).

### Version 0.22.2 (31/7/2026)
- Fix issue (https://github.com/mikeph52/nessie/issues/15).
  
### Version 0.22.1 (31/7/2026)
- Fix issue (https://github.com/mikeph52/nessie/issues/11).
- Fix issue (https://github.com/mikeph52/nessie/issues/12).
- Fix issue (https://github.com/mikeph52/nessie/issues/10).
- Add cleanup script.
- Add filtering DCS fasta.
- Add final assembly plots.

### Version 0.21.1 (25/6/2026)
- Fix java memory bug on BUSCO.
- Change default basecaller model.

### Version 0.20.2 (12/6/2026)
- Minor benchmarking bugs fixed in qc.smk.

### Version 0.20.1 (12/6/2026)
- Command `benchmark:` added to every `rule.smk` to capture resources.
- Banner logo added.
- Success and error warning message added.
- correct multiQC formatting issues.
- Minor bugs fixed.

### Version 0.19.1 (7/6/2026)
- Fix issue (https://github.com/mikeph52/nessie/issues/8).

### Version 0.18.1 (1/6/2026)
- Old rm_haplotigs.smk removed.
- Fixed automatic coverage cutoff computation.
- Formatting issues fixed.
- Fixed medaka version in conda env.

## Tests & Benchmarks
The workflow has been tested and used on these assemblies so far:
- **_Clonostachys chloroleuca_ strain Cc878**
- **_Eulemur rufifrons_**
- **_Alexandromys oeconomus_**
- **_Stenella coeruleoalba_**
- **_Ziphius cavirostris_**
- **_Hippospongia sp._**

For the results of each run, visit [_Benchmarks & Results_](docs/benchmarks.md).

## Citation

If you use Nessie in your research, please cite it:

> Filippakis, M. (2026). *Nessie: A de novo genome assembly workflow for animal species using long reads* (Version 0.27.1) [Computer software]. https://github.com/mikeph52/nessie

```bibtex
@software{filippakis_nessie_2026,
  author  = {Filippakis, Mike},
  title   = {Nessie: A de novo genome assembly workflow for animal species using long reads},
  version = {0.27.1},
  year    = {2026},
  url     = {https://github.com/mikeph52/nessie},
  license = {GPL-3.0}
}
```

The citation metadata is also in [CITATION.cff](docs/CITATION.cff); GitHub's **"Cite this repository"** button uses it.

Nessie is a wrapper around several published tools. Please also cite the tools you used:
Flye, Medaka, purge_haplotigs, Kraken2, BUSCO, QUAST, NanoStat, MultiQC, minimap2, SAMtools, seqkit, MitoHiFi and Snakemake.

## Acknowledgements

All data used for the development of this workflow were provided by the
**Institute of Marine Biology, Biotechnology and Aquaculture (IMBBC)**
of the **Hellenic Centre for Marine Research (HCMR)**, Heraklion, Crete.
This workflow was developed and executed on the **Zorbas HPC** infrastructure of IMBBC-HCMR (Zafeiropoulos et al., 2021).

## References

- Hauff, L., Rasoanaivo, N.E., Razafindrakoto, A., Ravelonjanahary, H., Wright, P.C., Rakotoarivony, R. and Bergey, C.M. (2025), De Novo Genome Assembly for an Endangered Lemur Using Portable Nanopore Sequencing in Rural Madagascar. Ecol Evol, 15: e70734. [https://doi.org/10.1002/ece3.70734](https://doi.org/10.1002/ece3.70734)

- Kolmogorov, M., Yuan, J., Lin, Y. et al. Assembly of long, error-prone reads using repeat graphs. Nat Biotechnol 37, 540–546 (2019). https://doi.org/10.1038/s41587-019-0072-8

- Cheng, H., Asri, M., Lucas, J., Koren, S., Li, H. (2024) Scalable telomere-to-telomere assembly for diploid and polyploid genomes with double graph. Nat Methods, 21:967-970. https://doi.org/10.1038/s41592-024-02269-8

- Tegenfeldt F., Kuznetsov D., Manni M., Berkeley M., Zdobnov E.M., Kriventseva E.V. OrthoDB and BUSCO update: annotation of orthologs with wider sampling of genomes.  Nucleic Acids Research, Volume 53, Issue D1, 6 January 2025, Pages D516–D522, https://doi.org/10.1093/nar/gkae987

- Alla Mikheenko, Vladislav Saveliev, Pascal Hirsch, Alexey Gurevich,
WebQUAST: online evaluation of genome assemblies,
Nucleic Acids Research (2023) 51 (W1): W601–W606. doi: 10.1093/nar/gkad406
First published online: May 17, 2023

- Wood, D.E., Lu, J. & Langmead, B. Improved metagenomic analysis with Kraken 2. Genome Biol 20, 257 (2019). https://doi.org/10.1186/s13059-019-1891-0

- Shen, Wei, BotondSipos, and LiuyangZhao. 2024. “SeqKit2: A Swiss Army Knife for Sequence and Alignment Processing.” iMeta3, e191. https://doi.org/10.1002/imt2.191

- Roach, M.J., Schmidt, S.A. & Borneman, A.R. Purge Haplotigs: allelic contig reassignment for third-gen diploid genome assemblies. BMC Bioinformatics 19, 460 (2018). https://doi.org/10.1186/s12859-018-2485-7

- Wick RR, Judd LM, Gorrie CL, Holt KE. Completing bacterial genome assemblies with multiplex MinION sequencing. Microb Genom. 2017;3(10):e000132. Published 2017 Sep 14. doi:10.1099/mgen.0.000132

- Danecek P, Bonfield JK, Liddle J, Marshall J, Ohan V, Pollard MO, Whitwham A, Keane T, McCarthy SA, Davies RM, Li H, Twelve years of SAMtools and BCFtools, GigaScience (2021) 10(2) giab008 [33590861]

- Philip Ewels, Måns Magnusson, Sverker Lundin, Max Käller, MultiQC: summarize analysis results for multiple tools and samples in a single report, Bioinformatics, Volume 32, Issue 19, October 2016, Pages 3047–3048, https://doi.org/10.1093/bioinformatics/btw354

- O’Leary NA, Cox E, Holmes JB, Anderson WR, Falk R, Hem V, Tsuchiya MTN, Schuler GD, Zhang X, Torcivia J, Ketter A, Breen L, Cothran J, Bajwa H, Tinne J, Meric PA, Hlavina W, Schneider VA. Exploring and retrieving sequence and metadata for species across the tree of life with NCBI Datasets. Sci Data. 2024 Jul 5;11(1):732. doi: 10.1038/s41597-024-03571-y. PMID: 38969627; PMCID: PMC11226681.

- Wouter De Coster, Svenn D’Hert, Darrin T Schultz, Marc Cruts, Christine Van Broeckhoven, NanoPack: visualizing and processing long-read sequencing data, Bioinformatics, Volume 34, Issue 15, August 2018, Pages 2666–2669, https://doi.org/10.1093/bioinformatics/bty149

- Haris Zafeiropoulos, Anastasia Gioti, Stelios Ninidakis, Antonis Potirakis, Savvas Paragkamian, Nelina Angelova, Aglaia Antoniou, Theodoros Danis, Eliza Kaitetzidou, Panagiotis Kasapidis, Jon Bent Kristoffersen, Vasileios Papadogiannis, Christina Pavloudi, Quoc Viet Ha, Jacques Lagnel, Nikos Pattakos, Giorgos Perantinos, Dimitris Sidirokastritis, Panagiotis Vavilis, Georgios Kotoulas, Tereza Manousaki, Elena Sarropoulou, Costas S Tsigenopoulos, Christos Arvanitidis, Antonios Magoulas, Evangelos Pafilis, 0s and 1s in marine molecular research: a regional HPC perspective, GigaScience, Volume 10, Issue 8, August 2021, giab053, https://doi.org/10.1093/gigascience/giab053
