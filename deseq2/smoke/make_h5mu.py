"""A small bulk MuData like gcf-workflows' rnaseq file (rnaseq/docs/anndata-contract.md): a gene modality with estimated
counts in X and effective lengths in layers['length'], six samples in two groups, the first ten genes up in group b.
Run in gcfntnu/scanpy: python make_h5mu.py <out.h5mu>."""
import sys

import anndata as ad
import mudata as md
import numpy as np
import pandas as pd

rng = np.random.default_rng(1)
genes, samples = ['G{:03d}'.format(i) for i in range(100)], ['S1', 'S2', 'S3', 'S4', 'S5', 'S6']
length = rng.uniform(500, 3000, (6, 100))
mu = rng.gamma(2, 150, 100) * length / 1500
mu[3:, :10] *= 8
obs = pd.DataFrame({'Sample_Group': ['a'] * 3 + ['b'] * 3}, index=samples)
gene = ad.AnnData(X=rng.negative_binomial(20, 20 / (20 + mu)).astype(float), obs=obs.copy(), var=pd.DataFrame(index=genes),
                  layers={'length': length})
mdata = md.MuData({'gene': gene})
mdata.obs = obs.copy()
mdata.write(sys.argv[1])
