#!/usr/bin/env bash
# unitas_trna_flanks.pl (gcfntnu/gcf-docker#71) on a synthetic genome, GtRNAdb FASTA, GTF and MT sequence:
#   - the leader is the 50 nt before the gene; cut by a contig's start, it is left out;
#   - the trailer runs from the base after the gene through the first run of at least four T that starts within 30
#     nt, else through the first run of at least three T, the whole run; none when that run ends beyond 200 nt;
#   - records with N are left out; minus-strand genes read the other strand; MT is circular;
#   - names: the GtRNAdb tRNA name, the Mt_tRNA gene_name;
#   - the script stops when a GtRNAdb sequence differs from the genome, a contig is missing, the GTF has no Mt_tRNA
#     gene or one without gene_name, or the MT file is another sequence.
# Usage: tests/test_trna_flanks.sh (needs perl and gzip; also runs in the image)
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script=$here/../unitas_trna_flanks.pl
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
rc() { printf '%s' "$1" | rev | tr ACGT TGCA; }
rep() { local s=''; for ((i = 0; i < $2; i++)); do s+=$1; done; printf '%s' "$s"; }

L=$(rep ACGA 12)AC            # a 50 nt leader without T
G=GGGGGTGTAGCTCAG             # a 15 nt tRNA gene
S=$(rep ACG 10)               # spacer without T
[[ ${#L} == 50 ]] || fail "test setup: leader length ${#L}"
# chrA: <leader><gene><downstream><spacer> per tRNA; the minus-strand tRNA is the reverse complement of that.
cases=(
    'tRNA-Ala-AGC-1-1 + ACGTTTTTGCA'                         # a run of 4+ near: the whole run
    'tRNA-Ala-AGC-2-1 + ACTTTGCTTTTA'                        # a 3-run before a near 4-run: through the 4-run
    "tRNA-Ala-AGC-3-1 + ACTTTG$(rep ACG 14)TTTTA"            # the 4-run starts beyond 30 nt: the first 3-run
    "tRNA-Ala-AGC-4-1 + $(rep ACG 70)TTTTA"                  # the first run ends beyond 200 nt: no trailer
    'tRNA-Ala-AGC-5-1 + ACNGTTTTA'                           # an N: no trailer
    'tRNA-Ala-AGC-6-1 - CAGTTTTC'                            # minus strand
)
chra= headers=()
for c in "${cases[@]}"; do
    read -r name strand down <<< "$c"
    unit=$L$G$down
    [[ $strand == - ]] && unit=$(rc "$unit")
    off=${#chra}
    if [[ $strand == + ]]; then start=$((off + 51)); else start=$((off + ${#down} + 1)); fi
    headers+=(">Homo_sapiens_$name (tRNAscan-SE ID: chrA.trna1) Ala (AGC) 15 bp Sc: 80.0 chrA:$start-$((start + 14)) ($strand)")
    chra+=$unit$S
done
chrb=$(rep ACGA 5)${G}AATTTTC$S   # the gene at 21-35: a 20 nt leader, left out
headers+=(">Homo_sapiens_tRNA-Gly-GCC-1-1 (tRNAscan-SE ID: chrB.trna1) Gly (GCC) 15 bp Sc: 80.0 chrB:21-35 (+)")
{ for h in "${headers[@]}"; do printf '%s\n%s\n' "$h" "${G:0:8}"; printf '%s\n' "${G:8}"; done; } > "$tmp/trnas.fa"
wrap() { printf '%s\n' "$1" | sed -E 's/(.{60})/\1\n/g' | sed '/^$/d'; }
{ printf '>chrC other\n'; wrap "$(rep ACGT 40)"; printf '>chrA\n'; wrap "$chra" | tr ACGT acgt; printf '>chrB\n'; wrap "$chrb"; } \
    | gzip -n > "$tmp/genome.fa.gz"   # soft-masked chrA: lower case is read as upper case

# MT (200 nt, circular): MT-TF at 10-18 (+), its leader wrapping the end; MT-TP at 94-102 (-).
P=CAGCAGCAG F1=$(rep ACG 20) F2=$(rep ACG 16)
mt=${P}GAGTGTAGCAATTTGCC$F1$(rc "${L}GCTACACTCCCTTTTG")$F2
[[ ${#mt} == 200 ]] || fail "test setup: MT length ${#mt}"
{ printf '>MT dna:chromosome chromosome:GRCh38:MT:1:200:1 REF\n'; wrap "$mt"; } | gzip -n > "$tmp/mt.fa.gz"
gtf_line() { printf '%s\tinsdc\t%s\t%s\t%s\t.\t%s\t.\t%s\n' "$@"; }
{
    printf '#!genome-build test\n'
    gtf_line MT gene 10 18 + 'gene_id "ENSG00000000101"; gene_version "1"; gene_name "MT-TF"; gene_source "insdc"; gene_biotype "Mt_tRNA";'
    gtf_line MT transcript 10 18 + 'gene_id "ENSG00000000101"; transcript_id "ENST00000000101"; gene_name "MT-TF"; gene_biotype "Mt_tRNA";'
    gtf_line 1 gene 100 200 + 'gene_id "ENSG00000000102"; gene_name "LINC1"; gene_biotype "lncRNA";'
    gtf_line MT gene 94 102 - 'gene_id "ENSG00000000103"; gene_version "1"; gene_name "MT-TP"; gene_source "insdc"; gene_biotype "Mt_tRNA";'
} | gzip -n > "$tmp/genes.gtf.gz"

run() {  # name [gtrnadb genome gtf mt]: runs the script into $tmp/<name>.{trf1,leader,out}
    perl "$script" --gtrnadb "${2:-$tmp/trnas.fa}" --genome "${3:-$tmp/genome.fa.gz}" --gtf "${4:-$tmp/genes.gtf.gz}" \
        --mt "${5:-$tmp/mt.fa.gz}" --trf1 "$tmp/$1.trf1" --leader "$tmp/$1.leader" > "$tmp/$1.out" 2>&1
}
run ok || fail "the script failed: $(cat "$tmp/ok.out")"
printf '%s\n' '>tRNA|tRF-1_tRNA-Ala-AGC-1-1' ACGTTTTT '>tRNA|tRF-1_tRNA-Ala-AGC-2-1' ACTTTGCTTTT \
    '>tRNA|tRF-1_tRNA-Ala-AGC-3-1' ACTTT '>tRNA|tRF-1_tRNA-Ala-AGC-6-1' CAGTTTT '>tRNA|tRF-1_tRNA-Gly-GCC-1-1' AATTTT \
    '>Mt_tRNA|tRF-1_MT-TF' AATTT '>Mt_tRNA|tRF-1_MT-TP' CCTTTT | diff -u - "$tmp/ok.trf1" || fail "tRF-1 records"
{
    for i in 1 2 3 4 5 6; do printf '>tRNA|tRNA-leader_tRNA-Ala-AGC-%s-1\n%s\n' "$i" "$L"; done
    printf '>Mt_tRNA|tRNA-leader_MT-TF\n%s\n>Mt_tRNA|tRNA-leader_MT-TP\n%s\n' "${F2:7}$P" "$L"
} | diff -u - "$tmp/ok.leader" || fail "tRNA-leader records"
grep -qxF 'gcf: tRNA flanks of 7 GtRNAdb tRNAs and 2 Ensembl Mt_tRNA genes: 7 tRF-1 records (left out: 1 without an oligo-T run ending within 200 nt, 1 with bases other than ACGT), 8 tRNA-leader records (left out: 1 at a contig end, 0 with bases other than ACGT)' \
    "$tmp/ok.out" || fail "summary: $(cat "$tmp/ok.out")"

# Stops: another assembly, a missing contig, no Mt_tRNA gene, one without gene_name, another MT sequence.
sed 's/^GGGGGTGT$/GGGGGTGA/' "$tmp/trnas.fa" > "$tmp/other.fa"
if run other "$tmp/other.fa"; then fail "a GtRNAdb sequence unlike the genome was accepted"; fi
grep -q '7 GtRNAdb tRNAs differ from the genome at their coordinates (another assembly?): tRNA-Ala-AGC-1-1 (chrA:51-65 +)' \
    "$tmp/other.out" || fail "other assembly: $(cat "$tmp/other.out")"
sed 's/chrB:21-35/chrZ:21-35/' "$tmp/trnas.fa" > "$tmp/nocontig.fa"
if run nocontig "$tmp/nocontig.fa"; then fail "a missing contig was accepted"; fi
grep -q 'contigs of GtRNAdb tRNAs missing from .*: chrZ' "$tmp/nocontig.out" || fail "missing contig: $(cat "$tmp/nocontig.out")"
gzip -dc "$tmp/genes.gtf.gz" | grep -v Mt_tRNA | gzip -n > "$tmp/nomt.gtf.gz"
if run nomt '' '' "$tmp/nomt.gtf.gz"; then fail "a GTF without Mt_tRNA genes was accepted"; fi
grep -q 'no Mt_tRNA gene in' "$tmp/nomt.out" || fail "no Mt_tRNA: $(cat "$tmp/nomt.out")"
gzip -dc "$tmp/genes.gtf.gz" | sed 's/ gene_name "MT-TP";//' | gzip -n > "$tmp/noname.gtf.gz"
if run noname '' '' "$tmp/noname.gtf.gz"; then fail "an Mt_tRNA gene without gene_name was accepted"; fi
grep -q 'the Mt_tRNA gene ENSG00000000103 has no gene_name' "$tmp/noname.out" || fail "no gene_name: $(cat "$tmp/noname.out")"
gzip -dc "$tmp/mt.fa.gz" | sed 's/^>MT/>chrM/' | gzip -n > "$tmp/chrm.fa.gz"
if run chrm '' '' '' "$tmp/chrm.fa.gz"; then fail "another MT sequence was accepted"; fi
grep -q 'is not the sequence MT of the Mt_tRNA genes' "$tmp/chrm.out" || fail "MT name: $(cat "$tmp/chrm.out")"
echo ok
