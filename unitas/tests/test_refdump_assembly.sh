#!/usr/bin/env bash
# Synthetic check that unitas_build_refdump.sh takes the genome assembly from the Ensembl release and the GtRNAdb set
# from the assembly (gcfntnu/gcf-docker#67): for each row of the table in its header, the Ensembl ncRNA, cDNA, GTF and
# MT sequence, the GtRNAdb tRNAs and the UCSC genome (#71) are requested on that assembly, and gcf_manifest.tsv records
# the release and assembly. A release
# whose assembly has no GtRNAdb set (rat on GRCr8, Rnor_5.0) or is not supported (human GRCh37, mouse GRCm38) stops
# before any download, the MirGeneDB release lookup included.
# A fake curl (tests/fake_curl) serves tiny files and logs the requested URLs; a fake unitas.pl
# (tests/fake_unitas) writes a minimal dump. No network, no UNITAS.
# Usage: tests/test_refdump_assembly.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script=$here/../unitas_build_refdump.sh
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# The fakes are exported functions, not files on PATH (see tests/test_build_refdump_mirbase.sh).
export FAKE_CURL=$here/fake_curl FAKE_UNITAS=$here/fake_unitas
curl() { bash "$FAKE_CURL" "$@"; }
unitas.pl() { bash "$FAKE_UNITAS" "$@"; }
export -f curl unitas.pl
build() {  # name species release args...: runs the builder, logs to $tmp/<name>.{out,urls}
    local name=$1 species=$2 release=$3; shift 3
    export FAKE_CURL_LOG=$tmp/$name.urls; : > "$FAKE_CURL_LOG"
    bash "$script" --species "$species" --ensembl-release "$release" \
        --outdir "$tmp/$name" "$@" > "$tmp/$name.out" 2>&1
}

# species release Ensembl-name assembly GtRNAdb Ensembl-MT-file-kind: the table's rows, at their bounds.
while read -r species release ens asm gtrnadb mt_kind; do
    name=$species-$release
    UNITAS_BUILD=1.8.0-test build "$name" "$species" "$release" --mirbase-release 23.1 \
        || fail "$name: the build failed: $(tail -3 "$tmp/$name.out")"
    base=https://ftp.ensembl.org/pub/release-$release/fasta/$species
    for u in "$base/ncrna/$ens.$asm.ncrna.fa.gz" "$base/cdna/$ens.$asm.cdna.all.fa.gz" \
             "https://ftp.ensembl.org/pub/release-$release/gtf/$species/$ens.$asm.$release.gtf.gz" \
             "https://gtrnadb.ucsc.edu/genomes/eukaryota/$gtrnadb-tRNAs.fa" "$base/dna/$ens.$asm.dna.$mt_kind.MT.fa.gz" \
             "https://hgdownload.soe.ucsc.edu/goldenPath/${gtrnadb#*/}/bigZips/${gtrnadb#*/}.fa.gz"; do
        grep -qxF "$u" "$tmp/$name.urls" || fail "$name: $u was not requested: $(grep -E 'ensembl|ucsc' "$tmp/$name.urls" | tr '\n' ' ')"
    done
    [[ $(grep -cE 'ftp\.ensembl\.org|\.ucsc\.edu' "$tmp/$name.urls") == 6 ]] || fail "$name: other Ensembl, GtRNAdb or UCSC downloads"
    printf 'key\tvalue\nspecies\t%s\nensembl_release\t%s\ngenome_assembly\t%s\nassembly_sources\t%s\ngtrnadb\t%s\nbuilder_image\t%s\n' \
        "$species" "$release" "$asm" 'Ensembl ncRNA, Ensembl cDNA, Ensembl GTF, Ensembl MT sequence, GtRNAdb tRNAs, UCSC genome' \
        "$gtrnadb" 1.8.0-test \
        | diff -u - "$tmp/$name/UNITAS_refdump_$species/gcf_manifest.tsv" || fail "$name: gcf_manifest.tsv"
    tar -tzf "$tmp/$name/UNITAS_refdump_$species.tar.gz" | grep -qx "UNITAS_refdump_$species/gcf_manifest.tsv" \
        || fail "$name: gcf_manifest.tsv is not in the archive"
done <<'EOF'
homo_sapiens 76 Homo_sapiens GRCh38 Hsapi38/hg38 chromosome
homo_sapiens 116 Homo_sapiens GRCh38 Hsapi38/hg38 chromosome
mus_musculus 103 Mus_musculus GRCm39 Mmusc39/mm39 chromosome
mus_musculus 116 Mus_musculus GRCm39 Mmusc39/mm39 chromosome
rattus_norvegicus 80 Rattus_norvegicus Rnor_6.0 Rnorv6/rn6 chromosome
rattus_norvegicus 104 Rattus_norvegicus Rnor_6.0 Rnorv6/rn6 chromosome
rattus_norvegicus 105 Rattus_norvegicus mRatBN7.2 Rnorv7/rn7 primary_assembly
rattus_norvegicus 113 Rattus_norvegicus mRatBN7.2 Rnorv7/rn7 primary_assembly
EOF

# Outside the table: stops before any download, naming the assembly and the reason. With MirGeneDB and no
# --mirgenedb-release, the release lookup at mirgenedb.org would be the first request.
while read -r species release asm reason; do
    for db in mirbase mirgenedb; do
        name=stop-$species-$release-$db
        if [[ $db == mirbase ]]; then args=(--mirbase-release 23.1); else args=(--mirna-db mirgenedb); fi
        if build "$name" "$species" "$release" "${args[@]}"; then fail "$name: the build succeeded"; fi
        grep -qF "$species on Ensembl $release is $asm, $reason" "$tmp/$name.out" || fail "$name: $(tail -2 "$tmp/$name.out")"
        [[ ! -s $tmp/$name.urls ]] || fail "$name: downloaded $(head -1 "$tmp/$name.urls")"
        [[ ! -e $tmp/$name/UNITAS_refdump_$species.tar.gz ]] || fail "$name: wrote a dump"
    done
done <<'EOF'
homo_sapiens 75 GRCh37 which the builder does not support
mus_musculus 102 GRCm38 which the builder does not support
rattus_norvegicus 79 Rnor_5.0 which has no GtRNAdb tRNA set (no rn5)
rattus_norvegicus 114 GRCr8 which has no GtRNAdb tRNA set (no rn8)
rattus_norvegicus 116 GRCr8 which has no GtRNAdb tRNA set (no rn8)
EOF

# A release with a leading zero is not a release number.
if build zero homo_sapiens 0116 --mirbase-release 23.1; then fail "--ensembl-release 0116 was accepted"; fi
grep -q -- '--ensembl-release must be a number, got 0116' "$tmp/zero.out" || fail "0116: $(tail -2 "$tmp/zero.out")"
echo ok
