# tximport and DESeq2 of Bioconductor 3.24, for gcf-workflows' `tximport` key: the rnaseq tximport, terminus and
# featureCounts quant rules and small RNA's VSN rule. Their scripts load argparse (which runs python3), readr,
# data.table, tximport and DESeq2; tximport reads Salmon's inferential replicates with jsonlite. tximeta is left out
# from 1.42.0-1: its rules in gcf-workflows are reached from no target and are to be removed.
#
# Every source is pinned to one date, so a rebuild resolves the same packages: R from rocker/r-ver (by digest), Ubuntu
# packages from the dated Ubuntu archive snapshot, and CRAN and Bioconductor 3.24 packages (Ubuntu binaries) from the
# dated Posit Package Manager snapshots. The build fails unless the two Bioconductor packages have the versions
# below, and packages.txt records every R package of the published build:
#   docker run --rm gcfntnu/tximport:<tag> Rscript -e 'ip <- installed.packages(); write.table(ip[order(ip[, "Package"]), c("Package", "Version")], quote = FALSE, row.names = FALSE, col.names = FALSE)' > packages.txt
FROM rocker/r-ver:4.6.2@sha256:b344cf44c8cfb787d9e091cb88a9694fbc771e7600edaa7b545030babfc05bf3

ENV TXIMPORT_BUILD=1.42.0-1
ARG SNAPSHOT_DATE=2026-12-10
ARG UBUNTU_SNAPSHOT=20261210T000000Z
ARG CRAN=https://p3m.dev/cran/__linux__/resolute/${SNAPSHOT_DATE}
ARG BIOC_MIRROR=https://p3m.dev/bioconductor/__linux__/resolute/${SNAPSHOT_DATE}
ARG BIOC_VERSION=3.24
ARG TXIMPORT_VER=1.42.0
ARG DESEQ2_VER=1.54.1

RUN apt-get update -o Acquire::Retries=10 -o APT::Update::Error-Mode=any --snapshot ${UBUNTU_SNAPSHOT} && \
    apt-get install -y --no-install-recommends -o Acquire::Retries=10 --snapshot ${UBUNTU_SNAPSHOT} \
        python3 libcurl4-openssl-dev libssl-dev libxml2-dev zlib1g-dev libbz2-dev liblzma-dev libdeflate-dev \
        libpng-dev libsqlite3-dev && \
    rm -rf /var/lib/apt/lists/* && \
    echo "options(repos = c(CRAN = '${CRAN}'), BioC_mirror = '${BIOC_MIRROR}')" >> /usr/local/lib/R/etc/Rprofile.site

RUN Rscript -e "install.packages(c('BiocManager', 'argparse', 'readr', 'data.table', 'jsonlite'), Ncpus = parallel::detectCores())" && \
    Rscript -e "BiocManager::install(version = '${BIOC_VERSION}', ask = FALSE, update = FALSE)" && \
    Rscript -e "BiocManager::install(c('tximport', 'DESeq2'), ask = FALSE, update = FALSE, Ncpus = parallel::detectCores())" && \
    rm -rf /tmp/*

RUN Rscript -e " \
      want <- c(tximport = '${TXIMPORT_VER}', DESeq2 = '${DESEQ2_VER}'); \
      got <- sapply(names(want), function(p) as.character(packageVersion(p))); \
      if (!identical(unname(got), unname(want))) stop('versions: ', paste(names(got), got, collapse = ', ')); \
      for (p in c('argparse', 'readr', 'data.table', 'jsonlite', names(want))) suppressPackageStartupMessages(library(p, character.only = TRUE)); \
      argparse::ArgumentParser()\$parse_args(character()); \
      cat('tximport', got[['tximport']], 'DESeq2', got[['DESeq2']], R.version.string, '\n')"
