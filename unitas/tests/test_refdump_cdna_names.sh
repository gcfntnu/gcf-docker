#!/usr/bin/env bash
# cDNA names in a dump built by the real unitas.pl -refdump (gcfntnu/gcf-docker#72): runs unitas_build_refdump.sh with
# the fake curl (tests/fake_curl) serving a synthetic Ensembl cDNA FASTA, and the unitas.pl on PATH. Run it inside the
# image; without unitas.pl it skips.
#   - a record is named <transcript biotype>|<symbol>-<gene ID>, or <transcript biotype>|<gene ID> without a symbol;
#   - UNITAS keeps the longest transcript per name, so a gene keeps its longest transcript of each biotype, and two
#     genes sharing a symbol keep a record each (the unpatched <biotype>|<symbol> name kept one between them);
#   - a header without a gene ID keeps the symbol alone (no gene ID left over from the record before), and the builder
#     stops on that name.
# Usage: docker run --rm --user 1000:1000 --read-only --tmpfs /tmp -v "$PWD/unitas:/src:ro" \
#            gcfntnu/unitas:<tag> bash /src/tests/test_refdump_cdna_names.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script=$here/../unitas_build_refdump.sh
command -v unitas.pl > /dev/null || { echo "skip: no unitas.pl on PATH (run in the image)"; exit 0; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir -p "$tmp/static"
# The fake curl is an exported function, not a file on PATH: /tmp may be noexec (docker --tmpfs),
# and a skipped fake would let the builder download the real data.
export FAKE_CURL=$here/fake_curl
curl() { bash "$FAKE_CURL" "$@"; }
export -f curl
for f in tRF-1.fas tRNA_leader.fas; do printf '>s\nACGT\n' > "$tmp/static/$f"; done
cat > "$tmp/static/db_versions.info" <<'EOF'
tRF-1 sequence data version/date: ......... 09.04.2019 (dd.mm.yyyy)
tRNA-leader sequence data version/date: ... 09.04.2019 (dd.mm.yyyy)
EOF
h() {  # transcript gene transcript_biotype [symbol]: an Ensembl 116 cDNA header (gene_biotype protein_coding)
    printf '>%s cdna chromosome:GRCh38:1:1:100:1%s gene_biotype:protein_coding transcript_biotype:%s%s description:alpha [Source:HGNC Symbol;Acc:HGNC:5]\n' \
        "$1" "${2:+ gene:$2}" "$3" "${4:+ gene_symbol:$4}"
}
build() {  # name: builds with $tmp/<name>.fa as the cDNA download, into $tmp/<name>/
    export FAKE_CURL_LOG=$tmp/$1.urls FAKE_CDNA=$tmp/$1.fa
    : > "$FAKE_CURL_LOG"
    bash "$script" --species homo_sapiens --static-dir "$tmp/static" --ensembl-release 116 \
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
} > "$tmp/names.fa"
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
    'retained_intron|GENEX-ENSG00000000001.1' TTTTT | sort > "$tmp/want.tsv"
diff -u "$tmp/want.tsv" "$tmp/got.tsv" || fail "cDNA.fas records differ from the expected names and sequences"

# A header without a gene ID after one with it: the symbol alone, and the builder stops on it.
{
    h ENST00000000007.1 ENSG00000000007.1 protein_coding GENEZ; printf 'ACGTAC\n'
    h ENST00000000008.1 '' protein_coding GENEY; printf 'TTGGCC\n'
} > "$tmp/nogene.fa"
if build nogene; then fail "the builder accepted a cDNA name without a gene ID"; fi
grep -q 'cDNA.fas names without the Ensembl gene ID' "$tmp/nogene.log" || fail "unexpected failure: $(tail -2 "$tmp/nogene.log")"
records "$tmp/nogene/work/run/UNITAS_refdump_homo_sapiens/cDNA.fas" > "$tmp/got.tsv"
printf '%s\t%s\n' 'protein_coding|GENEY' TTGGCC 'protein_coding|GENEZ-ENSG00000000007.1' ACGTAC | sort > "$tmp/want.tsv"
diff -u "$tmp/want.tsv" "$tmp/got.tsv" || fail "a cDNA header without a gene ID should keep its symbol alone"
echo ok
