#!/usr/bin/env bash
# Check #1: reject Chinese characters anywhere in the tracked repository.
# Scope: FULL repo (all git-tracked files in the working tree).
# Rule : any Han ideograph or CJK/fullwidth Chinese punctuation -> fail the check.
# Exempt: files whose name ends with .json (case-insensitive).
# Exit : 0 = clean, 1 = Chinese found (blocks merge), 2 = environment error.
#
# NOTE: this file and its workflow are intentionally ASCII-only. Under a full-repo
# scan, Chinese in the checker itself would make the gate fail on its own PR.
# Match engine: perl (GNU grep -P and BSD grep differ on Unicode; perl is on both).
# Kept readable for manual review (lesson LES-003: no blind generator output).

set -euo pipefail

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "ERROR: not inside a git work tree" >&2
  exit 2
fi

perl -e '
  binmode(STDOUT, ":encoding(UTF-8)");
  # Han (basic / ext-A / compatibility) + CJK punctuation + fullwidth Chinese
  # punctuation + Chinese quotes / dash / ellipsis.
  # Deliberately excluded: fullwidth Latin & digits (FF10-19/FF21-3A/FF41-5A),
  # fullwidth space (U+3000). Add \x{3000} inside the class to make it stricter.
  my $re = qr/[\x{3400}-\x{4DBF}\x{4E00}-\x{9FFF}\x{F900}-\x{FAFF}\x{3001}-\x{303F}\x{FF01}-\x{FF0F}\x{FF1A}-\x{FF20}\x{FF3B}-\x{FF40}\x{FF5B}-\x{FF65}\x{FFE0}-\x{FFE6}\x{2014}\x{2018}\x{2019}\x{201C}\x{201D}\x{2026}]/;
  my $fail = 0;
  while (my $f = do { local $/ = "\0"; <STDIN> }) {
    $f =~ s/\0\z//;
    next if $f eq "";
    next if lc($f) =~ /\.json\z/;
    # Skip binary files (NUL byte in the first 8 KiB).
    open my $bh, "<:raw", $f or next;
    my $head = "";
    read($bh, $head, 8192);
    close $bh;
    next if $head =~ /\x00/;
    open my $fh, "<:encoding(UTF-8)", $f or next;
    my $ln = 0;
    while (my $line = <$fh>) {
      $ln++;
      if ($line =~ $re) {
        chomp $line;
        print "::error file=$f,line=${ln}::Chinese character found: $line\n";
        $fail = 1;
      }
    }
    close $fh;
  }
  exit $fail;
' < <(git ls-files -z)

rc=$?
if (( rc != 0 )); then
  echo "FAILED: Chinese characters found in tracked files (.json exempt). Merge blocked."
  exit 1
fi
echo "OK: full-repository scan clean (.json exempt)."
exit 0
