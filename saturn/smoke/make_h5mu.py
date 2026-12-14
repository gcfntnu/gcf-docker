"""A small bulk MuData like gcf-workflows' rnaseq file (rnaseq/docs/anndata-contract.md), with a planted usage switch:
a transcript modality (fractional estimated counts in X, TPM in layers['abundance'], effective lengths in layers['length'],
var['gene_id']) and a gene modality of its sums, eight samples in two groups (Sample_Group a, b) and two batches.
300 genes with two to four transcripts. Genes G000-G009 have two transcripts whose shares swap from 0.8/0.2 in group a
to 0.2/0.8 in group b at the same gene total; genes G010-G014 have every transcript up eightfold in group b (expression
changes, usage does not); the other genes do not change. Run in gcfntnu/scanpy: python make_h5mu.py <out.h5mu>."""
import sys

import anndata as ad
import mudata as md
import numpy as np
import pandas as pd

rng = np.random.default_rng(3)
samples = ['S{}'.format(i) for i in range(1, 9)]
obs = pd.DataFrame({'Sample_Group': ['a'] * 4 + ['b'] * 4, 'batch': ['1', '2'] * 4}, index=samples)
group_b = (obs['Sample_Group'] == 'b').to_numpy()
depth = rng.uniform(0.7, 1.3, len(samples))
tx, tx_gene, mean = [], [], []
for g in range(300):
    gene = 'G{:03d}'.format(g)
    n = 2 if g < 15 else int(rng.integers(2, 5))
    share = np.array([0.8, 0.2]) if g < 10 else rng.dirichlet(np.full(n, 2.0))
    total = rng.gamma(2, 300)
    m = np.outer(depth, total * share)  # samples x transcripts of this gene
    if g < 10:
        m[group_b] = np.outer(depth[group_b], total * share[::-1])
    elif g < 15:
        m[group_b] *= 8
    tx += ['{}.T{}'.format(gene, t + 1) for t in range(n)]
    tx_gene += [gene] * n
    mean.append(m)
mean = np.hstack(mean)
counts = np.round(rng.negative_binomial(50, 50 / (50 + mean)) * rng.uniform(0.9, 1.1, mean.shape), 3)  # fractional, as Salmon's
length = rng.uniform(500, 3000, len(tx))[None, :] * rng.uniform(0.95, 1.05, counts.shape)
rate = counts / length
transcript = ad.AnnData(X=counts, obs=obs.copy(), var=pd.DataFrame({'gene_id': tx_gene}, index=tx),
                        layers={'abundance': rate / rate.sum(axis=1, keepdims=True) * 1e6, 'length': length})
genes = sorted(set(tx_gene))
member = (np.array(tx_gene)[:, None] == np.array(genes)[None, :]).astype(float)  # transcripts x genes
gcounts, gtpm = counts @ member, transcript.layers['abundance'] @ member
glength = (transcript.layers['abundance'] * length) @ member / np.where(gtpm > 0, gtpm, 1)
gene = ad.AnnData(X=gcounts, obs=obs.copy(), var=pd.DataFrame(index=genes), layers={'abundance': gtpm, 'length': glength})
mdata = md.MuData({'gene': gene, 'transcript': transcript})
mdata.obs = obs.copy()
mdata.write(sys.argv[1])
print('wrote', sys.argv[1], ':', len(samples), 'samples,', len(tx), 'transcripts of', len(genes), 'genes')
