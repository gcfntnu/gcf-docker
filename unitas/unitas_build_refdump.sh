#!/usr/bin/env bash
# Build UNITAS_refdump_<species> from primary sources, without the defunct smallRNAgroup server.
#
# Downloaded (pinned per run):  Ensembl ncRNA + cDNA (cdna.all), kept to the genes of the release's main
#                               GTF (the primary assembly), and GtRNAdb tRNAs, on the genome
#                               assembly of --ensembl-release (table below), and the miRNAs:
#                               miRBase mature + hairpin, or MirGeneDB mature + star + precursors
#                               (--mirna-db). miRBase comes from the release-specific download
#                               (--mirbase-release); MirGeneDB from the current files, checked
#                               against --mirgenedb-release.
#                               piRNA clusters from piRNAclusterDB (www.pirnaclusterdb.org; the
#                               files are unchanged since the 2022 dumps), dated by download as
#                               UNITAS does.
#                               SILVA 132 SSURef/LSURef rRNA, md5-checked against SILVA's files and
#                               selected by the species' NCBI taxid (unitas_silva_species.awk):
#                               the records of the old server's SILVA files. Later SILVA releases
#                               do not fit (see the awk header).
#                               The species' 45S pre-rRNA, a pinned RefSeq version from NCBI
#                               (human NR_046235.3, mouse NR_046233.2, rat NR_046239.1).
#                               For the tRF-1 and tRNA leaders: the UCSC genome FASTA of the
#                               GtRNAdb assembly (<db>.fa.gz) and Ensembl's MT sequence.
# Built here (gcfntnu/gcf-docker#71): tRF-1 (3' trailers) and tRNA leaders of the GtRNAdb tRNAs and the
# Ensembl Mt_tRNA genes, cut from the genome by unitas_trna_flanks.pl (rules in its header). UNITAS's own
# files, only ever served by the smallRNAgroup server, named the tRNAs of an older GtRNAdb set (rat's
# carry no tRNA names).
#
# The sources are placed in a local mirror of the old server layout and processed by unitas' own
# -refdump code (unitas.pl -mirror), so the files are formatted exactly as UNITAS expects.
# Before that, unitas_normalize_hairpin.awk strips a record's own species prefix from the miRBase
# hairpin names (hsa-miR-13167 -> miR-13167); the renamed names are listed in
# gcf_hairpin_renamed.tsv in the dump.
# The image's unitas.pl (unitas-1.8.0-6.patch) names Ensembl ncRNA records without a gene symbol by
# the transcript ID (lncRNA|ENST...-ENSG..., formerly with the FASTA '>') and a gene's further
# transcripts <symbol>-<gene>_(n) (formerly <symbol>-(n), which merged transcripts of genes sharing a
# symbol); the dump is rejected if either old form appears (gcfntnu/gcf-docker#56).
# The image's unitas.pl (unitas-1.8.0-11.patch) names Ensembl cDNA records <symbol>-<gene>, or <gene> without a symbol;
# before, <symbol> alone (gcfntnu/gcf-docker#72). UNITAS keeps the longest transcript per <transcript biotype>|<name>,
# so each gene now keeps its own record; the dump is rejected if a cDNA name lacks the gene ID.
# Primary assembly only (#72): the Ensembl ncRNA and cDNA FASTA also hold the genes of the assembly's alternative
# haplotypes and patches (human: about 3,200 genes, KIR, LILR, HLA and others), near-copies of primary genes that UNITAS
# would count as further records of a read. Before UNITAS reads them, both files are kept to the genes of the release's
# main GTF (<Species>.<assembly>.<release>.gtf.gz), which Ensembl writes for the chromosomes and the unlocalized and
# unplaced scaffolds. A record without a gene ID stops the build. gcf_sources.tsv records the GTF and the counts.
# After the dump is written, unitas_refdump_extras.pl adds the 45S pre-rRNA to ncRNA.fas as
# rRNA|45S_pre-rRNA-<accession> (gcfntnu/gcf-docker#61: reads from the 5' end of the 5.8S long form, 28S 5'-end variants
# and the spacers had no reference), and masks by N every exact copy of a snoRNA or scaRNA (at least 50 nt) inside other
# ncRNA.fas and cDNA.fas records (gcfntnu/gcf-docker#62: host-gene transcripts took most of a snoRNA read, since UNITAS
# divides a read equally over every matching record). The counts are in gcf_refdump.log.
#
# With --mirna-db mirgenedb, MirGeneDB takes miRBase's place: unitas_mirgenedb2mirbase.awk writes
# the MirGeneDB FASTA of all species in miRBase's header layout (mature and star sequences as the
# mature file, precursors as the hairpin file), so UNITAS reads them unchanged. It reports MirGeneDB
# genes without the species code, one name per arm (Let-7-P1b-5p, Let-7-P1b-3p; see the awk header
# for why not Let-7-P1b_3p*). The dump keeps the species' MirGeneDB
# GFF as gcf_mirgenedb.gff3 for annotation. UNITAS still labels the database "miRBase" in
# db_versions.info; gcf_mirna_db.tsv in the dump records which database was used.
#
# Usage: unitas_build_refdump.sh --species NAME --ensembl-release N --outdir DIR
#                                [--mirna-db mirbase|mirgenedb] [--mirbase-release X]
#                                [--mirgenedb-release X] [--workdir DIR] [--keep-raw]
#   --species          homo_sapiens | mus_musculus | rattus_norvegicus
#   --ensembl-release  Ensembl release to download, e.g. 116; it decides the assembly (below)
#   --outdir           writes UNITAS_refdump_<species>/ and UNITAS_refdump_<species>.tar.gz here
#   --mirna-db         miRNA database: mirbase (default) or mirgenedb
#   --mirbase-release  miRBase release to download, e.g. 23.1; required with --mirna-db mirbase
#                      (www.mirbase.org/download_version_files/<release>/)
#   --mirgenedb-release  MirGeneDB release, checked against the downloaded GFF
#                      (default: read from mirgenedb.org)
#   --keep-raw         keep the raw downloads (ensembl_ncRNA, ensembl_cDNA, miRBase_hairpin) in
#                      the dump; UNITAS only reads them while building the dump
#
# Assembly (gcfntnu/gcf-docker#67): the Ensembl ncRNA, cDNA, GTF and MT sequence, the GtRNAdb tRNAs and the UCSC
# genome (at the GtRNAdb coordinates, for the tRF-1 and tRNA leaders, #71) come from one genome assembly, the one of
# the Ensembl release. A release whose assembly has no GtRNAdb set, or that the builder does not support, stops before
# any download instead of mixing assemblies:
#   species            Ensembl release  assembly   GtRNAdb and UCSC genome
#   homo_sapiens       76 and later     GRCh38     Hsapi38/hg38    (75 and earlier, GRCh37: stop)
#   mus_musculus       103 and later    GRCm39     Mmusc39/mm39    (102 and earlier, GRCm38: stop)
#   rattus_norvegicus  80-104           Rnor_6.0   Rnorv6/rn6
#                      105-113          mRatBN7.2  Rnorv7/rn7
#                      114 and later    GRCr8      none: stop      (79 and earlier, Rnor_5.0: none, stop)
# The other sources have no genome coordinates the dump uses: miRBase or MirGeneDB, SILVA and the 45S record are
# sequences, and the piRNA clusters are not tied to this assembly. The dump records the release and assembly in
# gcf_manifest.tsv (key, value), which gcf-workflows checks against the genome's Ensembl release.
set -euo pipefail

species= ensembl= outdir= mirbase_release= workdir= keep_raw=0 mirna_db=mirbase mirgenedb_release=
while (( $# )); do
    case $1 in
        --species) species=$2; shift 2 ;;
        --ensembl-release) ensembl=$2; shift 2 ;;
        --outdir) outdir=$2; shift 2 ;;
        --mirna-db) mirna_db=$2; shift 2 ;;
        --mirbase-release) mirbase_release=$2; shift 2 ;;
        --mirgenedb-release) mirgenedb_release=$2; shift 2 ;;
        --workdir) workdir=$2; shift 2 ;;
        --keep-raw) keep_raw=1; shift ;;
        -h|--help) awk 'NR > 1 && !/^#/ { exit } NR > 1 { print }' "$0"; exit 0 ;;   # the header comment
        *) echo "unitas_build_refdump: unknown argument $1" >&2; exit 2 ;;
    esac
done
die() { echo "unitas_build_refdump: $*" >&2; exit 1; }
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
normalize_awk=$here/unitas_normalize_hairpin.awk
silva_awk=$here/unitas_silva_species.awk
[[ -r $silva_awk ]] || die "missing $silva_awk"
extras=$here/unitas_refdump_extras.pl   # beside the builder, as the awk helpers
[[ -r $extras ]] || die "missing $extras"
flanks=$here/unitas_trna_flanks.pl
[[ -r $flanks ]] || die "missing $flanks"
mirgenedb_awk=$here/unitas_mirgenedb2mirbase.awk
mirgenedb_species=$here/mirgenedb_species.tsv
case $mirna_db in
    mirbase) [[ -r $normalize_awk ]] || die "missing $normalize_awk" ;;
    mirgenedb) for f in "$mirgenedb_awk" "$mirgenedb_species"; do [[ -r $f ]] || die "missing $f"; done ;;
    *) die "--mirna-db must be mirbase or mirgenedb, got $mirna_db" ;;
esac
for name in species ensembl outdir; do
    [[ -n ${!name} ]] || die "--${name/ensembl/ensembl-release} is required (see --help)"
done
[[ $ensembl =~ ^[1-9][0-9]*$ ]] || die "--ensembl-release must be a number, got $ensembl"

# Ensembl species name, NCBI taxid (for SILVA), the 45S pre-rRNA.
case $species in
    homo_sapiens)      ens_name=Homo_sapiens;      org=Human; code=hsa; taxid=9606;  pre_rrna=NR_046235.3 ;;
    mus_musculus)      ens_name=Mus_musculus;      org=Mouse; code=mmu; taxid=10090; pre_rrna=NR_046233.2 ;;
    rattus_norvegicus) ens_name=Rattus_norvegicus; org=Rat;   code=rno; taxid=10116; pre_rrna=NR_046239.1 ;;
    *) die "unsupported species $species (homo_sapiens, mus_musculus, rattus_norvegicus)" ;;
esac
# The assembly of the Ensembl release and its GtRNAdb set (the table in the header), before any download; Ensembl
# names the MT sequence file of mRatBN7.2 primary_assembly, the others chromosome.
no_assembly() {  # assembly reason
    die "$species on Ensembl $ensembl is $1, $2; supported: human 76 and later (GRCh38), mouse 103 and later (GRCm39), rat 80-104 (Rnor_6.0) and 105-113 (mRatBN7.2)"
}
mt_kind=chromosome
case $species in
    homo_sapiens) (( ensembl >= 76 )) || no_assembly GRCh37 'which the builder does not support'
        ens_asm=GRCh38 gtrnadb=Hsapi38/hg38 ;;
    mus_musculus) (( ensembl >= 103 )) || no_assembly GRCm38 'which the builder does not support'
        ens_asm=GRCm39 gtrnadb=Mmusc39/mm39 ;;
    rattus_norvegicus)
        if (( ensembl >= 114 )); then no_assembly GRCr8 'which has no GtRNAdb tRNA set (no rn8)'
        elif (( ensembl >= 105 )); then ens_asm=mRatBN7.2 gtrnadb=Rnorv7/rn7 mt_kind=primary_assembly
        elif (( ensembl >= 80 )); then ens_asm=Rnor_6.0 gtrnadb=Rnorv6/rn6
        else no_assembly Rnor_5.0 'which has no GtRNAdb tRNA set (no rn5)'
        fi ;;
esac
ucsc=$(basename "$gtrnadb")   # the UCSC assembly name of the GtRNAdb set (hg38, mm39, rn7, rn6)
silva_release=132

# miRBase: always a pinned release. The unversioned download serves whatever is current, so a
# dump labelled with one release could contain another.
if [[ $mirna_db == mirbase ]]; then
    [[ -n $mirbase_release ]] || die "--mirbase-release is required with --mirna-db mirbase (e.g. 23.1)"
    [[ $mirbase_release =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "--mirbase-release must look like 23.1, got $mirbase_release"
fi
if [[ $mirna_db == mirgenedb && -z $mirgenedb_release ]]; then
    mirgenedb_release=$(curl -fsSL --retry 3 https://mirgenedb.org/ | grep -oE 'MirGeneDB [0-9]+(\.[0-9]+)?' | head -1 | cut -d' ' -f2 || true)
    [[ -n $mirgenedb_release ]] || die "could not read the MirGeneDB release from mirgenedb.org; use --mirgenedb-release"
fi
case $mirna_db in
    mirbase) mirna_label="miRBase $mirbase_release" mirna_release_field="Release $mirbase_release" ;;
    mirgenedb) mirna_label="MirGeneDB $mirgenedb_release" mirna_release_field="MirGeneDB $mirgenedb_release" ;;
esac

mkdir -p "$outdir"
outdir=$(cd "$outdir" && pwd)
if [[ -z $workdir ]]; then workdir=$(mktemp -d); trap 'rm -rf "$workdir"' EXIT; fi
mkdir -p "$workdir"
workdir=$(cd "$workdir" && pwd)
mirror=$workdir/mirror
src=$mirror/src
U=$mirror/data/UNITAS
rm -rf "$mirror" "$workdir/run"
mkdir -p "$src" "$U/URLs" "$U/tRF-1" "$U/tRNA_leader" "$U/SILVA_rRNA" "$U/SeqMap" "$workdir/run"

sources=$workdir/gcf_sources.tsv
printf 'file\turl\tsha256\tretrieved\n' > "$sources"
fetch() {  # url output [kind]; checks that FASTA downloads really are FASTA (not an error page)
    local url=$1 out=$2 kind=${3:-}
    echo "download $url"
    curl -fsSL --retry 3 -o "$out.part" "$url" || die "download failed: $url"
    case $kind in
        fasta) [[ $(head -c1 "$out.part") == '>' ]] || die "not FASTA: $url" ;;
        fasta.gz) [[ $(gzip -dc "$out.part" | head -c1) == '>' ]] || die "not gzipped FASTA: $url" ;;
    esac
    mv "$out.part" "$out"
    printf '%s\t%s\t%s\t%s\n' "$(basename "$out")" "$url" "$(sha256sum "$out" | cut -d' ' -f1)" \
        "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$sources"
}
fetch_md5() {  # url output [kind]: fetch, then check against the <url>.md5 that SILVA publishes
    local want
    fetch "$@"
    want=$(curl -fsSL --retry 3 "$1.md5" | cut -d' ' -f1) || die "download failed: $1.md5"
    [[ $(md5sum "$2" | cut -d' ' -f1) == "$want" ]] || die "md5 differs from $1.md5"
}

ens_base=https://ftp.ensembl.org/pub/release-$ensembl/fasta/$species
ncrna=$ens_name.$ens_asm.ncrna.fa.gz
cdna=$ens_name.$ens_asm.cdna.all.fa.gz
trna=$(basename "$gtrnadb")-tRNAs.fa
fetch "$ens_base/ncrna/$ncrna" "$src/$ncrna" fasta.gz
fetch "$ens_base/cdna/$cdna" "$src/$cdna" fasta.gz
# Primary assembly only (gcfntnu/gcf-docker#72, header): the genes of the release's main GTF.
gtf=$ens_name.$ens_asm.$ensembl.gtf.gz
fetch "https://ftp.ensembl.org/pub/release-$ensembl/gtf/$species/$gtf" "$src/$gtf"
gzip -dc "$src/$gtf" | awk -F'\t' '!/^#/ { if (NF != 9) exit 1; if ($3 == "gene" && match($9, /gene_id "[^"]+"/)) print substr($9, RSTART + 9, RLENGTH - 10) }' \
    > "$workdir/primary_genes.txt" || die "not a GTF: $gtf"
[[ -s $workdir/primary_genes.txt ]] || die "no genes in $gtf"
primary_only() {  # in.fa.gz out.fa.gz: the records of the GTF's genes (gene IDs compared without version)
    local counts=$workdir/$(basename "$1").counts
    gzip -dc "$1" | awk -v genes="$workdir/primary_genes.txt" -v counts="$counts" '
        BEGIN { while ((getline g < genes) > 0) keep[g] = 1; n[0] = n[1] = 0 }
        /^>/ { if (!match($0, / gene:[^ ]+/)) { print "no gene ID: " $0 > "/dev/stderr"; exit 2 }
               g = substr($0, RSTART + 6, RLENGTH - 6); sub(/\.[0-9]+$/, "", g); on = (g in keep); n[on]++ }
        on { print }
        END { print n[1], n[0] > counts }' | gzip -n > "$2" || die "keeping the primary-assembly genes of $(basename "$1") failed"
    read -r kept dropped < "$counts"
    (( kept > 0 )) || die "no record of $(basename "$1") is a gene of $gtf"
    printf '%s\t%s\t%s\t%s\n' "$(basename "$2")" "gcf:genes of $gtf, $kept records kept, $dropped dropped" \
        "$(sha256sum "$2" | cut -d' ' -f1)" "NA" >> "$sources"
    echo "gcf: $(basename "$1"): kept $kept records of genes in $gtf, dropped $dropped (alternative haplotypes and patches)"
}
primary_only "$src/$ncrna" "$src/primary.$ncrna"
primary_only "$src/$cdna" "$src/primary.$cdna"
# The species' 45S pre-rRNA, a pinned RefSeq version (gcfntnu/gcf-docker#61), added to ncRNA.fas after the dump
fetch "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi?db=nuccore&id=$pre_rrna&rettype=fasta&retmode=text" \
    "$src/$pre_rrna.fa" fasta
fetch "https://gtrnadb.ucsc.edu/genomes/eukaryota/$gtrnadb-tRNAs.fa" "$src/$trna" fasta
# tRF-1 and tRNA leaders (gcfntnu/gcf-docker#71): cut from the UCSC genome of the GtRNAdb assembly at the GtRNAdb
# coordinates, and from Ensembl's MT sequence at the Mt_tRNA records of the ncRNA FASTA unitas.pl reads
# (unitas_trna_flanks.pl); dated by the build.
genome=$ucsc.fa.gz
mt=$ens_name.$ens_asm.dna.$mt_kind.MT.fa.gz
fetch "https://hgdownload.soe.ucsc.edu/goldenPath/$ucsc/bigZips/$genome" "$src/$genome" fasta.gz
fetch "$ens_base/dna/$mt" "$src/$mt" fasta.gz
perl "$flanks" --gtrnadb "$src/$trna" --genome "$src/$genome" --ncrna "$src/primary.$ncrna" --mt "$src/$mt" \
    --trf1 "$U/tRF-1/$species.tRF-1.fas" --leader "$U/tRNA_leader/$species.tRNA_leader.fas" > "$workdir/flanks.log" 2>&1 \
    || die "building the tRF-1 and tRNA leaders failed: $(tail -2 "$workdir/flanks.log")"
flanks_note=$(tail -1 "$workdir/flanks.log")
echo "$flanks_note"
rm -f "$src/$genome"
for f in tRF-1 tRNA_leader; do
    date -u +%d.%m.%Y | tr -d '\n' > "$U/$f/release"
    printf '%s\t%s\t%s\t%s\n' "$f.fas" "gcf:unitas_trna_flanks.pl from $trna, $genome, $ncrna and $mt" \
        "$(sha256sum "$U/$f/$species.$f.fas" | cut -d' ' -f1)" "NA" >> "$sources"
done
renamed=$workdir/gcf_hairpin_renamed.tsv
if [[ $mirna_db == mirbase ]]; then
    for f in mature hairpin; do
        fetch "https://www.mirbase.org/download_version_files/$mirbase_release/$f.fa" "$src/$f.fa" fasta
    done
    # UNITAS names species hairpins from the header's name field; strip the record's own species
    # prefix there so that all miRNAs are reported without it (gcfntnu/gcf-docker#8).
    awk -v report="$renamed" -f "$normalize_awk" "$src/hairpin.fa" > "$src/hairpin.fa.normalized" 2> "$workdir/normalize.log" \
        || die "hairpin normalization failed: $(cat "$workdir/normalize.log")"
    awk -v mode=check -f "$normalize_awk" "$src/hairpin.fa.normalized" > "$workdir/normalize.check" \
        || die "hairpin names still carry their own species prefix: $(head -3 "$workdir/normalize.check")"
    mv "$src/hairpin.fa.normalized" "$src/hairpin.fa"
    normalize_note="gcf: stripped the own species prefix from $(wc -l < "$renamed") miRBase hairpin names (gcf_hairpin_renamed.tsv)"
    echo "$normalize_note"
    printf '%s\t%s\t%s\t%s\n' "hairpin.fa" "gcf:unitas_normalize_hairpin.awk" \
        "$(sha256sum "$src/hairpin.fa" | cut -d' ' -f1)" "NA" >> "$sources"
else
    # MirGeneDB: all species, so that UNITAS can label hits to other species as with miRBase.
    mgdb=https://mirgenedb.org
    for q in mat star pre; do
        fetch "$mgdb/fasta/ALL?$q=1" "$src/mirgenedb_$q.fa" fasta
    done
    fetch "$mgdb/gff/$code?all=1&sort=pos" "$src/mirgenedb_$code.gff3"
    head -n 1 "$src/mirgenedb_$code.gff3" | grep -qx '##gff-version 3' || die "MirGeneDB GFF for $code is not GFF3"
    grep -qE "^# microRNAs:[[:space:]]+MirGeneDB v$mirgenedb_release\$" "$src/mirgenedb_$code.gff3" \
        || die "MirGeneDB GFF for $code is not MirGeneDB $mirgenedb_release: $(grep -m1 '^# microRNAs' "$src/mirgenedb_$code.gff3")"
    conv() {  # kind output inputs...
        local kind=$1 out=$2; shift 2
        awk -v kind="$kind" -v species="$mirgenedb_species" -f "$mirgenedb_awk" "$@" > "$out" 2> "$workdir/mirgenedb_$kind.log" \
            || die "MirGeneDB $kind conversion failed: $(cat "$workdir/mirgenedb_$kind.log")"
        printf '%s\t%s\t%s\t%s\n' "$(basename "$out")" "gcf:unitas_mirgenedb2mirbase.awk" \
            "$(sha256sum "$out" | cut -d' ' -f1)" "NA" >> "$sources"
    }
    conv mature "$src/mature.fa" "$src/mirgenedb_mat.fa" "$src/mirgenedb_star.fa"
    conv hairpin "$src/hairpin.fa" "$src/mirgenedb_pre.fa"
    n_mature=$(grep -ci "^>$code-" "$src/mature.fa" || true)
    n_hairpin=$(grep -ci "^>$code-" "$src/hairpin.fa" || true)
    (( n_mature > 0 && n_hairpin > 0 )) || die "MirGeneDB has no $code miRNAs (mature $n_mature, precursors $n_hairpin)"
    : > "$renamed"
    normalize_note="gcf: MirGeneDB $mirgenedb_release, $n_mature $code mature/star and $n_hairpin precursor sequences (all species: $(grep -c '^>' "$src/mature.fa") and $(grep -c '^>' "$src/hairpin.fa"))"
    echo "$normalize_note"
fi
for f in mature hairpin; do
    gzip -n "$src/$f.fa"
done

# piRNA clusters (unitas formats them into piRclDB)
fetch "https://www.pirnaclusterdb.org/data/FASTA/$ens_name.piRNAclusters.fasta" "$src/piRNAclusters.fasta" fasta
pirc_date=$(date -u +%d.%m.%Y)

# SILVA rRNA: the species' SSU and LSU Ref entries, in the old server's file layout
silva=https://ftp.arb-silva.de/release_$silva_release/Exports
for unit in SSU LSU; do
    fasta=$src/SILVA_${silva_release}_${unit}Ref_tax_silva.fasta.gz
    taxmap=$src/taxmap_embl_${unit,,}_ref_$silva_release.txt.gz
    fetch_md5 "$silva/$(basename "$fasta")" "$fasta" fasta.gz
    fetch_md5 "$silva/taxonomy/$(basename "$taxmap")" "$taxmap"
    out=$U/SILVA_rRNA/SILVA_${unit}_$species.fasta
    awk -v taxid="$taxid" -v unit="$unit" -f "$silva_awk" <(gzip -dc "$taxmap") <(gzip -dc "$fasta") \
        > "$out" 2> "$workdir/silva_$unit.log" || die "SILVA $unit selection failed: $(cat "$workdir/silva_$unit.log")"
    cat "$workdir/silva_$unit.log"
    printf '%s\t%s\t%s\t%s\n' "SILVA_rRNA.$unit" "gcf:unitas_silva_species.awk taxid $taxid" \
        "$(sha256sum "$out" | cut -d' ' -f1)" "NA" >> "$sources"
    rm -f "$fasta"
done

printf '%s' "$silva_release" > "$U/SILVA_rRNA/release"
printf 'NA' > "$U/SeqMap/release"

# URL tables (Perl, evaluated by unitas as on the old server)
cat > "$U/URLs/gtRNAdb" <<EOF
%gtRNAdb_urls=('$species'=>'file://$src/$trna');
\$miRBase_mature='file://$src/mature.fa.gz';
\$miRBase_hairpin='file://$src/hairpin.fa.gz';
\$miRBase_release='$mirna_release_field';
\$ensembl_release='$ensembl';
\$ensemblgenomes_release='NA';
\$piRclDB_date='$pirc_date';
EOF
echo "%piRclDB_urls=('$species'=>'file://$src/piRNAclusters.fasta');" > "$U/URLs/piRclDB"
echo "%ensembl_ncRNA=('$species'=>'file://$src/primary.$ncrna');" > "$U/URLs/Ensembl_ncRNA"
echo "%ensembl_cDNA=('$species'=>'file://$src/primary.$cdna');" > "$U/URLs/Ensembl_cDNA"

echo "build UNITAS_refdump_$species (Ensembl $ensembl $ens_asm, GtRNAdb $(basename "$gtrnadb"), $mirna_label)"
log=$workdir/run/refdump.log
if ! (cd "$workdir/run" && unitas.pl -refdump -species "$species" -mirror "$mirror" > "$log" 2>&1) \
        || grep -q 'ERROR' "$log"; then
    tail -n 30 "$log" >&2
    die "unitas -refdump failed for $species (log: $log)"
fi

dump=$workdir/run/UNITAS_refdump_$species
for f in db_versions.info ncRNA.fas cDNA.fas tRF-1.fas tRNA_leader.fas miRBase_mature piRclDB \
         "miRBase_hairpin_$org.fas" "miRBase_hairpin_non-$org.fas"; do
    [[ -s $dump/$f ]] || die "dump is missing $f"
done
# Species hairpins are named from the normalized header; none may keep the species prefix.
# (miRBase_hairpin_non-$org.fas is named from the record IDs, which always carry a prefix.)
if grep -qi "^>$code-" "$dump/miRBase_hairpin_$org.fas"; then
    die "miRBase_hairpin_$org.fas has $code- names: $(grep -i "^>$code-" "$dump/miRBase_hairpin_$org.fas" | head -3 | tr '\n' ' ')"
fi
# Names (gcfntnu/gcf-docker#56): no '>' inside a header, and no <symbol>-(n) name without the gene ID.
bad=$(grep -h '^>.*>' "$dump/ncRNA.fas" "$dump/cDNA.fas" | head -3 | tr '\n' ' ' || true)
[[ -z $bad ]] || die "headers with '>' after the first character (unitas.pl without unitas-1.8.0-6.patch?): $bad"
bad=$(grep -E -- '-\([0-9]+\)$' "$dump/ncRNA.fas" | head -3 | tr '\n' ' ' || true)
[[ -z $bad ]] || die "ncRNA.fas names without the gene ID, <symbol>-(n) (unitas.pl without unitas-1.8.0-6.patch?): $bad"
# gcfntnu/gcf-docker#72: every cDNA name carries the Ensembl gene ID, <symbol>-<gene>.<version> or <gene>.<version>.
bad=$(grep '^>' "$dump/cDNA.fas" | grep -Ev '^>[^|]+\|(.+-)?ENS[A-Z]*G[0-9]+(\.[0-9]+)?$' | head -3 | tr '\n' ' ' || true)
[[ -z $bad ]] || die "cDNA.fas names without the Ensembl gene ID (unitas.pl without unitas-1.8.0-11.patch?): $bad"
# gcfntnu/gcf-docker#71: every tRF-1 and tRNA-leader record names a tRNA record of ncRNA.fas (an Mt_tRNA one by its
# name without the gene ID, as UNITAS's own files named them), so that its fragments can be traced to that tRNA.
bad=$(awk 'FNR == 1 { file++ }
    file == 1 && /^>(tRNA|Mt_tRNA)\|/ && !/\|(tRF-1|tRNA-leader)_/ {
        n = substr($0, 2); if (n ~ /^Mt_tRNA\|/) sub(/-ENS[A-Z]*G[0-9]+(\.[0-9]+)?(_\([0-9]+\))?$/, "", n); have[n] = 1; next }
    file > 1 && /^>/ { n = substr($0, 2); sub(/\|(tRF-1|tRNA-leader)_/, "|", n); if (!(n in have)) print }' \
    "$dump/ncRNA.fas" "$dump/tRF-1.fas" "$dump/tRNA_leader.fas" | head -3 | tr '\n' ' ' || true)
[[ -z $bad ]] || die "tRF-1 or tRNA-leader records whose tRNA has no record in ncRNA.fas: $bad"
# gcfntnu/gcf-docker#61 and #62: the 45S pre-rRNA in ncRNA.fas, and snoRNA/scaRNA copies masked by N in other ncRNA
# and cDNA records (host-gene transcripts), since UNITAS divides a read equally over every matching record.
# Masking first, so the 45S record is never masked.
perl "$extras" mask "$dump/ncRNA.fas" "$dump/cDNA.fas" | tee -a "$log" || die "masking snoRNA copies failed"
perl "$extras" add45s "$dump/ncRNA.fas" "$src/$pre_rrna.fa" "45S_pre-rRNA-$pre_rrna" "$pre_rrna" | tee -a "$log" \
    || die "adding the 45S pre-rRNA failed"
# gcfntnu/gcf-docker#65: the CCA on every mature tRNA, so that UNITAS's run-time check (by the last bases) adds nothing.
perl "$extras" cca "$dump/ncRNA.fas" | tee -a "$log" || die "adding CCA to the tRNAs failed"
bad=$(awk '/^>/ { t = ($0 ~ /^>(tRNA|Mt_tRNA)\|/ && $0 !~ /tRF-1_|tRNA-leader_/); next } t && $0 !~ /CCA$/' "$dump/ncRNA.fas" | head -1 || true)
[[ -z $bad ]] || die "a mature tRNA record of ncRNA.fas does not end in CCA: $bad"
if (( ! keep_raw )); then
    rm -f "$dump/ensembl_ncRNA" "$dump/ensembl_cDNA" "$dump/miRBase_hairpin"
fi
cp "$sources" "$dump/gcf_sources.tsv"
if [[ $mirna_db == mirbase ]]; then
    cp "$renamed" "$dump/gcf_hairpin_renamed.tsv"
else
    cp "$src/mirgenedb_$code.gff3" "$dump/gcf_mirgenedb.gff3"
fi
printf 'database\trelease\n%s\t%s\n' "$mirna_db" "${mirbase_release}${mirgenedb_release}" > "$dump/gcf_mirna_db.tsv"
# The dump's genome assembly (gcfntnu/gcf-docker#67): gcf-workflows checks ensembl_release against the genome's release.
printf 'key\tvalue\nspecies\t%s\nensembl_release\t%s\ngenome_assembly\t%s\nassembly_sources\t%s\ngtrnadb\t%s\nbuilder_image\t%s\n' \
    "$species" "$ensembl" "$ens_asm" 'Ensembl ncRNA, Ensembl cDNA, Ensembl GTF, Ensembl MT sequence, GtRNAdb tRNAs, UCSC genome' \
    "$gtrnadb" "${UNITAS_BUILD:-NA}" > "$dump/gcf_manifest.tsv"
cp "$log" "$dump/gcf_refdump.log"
printf '%s\n' "$normalize_note" "$flanks_note" >> "$dump/gcf_refdump.log"

rm -rf "$outdir/UNITAS_refdump_$species" "$outdir/UNITAS_refdump_$species.tar.gz"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime='1970-01-01' \
    -C "$workdir/run" -czf "$outdir/UNITAS_refdump_$species.tar.gz" "UNITAS_refdump_$species"
mv "$dump" "$outdir/"
echo "done: $outdir/UNITAS_refdump_$species.tar.gz"
cat "$outdir/UNITAS_refdump_$species/db_versions.info"
