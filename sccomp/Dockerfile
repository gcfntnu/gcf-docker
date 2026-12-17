# sccomp, a candidate method for differential transcript usage (DTU), for the method benchmark in gcf-benchmarks.
# Experimental: gcf-workflows does not use this image. sccomp (Bioconductor, GPL-3) fits a Bayesian beta-binomial model of
# composition in Stan, through cmdstanr and CmdStan; the benchmark fits it per gene, with the transcripts as the groups.
#
# Built on gcfntnu/dtu-candidates:3.24 by digest, which has R 4.6.2, the benchmark's frame reader (anndataR, rhdf5), edgeR
# and jsonlite, and installs from the same dated Posit Package Manager snapshots (its Rprofile.site): the build fails if a
# package of 3.24 changes version. CmdStan and cmdstanr are not on CRAN or Bioconductor: both come from their GitHub
# releases, checked by sha256. packages.txt records every R package of the build:
#   docker run --rm gcfntnu/sccomp:<tag> Rscript -e 'ip <- installed.packages(); write.table(ip[order(ip[, "Package"]), c("Package", "Version")], quote = FALSE, row.names = FALSE, col.names = FALSE)' > packages.txt
#
# The Stan models are compiled at build, as gcf-workflows runs images with a read-only root: sccomp writes the executables
# into the package's own stan folder and the model objects into $SCCOMP_MODELS/<sccomp version>. A run reads them from
# there when it passes cache_stan_model = Sys.getenv("SCCOMP_MODELS"). Without it, sccomp looks in the binary's built-in
# default (/home/builder/.sccomp_models), finds nothing, and stops on the read-only package folder when it tries to compile.
# smoke/run.sh <tag> fits a planted usage switch as Apptainer runs images (non-root, read-only root filesystem).
FROM gcfntnu/dtu-candidates:3.24@sha256:5dfd61f90df34ef4201de9c80e25db8442690513c324697af507914020dfa8ab

ENV SCCOMP_BUILD=2.6.0
ARG SCCOMP_VER=2.6.0
ARG INSTANTIATE_VER=0.2.4
ARG CMDSTANR_VER=0.9.0
ARG CMDSTANR_SHA256=55e1d9f7d2dba08771850243944606020c9ca4e682ff53ab6a4e9fbc3032a003
ARG CMDSTAN_VER=2.40.0
ARG CMDSTAN_SHA256=26d21c9737b35728e926f9b7a5d7362b38dc23e2e7d5e166c890e1fa74dac90c
ARG JOBS=4

ENV CMDSTAN=/opt/cmdstan/cmdstan-${CMDSTAN_VER}
ENV SCCOMP_MODELS=/opt/sccomp/models

ARG UBUNTU_SNAPSHOT=20261210T000000Z
# System libraries that the new packages' binaries need (fs, through sccomp: libuv), from 3.24's Ubuntu snapshot.
RUN apt-get update -o Acquire::Retries=10 -o APT::Update::Error-Mode=any --snapshot ${UBUNTU_SNAPSHOT} && \
    apt-get install -y --no-install-recommends -o Acquire::Retries=10 --snapshot ${UBUNTU_SNAPSHOT} libuv1 && \
    rm -rf /var/lib/apt/lists/*

# CmdStan from its release, built with its own TBB (make build).
RUN mkdir -p /opt/cmdstan && \
    Rscript -e "download.file('https://github.com/stan-dev/cmdstan/releases/download/v${CMDSTAN_VER}/cmdstan-${CMDSTAN_VER}.tar.gz', '/tmp/cmdstan.tar.gz', mode = 'wb')" && \
    echo "${CMDSTAN_SHA256}  /tmp/cmdstan.tar.gz" | sha256sum -c - && \
    tar -xzf /tmp/cmdstan.tar.gz -C /opt/cmdstan && \
    make -C ${CMDSTAN} build -j${JOBS} && \
    rm -rf /tmp/cmdstan.tar.gz ${CMDSTAN}/examples

# The versions of 3.24, to check after the installs below.
RUN Rscript -e "ip <- installed.packages(); write.table(ip[, c('Package', 'Version')], '/tmp/before.tsv', quote = FALSE, row.names = FALSE, col.names = FALSE)"

RUN Rscript -e "install.packages(c('checkmate', 'data.table', 'jsonlite', 'posterior', 'processx', 'R6', 'withr', 'rlang', 'instantiate'), Ncpus = 4)" && \
    Rscript -e "download.file('https://codeload.github.com/stan-dev/cmdstanr/tar.gz/refs/tags/v${CMDSTANR_VER}', '/tmp/cmdstanr.tar.gz', mode = 'wb')" && \
    echo "${CMDSTANR_SHA256}  /tmp/cmdstanr.tar.gz" | sha256sum -c - && \
    R CMD INSTALL /tmp/cmdstanr.tar.gz && \
    Rscript -e "BiocManager::install('sccomp', ask = FALSE, update = FALSE, Ncpus = 4)" && \
    rm -rf /tmp/cmdstanr.tar.gz /tmp/Rtmp* /tmp/downloaded_packages

# Compile every sccomp model (the fit, and the generated quantities that sccomp_replicate and sccomp_predict use).
RUN Rscript -e " \
      for (m in c('glm_multi_beta_binomial', 'glm_multi_beta_binomial_generate_data', 'glm_multi_beta_binomial_simulate_data')) \
        sccomp:::load_model(m, cache_dir = Sys.getenv('SCCOMP_MODELS'), threads = ${JOBS}); \
      stopifnot(length(list.files(file.path(Sys.getenv('SCCOMP_MODELS'), '${SCCOMP_VER}'), '[.]rds\$')) == 3)" && \
    rm -rf /tmp/Rtmp*

# Every installed package loads, except base R's tcltk, which the rocker base has without Tcl/Tk.
RUN Rscript -e "bad <- Filter(function(p) inherits(try(loadNamespace(p), silent = TRUE), 'try-error'), setdiff(rownames(installed.packages()), 'tcltk')); \
      if (length(bad)) stop('packages that do not load: ', paste(bad, collapse = ', '))"

RUN Rscript -e " \
      before <- read.table('/tmp/before.tsv', col.names = c('p', 'v'), colClasses = 'character'); \
      now <- installed.packages()[, 'Version']; \
      changed <- before[now[before\$p] != before\$v, ]; \
      if (nrow(changed)) stop('versions of 3.24 changed: ', paste(changed\$p, changed\$v, '->', now[changed\$p], collapse = ', ')); \
      want <- c(sccomp = '${SCCOMP_VER}', instantiate = '${INSTANTIATE_VER}', cmdstanr = '${CMDSTANR_VER}'); \
      got <- sapply(names(want), function(p) as.character(packageVersion(p))); \
      if (any(got != want)) stop(paste(names(want), got, collapse = ', ')); \
      stopifnot(as.character(cmdstanr::cmdstan_version()) == '${CMDSTAN_VER}', instantiate::stan_cmdstan_exists()); \
      for (p in c(names(want), 'anndataR', 'rhdf5', 'edgeR', 'jsonlite')) suppressPackageStartupMessages(library(p, character.only = TRUE)); \
      cat(paste(names(got), got), 'CmdStan', as.character(cmdstanr::cmdstan_version()), R.version.string, '\n')" && \
    rm /tmp/before.tsv
