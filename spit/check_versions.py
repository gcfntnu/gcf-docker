"""Stop the build unless every package of requirements.txt, and SPIT, has its pinned version; then import what the image is for."""
import importlib.metadata
import os
import sys

want = dict(line.strip().split('==') for line in open(sys.argv[1]) if '==' in line and not line.startswith('#'))
want['spit'] = os.environ['SPIT_VER']
got = {p: importlib.metadata.version(p) for p in want}
wrong = {p: (v, got[p]) for p, v in want.items() if got[p] != v}
if wrong:
    sys.exit('versions differ from the pins (pinned, installed): %s' % wrong)
import anndata, h5py, mudata, spit.run_spit  # noqa: E401,E402,F401
print(' '.join('%s %s' % kv for kv in sorted(got.items())))
