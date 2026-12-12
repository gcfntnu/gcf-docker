# Reads the gene modality of make_h5mu.py's file with gcf-workflows' reader and fits DESeq2 as rnaseq's analysis does
# (DESeqDataSetFromTximport, DESeq, results). Usage: Rscript deseq2.R <object.h5mu> <gcf-workflows checkout>
a <- commandArgs(TRUE)
source(file.path(a[2], 'common', 'scripts', 'read_h5mu.R'))
suppressPackageStartupMessages(library(DESeq2))
g <- read_h5mu_modality(a[1], 'gene')
txi <- list(counts = t(as.matrix(g$X)), length = t(as.matrix(g$layers[['length']])), countsFromAbundance = 'no')
dimnames(txi$counts) <- dimnames(txi$length) <- list(as.character(g$var_names), as.character(g$obs_names))
txi$abundance <- txi$counts / txi$length
coldata <- data.frame(group = factor(as.character(g$obs$Sample_Group)), row.names = colnames(txi$counts))
dds <- DESeq(suppressMessages(DESeqDataSetFromTximport(txi, coldata, ~ group)), quiet = TRUE)
r <- results(dds, name = 'group_b_vs_a')
called <- rownames(r)[which(r$padj < 0.05 & r$log2FoldChange > 0)]
stopifnot(all(sprintf('G%03d', 0:9) %in% called))
cat('smoke ok: DESeq2', as.character(packageVersion('DESeq2')), 'anndataR', as.character(packageVersion('anndataR')), '\n')
