# tximport, tximeta and DESeq2 of Bioconductor 3.24, for gcf-workflows' `tximport` key: the rnaseq tximport, tximeta,
# terminus and featureCounts quant rules, gcfdb's linked transcriptome and small RNA's VSN rule. Their scripts load
# argparse (which runs python3), readr, data.table, tximport, tximeta and DESeq2; tximport reads Salmon's
# inferential replicates with jsonlite.
#
# R comes from rocker/r-ver (pinned by digest); CRAN packages from a dated Posit Package Manager snapshot (Ubuntu
# binaries); Bioconductor packages from the 3.24 release, built from source. The build fails unless the three
# Bioconductor packages have the versions below, and packages.txt records every package of the published build:
#   docker run --rm gcfntnu/tximport:<tag> Rscript -e 'ip <- installed.packages(); write.table(ip[order(ip[, "Package"]), c("Package", "Version")], quote = FALSE, row.names = FALSE, col.names = FALSE)' > packages.txt
FROM rocker/r-ver:4.6.2@sha256:b344cf44c8cfb787d9e091cb88a9694fbc771e7600edaa7b545030babfc05bf3

ENV TXIMPORT_BUILD=1.42.0
ARG CRAN=https://p3m.dev/cran/__linux__/resolute/2026-12-10
ARG BIOC_VERSION=3.24
ARG TXIMPORT_VER=1.42.0
ARG TXIMETA_VER=1.32.0
ARG DESEQ2_VER=1.54.1

RUN apt-get update && apt-get install -y --no-install-recommends \
        python3 libcurl4-openssl-dev libssl-dev libxml2-dev zlib1g-dev libbz2-dev liblzma-dev libdeflate-dev \
        libpng-dev libsqlite3-dev && \
    rm -rf /var/lib/apt/lists/* && \
    echo "options(repos = c(CRAN = '${CRAN}'))" >> /usr/local/lib/R/etc/Rprofile.site

RUN Rscript -e "install.packages(c('BiocManager', 'argparse', 'readr', 'data.table', 'jsonlite'), Ncpus = parallel::detectCores())" && \
    Rscript -e "BiocManager::install(version = '${BIOC_VERSION}', ask = FALSE, update = FALSE)" && \
    Rscript -e "BiocManager::install(c('tximport', 'tximeta', 'DESeq2'), ask = FALSE, update = FALSE, Ncpus = parallel::detectCores())" && \
    rm -rf /tmp/*

RUN Rscript -e " \
      want <- c(tximport = '${TXIMPORT_VER}', tximeta = '${TXIMETA_VER}', DESeq2 = '${DESEQ2_VER}'); \
      got <- sapply(names(want), function(p) as.character(packageVersion(p))); \
      if (!identical(unname(got), unname(want))) stop('versions: ', paste(names(got), got, collapse = ', ')); \
      for (p in c('argparse', 'readr', 'data.table', 'jsonlite', names(want))) suppressPackageStartupMessages(library(p, character.only = TRUE)); \
      argparse::ArgumentParser()\$parse_args(character()); \
      cat('tximport', got[['tximport']], 'tximeta', got[['tximeta']], 'DESeq2', got[['DESeq2']], R.version.string, '\n')"
