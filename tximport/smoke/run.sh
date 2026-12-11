#!/usr/bin/env bash
# Smoke test of gcfntnu/tximport:<tag> with the scripts of gcf-workflows' rules on the `tximport` key, on the synthetic
# Salmon fixture of a gcf-workflows checkout (rnaseq/.tests/fixture), as a non-root user on a read-only root
# filesystem (as Apptainer runs them). Writes every table the tximport rules make (the Salmon and the Terminus import),
# runs small RNA's VSN and the featureCounts quant script on synthetic counts, and checks that every output exists and
# is not empty.
# Usage: tximport/smoke/run.sh <tag> <gcf-workflows checkout> [new output directory, kept]
# Run it as a non-root user: the containers run as the caller.
set -euo pipefail
[ "$(id -u)" != 0 ] || { echo "run as a non-root user: the containers run as the caller" >&2; exit 1; }
tag=$1; gcf=$(cd "$2" && pwd); out=${3:-}
if [ -n "$out" ]; then
  mkdir -p "$(dirname "$out")"
  mkdir "$out" 2> /dev/null || { echo "$out exists: give a new output directory" >&2; exit 1; }
  work=$(cd "$out" && pwd)
else
  work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
fi
fx=$gcf/rnaseq/.tests/fixture
run() { local image=$1; shift; docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp --read-only --tmpfs /tmp \
  -v "$gcf:$gcf:ro" -v "$work:$work" -w "$work" "$image" "$@"; }
tx() { run "gcfntnu/tximport:$tag" Rscript "$@"; }
rq=$gcf/rnaseq/rules/quant/scripts
libs=("$fx/salmon/L1/quant.sf" "$fx/salmon/L2/quant.sf" "$fx/salmon/L3/quant.sf" "$fx/salmon/L4/quant.sf")
expected=()

# salmon_tximport, then every tximport2csv.R type a tximport rule passes (and the scaled-gene types, which no rule passes yet)
tx "$rq/tximport.R" "${libs[@]}" --txinfo "$fx/transcripts.tsv" -t salmon -o "$work/transcriptome_salmon.rds"
awk -F'\t' 'NR == 1 {print "gene_id\tgene_name\tgene_biotype"; next} !seen[$2]++ {print $2 "\t" ($2 == "SYNG0002" ? "" : $2) "\tNA"}' \
  "$fx/transcripts.tsv" > "$work/genes.tsv"
for type in gene gene_tpm gene_length gene_tpm_scaled gene_tpm_length_scaled gene_vst gene_rlog tx tx_tpm tx_vst tx_rlog; do
  tx "$rq/tximport2csv.R" --type "$type" --output "$work/$type.tsv" "$work/transcriptome_salmon.rds"; expected+=("$type.tsv")
done
tx "$rq/tximport2csv.R" --type gene_info --geneinfo "$work/genes.tsv" --output "$work/gene_info.tsv" "$work/transcriptome_salmon.rds"
tx "$rq/tximport2csv.R" --type tx_info --txinfo "$fx/transcripts.tsv" --output "$work/tx_info.tsv" "$work/transcriptome_salmon.rds"
expected+=(transcriptome_salmon.rds gene_info.tsv tx_info.tsv)

# terminus_tximport and tximport_terminus_info, on a synthetic tx2terminus table as terminus_tx2terminus writes it
# (transcript_id, terminus_id, gene_id): SYNG0001's two isoforms collapsed into NewTr0, SYNG0006's three into NewTr1
awk -F'\t' 'NR == 1 {print "transcript_id\tterminus_id\tgene_id"; next}
     {t = ($2 == "SYNG0001") ? "NewTr0" : ($2 == "SYNG0006") ? "NewTr1" : $1; print $1 "\t" t "\t" $2}' "$fx/transcripts.tsv" > "$work/tx2terminus.tsv"
tx "$rq/tximport.R" "${libs[@]}" --txinfo "$work/tx2terminus.tsv" -t terminus -o "$work/transcriptome_terminus.rds"
tx "$rq/tximport2csv.R" --type tx_info --txinfo "$work/tx2terminus.tsv" --output "$work/terminus_info.tsv" "$work/transcriptome_terminus.rds"
tx "$rq/tximport2csv.R" --type tx --output "$work/terminus_counts.tsv" "$work/transcriptome_terminus.rds"
expected+=(transcriptome_terminus.rds terminus_info.tsv terminus_counts.tsv)
# 70 transcripts in 67 targets: five collapsed into two groups
[ "$(($(wc -l < "$work/terminus_counts.tsv") - 1))" = 67 ] || { echo "terminus: expected 67 targets" >&2; exit 1; }

# small RNA's unitas_mirna_vsn (rlog below 51 samples, VST above), on synthetic miRNA counts
awk 'BEGIN {srand(1); printf "mirna"; for (j = 1; j <= 60; j++) printf "\tS%d", j; print "";
            for (i = 1; i <= 40; i++) {printf "hsa-miR-%d", i; for (j = 1; j <= 60; j++) printf "\t%d", int(rand() * 50 * i); print ""}}' > "$work/mirna60.tsv"
cut -f1-7 "$work/mirna60.tsv" > "$work/mirna6.tsv"
for n in 6 60; do
  tx "$gcf/smallrna/rules/quant/scripts/mirna_vsn.R" --input "$work/mirna$n.tsv" --output "$work/mirna${n}_vsd.tsv"; expected+=("mirna${n}_vsd.tsv")
done

# featurecounts_quant on synthetic featureCounts tables (one per library, as rule featurecounts writes them)
fc=()
for lib in L1 L2 L3 L4; do
  mkdir -p "$work/fc/$lib"
  { echo "# Program:featureCounts v2.0.1; synthetic"; printf 'Geneid\tChr\tStart\tEnd\tStrand\tLength\t%s.bam\n' "$lib"
    awk -F'\t' 'FNR == NR {gene[$1] = $2; next} FNR > 1 {g = gene[$1]; n[g] += $5; if ($2 > len[g]) len[g] = $2}
         END {for (g in n) print g "\tchrS\t1\t" len[g] "\t+\t" len[g] "\t" int(n[g])}' "$fx/transcripts.tsv" "$fx/salmon/$lib/quant.sf" | sort -k1,1
  } > "$work/fc/$lib/counts.txt"
  fc+=("$work/fc/$lib/counts.txt")
done
tx "$rq/gene_quant.R" "${fc[@]}" -o "$work/fc/featurecounts" -t featurecounts --output-tpm --gene-info "$work/genes.tsv" -v > /dev/null
expected+=(fc/featurecounts.gene.quant fc/featurecounts.gene.tpm fc/featurecounts.gene_info.tsv)

for f in "${expected[@]}"; do
  test -s "$work/$f" || { echo "missing or empty: $f" >&2; exit 1; }
done
echo "smoke ok: gcfntnu/tximport:$tag (${#expected[@]} outputs)"
