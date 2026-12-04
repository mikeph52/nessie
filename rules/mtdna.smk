MITO = config["mitohifi"]

rule mtdna_asm:
    input:
        fastq = "results/trim_adapters/{sample}_filtered.fastq.gz",
    output:
        mt_fasta = "results/mtdna/{sample}_mtdna.fasta",
        mt_gb    = "results/mtdna/{sample}_mtdna.gb",
    params:
        outdir       = "results/mtdna/{sample}",
        refdir       = "results/mtdna/{sample}/ref",
        container    = MITO["container"],
        species      = MITO["species"],
        email        = MITO["email"],
        min_length   = MITO.get("min_length", 14000),
        genetic_code = MITO.get("genetic_code", 2),
        genome_size  = MITO.get("genome_size", "17k"),
        min_aln_frac = MITO.get("min_aln_frac", 0.8),
        read_type    = config["flye"]["read_type"],
    threads: config["threads"]["mitohifi"]
    conda: "envs/mtdna.yaml"
    log: "logs/mtdna/{sample}.log"
    benchmark: "benchmarks/mtdna/{sample}.txt"
    shell:
        """
        PROJ=$PWD
        mkdir -p {params.refdir}
        echo "$(date): mtDNA assembly is starting (rules/mtdna.smk)..."

        # 1. Pull the MitoHiFi container once (skipped if it already exists)
        if [ ! -f {params.container} ]; then
            echo "$(date): Pulling MitoHiFi container..."
            mkdir -p $(dirname {params.container})
            singularity pull {params.container} \
                docker://ghcr.io/marcelauliano/mitohifi:master 2>> {log}
        fi

        # 2. Fetch the closest reference mitogenome from NCBI
        echo "$(date): Fetching reference mitogenome for {params.species}..."
        singularity exec --cleanenv -B $PROJ {params.container} \
            python /opt/MitoHiFi/src/findMitoReference.py \
                --species "{params.species}" \
                --email {params.email} \
                --outfolder {params.refdir} \
                --min_length {params.min_length} \
            >> {log} 2>&1

        REF_FA=$(ls {params.refdir}/*.fasta | head -n1)
        REF_GB=${{REF_FA%.fasta}}.gb
        if [ ! -s "$REF_FA" ] || [ ! -s "$REF_GB" ]; then
            echo "ERROR: no reference mitogenome downloaded" | tee -a {log}
            exit 1
        fi
        echo "$(date): Reference: $(basename $REF_FA .fasta)" | tee -a {log}

        # 3. Pull out mitochondrial reads
        echo "$(date): Mapping reads to reference mitogenome..."
        minimap2 -x map-ont -t {threads} "$REF_FA" {input.fastq} \
            > {params.outdir}/mito.paf 2>> {log}

        # keep reads with >= min_aln_frac aligned (filters NUMT-carrying nuclear reads)
        awk -v frac={params.min_aln_frac} \
            '{{al[$1]+=$4-$3; len[$1]=$2}} END{{for(r in al) if(al[r]/len[r]>frac) print r}}' \
            {params.outdir}/mito.paf > {params.outdir}/mito_ids.txt

        N=$(wc -l < {params.outdir}/mito_ids.txt)
        echo "$(date): $N mitochondrial reads found" | tee -a {log}
        if [ "$N" -eq 0 ]; then
            echo "ERROR: no mitochondrial reads found" | tee -a {log}
            exit 1
        fi

        seqkit grep -f {params.outdir}/mito_ids.txt {input.fastq} \
            -o {params.outdir}/mito_reads.fastq.gz 2>> {log}
        seqkit stats {params.outdir}/mito_reads.fastq.gz >> {log}

        # 4. Assemble them
        echo "$(date): Assembling mitochondrial reads with Flye..."
        flye {params.read_type} {params.outdir}/mito_reads.fastq.gz \
            --genome-size {params.genome_size} \
            --threads {threads} \
            --out-dir {params.outdir}/flye_mito \
            2>> {log}
        cat {params.outdir}/flye_mito/assembly_info.txt >> {log}

        # 5. Circularise, rotate and annotate with MitoHiFi
        echo "$(date): MitoHiFi is starting..."
        export SINGULARITYENV_APPEND_PATH=/opt/wrappers:/opt/MitoHiFi/src:/opt/cdhit
        export APPTAINERENV_APPEND_PATH=/opt/wrappers:/opt/MitoHiFi/src:/opt/cdhit

        cd {params.outdir}
        singularity exec --cleanenv -B $PROJ $PROJ/{params.container} \
            python /opt/MitoHiFi/src/mitohifi.py \
                -c $PROJ/{params.outdir}/flye_mito/assembly.fasta \
                -f $PROJ/$REF_FA \
                -g $PROJ/$REF_GB \
                -t {threads} \
                -o {params.genetic_code} \
                -a animal \
            >> $PROJ/{log} 2>&1
        cd $PROJ

        cp {params.outdir}/final_mitogenome.fasta {output.mt_fasta}
        cp {params.outdir}/final_mitogenome.gb    {output.mt_gb}

        echo "$(date): MitoHiFi completed."
        echo "$(date): mtDNA assembly completed."
        """
