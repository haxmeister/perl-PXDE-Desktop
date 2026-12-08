use v5.36;
use Test::More;
use File::Temp qw(tempdir);
use File::Spec;
use PXDE::Desktop;
use PXDE::Desktop::Theme;

my $theme = PXDE::Desktop::Theme->new;
my ($rml, $url) = $theme->source;
like $rml, qr/P X D E/, 'default RML';
like $rml, qr/background-color: #101e29/, 'external stylesheet inserted';
unlike $rml, qr/PXDE_STYLE/, 'marker replaced';
my (undef, $next) = $theme->source;
isnt $url, $next, 'fresh document URL for reload';

my $dir = tempdir(CLEANUP => 1);
sub put ($name, $value) {
    open my $fh, '>', File::Spec->catfile($dir, $name) or die $!;
    print {$fh} $value;
    close $fh or die $!;
}
put('desktop.rml', '<rml><head><!-- PXDE_STYLE --></head><body/></rml>');
put('desktop.rcss', 'body { color: red; }');
my $custom = PXDE::Desktop::Theme->new($dir);
like scalar(($custom->source)[0]), qr/color: red/, 'custom stylesheet';
put('desktop.rcss', 'body { color: blue; }');
like scalar(($custom->source)[0]), qr/color: blue/, 'new contents';
put('desktop.rml', '<rml/>');
eval { $custom->source };
like $@, qr/exactly one/, 'missing marker rejected';
put('desktop.rml', '<rml><!-- PXDE_STYLE --><!-- PXDE_STYLE --></rml>');
eval { $custom->source };
like $@, qr/exactly one/, 'duplicate marker rejected';
put('desktop.rml', '<rml><!-- PXDE_STYLE --></rml>');
put('desktop.rcss', '</style>');
eval { $custom->source };
like $@, qr/closing style/, 'closing style rejected';
eval { PXDE::Desktop->new(width => 0) };
like $@, qr/Invalid width/, 'bad size rejected';
ok PXDE::Desktop->new, 'constructor needs no display';
done_testing;
