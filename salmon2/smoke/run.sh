#!/usr/bin/env bash
# Smoke test of gcfntnu/salmon2:<tag> with the options of gcf-workflows' salmon2 rules, on synthetic transcripts and
# reads of known origin, as a non-root user on a read-only root filesystem (as Apptainer runs it): the index, a
# paired-end quantification (ISR, Gibbs draws, bias models) and a single-end one. Checks that Salmon detected the
# simulated library type, that the Gibbs draws and the logs gcf-workflows reads are written, and that every transcript's
# estimated count is within 10% of its true count.
# Usage: salmon2/smoke/run.sh <tag>   (needs python3 on the host to write the synthetic data)
set -euo pipefail
[ "$(id -u)" != 0 ] || { echo "run as a non-root user: the container runs as the caller" >&2; exit 1; }
tag=$1; work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
python3 -I - "$work" <<'PY'
import random, sys
random.seed(1); out = sys.argv[1]; comp = str.maketrans('ACGT', 'TGCA')
tx = {'T%d' % i: ''.join(random.choice('ACGT') for _ in range(2000)) for i in range(10)}
truth = {k: 1000 * (i + 1) for i, k in enumerate(tx)}
open(out + '/tx.fa', 'w').write(''.join('>%s\n%s\n' % kv for kv in tx.items()))
open(out + '/truth.tsv', 'w').write(''.join('%s\t%d\n' % kv for kv in truth.items()))
with open(out + '/r1.fq', 'w') as r1, open(out + '/r2.fq', 'w') as r2, open(out + '/se.fq', 'w') as se:
    n = 0
    for k, count in truth.items():
        for _ in range(count):
            p = random.randint(0, 2000 - 250); f = tx[k][p:p + 250]; n += 1
            # ISR: read 1 from the reverse strand at the fragment's 3' end, read 2 from the forward strand at its 5' end
            r1.write('@r%d\n%s\n+\n%s\n' % (n, f[-100:][::-1].translate(comp), 'I' * 100))
            r2.write('@r%d\n%s\n+\n%s\n' % (n, f[:100], 'I' * 100))
            se.write('@r%d\n%s\n+\n%s\n' % (n, f[-100:][::-1].translate(comp), 'I' * 100))
PY
run() { docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp --read-only --tmpfs /tmp -v "$work:$work" -w "$work" \
  "gcfntnu/salmon2:$tag" "$@"; }
run salmon --version
run salmon index --threads 2 --index idx --transcripts tx.fa
run salmon quant -i idx -l ISR -p 2 --numGibbsSamples 10 --rangeFactorizationBins 4 --seqBias -o pe -1 r1.fq -2 r2.fq --gcBias
run salmon quant -i idx -l SR -p 2 --numGibbsSamples 10 --rangeFactorizationBins 4 --seqBias -o se -r se.fq --fldMean 250 --fldSD 20
for f in idx/info.json pe/aux_info/meta_info.json pe/libParams/flenDist.txt pe/aux_info/bootstrap/bootstraps.gz \
         pe/aux_info/bootstrap/names.tsv.gz se/aux_info/meta_info.json se/aux_info/bootstrap/bootstraps.gz; do
  [ -s "$work/$f" ] || { echo "missing or empty: $f" >&2; exit 1; }
done
for q in pe:ISR se:SR; do
  grep -q "\"expected_format\": \"${q#*:}\"" "$work/${q%:*}/lib_format_counts.json"
  grep -q '"strand_mapping_bias": 0.0' "$work/${q%:*}/lib_format_counts.json" || grep -q '"strand_mapping_bias": 1.0' "$work/${q%:*}/lib_format_counts.json"
  awk -F'\t' 'NR == FNR {t[$1] = $2; next} FNR > 1 {d = $5 - t[$1]; if (d < 0) d = -d; if (d > 0.1 * t[$1]) {print FILENAME ": " $1 " " $5 " vs " t[$1]; bad = 1}}
              END {exit bad}' "$work/truth.tsv" "$work/${q%:*}/quant.sf"
done
echo "salmon2:$tag smoke test passed"
