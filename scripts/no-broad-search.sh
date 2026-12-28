#!/bin/bash
# description: PreToolUse hook for Bash. Denies file searches that walk the whole disk, the home directory, or a top-level system directory.
#
# A walker is find, fd, rg, recursive grep, du, ls -R, or tree. A broad root is
# /, the home directory, /Users or a home directory under it, or a top-level
# system directory such as /Library or /usr. A walker given a broad root as a
# path, or run with no path after cd to one, is denied, as is any mdfind or
# locate. A path below a broad root is allowed.
#
# The command is split into words the way the shell splits it, so a root inside
# a heredoc body or inside a quoted argument such as a grep pattern does not
# match. Paths are normalized lexically, so /./, // and a trailing slash match.
# Relative paths resolve against the session's working directory.
#
# A search that must cover a broad root is allowed when the call states why:
# lead the command with the statement  : 'broad-search: <reason>';

input=$(cat)
tool=$(printf '%s' "$input" | jq -r '.tool_name // empty')

deny() {
  jq -n --arg reason "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}}'
  exit 0
}

[ "$tool" = Bash ] || exit 0

cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // ""')
cwd=$(printf '%s' "$input" | jq -r '.cwd // ""')

# The stated reason, as a leading no-op statement.
if printf '%s' "$cmd" | grep -qE "^[[:space:]]*:[[:space:]]+['\"]?broad-search:[[:space:]]*[^;]{4,}"; then
  exit 0
fi

# Prints what the first broad search does, or nothing. The Perl source is read
# into a variable first: bash 3.2 misparses a heredoc inside $(...) when the
# heredoc body has unbalanced parentheses or backticks.
read -r -d '' src <<'PERL'
use strict;
use warnings;

my $PIPE = "\0|";
my $SEP  = "\0;";

sub normalize {
  my ($p) = @_;
  my @parts;
  for (split m{/}, $p) {
    next if $_ eq '' || $_ eq '.';
    if ($_ eq '..') { pop @parts; next }
    push @parts, $_;
  }
  return '/' . join('/', @parts);
}

my $home = normalize($ENV{HOME} // '/');
my %broad = map { $_ => 1 } ('/', $home, qw(
  /Users /Applications /Library /System /System/Volumes/Data /private
  /private/var /private/etc /var /usr /opt /etc /Volumes));

# An absolute normalized path, or undef when the word's value is unknown.
sub resolve {
  my ($p, $cwd) = @_;
  return undef unless defined $p && length $p;
  if ($p eq '~' || $p =~ m{^~/}) { $p = $home . substr($p, 1) }
  elsif ($p =~ m{^~([A-Za-z0-9._-]+)(/.*)?$}) { $p = "/Users/$1" . ($2 // '') }
  $p =~ s{^\$(?:HOME|\{HOME\})(?=/|$)}{$home};
  if ($p eq '*') { $p = '.' }
  elsif ($p =~ s{/\*$}{}) { $p = '/' if $p eq '' }
  return undef if $p =~ /[\$*?\[`]/;
  if ($p !~ m{^/}) {
    return undef unless defined $cwd;
    $p = "$cwd/$p";
  }
  return normalize($p);
}

sub is_broad {
  my ($abs) = @_;
  return defined $abs && ($broad{$abs} || $abs =~ m{^/Users/[^/]+$});
}

# Drop heredoc bodies and their terminator lines.
sub strip_heredocs {
  my ($s) = @_;
  my ($out, @pending) = ('');
  for my $line (split /\n/, $s, -1) {
    if (@pending) {
      my ($word, $tabs) = @{ $pending[0] };
      my $l = $line;
      $l =~ s/^\t+// if $tabs;
      shift @pending if $l eq $word;
      next;
    }
    $out .= "$line\n";
    while ($line =~ /(?<!<)<<(-?)(?!<)[ \t]*(?:'([^']*)'|"([^"]*)"|\\?([A-Za-z0-9_]+))/g) {
      push @pending, [ $2 // $3 // $4, $1 eq '-' ];
    }
  }
  return $out;
}

# Shell words, with quotes removed, and separators between commands.
sub tokenize {
  my ($s) = @_;
  my (@t, $w);
  my $redir = 0;
  my $push = sub {
    if (defined $w) { if ($redir) { $redir = 0 } else { push @t, $w } }
    undef $w;
  };
  my $sep = sub { $push->(); $redir = 0; push @t, $_[0] };
  my ($i, $n) = (0, length $s);
  while ($i < $n) {
    my $c = substr($s, $i, 1);
    if ($c eq '\\') {
      my $d = substr($s, $i + 1, 1);
      $w = ($w // '') . $d if $d ne "\n" && $d ne '';
      $i += 2; next;
    }
    if ($c eq "'") {
      my $j = index($s, "'", $i + 1); $j = $n if $j < 0;
      $w = ($w // '') . substr($s, $i + 1, $j - $i - 1);
      $i = $j + 1; next;
    }
    if ($c eq '"') {
      my ($j, $v) = ($i + 1, '');
      while ($j < $n && substr($s, $j, 1) ne '"') {
        if (substr($s, $j, 1) eq '\\' && $j + 1 < $n) { $v .= substr($s, $j + 1, 1); $j += 2; next }
        $v .= substr($s, $j, 1); $j++;
      }
      $w = ($w // '') . $v;
      $i = $j + 1; next;
    }
    if ($c eq '#' && !defined $w) {
      my $j = index($s, "\n", $i); $i = $j < 0 ? $n : $j; next;
    }
    if ($c eq ' ' || $c eq "\t") { $push->(); $i++; next }
    if ($c eq '|' && substr($s, $i + 1, 1) ne '|') { $sep->($PIPE); $i++; next }
    if ($c =~ /[;|\n()`]/) { $sep->($SEP); $i++; next }
    if ($c eq '$' && substr($s, $i + 1, 1) eq '(') { $sep->($SEP); $i += 2; next }
    if ($c eq '&' && substr($s, $i + 1, 1) ne '>') { $sep->($SEP); $i++; next }
    if ($c =~ /[<>&]/) {
      if (defined $w && $w =~ /^\d+$/) { undef $w } else { $push->() }
      $i++ while $i < $n && substr($s, $i, 1) =~ /[<>&|-]/;
      $redir = 1; next;
    }
    $w = ($w // '') . $c; $i++;
  }
  $push->();
  return @t;
}

# Options, operands and option values. Short options in $short_val and long
# options in %$long_val take a value.
sub parse_opts {
  my ($args, $short_val, $long_val) = @_;
  my (%seen, @pos, %vals);
  my ($i, $dd) = (0, 0);
  while ($i < @$args) {
    my $x = $args->[$i++];
    if ($dd || $x eq '-' || $x !~ /^-/) { push @pos, $x; next }
    if ($x eq '--') { $dd = 1; next }
    if ($x =~ /^--([^=]+)(?:=(.*))?$/s) {
      my ($k, $v) = ($1, $2);
      $seen{"--$k"} = 1;
      $v = $args->[$i++] if !defined $v && $long_val->{$k};
      push @{ $vals{"--$k"} }, $v if defined $v;
      next;
    }
    my $cl = substr($x, 1);
    while (length $cl) {
      my $ch = substr($cl, 0, 1, '');
      $seen{$ch} = 1;
      if (index($short_val, $ch) >= 0) {
        my $v = length $cl ? $cl : $args->[$i++];
        $cl = '';
        push @{ $vals{$ch} }, $v if defined $v;
      }
    }
  }
  return (\%seen, \@pos, \%vals);
}

sub set { return { map { $_ => 1 } @_ } }

my %prefix = map { $_ => 1 } qw(sudo doas command exec time nice nohup builtin env timeout xargs
  then do else elif if while until ! { });
my %prefix_val = (sudo => 'ugCh', doas => 'u', nice => 'n', env => 'uSP', xargs => 'IJnPLsEdRS', timeout => 'sk');
my %name_of = (find => 'find', gfind => 'find', fd => 'fd', fdfind => 'fd', rg => 'rg',
  grep => 'grep', egrep => 'grep', fgrep => 'grep', ggrep => 'grep', du => 'du', gdu => 'du',
  ls => 'ls', gls => 'ls', tree => 'tree', mdfind => 'mdfind', locate => 'locate',
  glocate => 'locate', plocate => 'locate', mlocate => 'locate');

my $grep_long = set(qw(regexp file max-count after-context before-context context include exclude
  exclude-dir exclude-from label binary-files devices directories));
my $rg_long = set(qw(regexp file glob iglob type type-not max-count after-context before-context
  context threads max-columns replace encoding max-depth maxdepth type-add type-clear pre pre-glob
  sort sortr max-filesize ignore-file path-separator context-separator field-match-separator
  field-context-separator colors dfa-size-limit regex-size-limit engine hostname-bin
  hyperlink-format generate));
my $fd_long = set(qw(extension type exclude max-depth min-depth exact-depth threads size owner
  changed-within changed-before change-newer-than change-older-than color search-path
  base-directory ignore-file max-results path-separator batch-size format));
my $du_long = set(qw(max-depth exclude threshold block-size files0-from time-style time));
my $tree_long = set(qw(filelimit charset timefmt sort gitfile infofile));
my $ls_long = set(qw(ignore hide tabsize width block-size format sort time time-style
  indicator-style quoting-style));

# The first broad path among @$paths, resolved against $cwd.
sub first_broad {
  my ($paths, $cwd) = @_;
  for my $p (@$paths) { return $p if is_broad(resolve($p, $cwd)) }
  return undef;
}

sub analyze {
  my ($script, $cwd) = @_;
  my @tokens = tokenize(strip_heredocs($script));
  my (@seg, $piped);
  my $next_piped = 0;
  push @tokens, $SEP;
  for my $t (@tokens) {
    if ($t ne $SEP && $t ne $PIPE) { push @seg, $t; next }
    if (@seg) {
      my $hit;
      ($hit, $cwd) = command(\@seg, $cwd, $next_piped);
      return $hit if defined $hit;
    }
    @seg = ();
    $next_piped = $t eq $PIPE;
  }
  return undef;
}

# Returns the hit, if any, and the working directory after the command.
sub command {
  my ($words, $cwd, $piped) = @_;
  my @a = @$words;
  while (@a) {
    if ($a[0] =~ /^[A-Za-z_][A-Za-z0-9_]*=/s) { shift @a; next }
    (my $base = $a[0]) =~ s{.*/}{};
    last unless $prefix{$base};
    shift @a;
    my $vals = $prefix_val{$base} // '';
    while (@a && $a[0] =~ /^-./) {
      my $o = shift @a;
      last if $o eq '--';
      shift @a if length($o) == 2 && index($vals, substr($o, 1, 1)) >= 0;
    }
    if ($base eq 'env') { shift @a while @a && $a[0] =~ /^[A-Za-z_][A-Za-z0-9_]*=/s }
    shift @a if $base eq 'timeout' && @a;
  }
  return (undef, $cwd) unless @a;
  (my $base = shift @a) =~ s{.*/}{};

  if ($base eq 'cd' || $base eq 'pushd') {
    shift @a while @a && $a[0] =~ /^-[LPe@]+$/;
    my $target = @a ? $a[0] : '~';
    return (undef, $target eq '-' ? undef : resolve($target, $cwd));
  }
  if ($base =~ /^(?:ba|z|da|k)?sh$/) {
    while (@a && $a[0] =~ /^-/) {
      my $o = shift @a;
      return (analyze($a[0], $cwd), $cwd) if $o =~ /^-[a-z]*c[a-z]*$/ && @a;
    }
    return (undef, $cwd);
  }
  if ($base eq 'eval') { return (analyze(join(' ', @a), $cwd), $cwd) }

  my $name = $name_of{$base} // return (undef, $cwd);
  my $what = sub { "`$base $_[0]` walks $_[1]" };
  my $root = sub {
    my $abs = resolve($_[0], $_[1] // $cwd);
    return ($abs // '') eq '/' ? 'the whole disk'
         : ($abs // '') eq $home ? 'the home directory' : $abs;
  };

  if ($name eq 'mdfind' || $name eq 'locate') {
    return ("`$base` searches the index of the whole disk", $cwd);
  }

  my @paths;
  my $implicit = 1;
  my $c = $cwd;
  if ($name eq 'find') {
    my $i = 0;
    while ($i < @a) {
      my $x = $a[$i];
      if ($x =~ /^-[HLPEXsdx]+$/ || $x =~ /^-O\d*$/ || $x eq '--') { $i++; next }
      if ($x eq '-D') { $i += 2; next }
      if ($x eq '-f') { push @paths, $a[$i + 1] if defined $a[$i + 1]; $i += 2; next }
      last;
    }
    while ($i < @a && $a[$i] !~ /^[-(!]/) { push @paths, $a[$i++] }
  } elsif ($name eq 'grep') {
    my ($seen, $pos, $vals) = parse_opts(\@a, 'efmABCdD', $grep_long);
    my $recursive = $seen->{r} || $seen->{R} || $seen->{'--recursive'} || $seen->{'--dereference-recursive'}
      || grep { ($_ // '') eq 'recurse' } @{ $vals->{d} // [] }, @{ $vals->{'--directories'} // [] };
    return (undef, $cwd) unless $recursive;
    my $given = $seen->{e} || $seen->{f} || $seen->{'--regexp'} || $seen->{'--file'};
    @paths = @$pos;
    shift @paths unless $given;
    $implicit = !$piped;
  } elsif ($name eq 'rg') {
    my ($seen, $pos, $vals) = parse_opts(\@a, 'efgtTmABCjMrEd', $rg_long);
    my $no_pattern = $seen->{e} || $seen->{f} || $seen->{'--regexp'} || $seen->{'--file'}
      || $seen->{'--files'} || $seen->{'--type-list'};
    @paths = @$pos;
    shift @paths unless $no_pattern;
    $implicit = !$piped;
  } elsif ($name eq 'fd') {
    my @own;
    for (@a) { last if /^(?:-x|-X|--exec|--exec-batch)$/; push @own, $_ }
    my ($seen, $pos, $vals) = parse_opts(\@own, 'etEdjSoc', $fd_long);
    @paths = @$pos;
    shift @paths;
    push @paths, @{ $vals->{'--search-path'} // [] };
    if (my ($b) = @{ $vals->{'--base-directory'} // [] }) {
      $c = resolve($b, $cwd);
      return ($what->("--base-directory $b", $root->($b)), $cwd) if is_broad($c);
    }
  } elsif ($name eq 'du') {
    my ($seen, $pos) = parse_opts(\@a, 'dBtI', $du_long);
    @paths = @$pos;
  } elsif ($name eq 'tree') {
    my ($seen, $pos) = parse_opts(\@a, 'LPIoH', $tree_long);
    @paths = @$pos;
  } elsif ($name eq 'ls') {
    my ($seen, $pos) = parse_opts(\@a, '', $ls_long);
    return (undef, $cwd) unless $seen->{R} || $seen->{'--recursive'};
    @paths = @$pos;
  }

  if (!@paths) {
    return (undef, $cwd) unless $implicit && is_broad($c);
    return ("`$base` with no path walks its working directory, $c", $cwd);
  }
  my $p = first_broad(\@paths, $c);
  return ($what->($p, $root->($p, $c)), $cwd) if defined $p;
  return (undef, $cwd);
}

my $cwd0 = $ENV{BS_CWD} // '';
my $hit = analyze($ENV{BS_CMD} // '', $cwd0 =~ m{^/} ? normalize($cwd0) : undef);
print $hit if defined $hit;
PERL
hit=$(BS_CMD="$cmd" BS_CWD="$cwd" perl -e "$src")

if [ -n "$hit" ]; then
  deny "Blocked: $hit, which reads the user's files and takes minutes. Search the narrowest directory that holds the file: the repository, the main tree of a worktree (\`git worktree list\` gives its path), or the directory a tool writes to. If no narrower path will do, re-run the command with this leading statement: : 'broad-search: <why no narrower path will do>'; <command>."
fi
exit 0
