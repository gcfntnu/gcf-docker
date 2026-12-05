FROM gcfntnu/build-base:22.04

# unitas 1.8.0 with GCF fixes (image tag 1.8.0-12).
#   1.8.0-1: offline build and workflow fixes, see unitas-1.8.0-1.patch.
#   1.8.0-2: unitas_build_refdump.sh strips own species prefixes from miRBase hairpin names
#            (unitas_normalize_hairpin.awk, gcfntnu/gcf-docker#8). unitas.pl is unchanged.
#   1.8.0-3: unitas_build_refdump.sh --mirna-db mirgenedb builds dumps from MirGeneDB instead of
#            miRBase (unitas_mirgenedb2mirbase.awk, mirgenedb_species.tsv). unitas.pl is unchanged.
#   1.8.0-4: unitas_build_refdump.sh downloads miRBase from the release-specific URLs and requires
#            --mirbase-release; before, it took the current release and only used the option as a
#            label. unitas.pl is unchanged.
#   1.8.0-5: unitas_build_refdump.sh downloads piRNA clusters from piRNAclusterDB and SILVA 132 rRNA
#            (unitas_silva_species.awk) instead of copying them from an old dump; only tRF-1 and
#            tRNA leaders still come from --static-dir. unitas.pl is unchanged.
#   1.8.0-6: -refdump names Ensembl ncRNA records without a gene symbol by the transcript ID without
#            the FASTA '>', and keeps the gene ID in the names of a gene's further transcripts
#            (<symbol>-<gene>_(n)); before, those keys could merge transcripts of genes sharing a
#            symbol into one record (unitas-1.8.0-6.patch, gcfntnu/gcf-docker#56).
#            unitas_build_refdump.sh rejects dumps with either kind of name, and removes the
#            '>' inside the static rat tRF-1 and tRNA-leader names (tRF-1_>#297).
#   1.8.0-7: unitas_build_refdump.sh adds the species' 45S pre-rRNA (RefSeq) to ncRNA.fas (gcfntnu/gcf-docker#61)
#            and masks snoRNA/scaRNA copies inside host-gene transcripts in ncRNA.fas and cDNA.fas
#            (unitas_refdump_extras.pl, gcfntnu/gcf-docker#62). unitas.pl is unchanged.
#   1.8.0-8: review fixes to 1.8.0-7: the 45S download must name the pinned accession, the 45S is added after masking
#            and written through a checked temporary file, the helper is taken from beside the builder, --help prints
#            the whole header. Dumps built by 1.8.0-7 are the same (no 45S record held a masked base).
#   1.8.0-9: unitas_build_refdump.sh appends CCA to every mature tRNA record of ncRNA.fas (unitas_refdump_extras.pl cca,
#            gcfntnu/gcf-docker#65): UNITAS's run-time CCA check by the last bases gave tRNAs ending CC or CCA no or part
#            of their CCA. unitas.pl is unchanged; dumps built by 1.8.0-8 lack the step.
#   1.8.0-10: unitas_build_refdump.sh takes the genome assembly from --ensembl-release and the GtRNAdb set from the
#            assembly, stopping where no set exists (rat GRCr8, Ensembl 114 and later), and records the release and
#            assembly in gcf_manifest.tsv (gcfntnu/gcf-docker#67). Before, rat was always GRCr8 with GtRNAdb rn7.
#            unitas.pl is unchanged.
#   1.8.0-11: -refdump names Ensembl cDNA records <symbol>-<gene ID> (versioned), as ncRNA.fas records, or by the gene
#            ID alone without a symbol (unitas-1.8.0-11.patch, gcfntnu/gcf-docker#72). UNITAS keeps the longest
#            transcript per <transcript biotype>|<name>, so before, genes sharing a symbol kept one transcript between
#            them, and the names carried no gene ID. unitas_build_refdump.sh keeps the Ensembl ncRNA and cDNA to the
#            genes of the release's main GTF (the primary assembly: no alternative-haplotype or patch copies), and
#            rejects cDNA names without the gene ID.
#   1.8.0-12: unitas_build_refdump.sh builds the tRF-1 (3' trailer) and tRNA-leader records from the GtRNAdb tRNAs and
#            the UCSC genome of their assembly, and from the Mt_tRNA records of the Ensembl ncRNA FASTA and the MT
#            sequence (unitas_trna_flanks.pl, gcfntnu/gcf-docker#71), instead of reusing UNITAS's 2019 files, which
#            named the tRNAs of an older GtRNAdb set (rat: none). --static-dir is gone. The cDNA name check accepts
#            unversioned gene IDs (Ensembl 76-82). unitas.pl is unchanged. ca-certificates
#            is upgraded: the base image's 2021 store lacks the root of the UCSC download server (SSL.com TLS ECC
#            Root CA 2022).
#
# The upstream host (www.smallrnagroup.uni-mainz.de) is gone, so the script and SeqMap are
# supplied locally in files/ (git-ignored; local builds only):
#   files/unitas_1.8.0.pl  copy from the published image:
#       docker create --name u gcfntnu/unitas:1.8.0 && docker cp u:/opt/unitas/unitas_1.8.0.pl files/ && docker rm u
#   files/seqmap.exe       SeqMap 1.0.13 x86-64 Linux build (needs glibc >= 2.29)
#
# Annotation runs are offline: provide UNITAS_refdump_<species> in the working directory;
# seqmap.exe is picked up from PATH. Reference downloads and -riborase exit with an error.
# -refdump only works with -mirror DIR (a local copy of the old server layout); use
# unitas_build_refdump.sh to build reference dumps from Ensembl, GtRNAdb, the UCSC genome, miRBase or
# MirGeneDB, piRNAclusterDB and SILVA.

ENV UNITAS_VERSION=1.8.0
ENV UNITAS_BUILD=1.8.0-12
ARG UNITAS_PATCH=unitas-1.8.0-1.patch
ARG UNITAS_PATCH_REFDUMP=unitas-1.8.0-6.patch
ARG UNITAS_PATCH_CDNA=unitas-1.8.0-11.patch
ENV PATH=/opt/unitas:$PATH

RUN apt-get update --fix-missing && apt-get install -y \
    bzip2 \
    ca-certificates \
    perl \
    libssl-dev \
    libarchive-extract-perl \
    cpanminus \
    gcc-multilib \
    dos2unix \
    patch \
    sed && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

RUN cpanm LWP::Simple \
    LWP::UserAgent \
    Net::SSLeay \
    File::Path \
    Archive::Zip \
    File::Copy \
    File::Basename \
    Getopt::Long \
    Archive::Extract \
    LWP::Protocol::https \
    Scalar::Util

WORKDIR /opt/unitas
COPY files/unitas_${UNITAS_VERSION}.pl files/seqmap.exe ${UNITAS_PATCH} ${UNITAS_PATCH_REFDUMP} ${UNITAS_PATCH_CDNA} unitas_build_refdump.sh unitas_normalize_hairpin.awk \
     unitas_mirgenedb2mirbase.awk unitas_silva_species.awk unitas_refdump_extras.pl unitas_trna_flanks.pl mirgenedb_species.tsv ./
RUN dos2unix unitas_${UNITAS_VERSION}.pl
# Legacy header-length patches (already present in the script from gcfntnu/unitas:1.8.0; no-ops then)
RUN sed -i 's/head>30/head>1000/; s/head,0,27/head,0,1000/' unitas_${UNITAS_VERSION}.pl
RUN patch unitas_${UNITAS_VERSION}.pl < ${UNITAS_PATCH} \
    && patch unitas_${UNITAS_VERSION}.pl < ${UNITAS_PATCH_REFDUMP} \
    && patch unitas_${UNITAS_VERSION}.pl < ${UNITAS_PATCH_CDNA} \
    && rm ${UNITAS_PATCH} ${UNITAS_PATCH_REFDUMP} ${UNITAS_PATCH_CDNA} \
    && perl -c unitas_${UNITAS_VERSION}.pl
RUN ln -s unitas_${UNITAS_VERSION}.pl unitas.pl \
    && chmod 755 /opt/unitas/unitas* /opt/unitas/seqmap.exe \
    && seqmap.exe 2>&1 | grep -q 'SeqMap: Short Sequence Mapping Tool' \
    && printf '>hsa-mir-1 MI1 Homo sapiens hsa-miR-1 stem-loop\nACGU\n' \
       | awk -v report=/dev/null -f unitas_normalize_hairpin.awk 2>/dev/null \
       | grep -qx '>hsa-mir-1 MI1 Homo sapiens miR-1 stem-loop' \
    && printf '>Hsa-Let-7-P1b_pre\nACGU\n' \
       | awk -v kind=hairpin -v species=mirgenedb_species.tsv -f unitas_mirgenedb2mirbase.awk 2>/dev/null \
       | grep -qx '>Hsa-Let-7-P1b_pre Hsa-Let-7-P1b_pre Homo sapiens Let-7-P1b stem-loop' \
    && printf '>A1.1.4 Eukaryota;Homo sapiens (human)\nACGU\n' > /tmp/silva.fa \
    && printf 'h\nA1\t1\t4\tEukaryota;\tHomo sapiens (human)\t 9606\n' > /tmp/silva.tax \
    && awk -v taxid=9606 -v unit=SSU -f unitas_silva_species.awk /tmp/silva.tax /tmp/silva.fa 2>/dev/null \
       | tr '\n' ' ' | grep -qx '>rRNA|SSU:A1.1.4 ACGT ' \
    && rm /tmp/silva.fa /tmp/silva.tax \
    && perl -c unitas_refdump_extras.pl \
    && perl -c unitas_trna_flanks.pl
