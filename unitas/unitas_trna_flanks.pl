#!/usr/bin/env perl
# UNITAS's tRF-1 (3' trailer) and tRNA-leader records, built from the dump's own tRNA genes and their genome
# (gcfntnu/gcf-docker#71). UNITAS's own files (smallRNAgroup server, 09.04.2019) named the tRNAs of an older GtRNAdb
# set: rat's carry no tRNA names (#N), mouse's and human's cover about half of today's sets, and some point to another
# copy of the tRNA.
#
# Nuclear tRNAs: the GtRNAdb FASTA (headers end with <contig>:<start>-<end> (<strand>), 1-based) and the gzipped
# genome FASTA of the same assembly (UCSC contig names). The genome at a tRNA's coordinates must equal GtRNAdb's
# sequence, or the script stops (another assembly).
# Mitochondrial tRNAs: the Mt_tRNA records of the Ensembl ncRNA FASTA that unitas.pl reads (header location
# <type>:<assembly>:<contig>:<start>:<end>:<1|-1>) and Ensembl's MT sequence (circular). The MT sequence at a record's
# location must equal the record's sequence, or the script stops.
# Names as unitas.pl names the tRNA records of ncRNA.fas: the first tRNA... word of a GtRNAdb header; for an Mt_tRNA
# record, its name in ncRNA.fas without the gene ID (<name>-<gene ID>): the gene_symbol, else the transcript ID
# (Ensembl 83 and earlier have no gene_symbol). A gene's transcripts share the name and must share the location; two
# genes with one name stop the script.
#
# The UNITAS article (Gebert et al. 2017, BMC Genomics 18:644) defines tRF-1 as "3' end of mature tRNA to oligo-T
# signal" and tRNA-leader as "sequence upstream of 5' ends of mature tRNAs"; lengths and the oligo-T follow UNITAS's
# 2019 records where they match the genome:
#   leader   the 50 nt before the gene;
#   trailer  from the base after the gene through the first run of at least four T that starts within 30 nt, else
#            through the first run of at least three T, the whole run; no record when that run ends beyond 200 nt.
#            Of the 205 human 2019 records that match hg38, 176 are reproduced and 29 differ only in the run's length.
#            No CCA: the 2019 records of the 42 genes whose own last three bases are CCA begin with those bases.
# Records with a base other than ACGT, and leaders cut by the end of a (linear) contig, are left out and counted.
#
# Usage: unitas_trna_flanks.pl --gtrnadb TRNAS.fa --genome GENOME.fa.gz --ncrna NCRNA.fa.gz --mt MT.fa.gz \
#            --trf1 OUT.fas --leader OUT.fas
# Writes one record per tRNA and kind, >tRNA|tRF-1_<name> and >tRNA|tRNA-leader_<name> (>Mt_tRNA|... for the
# mitochondrial ones), each sequence on one line (unitas.pl reads a record's sequence lines as separate records), and a
# summary line on stdout.
use strict;
use warnings;
use Getopt::Long;

my ($LEADER, $NEAR, $MAX) = (50, 30, 200);
my $WINDOW = $MAX + 60;   # downstream bases read; a run must end within $MAX

sub fail { die "unitas_trna_flanks: @_\n" }
my %o;
GetOptions(\%o, 'gtrnadb=s', 'genome=s', 'ncrna=s', 'mt=s', 'trf1=s', 'leader=s') or fail 'bad arguments (see the header)';
for (qw(gtrnadb genome ncrna mt trf1 leader)) { defined $o{$_} or fail "--$_ is required" }

sub revcomp { my $s = reverse $_[0]; $s =~ tr/ACGTN/TGCAN/; return $s }
sub gunzip { my ($path) = @_; open(my $fh, '-|', 'gzip', '-dc', $path) or fail "cannot read $path: $!"; return $fh }

# A piece of a contig, uppercase: 0-based start, length. On a circular contig it wraps; on a linear one it is cut at
# the contig's ends (shorter, or empty).
sub piece {
    my ($ref, $from, $len, $circular) = @_;
    my $n = length $$ref;
    return uc(join('', map { substr($$ref, ($from + $_) % $n, 1) } 0 .. $len - 1)) if $circular;
    ($len, $from) = ($len + $from, 0) if $from < 0;
    return $len > 0 && $from < $n ? uc substr($$ref, $from, $len) : '';
}

sub trailer {
    my ($down) = @_;
    my ($start4, $end4, $end3);
    ($start4, $end4) = ($-[0], $+[0]) if $down =~ /T{4,}/;
    $end3 = $+[0] if $down =~ /T{3,}/;
    my $end = defined $start4 && $start4 < $NEAR ? $end4 : $end3;
    return defined $end && $end <= $MAX ? substr($down, 0, $end) : undef;
}

my %count = map { $_ => 0 } qw(no_run trf1_base leader_end leader_base);
# Leader and trailer of a gene (1-based start and end on the contig, strand + or -), into $t.
sub flanks {
    my ($t, $ref, $circular) = @_;
    my ($s, $e) = ($t->{start} - 1, $t->{end});   # 0-based, half-open
    my ($up, $down) = $t->{strand} eq '+'
        ? (piece($ref, $s - $LEADER, $LEADER, $circular), piece($ref, $e, $WINDOW, $circular))
        : (revcomp(piece($ref, $e, $LEADER, $circular)), revcomp(piece($ref, $s - $WINDOW, $WINDOW, $circular)));
    if (length $up < $LEADER) { $count{leader_end}++ }
    elsif ($up =~ /[^ACGT]/) { $count{leader_base}++ }
    else { $t->{leader} = $up }
    my $tail = trailer($down);
    if (!defined $tail) { $count{no_run}++ }
    elsif ($tail =~ /[^ACGT]/) { $count{trf1_base}++ }
    else { $t->{trf1} = $tail }
}

# Nuclear tRNAs: GtRNAdb.
my (@nuclear, %by_contig, %names);
{
    open(my $fh, '<', $o{gtrnadb}) or fail "cannot read $o{gtrnadb}: $!";
    my $t;
    while (<$fh>) {
        s/\s+$//;
        if (/^>/) {
            /tRNA[^ ]+/i or fail "no tRNA name in the GtRNAdb header $_";   # as unitas.pl names the tRNA records
            my $name = $&;
            /\s(\S+):(\d+)-(\d+) \(([+-])\)$/ && $2 <= $3 or fail "no coordinates at the end of the GtRNAdb header $_";
            $names{$name}++ and fail "GtRNAdb names $name twice";
            $t = { name => $name, contig => $1, start => $2, end => $3, strand => $4, seq => '' };
            push @nuclear, $t;
            push @{$by_contig{$1}}, $t;
        }
        elsif (defined $t) { $t->{seq} .= uc $_ }
        elsif (/\S/) { fail "$o{gtrnadb} is not FASTA" }
    }
    @nuclear or fail "no tRNA in $o{gtrnadb}";
}
{
    my $fh = gunzip($o{genome});
    my ($id, $seq, @wrong, %found) = ('', '');
    my $done = sub {
        return unless $by_contig{$id};
        $found{$id} = 1;
        for my $t (@{$by_contig{$id}}) {
            my $gene = piece(\$seq, $t->{start} - 1, $t->{end} - $t->{start} + 1, 0);
            $gene = revcomp($gene) if $t->{strand} eq '-';
            if ($gene ne $t->{seq}) { push @wrong, "$t->{name} ($t->{contig}:$t->{start}-$t->{end} $t->{strand})"; next }
            flanks($t, \$seq, 0);
        }
    };
    while (<$fh>) {
        if (/^>(\S+)/) { $done->(); ($id, $seq) = ($1, ''); fail "the genome has $id twice" if $found{$id}; next }
        next unless $by_contig{$id};
        chomp;
        $seq .= $_;
    }
    $done->();
    close $fh or fail "reading $o{genome} failed";
    my @missing = grep { !$found{$_} } sort keys %by_contig;
    fail "contigs of GtRNAdb tRNAs missing from $o{genome}: @missing" if @missing;
    fail scalar(@wrong) . " GtRNAdb tRNAs differ from the genome at their coordinates (another assembly?): "
        . join(', ', @wrong[0 .. ($#wrong < 2 ? $#wrong : 2)]) if @wrong;
}

# Mitochondrial tRNAs: the Mt_tRNA records of the Ensembl ncRNA FASTA on Ensembl's MT sequence.
my (@mt, %mt_named);
{
    my $fh = gunzip($o{ncrna});
    my $t;
    while (<$fh>) {
        s/\s+$//;
        if (/^>(\S+)/) {
            my $id = $1;
            undef $t;
            my $biotype = /gene_biotype:([^ ]+)/ ? $1 : /transcript_biotype:([^ ]+)/ ? $1 : '';   # as unitas.pl
            next unless $biotype eq 'Mt_tRNA';
            my $name = /gene_symbol:([^ ]+)/ ? $1 : $id;                                          # as unitas.pl
            my ($gene) = / gene:([^ ]+)/;
            defined $gene or fail "no gene ID in the Mt_tRNA header $_";
            / [^ :]+:[^ :]*:([^ :]+):(\d+):(\d+):(-?1)(?: |$)/ && $2 <= $3 or fail "no location in the Mt_tRNA header $_";
            my $new = { name => $name, gene => $gene, contig => $1, start => $2, end => $3, strand => $4 eq '1' ? '+' : '-',
                        seq => '' };
            if (my $old = $mt_named{$name}) {
                $old->{gene} eq $gene or fail "the Mt_tRNA genes $old->{gene} and $gene are both named $name";
                "@$old{qw(contig start end strand)}" eq "@$new{qw(contig start end strand)}"
                    or fail "the Mt_tRNA $name has transcripts at different locations";
                next;   # a further transcript of the gene: one record
            }
            $names{$name} and fail "the Mt_tRNA name $name is also a GtRNAdb tRNA";
            $t = $mt_named{$name} = $new;
            push @mt, $t;
        }
        elsif (defined $t) { $t->{seq} .= uc $_ }
    }
    close $fh or fail "reading $o{ncrna} failed";
    @mt or fail "no Mt_tRNA record in $o{ncrna}";
    my %contigs = map { $_->{contig} => 1 } @mt;
    my @contigs = sort keys %contigs;
    fail "Mt_tRNA records on several contigs: @contigs" if @contigs > 1;
    $fh = gunzip($o{mt});
    my ($id, $seq) = (undef, '');
    while (<$fh>) {
        if (/^>(\S*)/) { fail "$o{mt} holds more than one sequence" if defined $id; $id = $1; next }
        chomp;
        $seq .= $_;
    }
    close $fh or fail "reading $o{mt} failed";
    defined $id && $id eq $contigs[0] or fail "$o{mt} is not the sequence $contigs[0] of the Mt_tRNA records";
    my @wrong;
    for my $t (@mt) {
        $t->{end} <= length $seq or fail "Mt_tRNA $t->{name} ends after $id";
        my $gene = piece(\$seq, $t->{start} - 1, $t->{end} - $t->{start} + 1, 0);
        $gene = revcomp($gene) if $t->{strand} eq '-';
        if ($gene ne $t->{seq}) { push @wrong, "$t->{name} ($id:$t->{start}-$t->{end} $t->{strand})"; next }
        flanks($t, \$seq, 1);
    }
    fail scalar(@wrong) . " Mt_tRNA records differ from $o{mt} at their locations: "
        . join(', ', @wrong[0 .. ($#wrong < 2 ? $#wrong : 2)]) if @wrong;
}

my %written = (trf1 => 0, leader => 0);
for my $kind (qw(trf1 leader)) {
    open(my $out, '>', $o{$kind}) or fail "cannot write $o{$kind}: $!";
    my $label = $kind eq 'trf1' ? 'tRF-1' : 'tRNA-leader';
    for ([tRNA => \@nuclear], [Mt_tRNA => \@mt]) {
        my ($biotype, $list) = @$_;
        for my $t (grep { defined $_->{$kind} } @$list) {
            print $out ">$biotype|${label}_$t->{name}\n$t->{$kind}\n";
            $written{$kind}++;
        }
    }
    close $out or fail "writing $o{$kind} failed";
}
printf "gcf: tRNA flanks of %d GtRNAdb tRNAs and %d Ensembl Mt_tRNA genes: %d tRF-1 records (left out: %d without an "
    . "oligo-T run ending within %d nt, %d with bases other than ACGT), %d tRNA-leader records (left out: %d at a contig "
    . "end, %d with bases other than ACGT)\n", scalar @nuclear, scalar @mt, $written{trf1}, $count{no_run}, $MAX,
    $count{trf1_base}, $written{leader}, $count{leader_end}, $count{leader_base};
