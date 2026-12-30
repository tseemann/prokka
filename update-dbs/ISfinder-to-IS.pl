#!/usr/bin/env perl
use strict;
use warnings;

# Convert thanhleviet/ISfinder-sequences (IS.csv + IS.faa) into Prokka's
# db/kingdom/Bacteria/IS format, optionally merging with an existing IS file
# so entries missing from the ISfinder HTML scrape are preserved.
#
# Usage:
#   ./ISfinder-to-IS.pl IS.csv IS.faa [existing_IS] > IS

my ($csv_file, $faa_file, $existing_file) = @ARGV;
die "Usage: $0 <IS.csv> <IS.faa> [existing_IS]\n" unless $csv_file && $faa_file;

my %FAM_COG = (
  'IS1'  => 'COG1662',
  'IS4'  => 'COG3385',
  'IS5'  => 'COG3039',
  'IS30' => 'COG2826',
);

# 1. Load existing IS database if provided (preserves entries missed by scrape)
my %db;
if ($existing_file && -r $existing_file) {
  open my $fh, '<', $existing_file or die "Can't open $existing_file: $!";
  my ($id, $hdr, $seq);
  while (my $line = <$fh>) {
    chomp $line;
    if ($line =~ m/^>(\S+)/) {
      $db{$id} = [$hdr, $seq] if defined $id;
      $id = $1;
      $hdr = $line;
      $seq = '';
    }
    else {
      $seq .= $line;
    }
  }
  $db{$id} = [$hdr, $seq] if defined $id;
  close $fh;
}

# 2. Load Name -> Family mapping from IS.csv
my %fam_of;
open my $cfh, '<', $csv_file or die "Can't open $csv_file: $!";
my $header = <$cfh>;
while (my $line = <$cfh>) {
  chomp $line;
  # Columns: N°,Name,Family,...
  my ($num, $name, $fam) = split m/,/, $line, 4;
  next unless defined $name && defined $fam;
  $name =~ s/^\s+|\s+$//g;
  $fam  =~ s/^\s+|\s+$//g;
  $fam_of{$name} = $fam if $name ne '' && $fam ne '';
}
close $cfh;

# 3. Parse IS.faa, keeping the longest Transposase ORF per new IS name
my %best_seq;
open my $ffh, '<', $faa_file or die "Can't open $faa_file: $!";
my ($cur_name, $is_tp, $cur_seq);
my $flush = sub {
  return unless defined $cur_name && $is_tp && length($cur_seq);
  return if exists $db{$cur_name};
  $cur_seq =~ s/\*+$//;
  if (!exists $best_seq{$cur_name} || length($cur_seq) > length($best_seq{$cur_name})) {
    $best_seq{$cur_name} = $cur_seq;
  }
};
while (my $line = <$ffh>) {
  chomp $line;
  if ($line =~ m/^>(\S+)\s+(.*)$/) {
    $flush->();
    my ($raw_id, $desc) = ($1, $2);
    $raw_id =~ s{^html\.\d+//}{};
    $cur_name = $raw_id;
    $is_tp = ($desc =~ m/~~~Transposase~~~/) ? 1 : 0;
    $cur_seq = '';
  }
  else {
    $line =~ s/\s+//g;
    $cur_seq .= $line;
  }
}
$flush->();
close $ffh;

for my $name (keys %best_seq) {
  my $fam = $fam_of{$name} or next;
  my $cog = $FAM_COG{$fam} || '';
  my $hdr = ">$name ~~~~~~$fam family transposase $name~~~$cog";
  $db{$name} = [$hdr, $best_seq{$name}];
}

# 4. Write sorted FASTA wrapped at 60 characters
for my $id (sort keys %db) {
  my ($hdr, $seq) = @{$db{$id}};
  print "$hdr\n";
  $seq =~ s/(.{1,60})/$1\n/g;
  print $seq;
}
