# Candidate methods for differential transcript usage (DTU), for the method benchmark in gcf-benchmarks: DEXSeq, DRIMSeq
# and fishpond of Bioconductor 3.24. Experimental: gcf-workflows does not use this image. The benchmark's frame reads a
# bulk MuData file with anndataR and rhdf5 (gcf-workflows' common/scripts/read_h5mu.R), filters transcripts with edgeR's
# filterByExpr and writes its record with jsonlite.
#
# Every source is pinned to one date, as in saturn/Dockerfile, so that R, edgeR, limma and the reader are those of that
# image: R from rocker/r-ver (by digest), Ubuntu packages from the dated Ubuntu archive snapshot, CRAN and Bioconductor
# 3.24 packages (Ubuntu binaries) from the dated Posit Package Manager snapshots. The build fails unless the packages have
# the versions below; packages.txt records every R package of the build:
#   docker run --rm gcfntnu/dtu-candidates:<tag> Rscript -e 'ip <- installed.packages(); write.table(ip[order(ip[, "Package"]), c("Package", "Version")], quote = FALSE, row.names = FALSE, col.names = FALSE)' > packages.txt
# The tag is the Bioconductor release, because there is no main tool. smoke/run.sh tests a planted usage switch with each.
FROM rocker/r-ver:4.6.2@sha256:b344cf44c8cfb787d9e091cb88a9694fbc771e7600edaa7b545030babfc05bf3

ENV DTU_CANDIDATES_BUILD=3.24
ARG SNAPSHOT_DATE=2026-12-10
ARG UBUNTU_SNAPSHOT=20261210T000000Z
ARG CRAN=https://p3m.dev/cran/__linux__/resolute/${SNAPSHOT_DATE}
ARG BIOC_MIRROR=https://p3m.dev/bioconductor/__linux__/resolute/${SNAPSHOT_DATE}
ARG BIOC_VERSION=3.24
ARG DEXSEQ_VER=1.60.0
ARG DRIMSEQ_VER=1.42.0
ARG FISHPOND_VER=2.20.0
ARG EDGER_VER=5.0.0

RUN apt-get update -o Acquire::Retries=10 -o APT::Update::Error-Mode=any --snapshot ${UBUNTU_SNAPSHOT} && \
    apt-get install -y --no-install-recommends -o Acquire::Retries=10 --snapshot ${UBUNTU_SNAPSHOT} \
        libcurl4-openssl-dev libssl-dev libxml2-dev libpng-dev zlib1g-dev libbz2-dev liblzma-dev libdeflate-dev && \
    rm -rf /var/lib/apt/lists/* && \
    echo "options(repos = c(CRAN = '${CRAN}'), BioC_mirror = '${BIOC_MIRROR}')" >> /usr/local/lib/R/etc/Rprofile.site

RUN Rscript -e "install.packages(c('BiocManager', 'jsonlite'), Ncpus = 4)" && \
    Rscript -e "BiocManager::install(version = '${BIOC_VERSION}', ask = FALSE, update = FALSE)" && \
    Rscript -e "BiocManager::install(c('DEXSeq', 'DRIMSeq', 'fishpond', 'edgeR', 'anndataR', 'rhdf5'), ask = FALSE, update = FALSE, Ncpus = 4)" && \
    rm -rf /tmp/*

RUN Rscript -e " \
      want <- c(DEXSeq = '${DEXSEQ_VER}', DRIMSeq = '${DRIMSEQ_VER}', fishpond = '${FISHPOND_VER}', edgeR = '${EDGER_VER}'); \
      got <- sapply(names(want), function(p) as.character(packageVersion(p))); \
      if (any(got != want)) stop(paste(names(want), got, collapse = ', ')); \
      for (p in c(names(want), 'anndataR', 'rhdf5', 'jsonlite')) suppressPackageStartupMessages(library(p, character.only = TRUE)); \
      cat(paste(names(got), got), 'DESeq2', as.character(packageVersion('DESeq2')), 'limma', as.character(packageVersion('limma')), R.version.string, '\n')"
