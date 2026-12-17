# The methods that release 3.24-1 adds, on the same file and filter as candidates.R: DoubleExpSeq, a beta-binomial GLM with
# glmmTMB, crumblr (two-class weights, then limma), CompDTUReg and BANDITS. Each has to call the ten planted switches at
# 0.05 and none of the expression-only controls (glmmTMB on draws of its own, see there). BANDITS needs equivalence classes: each sample gets a made-up Salmon
# eq_classes.txt in which every transcript has a class of its own and the first two transcripts of a gene share one.
# This shows that the packages work here; it says nothing about their error rates.
# Usage: Rscript added.R <object.h5mu> <gcf-workflows checkout>
a <- commandArgs(TRUE)
source(file.path(a[2], 'common', 'scripts', 'read_h5mu.R'))
suppressPackageStartupMessages({ library(edgeR); library(DoubleExpSeq); library(glmmTMB); library(crumblr); library(limma); library(variancePartition)
  library(CompDTUReg); library(BANDITS) })
check <- function(ok, what) if (!isTRUE(ok)) stop('dtu-candidates smoke (added): ', what, call. = FALSE)
tx <- read_h5mu_modality(a[1], 'transcript')
counts <- t(as.matrix(tx$X))
dimnames(counts) <- list(as.character(tx$var_names), as.character(tx$obs_names))
gene_id <- setNames(as.character(tx$var$gene_id), rownames(counts))
group <- factor(as.character(tx$obs$Sample_Group))
keep <- filterByExpr(counts, design = model.matrix(~ group))
keep[keep] <- ave(seq_along(gene_id[keep]), gene_id[keep], FUN = length) > 1
y <- counts[keep, ]
gene <- gene_id[keep]
total <- rowsum(y, gene)[gene, , drop = FALSE]
rownames(total) <- rownames(y)
switches <- c(sprintf('G%03d.T1', 0:9), sprintf('G%03d.T2', 0:9))
scaled <- grep('^G01[0-4]\\.', rownames(y), value = TRUE)
check(all(switches %in% rownames(y)) && length(scaled) == 10, 'the planted transcripts pass the filter')
report <- function(name, padj, planted = switches, controls = scaled) {
  called <- names(padj)[which(padj < 0.05)]
  check(all(planted %in% called), paste(name, 'calls every planted switch; missed:', paste(setdiff(planted, called), collapse = ' ')))
  check(all(is.finite(padj[controls])) && !any(controls %in% called), paste(name, 'tests the expression-only controls and does not call them'))
  cat(sprintf('%s: %d tested, %d called at 0.05, %d of them planted\n', name, sum(!is.na(padj)), length(called), length(planted)))
}

r <- DBGLM1(round(y), round(total), as.character(group), contrast = c(1, 2))$All  # contrast: positions in order of first appearance (a, b)
report('DoubleExpSeq', setNames(r[, 'Adj.pVal'], rownames(r)))

# glmmTMB on beta-binomial draws of its own: on the shared object most counts are nearly binomial, and the fit then puts
# the dispersion at its boundary (phi towards infinity, no positive-definite Hessian, NA test); that is the method's
# business, not the image's. Here 20 transcripts, phi 20, the first ten with a share of 0.3 in a and 0.6 in b.
set.seed(2)
bb_n <- matrix(rpois(20 * 8, 400), 20)
bb_share <- cbind(matrix(0.3, 20, 4), matrix(rep(c(0.6, 0.3), each = 10), 20, 4))
bb_t <- matrix(rbinom(length(bb_n), bb_n, rbeta(length(bb_n), bb_share * 20, (1 - bb_share) * 20)), 20)
lrt <- function(i) {
  d <- data.frame(t = bb_t[i, ], rest = bb_n[i, ] - bb_t[i, ], group = group)
  full <- glmmTMB(cbind(t, rest) ~ group, family = betabinomial, data = d)
  null <- glmmTMB(cbind(t, rest) ~ 1, family = betabinomial, data = d)
  check(full$sdr$pdHess && null$sdr$pdHess, paste('glmmTMB fits transcript', i))
  anova(null, full)[2, 'Pr(>Chisq)']
}
p <- setNames(vapply(1:20, lrt, numeric(1)), paste0('bb', 1:20))
report('glmmTMB beta-binomial (own draws)', p.adjust(p, 'BH'), paste0('bb', 1:10), paste0('bb', 11:20))

lists <- lapply(split(rownames(y), gene), function(ids) crumblr(t(y[ids, , drop = FALSE]), method = 'clr_2class'))
e <- new('EList', list(E = do.call(rbind, lapply(lists, `[[`, 'E')), weights = do.call(rbind, lapply(lists, `[[`, 'weights'))))
fit <- eBayes(lmFit(e, model.matrix(~ group)))
report('crumblr clr_2class', setNames(p.adjust(fit$p.value[, 2], 'BH'), rownames(e)))
fit <- variancePartition::eBayes(dream(e, ~ group, data.frame(group, row.names = colnames(y)), quiet = TRUE))  # the same with dream
report('crumblr clr_2class with dream', setNames(p.adjust(fit$p.value[, 'groupb'], 'BH'), rownames(e)))

genes <- unique(gene)
ilr <- function(x) { V <- contr.helmert(ncol(x)); log(x) %*% t(t(V) / sqrt(colSums(V^2))) }
gp <- vapply(genes, function(g) {
  x <- CorrectLowExpression(t(y[gene == g, , drop = FALSE]) / colSums(y[gene == g, , drop = FALSE]))
  CompDTUReg(g, Y = ilr(x), Group = group, runWithME = FALSE)$pval_CompDTU
}, numeric(1))
report('CompDTUReg', setNames(p.adjust(gp, 'BH'), genes), sprintf('G%03d', 0:9), sprintf('G%03d', 10:14))

classes <- function(s) {  # a made-up Salmon eq_classes.txt of sample s: own classes and one shared per gene
  ids <- rownames(y); first <- !duplicated(gene); second <- duplicated(gene) & !duplicated(paste(gene, duplicated(gene)))
  own <- round(y[, s] * ifelse(first | second, 0.8, 1))
  shared <- sapply(split(seq_along(ids), gene), function(i) c(i[1], i[2], round(sum(y[i[1:2], s]) * 0.2)))
  path <- file.path(tempdir(), s, 'eq_classes.txt'); dir.create(dirname(path), showWarnings = FALSE)
  writeLines(c(length(ids), length(ids) + ncol(shared), ids,
               paste(1, seq_along(ids) - 1, own, sep = '\t'), paste(2, shared[1, ] - 1, shared[2, ] - 1, shared[3, ], sep = '\t')), path)
  path
}
eff_len <- setNames(colMeans(as.matrix(tx$layers$length)), rownames(counts))[keep]  # the layer is samples x transcripts
check(!anyNA(eff_len) && identical(names(eff_len), rownames(y)), 'effective lengths for every kept transcript')
g2t <- data.frame(gene_id = unname(gene), transcript_id = rownames(y))
input <- create_data(salmon_or_kallisto = 'salmon', gene_to_transcript = g2t, salmon_path_to_eq_classes = vapply(colnames(y), classes, ''),
                     eff_len = eff_len, n_cores = 1)
input <- filter_genes(input, min_counts_per_gene = 20)
set.seed(1)
res <- test_DTU(BANDITS_data = input, samples_design = data.frame(sample_id = colnames(y), group = group), group_col_name = 'group',
                R = 10^4, burn_in = 2 * 10^3, n_cores = 1, gene_to_transcript = g2t)
g <- top_genes(res)
report('BANDITS (genes)', setNames(g$adj.p.values, g$Gene_id), sprintf('G%03d', 0:9), sprintf('G%03d', 10:14))
check(!file.exists('Rplots.pdf'), 'no Rplots.pdf left behind')
cat('smoke ok (added):', paste(c('DoubleExpSeq', 'glmmTMB', 'TMB', 'crumblr', 'variancePartition', 'CompDTUReg', 'BANDITS'),
  sapply(c('DoubleExpSeq', 'glmmTMB', 'TMB', 'crumblr', 'variancePartition', 'CompDTUReg', 'BANDITS'), function(p) as.character(packageVersion(p)))), '\n')
