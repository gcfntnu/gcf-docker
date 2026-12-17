"""Made-up transcript counts for SPIT's smoke test: genes of three transcripts, two groups of `n` samples each.

    python make_counts.py <output folder> <n>

In the planted genes the two leading transcripts swap their shares in the second group (condition 1); in the others nothing
changes. Gene totals are negative binomial, transcript counts Dirichlet-multinomial. Writes counts.tsv, tx2gene.tsv,
labels.tsv (only `id` and `condition`, so SPIT runs no confounding analysis) and planted.txt.
"""
import sys
from pathlib import Path

import numpy as np
import pandas as pd

GENES, PLANTED, SEED = 200, 10, 2026
out, n = Path(sys.argv[1]), int(sys.argv[2])
rng = np.random.default_rng(SEED)
out.mkdir(parents=True, exist_ok=True)
samples = ['s%02d' % i for i in range(2 * n)]
condition = np.repeat([0, 1], n)
rows, tx2gene = {}, []
for g in range(GENES):
    shares = np.sort(rng.dirichlet([4, 2, 1]))[::-1]
    for i, c in enumerate(condition):
        usage = shares[[1, 0, 2]] if c == 1 and g < PLANTED else shares
        total = rng.negative_binomial(5, 5 / (5 + 400))
        counts = rng.multinomial(total, rng.dirichlet(usage * 50))
        for t in range(3):
            rows.setdefault('g%03d.t%d' % (g, t), [0] * len(samples))[i] = int(counts[t])
for t in rows:
    tx2gene.append((t, t.split('.')[0]))
pd.DataFrame(rows, index=samples).T.rename_axis('tx_id').to_csv(out / 'counts.tsv', sep='\t')
pd.DataFrame(tx2gene, columns=['tx_id', 'gene_id']).to_csv(out / 'tx2gene.tsv', sep='\t', index=False)
pd.DataFrame({'id': samples, 'condition': condition}).to_csv(out / 'labels.tsv', sep='\t', index=False)
(out / 'planted.txt').write_text(''.join('g%03d\n' % g for g in range(PLANTED)))
