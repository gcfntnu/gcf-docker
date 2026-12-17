#!/usr/bin/env bash
# smoke/run.sh <tag>: sccomp fits from the compiled models, run as Apptainer runs images (non-root, read-only root filesystem).
# HOME stays on the read-only root, so a compile into sccomp's default cache (~/.sccomp_models) would fail here.
# What is asserted and what is printed: see fit.R.
set -euo pipefail
tag=${1:?usage: smoke/run.sh <tag>}
here=$(cd "$(dirname "$0")" && pwd)
docker run --rm --user 1000:1000 --read-only --tmpfs /tmp -v "$here":/smoke:ro "gcfntnu/sccomp:$tag" \
  Rscript /smoke/fit.R /tmp/smoke
