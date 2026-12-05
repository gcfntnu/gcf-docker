"""A small MuData like gcf-workflows' small-RNA objects, and the values a reader must return (JSON). Run in
gcfntnu/scanpy (anndata and mudata as in the workflows): python make_h5mu.py <out.h5mu> <expected.json>."""
import json
import sys

import anndata as ad
import mudata as md
import numpy as np
import pandas as pd
import scipy.sparse as sp

out, expected = sys.argv[1], sys.argv[2]
samples = ['007', '8', 'S 3']  # IDs as written: a leading zero, a number, a space
# the sample sheet as written (text, a gap is ''); library sizes are the only numbers
obs = pd.DataFrame({'Sample_Group': ['ctrl', 'trt', 'ctrl'], 'batch': ['010', '1.50', '2'], 'flag': ['true', 'no', 'NA'],
                    'note': ['<5', '3-7', ''], 'libsize_mirna': [10.5, 20.25, 3.0]}, index=samples)
mirna_x = np.array([[1.5, 0.0, 2.0, 7.0], [0.25, 3.0, 0.0, 17.0], [0.0, 0.0, 1.0, 2.0]])  # fractional counts
mirna = ad.AnnData(X=mirna_x, obs=obs.copy(), var=pd.DataFrame(
    {'kind': ['mature', 'mature', 'arm', 'mature'], 'same_sequence': ['', 'mir-b', '', '']}, index=['mir-a', 'mir-b', 'mir-c-5p', 'mir-d']),
    layers={'all_forms': mirna_x + 1.0})
isomir_x = sp.csr_matrix(np.array([[1.5, 0, 0, 0, 0], [0, 0.25, 0, 3.0, 0], [0, 0, 1.0, 0, 0.5]]))
isomir = ad.AnnData(X=isomir_x, obs=obs.copy(), var=pd.DataFrame({'mirna': ['mir-a', 'mir-a', 'mir-c-5p', 'mir-b', 'mir-d']},
                                                               index=['ACGU', 'ACGUA', 'GGCA', 'UUAG', 'CCGA']))
mdata = md.MuData({'mirna': mirna, 'isomir': isomir})
mdata.obs = obs.copy()
mdata.write(out)
text = [c for c in obs.columns if c != 'libsize_mirna']
want = {'obs_names': samples, 'obs': {c: obs[c].tolist() for c in text}, 'libsize_mirna': obs['libsize_mirna'].tolist(),
        'mods': {'mirna': {'var_names': list(mirna.var_names), 'X': mirna_x.tolist(), 'layers': {'all_forms': (mirna_x + 1.0).tolist()},
                           'var': {c: mirna.var[c].tolist() for c in mirna.var.columns}},
                 'isomir': {'var_names': list(isomir.var_names), 'X': isomir_x.toarray().tolist(), 'layers': {},
                            'var': {c: isomir.var[c].tolist() for c in isomir.var.columns}}}}
with open(expected, 'w') as fh:
    json.dump(want, fh)
print('wrote', out, 'mudata', md.__version__, 'anndata', ad.__version__)
