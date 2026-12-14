"""Tiny synthetic Salmon folders for edgeR::catchSalmon: <out>/<sample>/quant.sf, aux_info/meta_info.json and
aux_info/bootstrap/bootstraps.gz (and names.tsv.gz), laid out as Salmon writes them with --numGibbsSamples. Three samples,
eight transcripts, 40 draws each. T1 and T2 share their reads (their draws trade counts, so they are overdispersed),
T3 to T7 are Poisson-like, T8 has no reads. bootstraps.gz holds the draws as little-endian doubles, one draw after another.
Run in gcfntnu/scanpy: python make_salmon.py <out dir> <expected.json>."""
import gzip
import json
import os
import sys

import numpy as np

out, expected = sys.argv[1], sys.argv[2]
rng = np.random.default_rng(7)
names = ['T{}'.format(i) for i in range(1, 9)]
length = np.array([1500, 1400, 800, 2000, 1200, 3000, 600, 900])
n_draws = 40
counts = {}
for sample in ['S1', 'S2', 'S3']:
    mean = np.array([400.0, 300.0, 50.0, 200.0, 120.0, 500.0, 80.0, 0.0]) * rng.uniform(0.8, 1.2)
    draws = rng.poisson(mean, (n_draws, len(names))).astype(float)
    swap = rng.normal(0, 120, n_draws)  # T1 and T2 trade reads between draws
    draws[:, 0] = np.clip(mean[0] + swap, 0, None)
    draws[:, 1] = np.clip(mean[1] - swap, 0, None)
    num_reads = np.round(draws.mean(axis=0), 3)
    efflen = length - 211.3
    tpm = num_reads / efflen / (num_reads / efflen).sum() * 1e6
    d = os.path.join(out, sample)
    os.makedirs(os.path.join(d, 'aux_info', 'bootstrap'))
    with open(os.path.join(d, 'quant.sf'), 'w') as f:
        f.write('Name\tLength\tEffectiveLength\tTPM\tNumReads\n')
        for row in zip(names, length, efflen, tpm, num_reads):
            f.write('{}\t{}\t{:.3f}\t{:.6f}\t{:.3f}\n'.format(*row))
    with open(os.path.join(d, 'aux_info', 'meta_info.json'), 'w') as f:
        json.dump({'salmon_version': '1.10.3', 'samp_type': 'gibbs', 'num_valid_targets': len(names), 'num_decoy_targets': 0,
                   'num_bootstraps': n_draws}, f, indent=4)
    with gzip.open(os.path.join(d, 'aux_info', 'bootstrap', 'bootstraps.gz'), 'wb') as f:
        f.write(draws.astype('<f8').tobytes(order='C'))  # row-major: draw 1's eight values, then draw 2's, ...
    with gzip.open(os.path.join(d, 'aux_info', 'bootstrap', 'names.tsv.gz'), 'wt') as f:
        f.write('\t'.join(names) + '\n')
    counts[sample] = num_reads.tolist()
json.dump({'names': names, 'counts': counts, 'noisy': names[:2], 'quiet': names[2:7], 'no_reads': names[7:]},
          open(expected, 'w'))
