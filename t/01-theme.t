use v5.36;
use Test::More;
use File::Temp qw(tempdir);
use File::Spec;
use Encode qw(decode FB_CROAK);
use PXDE::Desktop;
use PXDE::Desktop::Theme;

local $ENV{PXDE_THEME_DIR};
delete $ENV{PXDE_THEME_DIR};
my $theme = PXDE::Desktop::Theme->new;
my ($rml, $url) = $theme->source;
# Theme artwork is user-editable, including the bundled development files.
# Compare the actual source files instead of requiring a specific design.
sub read_theme_file ($name) {
    open my $fh, '<:raw', File::Spec->catfile($theme->dir, $name) or die $!;
    local $/;
    my $bytes = <$fh> // '';
    close $fh or die $!;
    return decode('UTF-8', $bytes, FB_CROAK);
}
my $expected = read_theme_file('desktop.rml');
my $css = read_theme_file('desktop.rcss');
$expected =~ s/<!-- PXDE_STYLE -->/<style type="text\/rcss">$css<\/style>/;
$expected =~ s{<!-- PXDE_SVG ([^<>]+) -->}{read_theme_file($1) =~ s/\A\s*<\?xml[^?]*\?>\s*//r}ge;
is $rml, $expected, 'default RML preserved with actual stylesheet inserted';
ok index($rml, $css) >= 0, 'external stylesheet inserted';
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
put('desktop.rml', '<rml><head><!-- PXDE_STYLE --></head><body><!-- PXDE_SVG art.svg --></body></rml>');
put('art.svg', '<svg width="10" height="10"><rect width="10" height="10"/></svg>');
like scalar(($custom->source)[0]), qr/<svg width="10"/, 'local SVG read into RML';
put('art.svg', '<svg width="20" height="20"><rect width="20" height="20"/></svg>');
like scalar(($custom->source)[0]), qr/<svg width="20"/, 'SVG edit included';
put('art.svg', 'not SVG');
eval { $custom->source };
like $@, qr/Invalid SVG include/, 'invalid SVG rejected';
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
my $root = tempdir(CLEANUP => 1);
$ENV{PXDE_THEME_DIR} = $root;
is PXDE::Desktop::Theme->new->dir, $theme->dir, 'missing component falls back';
my $override = File::Spec->catdir($root, 'desktop');
mkdir $override or die $!;
is PXDE::Desktop::Theme->new->dir, $override, 'shared desktop override';
eval { PXDE::Desktop::Theme->new->source };
like $@, qr/Not a regular theme file/, 'incomplete override rejected';
is PXDE::Desktop::Theme->new($dir)->dir, $dir, 'explicit component path takes precedence';
$ENV{PXDE_THEME_DIR} = 'relative';
eval { PXDE::Desktop::Theme->new };
like $@, qr/absolute directory/, 'relative root rejected';
done_testing;
