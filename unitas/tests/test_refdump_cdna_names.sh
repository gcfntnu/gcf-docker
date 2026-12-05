#!/usr/bin/env bash
# cDNA names and the primary assembly in a dump built by the real unitas.pl -refdump (gcfntnu/gcf-docker#72): runs
# unitas_build_refdump.sh with the fake curl (tests/fake_curl) serving synthetic Ensembl ncRNA and cDNA FASTA and a GTF,
# and the unitas.pl on PATH. Run it inside the image; without unitas.pl it skips.
#   - a cDNA record is named <transcript biotype>|<symbol>-<gene ID>, or <transcript biotype>|<gene ID> without a symbol;
#     the gene ID keeps its version, and has none before Ensembl 83;
#   - UNITAS keeps the longest transcript per name, so a gene keeps its longest transcript of each biotype, and two
#     genes sharing a symbol keep a record each (the unpatched <biotype>|<symbol> name kept one between them);
#   - genes missing from the GTF (alternative haplotypes and patches) are left out of cDNA.fas and ncRNA.fas, and
#     gcf_sources.tsv records the counts;
#   - a record without a gene ID stops the build.
# Usage: docker run --rm --user 1000:1000 --read-only --tmpfs /tmp -v "$PWD/unitas:/src:ro" \
#            gcfntnu/unitas:<tag> bash /src/tests/test_refdump_cdna_names.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script=$here/../unitas_build_refdump.sh
command -v unitas.pl > /dev/null || { echo "skip: no unitas.pl on PATH (run in the image)"; exit 0; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# The fake curl is an exported function, not a file on PATH: /tmp may be noexec (docker --tmpfs),
# and a skipped fake would let the builder download the real data.
export FAKE_CURL=$here/fake_curl
curl() { bash "$FAKE_CURL" "$@"; }
export -f curl
h() {  # transcript gene transcript_biotype [symbol]: an Ensembl 116 cDNA header (gene_biotype protein_coding)
    printf '>%s cdna chromosome:GRCh38:1:1:100:1%s gene_biotype:protein_coding transcript_biotype:%s%s description:alpha [Source:HGNC Symbol;Acc:HGNC:5]\n' \
        "$1" "${2:+ gene:$2}" "$3" "${4:+ gene_symbol:$4}"
}
build() {  # name: builds with $tmp/<name>.fa as the cDNA download (and $tmp/<name>.ncrna.fa as the ncRNA one, if
            # present), into $tmp/<name>/
    export FAKE_CURL_LOG=$tmp/$1.urls FAKE_CDNA=$tmp/$1.fa FAKE_NCRNA=
    [[ -e $tmp/$1.ncrna.fa ]] && FAKE_NCRNA=$tmp/$1.ncrna.fa
    : > "$FAKE_CURL_LOG"
    bash "$script" --species homo_sapiens --ensembl-release 116 \
        --mirbase-release 23.1 --workdir "$tmp/$1/work" --outdir "$tmp/$1/out" > "$tmp/$1.log" 2>&1
}
records() {  # cDNA.fas -> sorted name<TAB>sequence
    awk '/^>/ { name = substr($0, 2); next } { seq[name] = seq[name] $0 } END { for (n in seq) print n "\t" seq[n] }' "$1" | sort
}

{
    h ENST00000000001.1 ENSG00000000001.1 protein_coding GENEX; printf 'AAAA\n'
    h ENST00000000002.1 ENSG00000000001.1 protein_coding GENEX; printf 'CCCCCC\n'   # the gene's longest: kept
    h ENST00000000003.1 ENSG00000000002.1 protein_coding GENEX; printf 'GGG\n'      # another gene with the symbol
    h ENST00000000004.1 ENSG00000000001.1 retained_intron GENEX; printf 'TTTTT\n'   # another transcript biotype
    h ENST00000000005.1 ENSG00000000005.1 IG_V_gene; printf 'ACGTA\n'               # no symbol
    h ENST00000000009.1 ENSG00000000009.1 protein_coding GENEX; printf 'CCCCCCCCCC\n'  # an alternative haplotype's copy
    h ENST00000000020 ENSG00000000020 protein_coding GENEY; printf 'GGTT\n'        # unversioned IDs (Ensembl 76-82)
} > "$tmp/names.fa"
{
    printf '>ENST00000000011.1 ncrna chromosome:GRCh38:1:1:9:1 gene:ENSG00000000011.1 gene_biotype:lncRNA transcript_biotype:lncRNA gene_symbol:LINCP\nAAACCCGGG\n'
    printf '>ENST00000000012.1 ncrna scaffold:GRCh38:HSCHR1_1_CTG1:1:9:1 gene:ENSG00000000012.1 gene_biotype:lncRNA transcript_biotype:lncRNA gene_symbol:LINCP\nAAACCCGGT\n'
    # the fake MT sequence's tRNA (tests/fake_curl), for its tRF-1 and tRNA leader (#71)
    printf '>ENST00000000013.1 ncrna chromosome:GRCh38:MT:61:75:1 gene:ENSG00000000013.1 gene_biotype:Mt_tRNA transcript_biotype:Mt_tRNA gene_symbol:MT-TF\nGAGTGTAGCTTAACA\n'
} > "$tmp/names.ncrna.fa"
export FAKE_ALT_GENES='ENSG00000000009 ENSG00000000012'
if ! build names; then
    found=$tmp/names/work/run/UNITAS_refdump_homo_sapiens/cDNA.fas
    [[ -s $found ]] && { echo "cDNA.fas:"; cat "$found"; } >&2
    fail "build failed: $(tail -2 "$tmp/names.log")"
fi
grep -q 'cdna/Homo_sapiens.GRCh38.cdna.all.fa.gz$' "$tmp/names.urls" || fail "the fake curl was not used"
records "$tmp/names/out/UNITAS_refdump_homo_sapiens/cDNA.fas" > "$tmp/got.tsv"
printf '%s\t%s\n' \
    'IG_V_gene|ENSG00000000005.1' ACGTA \
    'protein_coding|GENEX-ENSG00000000001.1' CCCCCC \
    'protein_coding|GENEX-ENSG00000000002.1' GGG \
    'protein_coding|GENEY-ENSG00000000020' GGTT \
    'retained_intron|GENEX-ENSG00000000001.1' TTTTT | sort > "$tmp/want.tsv"
diff -u "$tmp/want.tsv" "$tmp/got.tsv" || fail "cDNA.fas records differ from the expected names and sequences"
records "$tmp/names/out/UNITAS_refdump_homo_sapiens/ncRNA.fas" | grep '^lncRNA|' > "$tmp/got.tsv" || true
printf '%s\t%s\n' 'lncRNA|LINCP-ENSG00000000011.1' AAACCCGGG > "$tmp/want.tsv"
diff -u "$tmp/want.tsv" "$tmp/got.tsv" || fail "ncRNA.fas should keep the primary-assembly lncRNA only"
grep -q $'\tgcf:genes of Homo_sapiens.GRCh38.116.gtf.gz, 6 records kept, 1 dropped\t' "$tmp/names/out/UNITAS_refdump_homo_sapiens/gcf_sources.tsv" \
    || fail "gcf_sources.tsv lacks the cDNA counts: $(grep gcf:genes "$tmp/names/out/UNITAS_refdump_homo_sapiens/gcf_sources.tsv")"
grep -q $'\tgcf:genes of Homo_sapiens.GRCh38.116.gtf.gz, 2 records kept, 1 dropped\t' "$tmp/names/out/UNITAS_refdump_homo_sapiens/gcf_sources.tsv" \
    || fail "gcf_sources.tsv lacks the ncRNA counts"
grep -q 'release-116/gtf/homo_sapiens/Homo_sapiens.GRCh38.116.gtf.gz$' "$tmp/names.urls" || fail "the GTF was not downloaded"

# A record without a gene ID stops the build before UNITAS.
{
    h ENST00000000007.1 ENSG00000000007.1 protein_coding GENEZ; printf 'ACGTAC\n'
    h ENST00000000008.1 '' protein_coding GENEY; printf 'TTGGCC\n'
} > "$tmp/nogene.fa"
if build nogene; then fail "the builder accepted a cDNA record without a gene ID"; fi
grep -q 'no gene ID: >ENST00000000008.1' "$tmp/nogene.log" || fail "unexpected failure: $(tail -2 "$tmp/nogene.log")"
echo ok
