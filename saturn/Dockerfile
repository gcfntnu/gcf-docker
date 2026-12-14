# satuRn of Bioconductor 3.24, for gcf-workflows' `saturn` key: rnaseq's differential transcript usage (DTU) with satuRn
# (fitDTU, testDTU) on the transcript modality of the bulk MuData file. The frame reads that file with anndataR and rhdf5
# (common/scripts/read_h5mu.R), filters transcripts with edgeR's filterByExpr and writes its record with jsonlite.
# edgeR is a Suggests of satuRn, so it is installed by name. Nothing else (no stageR, DEXSeq or DRIMSeq).
#
# Every source is pinned to one date, as in deseq2/Dockerfile: R from rocker/r-ver (by digest), Ubuntu packages from
# the dated Ubuntu archive snapshot, CRAN and Bioconductor 3.24 packages (Ubuntu binaries) from the dated Posit Package
# Manager snapshots. The build fails unless the packages have the versions below; packages.txt records every R package
# of the published build:
#   docker run --rm gcfntnu/saturn:<tag> Rscript -e 'ip <- installed.packages(); write.table(ip[order(ip[, "Package"]), c("Package", "Version")], quote = FALSE, row.names = FALSE, col.names = FALSE)' > packages.txt
# smoke/run.sh reads a small MuData written by gcfntnu/scanpy with gcf-workflows' reader and tests a planted usage switch.
FROM rocker/r-ver:4.6.2@sha256:b344cf44c8cfb787d9e091cb88a9694fbc771e7600edaa7b545030babfc05bf3

ENV SATURN_BUILD=1.22.0
ARG SNAPSHOT_DATE=2026-12-10
ARG UBUNTU_SNAPSHOT=20261210T000000Z
ARG CRAN=https://p3m.dev/cran/__linux__/resolute/${SNAPSHOT_DATE}
ARG BIOC_MIRROR=https://p3m.dev/bioconductor/__linux__/resolute/${SNAPSHOT_DATE}
ARG BIOC_VERSION=3.24
ARG SATURN_VER=1.22.0

RUN apt-get update -o Acquire::Retries=10 -o APT::Update::Error-Mode=any --snapshot ${UBUNTU_SNAPSHOT} && \
    apt-get install -y --no-install-recommends -o Acquire::Retries=10 --snapshot ${UBUNTU_SNAPSHOT} \
        libcurl4-openssl-dev libssl-dev libxml2-dev zlib1g-dev libbz2-dev liblzma-dev libdeflate-dev && \
    rm -rf /var/lib/apt/lists/* && \
    echo "options(repos = c(CRAN = '${CRAN}'), BioC_mirror = '${BIOC_MIRROR}')" >> /usr/local/lib/R/etc/Rprofile.site

RUN Rscript -e "install.packages(c('BiocManager', 'jsonlite'), Ncpus = parallel::detectCores())" && \
    Rscript -e "BiocManager::install(version = '${BIOC_VERSION}', ask = FALSE, update = FALSE)" && \
    Rscript -e "BiocManager::install(c('satuRn', 'edgeR', 'anndataR', 'rhdf5'), ask = FALSE, update = FALSE, Ncpus = parallel::detectCores())" && \
    rm -rf /tmp/*

RUN Rscript -e " \
      got <- as.character(packageVersion('satuRn')); \
      if (got != '${SATURN_VER}') stop('satuRn ', got); \
      for (p in c('satuRn', 'edgeR', 'anndataR', 'rhdf5', 'jsonlite')) suppressPackageStartupMessages(library(p, character.only = TRUE)); \
      cat('satuRn', got, 'edgeR', as.character(packageVersion('edgeR')), 'limma', as.character(packageVersion('limma')), \
          'anndataR', as.character(packageVersion('anndataR')), R.version.string, '\n')"
