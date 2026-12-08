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
done_testing;
