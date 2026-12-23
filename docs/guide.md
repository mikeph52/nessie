# Setup Guide & Usage

## System requirements
The workflow works mainly on **Linux x86-64 HPC** systems. It's currently being tested on a macOS system with M4 ARM CPU.

The total resources needed are based on the size of the data and the genome that is been analyzed.

**Recomended specs**

- GNU Linux 64 bit
- x86-64 CPU Architecture, Min: 32 Cores
- A lot of RAM, Min: 120GB
- Slurm Workload Manager 

Some recomended options on threads:
(These are the default settings in `config.yaml` based on the _Stenella coeruleoalba_)

| Tool | Threads |
|------|---------|
| samtools | 16 |
| flye | 32 |
| hifiasm | 32 |
| medaka | 16 |
| purge_haplotigs | 16 |
| kraken2 | 16 |
| nanostat | 8 |
| quast | 8 |
| busco | 16 |
| multiqc | 8 |
| mitohifi | 16 |

### Depedencies
- **Flye**
- **Hifiasm**
- **Medaka**
- **Purge_haplotigs**
- **Nanostat**
- **QUAST**
- **BUSCO**
- **multiQC**
- **Kraken 2**
- **Seqkit**
- **Samtools**
- **mitoHiFi**
- **NCBI Datasets** (_Optional_)


## Installation
### 1. Conda
In order to run the workflow, conda must be installed. Bellow are the full steps for installing and setup conda and bioconda for Linux machines. If you want to experiment with other configurations and distros, [here are the instructions](https://docs.conda.io/projects/conda/en/stable/user-guide/install/index.html#regular-installation).

_Taken from the official conda documentation._

**Download the installer**:
- Miniconda installer for Linux --> [link](https://docs.anaconda.com/miniconda/)
- Anaconda Distribution installer for Linux --> [link](https://www.anaconda.com/download/)
- Miniforge installer for Linux --> [link](https://conda-forge.org/download/)

**Verify your installer hashes** --> [link](https://docs.conda.io/projects/conda/en/stable/user-guide/install/index.html#hash-verification)

**Run this command**:
```bash
bash <conda-installer-name>-latest-Linux-x86_64.sh
```
`conda-installer-name` will be one of "Miniconda3", "Anaconda", or "Miniforge3".

Then follow instructions on screen.

**Verify installation with**:
```bash
conda list
```
**Setup Bioconda**:

To add the bioconda channel on `~/.condarc` file, run the following in the correct order:
```bash
conda config --add channels bioconda
conda config --add channels conda-forge
conda config --set channel_priority strict
```

Even if you have a previous bioconda setup, it is recommended to re-run these commands.
### 2. Setup workflow

**Download the repository**:
You can simply `git clone` the repo, or download it manually from GitHub or the new GitHub CLI app.
```bash
git clone https://github.com/mikeph52/nessie.git
```
**Run setup.sh from inside the folder**:
```bash
./setup.sh
# or
bash setup.sh
```
Follow instructions. The `setup.sh` script enables you to rename the folder to your liking, creates importand project folders, checks for an existent conda installation and installs snakemake if it's not installed.

Here's an example of the script:
```
-------------------------------------
|              Nessie               |
|De novo assembly snakemake workflow|
|         by mikeph52, 2026         |
-------------------------------------
Enter project name: pseudomonas_syringae
The following changes will happen:
 - Name project pseudomonas_syringae
 - Create directories: data/ logs/ results/
 - Create subfolders on: data/ results/
 - Check conda availability
 - Install snakemake if it is not installed
 - Move setup.sh to scripts/
Continue? (Y/N): 
```
### 3. Reset installation
If you want to revert changes made by the `setup.sh` script, run the `reset.sh` inside the `scripts/` folder.

## Usage
### Workflow configuration
All settings and configuration is managed from the [config.yaml](config/config.yaml), found in the `config/` folder. Inside the config file there are 5 sections:

- **Samples**
Load your .BAM files here.

```yaml
samples: #.BAM files
  - sample1
  - sample2
  # etc
```
- **Assembler**

Select the assembler to use on the assembly between **Flye** for Nanopore reads and **Hifiasm** for PacBio HiFi reads.
```yaml
assembler: flye #flye or hifiasm
```

- **Genome size**

Enter the genome size of the organism. It's required for **Flye** and **QUAST** to run.
```yaml
genome_size: "500m"
```

- **Polishing**

Enable polishing if using Flye for the assembly. It is not necessary for PacBio data.

```yaml
polish: true #if HiFi ,set to false
```

- **mtDNA assembly**

```mermaid
flowchart TD
    A["Filtered reads<br/>{sample}_filtered.fastq.gz"] --> B["Pull MitoHiFi container<br/>skipped if .sif exists"]
    B --> C["Fetch reference mitogenome<br/>findMitoReference.py (NCBI)"]
    C -->|no reference| X1["exit 1"]
    C --> D["Map reads to reference<br/>minimap2 -x map-ont"]
    D --> E["Keep mitochondrial reads<br/>aligned fraction > 0.8, seqkit grep"]
    E -->|no mito reads| X2["exit 1"]
    E --> F["Assemble with Flye<br/>--genome-size 17k"]
    F --> G["Circularise and annotate<br/>mitohifi.py -o 2"]
    G --> H["Final mitogenome<br/>{sample}_mtdna.fasta + .gb"]

    classDef container fill:#EEEDFE,stroke:#534AB7,color:#3C3489
    classDef conda fill:#E1F5EE,stroke:#0F6E56,color:#085041
    classDef fail fill:#FCEBEB,stroke:#A32D2D,color:#791F1F
    class B,C,G container
    class D,E,F conda
    class X1,X2 fail
``` 
Assemble the mitochondrial genome of each sample with MitoHiFi. This step is on by default. Turn it off if you don't need the mitogenome, or if Singularity/Apptainer isn't available on your system:

```yaml
polish: true #if HiFi ,set to false
mtdna: true  # mtDNA assembly with MitoHiFi; set to false to skip it
```

You can also skip it for a single run without editing the config:

```bash
snakemake --use-conda --cores 16 --config mtdna=false
```

When `mtdna: true`, fill in the `mitohifi` section of `config.yaml`:

| Parameter | Description |
|---|---|
| container | Path to the MitoHiFi Singularity image (pulled automatically if missing) |
| species | Closest relative with a published mitogenome, used to fetch the reference from NCBI |
| email | Your email, required by NCBI Entrez |
| min_length | Minimum length of the reference mitogenome |
| genetic_code | NCBI genetic code (2 = vertebrate mitochondrial) |
| genome_size | Expected mitogenome size for Flye, e.g. `"17k"` |
| min_aln_frac | Minimum fraction of a read that must align to the reference to count as mitochondrial |

When `mtdna: false`, the `mitohifi` section is ignored, and you can delete it.

- **Threads**

Select the threads for each tool, depending on the available resources and the 

```yaml
threads:
  samtools: 16
  porechop: 16
  flye: 32
# . . . 
```

- **Tools arguments**
Here you can add additional arguments for the tools in this workflow.

```yaml
flye:
  read_type: "--nano-hq"    # --nano-raw # --nano-hq # --pacbio-raw # --pacbio-hifi
  extra_args: ""

busco:
  lineage: "fungi_odb10" # example for S.cerevisiae
  mode: "genome"
  extra_args: ""
# . . . 
```

### Execution with Slurm
To execute the workflow in an HPC System with the Slurm workflow manager installed, execute the `workflow.sh` script.
```bash
sbatch workflow.sh
```
### Manual execution
Inside the project folder, run the following:
```bash
snakemake -j 20 # select the cores you need
```

## Tests

These run automatically on every pull request and every push to `main`
(see `.github/workflows/ci.yaml`).

| Job | What it checks |
|---|---|
| Dry run | The workflow parses and the DAG builds for all 24 combinations of input (fastq / bam / mixed), assembler (flye / hifiasm), `polish` and `mtdna` true/false. It also checks that turning `polish` or `mtdna` off really removes those jobs. Runs `snakemake --lint` as advice only. |
| Unit tests | `rules/scripts/checksum.py` and `rules/scripts/plots.py`. |
| Integration | Runs the real tools on a tiny synthetic dataset (30 kb genome, one FASTQ and one BAM sample): checksums, BAM→FASTQ, DCS filtering, NanoStat, Flye and hifiasm, then checks the outputs. |

Medaka, purge_haplotigs, Kraken2, BUSCO, QUAST, MultiQC and MitoHiFi are only dry-run:
they need large databases, models or containers.

### Run locally

```bash
bash .test/dry_run.sh
pytest .test/unit
```