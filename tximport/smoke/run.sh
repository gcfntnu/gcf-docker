#!/usr/bin/env bash
# Smoke test of gcfntnu/tximport:<tag> with the scripts of gcf-workflows' rules on the `tximport` key, on the synthetic
# Salmon fixture of a gcf-workflows checkout (rnaseq/.tests/fixture), as a non-root user on a read-only root
# filesystem (as Apptainer runs them). Writes every table the tximport rules make, links a transcriptome with
# tximeta and imports with it, runs small RNA's VSN and the featureCounts quant script on synthetic counts.
# Usage: tximport/smoke/run.sh <tag> <gcf-workflows checkout> [output directory, kept]
# The transcriptome for tximeta is rebuilt with the fixture's own generator (gcfntnu/scanpy) and indexed with
# gcfntnu/salmon:1.7.0, the versions that made the fixture.
set -euo pipefail
tag=$1; gcf=$(cd "$2" && pwd); out=${3:-}
work=${out:-$(mktemp -d)}; mkdir -p "$work"; work=$(cd "$work" && pwd)
[ -n "$out" ] || trap 'rm -rf "$work"' EXIT
fx=$gcf/rnaseq/.tests/fixture
run() { local image=$1; shift; docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp --read-only --tmpfs /tmp \
  -v "$gcf:$gcf:ro" -v "$work:$work" -w "$work" "$image" "$@"; }
tx() { run "gcfntnu/tximport:$tag" Rscript "$@"; }
rq=$gcf/rnaseq/rules/quant/scripts
libs="$fx/salmon/L1/quant.sf $fx/salmon/L2/quant.sf $fx/salmon/L3/quant.sf $fx/salmon/L4/quant.sf"

# salmon_tximport, then every tximport2csv.R type a tximport rule passes (and the scaled-gene types, which no rule passes yet)
tx "$rq/tximport.R" $libs --txinfo "$fx/transcripts.tsv" -t salmon -o "$work/transcriptome_salmon.rds"
awk -F'\t' 'NR == 1 {print "gene_id\tgene_name\tgene_biotype"; next} !seen[$2]++ {print $2 "\t" ($2 == "SYNG0002" ? "" : $2) "\tNA"}' \
  "$fx/transcripts.tsv" > "$work/genes.tsv"
for type in gene gene_tpm gene_length gene_tpm_scaled gene_tpm_length_scaled gene_vst gene_rlog tx tx_tpm tx_vst tx_rlog; do
  tx "$rq/tximport2csv.R" --type $type --output "$work/$type.tsv" "$work/transcriptome_salmon.rds"
done
tx "$rq/tximport2csv.R" --type gene_info --geneinfo "$work/genes.tsv" --output "$work/gene_info.tsv" "$work/transcriptome_salmon.rds"
tx "$rq/tximport2csv.R" --type tx_info --txinfo "$fx/transcripts.tsv" --output "$work/tx_info.tsv" "$work/transcriptome_salmon.rds"

# gcfdb's linked transcriptome (salmon_index_tximeta) and salmon_tximeta
run gcfntnu/scanpy:1.12.3-1 python "$fx/make_fixture.py" "$work/ref" > /dev/null
run gcfntnu/salmon:1.7.0 salmon index -t "$work/ref/transcripts.fa" -i "$work/index/salmon" -p 2 > "$work/salmon_index.log" 2>&1
tx "$gcf/gcfdb/scripts/make_linked_txome.R" --index "$work/index/salmon/info.json" --cachedir "$work/cache" \
  --transcriptome "$work/ref/transcripts.fa" --organism homo_sapiens --gtf "$work/ref/genes.gtf" --source GCF_ensembl \
  --release 116 --assembly GRCh38 -o "$work/index/salmon/tximeta.json"
printf 'Sample_ID\tR1\tgroup\nL1\tL1_R1.fastq.gz\ta\nL2\tL2_R1.fastq.gz\ta\nL3\tL3_R1.fastq.gz\tb\nL4\tL4_R1.fastq.gz\tb\n' > "$work/sample_info.tsv"
tx "$rq/tximeta.R" $libs --sample-info "$work/sample_info.tsv" --txome "$work/index/salmon/tximeta.json" \
  --cachedir "$work/cache" -t salmon -o "$work/tximeta_salmon.rds"

# small RNA's unitas_mirna_vsn (rlog below 51 samples, VST above), on synthetic miRNA counts
awk 'BEGIN {srand(1); printf "mirna"; for (j = 1; j <= 60; j++) printf "\tS%d", j; print "";
            for (i = 1; i <= 40; i++) {printf "hsa-miR-%d", i; for (j = 1; j <= 60; j++) printf "\t%d", int(rand() * 50 * i); print ""}}' > "$work/mirna60.tsv"
cut -f1-7 "$work/mirna60.tsv" > "$work/mirna6.tsv"
for n in 6 60; do tx "$gcf/smallrna/rules/quant/scripts/mirna_vsn.R" --input "$work/mirna$n.tsv" --output "$work/mirna${n}_vsd.tsv"; done

# featurecounts_quant on synthetic featureCounts tables (one per library, as rule featurecounts writes them)
for lib in L1 L2 L3 L4; do
  mkdir -p "$work/fc/$lib"
  { echo "# Program:featureCounts v2.0.1; synthetic"; printf 'Geneid\tChr\tStart\tEnd\tStrand\tLength\t%s.bam\n' $lib
    awk -F'\t' 'FNR == NR {gene[$1] = $2; next} FNR > 1 {g = gene[$1]; n[g] += $5; if ($2 > len[g]) len[g] = $2}
         END {for (g in n) print g "\tchrS\t1\t" len[g] "\t+\t" len[g] "\t" int(n[g])}' "$fx/transcripts.tsv" "$fx/salmon/$lib/quant.sf" | sort -k1,1
  } > "$work/fc/$lib/counts.txt"
done
tx "$rq/gene_quant.R" $work/fc/L*/counts.txt -o "$work/fc/featurecounts" -t featurecounts --output-tpm --gene-info "$work/genes.tsv" -v > /dev/null

for f in transcriptome_salmon.rds gene.tsv tx_tpm.tsv gene_vst.tsv tx_rlog.tsv gene_info.tsv tx_info.tsv index/salmon/tximeta.json tximeta_salmon.rds mirna6_vsd.tsv mirna60_vsd.tsv fc/featurecounts.gene.quant fc/featurecounts.gene.tpm; do
  test -s "$work/$f" || { echo "missing or empty: $f" >&2; exit 1; }
done
echo "smoke ok: gcfntnu/tximport:$tag"
