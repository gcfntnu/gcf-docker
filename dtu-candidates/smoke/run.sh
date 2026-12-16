#!/usr/bin/env bash
# Smoke test of gcfntnu/dtu-candidates:<tag>: gcfntnu/scanpy writes the small bulk MuData of saturn's smoke test, with a
# planted usage switch; DEXSeq, DRIMSeq and fishpond each have to find it. Both as a non-root user on a read-only root
# filesystem (as Apptainer runs them). Usage: dtu-candidates/smoke/run.sh <tag> <gcf-workflows checkout> [scanpy tag]
set -euo pipefail
tag=$1; gcf=$(cd "$2" && pwd); scanpy=${3:-1.12.3-1}
here=$(cd "$(dirname "$0")" && pwd); data=$(cd "$here/../../saturn/smoke" && pwd); work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
run() { docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp --read-only --tmpfs /tmp -v "$here:/smoke:ro" -v "$data:/data:ro" -v "$gcf:/gcf:ro" -v "$work:/work" -w /work "$@"; }
run "gcfntnu/scanpy:$scanpy" python /data/make_h5mu.py /work/object.h5mu
run "gcfntnu/dtu-candidates:$tag" Rscript /smoke/candidates.R /work/object.h5mu /gcf
