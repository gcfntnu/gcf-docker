#!/usr/bin/env bash
# Smoke test of gcfntnu/saturn:<tag>: gcfntnu/scanpy writes a small bulk MuData with a planted usage switch, saturn reads
# its transcript modality with gcf-workflows' reader (common/scripts/read_h5mu.R), filters with edgeR's filterByExpr and
# tests differential transcript usage with satuRn; both as a non-root user on a read-only root filesystem (as Apptainer
# runs them). Usage: saturn/smoke/run.sh <tag> <gcf-workflows checkout> [scanpy tag]
set -euo pipefail
tag=$1; gcf=$(cd "$2" && pwd); scanpy=${3:-1.12.3-1}
here=$(cd "$(dirname "$0")" && pwd); work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
run() { docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp --read-only --tmpfs /tmp -v "$here:/smoke:ro" -v "$gcf:/gcf:ro" -v "$work:/work" -w /work "$@"; }
run "gcfntnu/scanpy:$scanpy" python /smoke/make_h5mu.py /work/object.h5mu
run "gcfntnu/saturn:$tag" Rscript /smoke/saturn.R /work/object.h5mu /gcf
