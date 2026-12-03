# gcfntnu/scanpy:1.12.3-1: the published 1.12.3 image plus mudata, for gcf-workflows' MuData objects (smallrna's
# per-route .h5mu, gcf-workflows #549).
#
# Built on the 1.12.3 image by digest, with pip constrained to its installed packages, so scanpy, anndata, numpy, pandas
# and everything else stay exactly as in 1.12.3: every gcf-workflows image keeps one scanpy/anndata version. A rebuild of
# the full recipe (Dockerfile.1.12.3, unpinned) would resolve newer packages. The build fails if the base versions move.
FROM gcfntnu/scanpy:1.12.3@sha256:b386644bbe0ec72ea9b55fd4da9bf03f676b8247d1b89959dadce4c85e9ff309

ENV SCANPY_BUILD=1.12.3-1 \
    MUDATA_VER=0.4.1 \
    SCANPY_BASE_VERSIONS="scanpy==1.12.3 anndata==0.13.3.post0 pandas==3.0.5 numpy==2.5.2"

RUN pip list --format=freeze > /opt/scanpy-1.12.3-packages.txt \
    && pip install --no-cache-dir -c /opt/scanpy-1.12.3-packages.txt "mudata==${MUDATA_VER}" \
    && python -c "import importlib.metadata as m, os; want = dict(s.split('==') for s in os.environ['SCANPY_BASE_VERSIONS'].split()); \
got = {k: m.version(k) for k in want}; assert got == want, got; assert m.version('mudata') == os.environ['MUDATA_VER']; \
import mudata, scanpy; print('scanpy', scanpy.__version__, 'mudata', mudata.__version__)"
