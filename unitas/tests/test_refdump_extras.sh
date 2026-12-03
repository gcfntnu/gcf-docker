#!/usr/bin/env bash
# unitas_refdump_extras.pl on synthetic dump files: add45s appends the 45S pre-rRNA as one rRNA record (once), and mask
# replaces every exact copy of a snoRNA or scaRNA (at least 50 nt) inside other ncRNA and cDNA records by N, keeps the
# snoRNA records themselves and short ones, and reports the counts (gcfntnu/gcf-docker#61, #62). No network.
# Usage: tests/test_refdump_extras.sh
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
extras=$here/../unitas_refdump_extras.pl
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

sno=CTGATGATGAGCTTGCTGAGGCATCTGAGTACGTTGGATCATGTTCGATCAGTCTGAGC   # 59 nt, C/D box-like
sca=GGCATTTGCAGTCCATGCGTTTGAGTCAACTGCAGTTCGATGCACGTGGTTCAAGTCC   # 58 nt
short=ACGTACGTACGTACGTACGTACGT                                     # 24 nt: too short to mask
cat > "$tmp/ncRNA.fas" <<EOF
>snoRNA|SNORD1-ENSG1
$sno
>scaRNA|SCARNA1-ENSG2
$sca
>snoRNA|SNORDX-ENSG3
$short
>lncRNA|GAS5-ENSG4_(2)
AAAA${sno}TTTT${sno}GG
>lncRNA|OTHER-ENSG5
CCCC${short}CCCC
>rRNA|5S_rRNA-ENSG6
GTCTACGGCCATACCACCCTGAACG
EOF
cat > "$tmp/cDNA.fas" <<EOF
>protein_coding|NOP56
GG${sca}AA
>protein_coding|ACTB
ATGGATGATGATATCGCCGCGCTCG
EOF

out=$(perl "$extras" mask "$tmp/ncRNA.fas" "$tmp/cDNA.fas") || fail "mask failed"
[[ $out == "masked 2 snoRNA/scaRNA sequences: ncRNA.fas 1 records, 2 copies, $(( 2 * ${#sno} )) nt; cDNA.fas 1 records, 1 copies, ${#sca} nt" ]] \
    || fail "unexpected summary: $out"
nsno=$(printf 'N%.0s' $(seq ${#sno})) nsca=$(printf 'N%.0s' $(seq ${#sca}))
grep -qx "AAAA${nsno}TTTT${nsno}GG" "$tmp/ncRNA.fas" || fail "both snoRNA copies in the host lncRNA should be masked"
grep -qx "GG${nsca}AA" "$tmp/cDNA.fas" || fail "the scaRNA copy in the cDNA should be masked"
grep -qx "$sno" "$tmp/ncRNA.fas" && grep -qx "$sca" "$tmp/ncRNA.fas" || fail "the snoRNA and scaRNA records must stay"
grep -qx "CCCC${short}CCCC" "$tmp/ncRNA.fas" || fail "a copy of a snoRNA under 50 nt must not be masked"
grep -qx 'ATGGATGATGATATCGCCGCGCTCG' "$tmp/cDNA.fas" || fail "an unrelated cDNA must not change"
[[ $(grep -c '^>' "$tmp/ncRNA.fas") == 6 && $(grep -c '^>' "$tmp/cDNA.fas") == 2 ]] || fail "record counts changed"

printf '>NR_046235.3 Homo sapiens RNA, 45S pre-ribosomal N5\nTACCTGGTTGATCCTGCCAG\ntcgtacgacucttagcgg\n' > "$tmp/45s.fa"
out=$(perl "$extras" add45s "$tmp/ncRNA.fas" "$tmp/45s.fa" 45S_pre-rRNA-NR_046235.3 NR_046235.3) || fail "add45s failed"
[[ $out == "added rRNA|45S_pre-rRNA-NR_046235.3 (38 nt) to $tmp/ncRNA.fas" ]] || fail "unexpected add45s output: $out"
tail -2 "$tmp/ncRNA.fas" | diff -u - <(printf '>rRNA|45S_pre-rRNA-NR_046235.3\nTACCTGGTTGATCCTGCCAGTCGTACGACTCTTAGCGG\n') \
    || fail "the 45S record should be one line, upper case, U as T"
perl "$extras" add45s "$tmp/ncRNA.fas" "$tmp/45s.fa" 45S_pre-rRNA-NR_046235.3 NR_046235.3 2> "$tmp/again.err" && fail "adding the 45S twice should fail"
grep -q 'already has' "$tmp/again.err" || fail "unexpected error: $(cat "$tmp/again.err")"
printf '>a\nACGT\n>b\nACGT\n' > "$tmp/two.fa"
perl "$extras" add45s "$tmp/ncRNA.fas" "$tmp/two.fa" X a 2> /dev/null && fail "a FASTA with two records should fail"
perl "$extras" add45s "$tmp/ncRNA.fas" "$tmp/45s.fa" 45S_pre-rRNA-NR_046235.2 NR_046235.2 2> "$tmp/wrong.err" && fail "another accession version should fail"
grep -q "is not NR_046235.2" "$tmp/wrong.err" || fail "unexpected error: $(cat "$tmp/wrong.err")"

# cca (gcfntnu/gcf-docker#65): every mature tRNA record gets CCA once, whatever its last bases; tRF-1, tRNA-leader and
# other classes are left as they are; a second run is refused.
{
    printf '>tRNA|tRNA-Ala-AGC-1-1\nGGGGGTGTAGCTCAGTGGTAGAGCGCGTGCTTAGCATGCACGAGGTCCTGGGTTCGATCCCCAGCACCTCCA\n'
    printf '>tRNA|tRNA-Pro-AGG-1-1\nGGCTCGTTGGTCTAGGGGTATGATTCTCGCTTAGGGTGCGAGAGGTCCCGGGTTCAAATCCCGGACGAGCCC\n'
    printf '>tRNA|tRNA-Gly-GCC-1-1\nGCATTGGTGGTTCAGTGGTAGAATTCTCGCCTGCCACGCGGGAGGCCCGGGTTCGATTCCCGGCCAATGCA\n'
    printf '>tRNA|tRNA-Xxx-NNN-1-1\nGGGGGTGTAGCTCAGC\n'
    printf '>Mt_tRNA|MT-TA-ENSG00000210127.1\nAAGGGCTTAGCTTAATTAAAGTGGCTGATTTGCGTTCAGTTGATGCAGAGTGGGGTTTTGCAGTCCTTA\n'
    printf '>tRNA|tRF-1_tRNA-Asp-GTC-2-6\nAAAAGTTGCTTTTT\n'
    printf '>tRNA|tRNA-leader_tRNA-Cys-GCA-1-1\nACGTTTAGCC\n'
    printf '>Mt_tRNA|tRF-1_MT-TA\nTTTTCCA\n'
    printf '>snoRNA|SNORD1-ENSG1\nGATGATGACCA\n'
} > "$tmp/cca.fas"
out=$(perl "$extras" cca "$tmp/cca.fas") || fail "cca failed"
[[ $out == "appended CCA to 4 tRNA and 1 Mt_tRNA records (1 had ended CCA and 1 CC, so UNITAS added no or part of the CCA)" ]] \
    || fail "unexpected cca summary: $out"
expect() {  # expect NAME SEQUENCE: the record NAME of cca.fas has SEQUENCE
    awk -v n=">$1" -v s="$2" '$0 == n { getline q; found = (q == s) } END { exit !found }' "$tmp/cca.fas" \
        || fail "$1: expected $2"
}
expect 'tRNA|tRNA-Ala-AGC-1-1' GGGGGTGTAGCTCAGTGGTAGAGCGCGTGCTTAGCATGCACGAGGTCCTGGGTTCGATCCCCAGCACCTCCACCA
expect 'tRNA|tRNA-Pro-AGG-1-1' GGCTCGTTGGTCTAGGGGTATGATTCTCGCTTAGGGTGCGAGAGGTCCCGGGTTCAAATCCCGGACGAGCCCCCA
expect 'tRNA|tRNA-Gly-GCC-1-1' GCATTGGTGGTTCAGTGGTAGAATTCTCGCCTGCCACGCGGGAGGCCCGGGTTCGATTCCCGGCCAATGCACCA
expect 'tRNA|tRNA-Xxx-NNN-1-1' GGGGGTGTAGCTCAGCCCA
expect 'Mt_tRNA|MT-TA-ENSG00000210127.1' AAGGGCTTAGCTTAATTAAAGTGGCTGATTTGCGTTCAGTTGATGCAGAGTGGGGTTTTGCAGTCCTTACCA
expect 'tRNA|tRF-1_tRNA-Asp-GTC-2-6' AAAAGTTGCTTTTT
expect 'tRNA|tRNA-leader_tRNA-Cys-GCA-1-1' ACGTTTAGCC
expect 'Mt_tRNA|tRF-1_MT-TA' TTTTCCA
expect 'snoRNA|SNORD1-ENSG1' GATGATGACCA
[[ -s $tmp/cca.fas.gcf-cca ]] || fail "cca did not write its marker"
perl "$extras" cca "$tmp/cca.fas" 2> "$tmp/cca.err" && fail "a second cca run should fail"
grep -q 'already added' "$tmp/cca.err" || fail "unexpected error: $(cat "$tmp/cca.err")"
printf '>snoRNA|S\nACGT\n' > "$tmp/none.fas"
perl "$extras" cca "$tmp/none.fas" 2> /dev/null && fail "a file without tRNA records should fail"
echo "test_refdump_extras.sh: ok"
