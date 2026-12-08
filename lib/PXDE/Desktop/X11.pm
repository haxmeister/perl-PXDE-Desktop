package PXDE::Desktop::X11;
use v5.36;
use PXDE::XCB 0.002 qw(STRUCTURE_NOTIFY ATOM CARDINAL);

sub new ($class) {
    my $x = PXDE::XCB->new;
    return bless { x => $x, root => $x->screen->{root}, atoms => {} }, $class;
}
sub connection ($self) { $self->{x} }
sub root ($self) { $self->{root} }
sub geometry ($self) { $self->{x}->get_geometry($self->root) }
sub atom ($self, $name) { $self->{atoms}{$name} //= $self->{x}->intern_atom($name) }

sub _set ($self, $win, $name, $type, @values) {
    $self->{x}->change_property($win, $self->atom($name), $type, 32, pack('L*', @values));
}

sub assert_no_desktop ($self) {
    my $x = $self->{x};
    my $list = $x->get_property($self->root, $self->atom('_NET_CLIENT_LIST'));
    return unless $list->{type} == $self->atom('WINDOW') && $list->{format} == 32;
    die "Cannot inspect complete X11 client list\n" if $list->{bytes_after};
    for my $win (unpack('L*', $list->{value})) {
        my $p = eval { $x->get_property($win, $self->atom('_NET_WM_WINDOW_TYPE'), ATOM) };
        next unless $p && $p->{type} == ATOM && $p->{format} == 32;
        die "A desktop window is already managed on this display; use --preview or a private Xephyr session\n"
            if grep { $_ == $self->atom('_NET_WM_WINDOW_TYPE_DESKTOP') } unpack('L*', $p->{value});
    }
}

sub configure ($self, $win) {
    my $x = $self->{x};
    die "Window belongs to another X11 screen\n" unless $x->get_geometry($win)->{root} == $self->root;
    $self->_set($win, '_NET_WM_WINDOW_TYPE', ATOM, $self->atom('_NET_WM_WINDOW_TYPE_DESKTOP'));
    $self->_set($win, '_NET_WM_DESKTOP', CARDINAL, 0xffffffff);
    $self->_set($win, '_NET_WM_STATE', ATOM,
        map { $self->atom("_NET_WM_STATE_$_") } qw(SKIP_TASKBAR SKIP_PAGER STICKY));
    $self->_set($win, '_MOTIF_WM_HINTS', $self->atom('_MOTIF_WM_HINTS'), 2, 0, 0, 0, 0);
    $self->_set($win, 'WM_HINTS', $self->atom('WM_HINTS'), 1, (0) x 8);
    $x->select_input($self->root, STRUCTURE_NOTIFY);
    return;
}
sub close ($self) { my $x = delete $self->{x}; $x->close if $x }
1;
