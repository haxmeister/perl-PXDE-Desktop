use v5.36;
use Test::More;
use Time::HiRes qw(time sleep);
use POSIX qw(WNOHANG);
use File::Temp qw(tempdir);
use File::Copy qw(copy);
use File::Spec;

plan skip_all => 'Use private Xvfb via tools/test-window.sh'
    unless $ENV{PXDE_DESKTOP_TEST_WINDOW};
require PXDE::XCB;
require PXDE::Desktop::Theme;
my $x = PXDE::XCB->new;
my $root = $x->screen->{root};
my $atom = sub ($name) { $x->intern_atom($name) };
my $dir = tempdir(CLEANUP => 1);
my $src = PXDE::Desktop::Theme->default_dir;
for my $file (qw(desktop.rml desktop.rcss radar.svg)) {
    copy(File::Spec->catfile($src,$file), File::Spec->catfile($dir,$file)) or die $!;
}
my $pid;
END { if ($pid) { kill 'KILL', $pid; waitpid($pid, 0) } }
sub wait_for ($cb) {
    my $end = time + 10;
    while (time < $end) {
        my $value = $cb->();
        return $value if $value;
        sleep 0.05;
    }
    return;
}
sub find_window ($desktop) {
    my $p = $x->get_property($root, $atom->('_NET_CLIENT_LIST'));
    return unless $p->{format} == 32;
    for my $w (unpack('L*', $p->{value})) {
        my $name = eval { $x->get_property($w, $atom->('_NET_WM_NAME')) };
        next unless $name && $name->{value} eq 'PXDE Desktop';
        my $t = $x->get_property($w, $atom->('_NET_WM_WINDOW_TYPE'));
        my $is_desktop = grep { $_ == $atom->('_NET_WM_WINDOW_TYPE_DESKTOP') } unpack('L*', $t->{value});
        return $w if !!$is_desktop == !!$desktop;
    }
    return;
}
for my $mode (qw(preview desktop)) {
    $pid = fork();
    die "fork failed: $!" unless defined $pid;
    if (!$pid) {
        exec $^X, '-Mblib', 'bin/pxde-desktop', "--$mode", '--theme-dir', $dir;
        die "exec: $!";
    }
    my $w = wait_for(sub { find_window($mode eq 'desktop') });
    ok $w, "$mode window managed by XFWM4";
    if ($w && $mode eq 'desktop') {
        my $p = $x->get_property($w, $atom->('_NET_WM_DESKTOP'));
        is unpack('L', $p->{value}), 0xffffffff, 'all workspaces';
        my $g = $x->get_geometry($w);
        my $screen = $x->get_geometry($root);
        is_deeply [@{$g}{qw(width height)}], [@{$screen}{qw(width height)}], 'covers root';
    }
    kill 'TERM', $pid;
    my $status;
    my $exited = wait_for(sub {
        my $r = waitpid($pid, WNOHANG);
        if ($r == $pid) { $status = $?; undef $pid; return 1 }
        return;
    });
    ok $exited, "$mode exits";
    is $status, 0, "$mode clean exit" if $exited;
    BAIL_OUT('window failed to exit') unless $exited;
}
# Prove that a changed SVG file produces new pixels in the same context,
# even while the old document (and its SVG cache entry) is still alive.
require RmlUi;
local $ENV{SDL_VIDEO_DRIVER} = 'x11';
my $fixture = tempdir(CLEANUP => 1);
sub put_file ($name, $text) {
    open my $fh, '>', File::Spec->catfile($fixture, $name) or die $!;
    print {$fh} $text;
    close $fh or die $!;
}
put_file('desktop.rml', '<rml><head><!-- PXDE_STYLE --></head><body><!-- PXDE_SVG art.svg --></body></rml>');
put_file('desktop.rcss', 'body { margin: 0; width: 100%; height: 100%; background-color: #000; } svg { display: block; width: 32px; height: 32px; }');
my $theme = PXDE::Desktop::Theme->new($fixture);
my $ctx = RmlUi::open_window(title => 'SVG reload test', width => 128, height => 128);
my $doc;
for my $color (qw(red lime)) {
    put_file('art.svg', '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="' . $color . '"/></svg>');
    my $next = $ctx->load_document_from_string($theme->source) or die "SVG document load failed";
    $next->show;
    ok $ctx->update, 'new SVG layout';
    $doc->close if $doc;
    $doc = $next;
    ok $ctx->update, 'remove old SVG document';
    my @rgb = unpack 'C3', $ctx->_test_render_pixel(16,16);
    ok($color eq 'red' ? ($rgb[0] > 240 && $rgb[1] < 15 && $rgb[2] < 15)
        : ($rgb[1] > 240 && $rgb[0] < 15 && $rgb[2] < 15), "new SVG renders $color pixels (@rgb)");
}
RmlUi::shutdown();
done_testing;
