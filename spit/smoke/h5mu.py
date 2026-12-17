"""Write a tiny made-up bulk MuData file and read its counts back with mudata, and with anndata through h5py."""
import sys

import anndata as ad
import h5py
import mudata as md
import numpy as np
import pandas as pd

path = sys.argv[1]
counts = np.arange(12, dtype=float).reshape(3, 4)
tx = ad.AnnData(counts, obs=pd.DataFrame(index=['s1', 's2', 's3']), var=pd.DataFrame({'gene_id': ['g1', 'g1', 'g2', 'g2']}, index=['t1', 't2', 't3', 't4']))
md.MuData({'transcript': tx}).write_h5mu(path)
back = md.read_h5mu(path)['transcript']
assert (back.X == counts).all() and list(back.var.gene_id) == ['g1', 'g1', 'g2', 'g2'], back
with h5py.File(path, 'r') as f:
    alone = ad.io.read_elem(f['mod/transcript'])
assert (alone.X == counts).all() and list(alone.obs_names) == ['s1', 's2', 's3'], alone
print('h5mu read back: %d samples, %d transcripts' % alone.shape)
