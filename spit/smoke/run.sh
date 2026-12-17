#!/usr/bin/env bash
# smoke/run.sh <tag>: SPIT end to end on made-up counts, run as Apptainer runs images (non-root, read-only root filesystem).
#   12 vs 12: every planted gene must be called (asserted). A second run with the same PYTHONHASHSEED must give the same files
#   (asserted). SPIT seeds its random numbers itself, but its preprocessing orders transcripts through a Python set, so that order,
#   and with it which transcript gets which random draw, follows the hash seed. A run with another hash seed is compared, not
#   asserted.
#   6 vs 6 and 3 vs 3: what SPIT calls there is printed, not asserted.
# Also writes a tiny MuData file and reads it back.
set -euo pipefail
tag=${1:?usage: smoke/run.sh <tag>}
here=$(cd "$(dirname "$0")" && pwd)
docker run --rm --user 1000:1000 --read-only --tmpfs /tmp -e PYTHONHASHSEED=0 -v "$here":/smoke:ro "gcfntnu/spit:$tag" bash -c '
set -euo pipefail
python /smoke/h5mu.py /tmp/tiny.h5mu
called() { tail -n +2 "$1/SPIT_analysis/spit_out.txt" | cut -f1 | sort; }
report() {
  echo "$1 vs $1: called $(called /tmp/n$1 | wc -l), planted among them $(comm -12 <(called /tmp/n$1) <(sort /tmp/n$1/data/planted.txt) | wc -l) of 10; $(grep -h "p-value threshold" /tmp/n$1/dtu.log || true)"
}
bash /smoke/inside.sh 12 /tmp/n12
report 12
for n in 6 3; do  # recorded, not asserted: SPIT may call nothing, or stop, with so few samples
  if bash /smoke/inside.sh $n /tmp/n$n; then report $n; else echo "$n vs $n: SPIT stopped: $(tail -n 1 /tmp/n$n/*.log | tail -n 1)"; fi
done
missing=$(comm -13 <(called /tmp/n12) <(sort /tmp/n12/data/planted.txt))
[ -z "$missing" ] || { echo "FAIL: planted genes not called at 12 vs 12: $missing"; exit 1; }
bash /smoke/inside.sh 12 /tmp/again
for f in spit_out.txt all_p_values.txt spit_cluster_matrix.txt; do cmp /tmp/n12/SPIT_analysis/$f /tmp/again/SPIT_analysis/$f; done
PYTHONHASHSEED=1 bash /smoke/inside.sh 12 /tmp/other
echo "12 vs 12, PYTHONHASHSEED 1 against 0: $(python /smoke/compare.py /tmp/n12 /tmp/other)"
echo "OK: every planted gene called at 12 vs 12, and a second run with the same hash seed gives the same files"
'
