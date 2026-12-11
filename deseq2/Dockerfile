# DESeq2 of Bioconductor 3.24, for gcf-workflows' `deseq2` key: rnaseq's differential expression with DESeq2
# (rnaseq/analysis/scripts/de.R and de_deseq2.R). The frame reads the bulk MuData file with anndataR and rhdf5
# (common/scripts/read_h5mu.R) and writes its record with jsonlite; the volcano is base R graphics. Nothing else.
#
# Every source is pinned to one date, as in tximport/Dockerfile: R from rocker/r-ver (by digest), Ubuntu packages from
# the dated Ubuntu archive snapshot, CRAN and Bioconductor 3.24 packages (Ubuntu binaries) from the dated Posit Package
# Manager snapshots. The build fails unless the packages have the versions below; packages.txt records every R package
# of the published build:
#   docker run --rm gcfntnu/deseq2:<tag> Rscript -e 'ip <- installed.packages(); write.table(ip[order(ip[, "Package"]), c("Package", "Version")], quote = FALSE, row.names = FALSE, col.names = FALSE)' > packages.txt
# smoke/run.sh reads a small MuData written by gcfntnu/scanpy with gcf-workflows' reader and fits DESeq2 on it.
FROM rocker/r-ver:4.6.2@sha256:b344cf44c8cfb787d9e091cb88a9694fbc771e7600edaa7b545030babfc05bf3

ENV DESEQ2_BUILD=1.54.1
ARG SNAPSHOT_DATE=2026-12-10
ARG UBUNTU_SNAPSHOT=20261210T000000Z
ARG CRAN=https://p3m.dev/cran/__linux__/resolute/${SNAPSHOT_DATE}
ARG BIOC_MIRROR=https://p3m.dev/bioconductor/__linux__/resolute/${SNAPSHOT_DATE}
ARG BIOC_VERSION=3.24
ARG DESEQ2_VER=1.54.1

RUN apt-get update -o Acquire::Retries=10 -o APT::Update::Error-Mode=any --snapshot ${UBUNTU_SNAPSHOT} && \
    apt-get install -y --no-install-recommends -o Acquire::Retries=10 --snapshot ${UBUNTU_SNAPSHOT} \
        libcurl4-openssl-dev libssl-dev libxml2-dev zlib1g-dev libbz2-dev liblzma-dev libdeflate-dev && \
    rm -rf /var/lib/apt/lists/* && \
    echo "options(repos = c(CRAN = '${CRAN}'), BioC_mirror = '${BIOC_MIRROR}')" >> /usr/local/lib/R/etc/Rprofile.site

RUN Rscript -e "install.packages(c('BiocManager', 'jsonlite'), Ncpus = parallel::detectCores())" && \
    Rscript -e "BiocManager::install(version = '${BIOC_VERSION}', ask = FALSE, update = FALSE)" && \
    Rscript -e "BiocManager::install(c('DESeq2', 'anndataR', 'rhdf5'), ask = FALSE, update = FALSE, Ncpus = parallel::detectCores())" && \
    rm -rf /tmp/*

RUN Rscript -e " \
      got <- as.character(packageVersion('DESeq2')); \
      if (got != '${DESEQ2_VER}') stop('DESeq2 ', got); \
      for (p in c('DESeq2', 'anndataR', 'rhdf5', 'jsonlite')) suppressPackageStartupMessages(library(p, character.only = TRUE)); \
      cat('DESeq2', got, 'anndataR', as.character(packageVersion('anndataR')), R.version.string, '\n')"
