# inside.sh <n per group> <folder>: make counts and run SPIT end to end with --no_clusters; prints the called genes.
set -euo pipefail
n=$1 dir=$2
python /smoke/make_counts.py $dir/data $n
for step in preprocess dtu; do
  spit $step -i $dir/data/counts.tsv -m $dir/data/tx2gene.tsv -l $dir/data/labels.tsv --no_clusters -O $dir > $dir/$step.log 2>&1
done
