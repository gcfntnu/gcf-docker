"""compare.py <run> <other run>: how far two SPIT runs on the same input differ, in transcript p-values and in called genes."""
import sys

import pandas as pd

a, b = (pd.read_csv('%s/SPIT_analysis/all_p_values.txt' % r, sep='\t', index_col=0).p_value for r in sys.argv[1:3])
calls = [set(pd.read_csv('%s/SPIT_analysis/spit_out.txt' % r, sep='\t').gene_id) for r in sys.argv[1:3]]
diff = (a - b.reindex(a.index)).abs()
print('%d of %d transcript p-values differ, by up to %.3f; called genes %s'
      % ((diff > 0).sum(), len(a), diff.max(), 'the same' if calls[0] == calls[1] else 'differ: %s' % ', '.join(sorted(calls[0] ^ calls[1]))))
