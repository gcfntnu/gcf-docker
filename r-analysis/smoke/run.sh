#!/usr/bin/env bash
# Smoke test of gcfntnu/r-analysis:<tag>, as a non-root user on a read-only root filesystem (as Apptainer runs them):
# gcfntnu/scanpy writes a small MuData and r-analysis reads it back; gcfntnu/scanpy writes tiny synthetic Salmon folders
# with Gibbs draws and edgeR::catchSalmon reads them. Usage: r-analysis/smoke/run.sh <tag> [scanpy tag]
set -euo pipefail
tag=$1; scanpy=${2:-1.12.3-1}
here=$(cd "$(dirname "$0")" && pwd); work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
run() { docker run --rm --user "$(id -u):$(id -g)" --read-only --tmpfs /tmp -v "$here:/smoke:ro" -v "$work:/work" -w /work "$@"; }
run "gcfntnu/scanpy:$scanpy" python /smoke/make_h5mu.py /work/object.h5mu /work/expected.json
run "gcfntnu/r-analysis:$tag" Rscript /smoke/read_h5mu.R /work/object.h5mu /work/expected.json
run "gcfntnu/scanpy:$scanpy" python /smoke/make_salmon.py /work/salmon /work/salmon.json
run "gcfntnu/r-analysis:$tag" Rscript /smoke/catch_salmon.R /work/salmon /work/salmon.json
