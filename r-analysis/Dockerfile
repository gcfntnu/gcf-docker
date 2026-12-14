# gcfntnu/r-analysis: R for analysing gcf-workflows' canonical AnnData/MuData objects (gcf-docker#69; gcf-workflows
# docs/analysis-architecture.md). anndataR reads an .h5ad, or one modality of an .h5mu; limma and edgeR are there for the
# recurring analyses (differential expression), and readr lets edgeR::catchSalmon read Salmon folders. R packages are
# pinned in env.yml; the resolved environment of the published build is listed in packages.txt. smoke/ holds the reader
# test (a MuData written by gcfntnu/scanpy, the stack that writes gcf-workflows' objects, read back here) and a
# catchSalmon test on synthetic Salmon folders. Publish every rebuild under a new tag (4.5.3-1, ...).
FROM gcfntnu/r-base-conda:4.5.3@sha256:2b24479434bf4ec4961137252f79cff55fcd6d80ff38d8ced93a9345df1ceff5

ENV R_ANALYSIS_BUILD=4.5.3-1

COPY env.yml /tmp/env.yml
RUN conda env update --name base --file /tmp/env.yml && \
    rm /tmp/env.yml && \
    conda clean --all --yes

RUN test "$(Rscript -e 'cat(as.character(getRversion()))')" = "${R_VER}" && \
    ! conda list 2>&1 | grep -qi "error while loading" && \
    Rscript -e 'want <- c(anndataR = "1.2.3", limma = "3.68.5", edgeR = "4.10.7", rhdf5 = "2.56.1", SingleCellExperiment = "1.34.0", jsonlite = "2.0.0", readr = "2.2.0"); \
      for (p in names(want)) { suppressPackageStartupMessages(library(p, character.only = TRUE)); stopifnot(as.character(packageVersion(p)) == want[[p]]) }; \
      cat(paste(names(want), want), sep = "\n")'
