#!/usr/bin/env perl
# ex:ts=8 sw=4:
# Every agent file of the org pack holds its front matter (REV-AGENTS)
#
# The panel dispatches an agent by its profile name, so the name must
# equal the file stem. aude reads the name and the description only,
# so the front matter holds no other key. A colon and a space inside a
# plain multi-line value break the YAML parse of the harness, and the
# agent then loads with no metadata, so the test rejects that form too.
#
# The reviewer reads only, so its prompt must forbid a write
# (REV-AGENTS-2). Each dispatch of a skill and of the root CLAUDE.md
# names the profile and the effort of the agent (REV-AGENTS-9).

use v5.36;
use Test::More;
use FindBin qw($RealBin);

my $pack = "$RealBin/../../org/sync";
my $dir  = "$pack/.claude/agents";

# The effort level of each agent of the pack (REV-AGENTS-9).
my %LEVEL = ( reviewer => q{high}, fixer => q{xhigh}, implementer => q{xhigh} );

# _slurp($path):
#	Whole file as text, or undef with a failed assertion.
sub _slurp ($path)
{
	open my $fh, '<', $path or do {
		fail("$path is readable");
		return;
	};
	local $/ = undef;
	my $text = <$fh>;
	close $fh;

	return $text;
}

# _front($text):
#	The front matter of one agent file, as a key-to-value hash. A
#	continuation line joins its key. The parser reads the subset
#	that an agent file uses: one scalar for each key.
sub _front ($text)
{
	return unless $text =~ /\A---\n(.*?)\n---\n/s;
	my %front;
	my $key;
	for my $line ( split /\n/, $1 ) {
		if ( $line =~ /^([A-Za-z][A-Za-z0-9]*):\s*(.*)$/ ) {
			$key = $1;
			$front{$key} = $2;
			next;
		}
		next unless defined $key && $line =~ /^\s+(\S.*)$/;
		$front{$key} = join ' ', grep { length } $front{$key}, $1;
	}

	return \%front;
}

opendir my $dh, $dir or die "opendir $dir: $!";
my @files = sort grep { /\.md\z/ } readdir $dh;
closedir $dh;

is(
	"@files",
	'fixer.md implementer.md reviewer.md',
	'the pack holds the three review agents'
);

for my $file (@files) {
	my $stem  = $file =~ s/\.md\z//r;
	my $front = _front( _slurp("$dir/$file") // q{} );
	ok( $front, "$file holds front matter" ) or next;

	is( $front->{name}, $stem, "$file names the agent $stem" );
	ok( length( $front->{description} // q{} ),
		"$file holds a description" );
	unlike( $front->{description} // q{},
		qr/:\s/, "$file keeps a colon out of the description" );
	is_deeply(
		[ sort keys %$front ],
		[qw(description name)],
		"$file holds no other key"
	);
}

# REV-AGENTS-2: the prompt of the reviewer forbids a write.
my $reviewer = _slurp("$dir/reviewer.md") // q{};
like( $reviewer, qr/You write no file\./, q{the reviewer writes no file} );
like(
	$reviewer,
	qr/Do not write a file\./,
	q{the method of the reviewer forbids a write}
);

# REV-AGENTS-9: each `aude send` of a skill or of the root CLAUDE.md
# names the profile and the level of the agent.
my %sent;
for my $path ( glob("$pack/.claude/skills/*/SKILL.md"), "$pack/CLAUDE.md" ) {
	my $text = ( _slurp($path) // q{} ) =~ s/\s+/ /gr;
	for my $send ( $text =~ /`(aude send [^`]*)`/g ) {
		my ($profile) = $send =~ /--profile (\S+)/;
		my ($effort)  = $send =~ /--effort (\S+)/;
		ok(
			defined $profile && defined $effort,
			"$path: $send names a profile and an effort"
		) or next;
		my $want = $LEVEL{$profile} // q{<level>};
		is( $effort, $want, "$path: $send uses the level $want" );
		$sent{$profile}++;
	}
}
ok( $sent{$_}, "a skill dispatches the $_" ) for qw(reviewer fixer);

# REV-LOOP-13: each round of the panel begins new agents, in places
# that carry the round number.
my $panel = _slurp("$pack/.claude/skills/review-panel/SKILL.md") // q{};
like( $panel, qr/`<branch>-$_-<N>`/, "the panel names the place $_ of round N" )
    for qw(rev-a rev-b rev-c fix);
unlike(
	$panel,
	qr/`<branch>-(?:rev-[abc]|fix)`/,
	q{the panel names no place without its round}
);
my $sheet = ( _slurp("$pack/CLAUDE.md") // q{} ) =~ s/\s+/ /gr;
like(
	$sheet,
qr/`high` for a `reviewer`, and `xhigh` for a `fixer` or an `implementer`/,
	q{the root CLAUDE.md states the level of each agent}
);

done_testing();
