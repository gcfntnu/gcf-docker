# Reads each modality of the MuData that make_h5mu.py wrote, with anndataR, and checks it against the expected values:
# identities and order, the sample sheet's text as written, library sizes, X (dense and sparse, fractional), layers and
# var. Run in gcfntnu/r-analysis: Rscript read_h5mu.R <in.h5mu> <expected.json>
#
# anndataR 1.2.3 reads the root of a file; a modality of an .h5mu is read by passing its group, opened with rhdf5, and
# asking for the HDF5AnnData backend: read_h5ad's own conversion then closes the handle with H5Fclose, which fails for a
# group. The backend's methods convert it, and the group and file are closed here.
suppressPackageStartupMessages({
  library(anndataR)
  library(jsonlite)
})
args <- commandArgs(trailingOnly = TRUE)
want <- fromJSON(args[2], simplifyVector = TRUE, simplifyMatrix = TRUE)
read_modality <- function(path, mod, as = 'InMemoryAnnData') {
  file <- rhdf5::H5Fopen(path, flags = 'H5F_ACC_RDONLY', native = FALSE)
  on.exit(rhdf5::H5Fclose(file))
  group <- rhdf5::H5Gopen(file, paste0('mod/', mod))
  on.exit(rhdf5::H5Gclose(group), add = TRUE, after = FALSE)
  # an open handle is not marked read-only, so anndataR warns about read/write mode; the file is opened read-only
  backend <- withCallingHandlers(read_h5ad(group, as = 'HDF5AnnData', mode = 'r'),
                                 warning = function(w) if (grepl('read/write mode', conditionMessage(w))) invokeRestart('muffleWarning'))
  switch(as, InMemoryAnnData = backend$as_InMemoryAnnData(), SingleCellExperiment = backend$as_SingleCellExperiment())
}
check <- function(ok, what) if (!isTRUE(ok)) stop('read_h5mu: ', what, call. = FALSE)
for (mod in c('mirna', 'isomir')) {
  adata <- read_modality(args[1], mod)
  m <- want$mods[[mod]]
  check(identical(adata$obs_names, want$obs_names), paste(mod, 'obs_names'))
  check(identical(adata$var_names, m$var_names), paste(mod, 'var_names'))
  for (column in names(want$obs)) {
    check(identical(as.character(adata$obs[[column]]), want$obs[[column]]), sprintf('%s obs[%s] as written: %s', mod, column,
                                                                                     paste(as.character(adata$obs[[column]]), collapse = ', ')))
  }
  check(is.numeric(adata$obs$libsize_mirna) && identical(as.numeric(adata$obs$libsize_mirna), want$libsize_mirna), paste(mod, 'libsize_mirna'))
  x <- as.matrix(adata$X)
  check(identical(unname(x), unname(m$X)), paste(mod, 'X'))
  for (layer in names(m$layers)) check(identical(unname(as.matrix(adata$layers[[layer]])), unname(m$layers[[layer]])), paste(mod, 'layer', layer))
  for (column in names(m$var)) check(identical(as.character(adata$var[[column]]), m$var[[column]]), sprintf('%s var[%s]', mod, column))
  cat(sprintf('%s: %d x %d, X %s, obs and var as written\n', mod, nrow(x), ncol(x), class(adata$X)[1]))
}
sce <- read_modality(args[1], 'mirna', as = 'SingleCellExperiment')
check(identical(as.character(SummarizedExperiment::colData(sce)$batch), want$obs$batch), 'SingleCellExperiment colData as written')
check(identical(unname(as.matrix(SummarizedExperiment::assay(sce, 'X'))), unname(t(want$mods$mirna$X))), 'SingleCellExperiment assay X')
cat('anndataR', as.character(packageVersion('anndataR')), 'reads both modalities as written\n')
