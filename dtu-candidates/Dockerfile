# Candidate methods for differential transcript usage (DTU), for the method benchmark in gcf-benchmarks, release 3.24-1:
# the image gcfntnu/dtu-candidates:3.24 (Dockerfile-3.24: DEXSeq, DRIMSeq, fishpond), unchanged, plus DoubleExpSeq, glmmTMB,
# crumblr with variancePartition, BANDITS and CompDTUReg. Experimental: gcf-workflows does not use this image.
#
# Built on 3.24 by digest, and installed from the same dated Posit Package Manager snapshots (its Rprofile.site), so the
# packages that 3.24 has keep their versions: the build fails if any of them changes. CompDTUReg is not on CRAN or
# Bioconductor; it is installed from its GitHub commit, checked by sha256. packages.txt records every R package of the build:
#   docker run --rm gcfntnu/dtu-candidates:<tag> Rscript -e 'ip <- installed.packages(); write.table(ip[order(ip[, "Package"]), c("Package", "Version")], quote = FALSE, row.names = FALSE, col.names = FALSE)' > packages.txt
# smoke/run.sh tests a planted usage switch with each method. Licences: glmmTMB AGPL-3, CompDTUReg GPL-2, the others GPL or
# Artistic-2.0 (their DESCRIPTION files).
FROM gcfntnu/dtu-candidates:3.24@sha256:5dfd61f90df34ef4201de9c80e25db8442690513c324697af507914020dfa8ab

ENV DTU_CANDIDATES_BUILD=3.24-1
ARG DOUBLEEXPSEQ_VER=1.1
ARG GLMMTMB_VER=1.1.15.2
ARG TMB_VER=1.9.27
ARG MATRIX_VER=1.7.6
ARG CRUMBLR_VER=1.6.0
ARG VARIANCEPARTITION_VER=1.44.0
ARG BANDITS_VER=1.30.0
ARG COMPDTUREG_COMMIT=d824df39f8628f8ffc9171edc7d673df7520ec1f
ARG COMPDTUREG_SHA256=abbf64984b921c601d222da862e719f90e20b6f1cce468df8c4d6e3602c41538

ARG UBUNTU_SNAPSHOT=20261210T000000Z
# System libraries that the new packages' binaries need (fs, through crumblr: libuv), from 3.24's Ubuntu snapshot.
RUN apt-get update -o Acquire::Retries=10 -o APT::Update::Error-Mode=any --snapshot ${UBUNTU_SNAPSHOT} && \
    apt-get install -y --no-install-recommends -o Acquire::Retries=10 --snapshot ${UBUNTU_SNAPSHOT} libuv1 && \
    rm -rf /var/lib/apt/lists/*

# The versions of 3.24, to check after the installs below.
RUN Rscript -e "ip <- installed.packages(); write.table(ip[, c('Package', 'Version')], '/tmp/before.tsv', quote = FALSE, row.names = FALSE, col.names = FALSE)"

RUN Rscript -e "install.packages(c('DoubleExpSeq', 'glmmTMB', 'compositions', 'gtools', 'plyr', 'data.table'), Ncpus = 4)" && \
    Rscript -e "BiocManager::install(c('crumblr', 'variancePartition', 'BANDITS', 'GenomicFeatures', 'tximport'), ask = FALSE, update = FALSE, Ncpus = 4)" && \
    Rscript -e "download.file('https://codeload.github.com/skvanburen/CompDTUReg/tar.gz/${COMPDTUREG_COMMIT}', '/tmp/CompDTUReg.tar.gz', mode = 'wb')" && \
    echo "${COMPDTUREG_SHA256}  /tmp/CompDTUReg.tar.gz" | sha256sum -c - && \
    R CMD INSTALL /tmp/CompDTUReg.tar.gz && \
    rm -rf /tmp/CompDTUReg.tar.gz /tmp/Rtmp* /tmp/downloaded_packages

# Every installed package loads (a missing system library shows here, as it would at run time), except base R's tcltk,
# which the rocker base has without Tcl/Tk, as 3.24 had.
RUN Rscript -e "bad <- Filter(function(p) inherits(try(loadNamespace(p), silent = TRUE), 'try-error'), setdiff(rownames(installed.packages()), 'tcltk')); \
      if (length(bad)) stop('packages that do not load: ', paste(bad, collapse = ', '))"

RUN Rscript -e " \
      before <- read.table('/tmp/before.tsv', col.names = c('p', 'v'), colClasses = 'character'); \
      now <- installed.packages()[, 'Version']; \
      changed <- before[now[before\$p] != before\$v, ]; \
      if (nrow(changed)) stop('versions of 3.24 changed: ', paste(changed\$p, changed\$v, '->', now[changed\$p], collapse = ', ')); \
      want <- c(DoubleExpSeq = '${DOUBLEEXPSEQ_VER}', glmmTMB = '${GLMMTMB_VER}', TMB = '${TMB_VER}', Matrix = '${MATRIX_VER}', \
                crumblr = '${CRUMBLR_VER}', variancePartition = '${VARIANCEPARTITION_VER}', BANDITS = '${BANDITS_VER}', CompDTUReg = '1.0.13'); \
      got <- sapply(names(want), function(p) as.character(packageVersion(p))); \
      if (any(got != want)) stop(paste(names(want), got, collapse = ', ')); \
      for (p in c(names(want), 'DEXSeq', 'DRIMSeq', 'fishpond', 'edgeR', 'anndataR', 'rhdf5', 'jsonlite')) suppressPackageStartupMessages(library(p, character.only = TRUE)); \
      cat(paste(names(got), got), R.version.string, '\n')" && \
    rm /tmp/before.tsv
