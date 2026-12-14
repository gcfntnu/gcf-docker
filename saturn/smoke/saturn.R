# Reads the transcript modality of make_h5mu.py's file with gcf-workflows' reader, filters with edgeR's filterByExpr and
# tests differential transcript usage with satuRn (fitDTU, testDTU) for group b against a, with a design formula and a
# contrast matrix, once with a batch covariate (~ batch + Sample_Group) and once as group means (~ 0 + Sample_Group).
# The planted switches must be called on the empirical FDR, the genes whose transcripts all change by the same factor
# must not. Usage: Rscript saturn.R <object.h5mu> <gcf-workflows checkout>
#
# satuRn 1.22.0, as read from its code: testDTU applies a contrast by position (contrast %*% coefficients), so the
# contrast matrix has one row per design column, in the design's order; its row names are not matched. testDTU always
# draws its two diagnostic plots (diagplot1 and diagplot2 are not passed on), so a graphics device is opened first; without
# one, R writes Rplots.pdf to the working directory, and fails where that is read-only. The empirical p-values need at least
# 500 transcripts with a result.
a <- commandArgs(TRUE)
source(file.path(a[2], 'common', 'scripts', 'read_h5mu.R'))
suppressPackageStartupMessages({ library(satuRn); library(edgeR); library(SummarizedExperiment) })
check <- function(ok, what) if (!isTRUE(ok)) stop('saturn smoke: ', what, call. = FALSE)
tx <- read_h5mu_modality(a[1], 'transcript')
counts <- t(as.matrix(tx$X))
dimnames(counts) <- list(as.character(tx$var_names), as.character(tx$obs_names))
gene_id <- setNames(as.character(tx$var$gene_id), rownames(counts))
coldata <- data.frame(Sample_Group = factor(as.character(tx$obs$Sample_Group)), batch = factor(as.character(tx$obs$batch)),
                      row.names = colnames(counts))
switched <- sprintf('G%03d.T%d', rep(0:9, each = 2), 1:2)
scaled <- grep('^G01[0-4]\\.', rownames(counts), value = TRUE)
designs <- list(additive = list(formula = ~ batch + Sample_Group, contrast = c(Sample_Groupb = 1)),
                means = list(formula = ~ 0 + Sample_Group, contrast = c(Sample_Groupb = 1, Sample_Groupa = -1)))
for (name in names(designs)) {
  d <- designs[[name]]
  design <- model.matrix(d$formula, coldata)
  keep <- filterByExpr(counts, design = design)
  keep[keep] <- ave(seq_along(gene_id[keep]), gene_id[keep], FUN = length) > 1  # a gene's only transcript has no usage
  se <- SummarizedExperiment(assays = list(counts = counts[keep, ]), colData = coldata,
                             rowData = DataFrame(isoform_id = rownames(counts)[keep], gene_id = gene_id[keep]))
  se <- fitDTU(se, formula = d$formula, parallel = FALSE, verbose = FALSE)
  fitted <- Filter(function(m) m@type == 'glm', rowData(se)[['fitDTUModels']])
  # the fitted coefficients are named design<column> (satuRn fits glm(y ~ -1 + design)), in the design's order
  check(length(fitted) > 0 && identical(names(fitted[[1]]@params$coefficients), paste0('design', colnames(design))), paste(name, 'coefficients in design order'))
  L <- matrix(0, ncol(design), 1, dimnames = list(colnames(design), 'b_vs_a'))
  L[names(d$contrast), 1] <- d$contrast
  pdf(NULL)
  se <- testDTU(se, contrasts = L, diagplot1 = FALSE, diagplot2 = FALSE)
  invisible(dev.off())
  r <- as.data.frame(rowData(se)[['fitDTUResult_b_vs_a']])
  check(sum(!is.na(r$empirical_pval)) >= 500, paste(name, 'empirical p-values computed'))
  called <- rownames(r)[which(r$empirical_FDR < 0.05)]
  check(all(switched %in% called), paste(name, 'every planted switch called; missed:', paste(setdiff(switched, called), collapse = ' ')))
  check(all(r[switched[c(TRUE, FALSE)], 'estimates'] < 0) && all(r[switched[c(FALSE, TRUE)], 'estimates'] > 0), paste(name, 'switch directions'))
  check(all(scaled %in% rownames(r)) && all(is.finite(r[scaled, 'empirical_FDR'])), paste(name, 'expression-only controls tested'))
  check(!any(scaled %in% called), paste(name, 'expression change without usage change not called'))
  cat(sprintf('%s (%s): %d of %d transcripts tested, %d called at empirical FDR 0.05 (%d planted, %d other)\n', name,
              deparse(d$formula), nrow(r), nrow(counts), length(called), sum(called %in% switched), sum(!called %in% switched)))
}
check(!file.exists('Rplots.pdf'), 'no Rplots.pdf left behind')
cat('smoke ok: satuRn', as.character(packageVersion('satuRn')), 'edgeR', as.character(packageVersion('edgeR')),
    'anndataR', as.character(packageVersion('anndataR')), '\n')
