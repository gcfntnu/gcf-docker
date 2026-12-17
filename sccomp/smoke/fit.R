# fit.R <folder>: sccomp on made-up transcript counts, one fit per gene as the benchmark fits it, from the compiled models.
# Two genes of three transcripts, 6 vs 6 samples. In gene g1 the two leading transcripts swap their shares in group b; in g2
# nothing changes. Asserted: in g1 both swapped transcripts have c_FDR < 0.05, and a second pathfinder fit with the same seed
# gives the same estimates. Printed, not asserted: the unchanged gene, and the same planted gene with sampling (hmc).
# Also writes a tiny AnnData under mod/transcript of an .h5mu file and reads it back as gcf-workflows' read_h5mu.R does.
suppressPackageStartupMessages({library(sccomp); library(dplyr)})
out <- commandArgs(TRUE)[1]
dir.create(out, showWarnings = FALSE)

counts <- matrix(1:12, 3, 4, dimnames = list(paste0('s', 1:3), paste0('t', 1:4)))
anndataR::write_h5ad(anndataR::AnnData(X = counts, obs = data.frame(row.names = rownames(counts)),
                                       var = data.frame(gene_id = c('g1', 'g1', 'g2', 'g2'), row.names = colnames(counts))),
                     file.path(out, 'tiny.h5mu'), mode = 'w', group = 'mod/transcript')
back <- anndataR::read_h5ad(file.path(out, 'tiny.h5mu'), as = 'InMemoryAnnData', mode = 'r', group = 'mod/transcript')
stopifnot(all(back$X == counts), identical(back$var$gene_id, c('g1', 'g1', 'g2', 'g2')), identical(back$obs_names, rownames(counts)))
cat(sprintf('h5mu read back: %d samples, %d transcripts\n', nrow(back$X), ncol(back$X)))

set.seed(2026)
n <- 6
shares <- c(0.6, 0.3, 0.1)
data <- bind_rows(lapply(c('g1', 'g2'), function(g) bind_rows(lapply(seq_len(2 * n), function(i) {
  b <- i > n
  p <- if (g == 'g1' && b) shares[c(2, 1, 3)] else shares
  total <- rnbinom(1, size = 5, mu = 400)
  p <- rgamma(3, p * 50); p <- p / sum(p)
  data.frame(gene = g, sample = sprintf('s%02d', i), group = if (b) 'b' else 'a', transcript = paste0(g, '.t', 1:3),
             count = as.integer(rmultinom(1, total, p)))
}))))

fit <- function(g, method) data |> filter(gene == g) |>
  sccomp_estimate(formula_composition = ~group, sample = 'sample', cell_group = 'transcript', abundance = 'count',
                  cores = 1, inference_method = method, mcmc_seed = 42, verbose = FALSE,
                  output_directory = file.path(out, paste0('draws_', g, '_', method)),
                  cache_stan_model = Sys.getenv('SCCOMP_MODELS')) |>
  sccomp_test() |>
  filter(parameter == 'groupb') |>
  select(transcript, c_lower, c_effect, c_upper, c_pH0, c_FDR)
show <- function(label, x) cat(label, '\n', paste(capture.output(print(as.data.frame(x), digits = 3, row.names = FALSE)), collapse = '\n'), '\n')

g1 <- fit('g1', 'pathfinder'); show('g1, planted, pathfinder:', g1)
again <- fit('g1', 'pathfinder')
show('g2, unchanged, pathfinder:', fit('g2', 'pathfinder'))
show('g1, planted, hmc:', fit('g1', 'hmc'))
called <- g1$transcript[g1$c_FDR < 0.05]
if (!all(c('g1.t1', 'g1.t2') %in% called)) stop('the swapped transcripts of g1 are not both called: ', paste(called, collapse = ', '))
# The columns only: the attached cmdstanr fit differs between runs in its start time, file names and run time.
if (!identical(lapply(g1, as.vector), lapply(again, as.vector))) stop('a second fit with the same seed differs')
cat('OK: both swapped transcripts of g1 called, and a second fit with the same seed gives the same estimates\n')
