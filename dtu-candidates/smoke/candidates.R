# Reads the transcript modality of saturn/smoke/make_h5mu.py's file with gcf-workflows' reader, filters with edgeR's
# filterByExpr and tests differential transcript usage, group b against a, with DEXSeq, DRIMSeq and fishpond. Each has to
# call the ten planted switches at 0.05 and give them the right direction, and none may call a gene whose transcripts all
# change by the same factor. This shows that the packages work here; it says nothing about their error rates.
# Usage: Rscript candidates.R <object.h5mu> <gcf-workflows checkout>
a <- commandArgs(TRUE)
source(file.path(a[2], 'common', 'scripts', 'read_h5mu.R'))
suppressPackageStartupMessages({ library(DEXSeq); library(DRIMSeq); library(fishpond); library(edgeR) })
check <- function(ok, what) if (!isTRUE(ok)) stop('dtu-candidates smoke: ', what, call. = FALSE)
tx <- read_h5mu_modality(a[1], 'transcript')
counts <- t(as.matrix(tx$X))
dimnames(counts) <- list(as.character(tx$var_names), as.character(tx$obs_names))
gene_id <- setNames(as.character(tx$var$gene_id), rownames(counts))
group <- factor(as.character(tx$obs$Sample_Group))
keep <- filterByExpr(counts, design = model.matrix(~ group))
keep[keep] <- ave(seq_along(gene_id[keep]), gene_id[keep], FUN = length) > 1
y <- counts[keep, ]
gene <- gene_id[keep]
down <- sprintf('G%03d.T1', 0:9)  # share 0.8 in a, 0.2 in b
up <- sprintf('G%03d.T2', 0:9)
scaled <- grep('^G01[0-4]\\.', rownames(y), value = TRUE)
check(all(c(down, up) %in% rownames(y)) && length(scaled) == 10, 'the planted transcripts pass the filter')
report <- function(name, padj, effect) {
  called <- names(padj)[which(padj < 0.05)]
  check(all(c(down, up) %in% called), paste(name, 'calls every planted switch; missed:', paste(setdiff(c(down, up), called), collapse = ' ')))
  check(all(effect[down] < 0) && all(effect[up] > 0), paste(name, 'gives the switches their direction'))
  check(all(is.finite(padj[scaled])) && !any(scaled %in% called), paste(name, 'tests the expression-only controls and does not call them'))
  cat(sprintf('%s: %d transcripts tested, %d called at 0.05, 20 of them planted\n', name, sum(!is.na(padj)), length(called)))
}

integers <- round(y)
storage.mode(integers) <- 'integer'
d <- DEXSeqDataSet(integers, data.frame(condition = group, row.names = colnames(y)), ~ sample + exon + condition:exon, rownames(y), unname(gene))
d <- estimateDispersions(estimateSizeFactors(d), quiet = TRUE)
d <- estimateExonFoldChanges(testForDEU(d, reducedModel = ~ sample + exon), fitExpToVar = 'condition')
r <- DEXSeqResults(d, independentFiltering = FALSE)
report('DEXSeq', setNames(r$padj, r$featureID), setNames(r$log2fold_b_a, r$featureID))
q <- perGeneQValue(r)
check(all(q[sprintf('G%03d', 0:9)] < 0.05), 'perGeneQValue calls the planted genes')

set.seed(1)  # dmPrecision draws genes
samples <- data.frame(sample_id = colnames(y), group = group)
m <- dmDSdata(data.frame(gene_id = unname(gene), feature_id = rownames(y), y, check.names = FALSE), samples)
m <- dmFilter(m, min_samps_gene_expr = 8, min_gene_expr = 10, min_samps_feature_expr = 4, min_feature_expr = 10, min_samps_feature_prop = 4, min_feature_prop = 0.1)
design <- model.matrix(~ group, DRIMSeq::samples(m))
m <- dmTest(dmFit(dmPrecision(m, design = design), design = design), coef = 'groupb')
r <- DRIMSeq::results(m, level = 'feature')
effect <- coefficients(m, level = 'feature')
report('DRIMSeq', setNames(r$adj_pvalue, r$feature_id), setNames(effect$groupb, effect$feature_id))

set.seed(1)  # the replicates, swish's ties and its permutations
draws <- setNames(lapply(1:20, function(i) matrix(rpois(length(y), y), nrow(y), dimnames = dimnames(y))), paste0('infRep', 1:20))
length <- matrix(1000, nrow(y), ncol(y), dimnames = dimnames(y))
s <- SummarizedExperiment(c(list(counts = y, abundance = y, length = length), draws), colData = DataFrame(group = group, row.names = colnames(y)), rowData = DataFrame(gene_id = unname(gene)))
s <- labelKeep(scaleInfReps(s))
s <- swish(isoformProportions(s[mcols(s)$keep, ]), x = 'group')
report('fishpond', setNames(mcols(s)$qvalue, rownames(s)), setNames(mcols(s)$log2FC, rownames(s)))
check(!file.exists('Rplots.pdf'), 'no Rplots.pdf left behind')
cat('smoke ok:', paste(c('DEXSeq', 'DRIMSeq', 'fishpond', 'DESeq2', 'edgeR', 'anndataR'), sapply(c('DEXSeq', 'DRIMSeq', 'fishpond', 'DESeq2', 'edgeR', 'anndataR'), function(p) as.character(packageVersion(p)))), '\n')
