# edgeR::catchSalmon on make_salmon.py's folders: it reads every sample (readr for quant.sf), returns NumReads as the
# counts and one overdispersion per transcript, finite and at least 1, higher for the transcripts whose draws trade reads
# than for the Poisson-like ones. Run in gcfntnu/r-analysis: Rscript catch_salmon.R <salmon dir> <expected.json>
args <- commandArgs(trailingOnly = TRUE)
want <- jsonlite::fromJSON(args[2])
check <- function(ok, what) if (!isTRUE(ok)) stop('catch_salmon: ', what, call. = FALSE)
samples <- names(want$counts)
s <- edgeR::catchSalmon(file.path(args[1], samples), verbose = FALSE)
check(identical(rownames(s$counts), want$names), 'transcript names')
check(isTRUE(all.equal(unname(s$counts), unname(do.call(cbind, want$counts)), tolerance = 1e-12)), 'counts are NumReads')
check(all(s$resample.type == 'gibbs'), 'resample type')
od <- setNames(s$annotation$Overdispersion, rownames(s$annotation))
check(all(is.finite(od) & od >= 1), 'overdispersion finite and at least 1')
check(min(od[want$noisy]) > 3 * max(od[want$quiet]), 'reads traded between draws give the larger overdispersion')
check(all(od[want$no_reads] == s$overdispersion.prior), 'a transcript without reads gets the prior')
cat(sprintf('%s %.2f', names(od), od), sep = '\n')
cat('edgeR', as.character(packageVersion('edgeR')), 'catchSalmon with readr', as.character(packageVersion('readr')),
    'reads', length(samples), 'Salmon folders\n')
