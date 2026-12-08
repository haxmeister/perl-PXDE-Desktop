package PXDE::Desktop;
use v5.36;
use PXDE::Desktop::Theme;
use Time::HiRes qw(clock_gettime CLOCK_MONOTONIC);
our $VERSION = '0.001';

sub new ($class, %opt) {
    my %arg = (preview => 1, width => 960, height => 600, watch => 1, %opt);
    die "Unknown desktop option\n" if grep { !/\A(?:preview|width|height|watch|theme_dir)\z/ } keys %arg;
    for my $key (qw(width height)) {
        die "Invalid $key\n" unless defined $arg{$key} && $arg{$key} =~ /\A[1-9][0-9]*\z/ && $arg{$key} <= 16384;
    }
    $arg{theme} = PXDE::Desktop::Theme->new(delete $arg{theme_dir});
    return bless \%arg, $class;
}
sub _now () { clock_gettime(CLOCK_MONOTONIC) }

sub _document ($self, $ctx) {
    my ($rml, $url) = $self->{theme}->source;
    my $doc = $ctx->load_document_from_string($rml, $url)
        or die "Cannot load desktop document\n";
    # The theme has no required widget IDs. This optional button is only a demo.
    my $ok = eval {
        if (my $button = $doc->get_element_by_id('demo-button')) {
            $self->{demo_count} //= 0;
            my $label = $doc->get_element_by_id('demo-status');
            $label->set_inner_rml('Clicks: ' . $self->{demo_count}) if $label;
            $button->add_event_listener(click => sub ($event) {
                my $text = 'Clicks: ' . ++$self->{demo_count};
                RmlUi::defer(sub {
                    my $label = $doc->get_element_by_id('demo-status');
                    $label->set_inner_rml($text) if $label;
                });
            });
        }
        1;
    };
    unless ($ok) { my $error = $@; $doc->close; die $error }
    return $doc;
}

sub run ($self) {
    die "An X11 DISPLAY is required\n" unless $ENV{DISPLAY};
    local $ENV{SDL_VIDEO_DRIVER} = 'x11';
    local $ENV{SDL_VIDEODRIVER} = 'x11';
    require RmlUi;
    RmlUi->VERSION('0.06');
    require Linux::Event::Loop;
    require Linux::Event::Kernel::Inotify;
    require PXDE::Desktop::X11 unless $self->{preview};
    die "RmlUi is already in use in this process\n" if RmlUi::is_initialized();
    my ($x11, $ctx, $doc, $watch, $xwatch, $inotify);
    my $quit = 0;
    my $reload_at;
    local $SIG{INT} = local $SIG{TERM} = sub { $quit = 1 };
    local $SIG{HUP} = sub { $reload_at = 0 };
    my $loop = Linux::Event::Loop->new;
    my $ok = eval {
        my ($w, $h) = @{$self}{qw(width height)};
        if (!$self->{preview}) {
            $x11 = PXDE::Desktop::X11->new;
            $x11->assert_no_desktop;
            my $g = $x11->geometry;
            ($w, $h) = @{$g}{qw(width height)};
        }
        $ctx = RmlUi::open_window(title => 'PXDE Desktop', width => $w, height => $h,
            hidden => 1, borderless => !$self->{preview}, resizable => $self->{preview},
            ($self->{preview} ? () : (x => 0, y => 0)));
        my $window = $ctx->window;
        if ($x11) {
            my $native = $window->native_handle;
            die "No X11 window ID\n" unless $native->{platform} eq 'x11' && $native->{window};
            $x11->configure($native->{window});
            $xwatch = $loop->watch(fd => $x11->connection->file_descriptor, read => sub {});
        }
        $doc = $self->_document($ctx);
        $doc->show;
        $ctx->update or die "RmlUi update failed\n";
        $window->show;
        $ctx->render or die "RmlUi render failed\n";

        if ($self->{watch}) {
            $inotify = Linux::Event::Kernel::Inotify->new(loop => $loop,
                on_overflow => sub { $reload_at = _now() + 0.1 });
            my $changed = sub ($event) {
                my $name = $event->name // '';
                $reload_at = _now() + 0.1 if $name eq 'desktop.rml' || $name eq 'desktop.rcss'
                    || $name =~ /\A[A-Za-z0-9_.-]+\.svg\z/;
            };
            $inotify->watch($self->{theme}->dir, only_dir => 1,
                on_close_write => $changed, on_moved_to => $changed,
                on_delete => $changed, on_moved_from => $changed);
        }

        my $fd = RmlUi::event_fd();
        $watch = $loop->watch(fd => $fd, read => sub {}) if defined $fd;
        my $deadline = 0;
        while (!$quit) {
            my $events = RmlUi::pump_events(256);
            last if $window->close_requested || $quit;
            my $dirty = $events > 0;
            my $more_x = 0;
            if ($x11) {
                my $x = $x11->connection;
                my $resize = 0;
                my $n = 0;
                while ($n < 256 && (my $event = $x->poll_event)) {
                    ++$n;
                    die "X11 protocol error\n" if $event->{name} eq 'Error';
                    $resize = 1 if $event->{name} eq 'ConfigureNotify' && $event->{window} == $x11->root;
                }
                $more_x = $n == 256;
                if ($resize) {
                    my $g = $x11->geometry;
                    $window->set_position(0, 0);
                    $window->set_size($g->{width}, $g->{height});
                    $dirty = 1;
                    # A synchronous query may have buffered more events.
                    $more_x = 1;
                }
            }
            if (defined $reload_at && _now() >= $reload_at) {
                undef $reload_at;
                my $candidate;
                my $loaded = eval {
                    $candidate = $self->_document($ctx);
                    $candidate->show;
                    $ctx->update or die "RmlUi update failed\n";
                    1;
                };
                if ($loaded) {
                    $doc->close;
                    $doc = $candidate;
                    warn "Theme reloaded\n";
                } else {
                    my $error = $@;
                    $candidate->close if $candidate;
                    warn "Theme reload failed: $error";
                }
                $dirty = 1;
            }
            my $now = _now();
            if ($dirty || $now >= $deadline) {
                $ctx->update or die "RmlUi update failed\n";
                $ctx->render or die "RmlUi render failed\n";
                $deadline = _now() + RmlUi::next_update_delay();
            }
            my $wait = $deadline - _now();
            $wait = 0.05 if $wait > 0.05; # SDL readiness is only a hint.
            if (defined $reload_at && $reload_at - _now() < $wait) {
                $wait = $reload_at - _now();
            }
            $loop->run_once($more_x || $events >= 256 || $wait <= 0 ? 0 : int($wait * 1000 + 0.999));
        }
        1;
    };
    my $error = $@;
    my @cleanup;
    for my $cb (sub { $watch->cancel if $watch }, sub { $xwatch->cancel if $xwatch },
        sub { $inotify->close if $inotify }, sub { $x11->close if $x11 },
        sub { RmlUi::shutdown() if RmlUi::is_initialized() }) {
        eval { $cb->(); 1 } or push @cleanup, $@;
    }
    die $error unless $ok;
    die join('', @cleanup) if @cleanup;
    return;
}
1;
__END__

=head1 NAME

PXDE::Desktop - A programmable X11 desktop surface

=head1 SYNOPSIS

    use PXDE::Desktop;
    PXDE::Desktop->new(preview => 1, theme_dir => './my-theme')->run;

=head1 DESCRIPTION

PXDE::Desktop draws a desktop with RmlUi. You can change its layout and
appearance by editing RML and RCSS files. Preview mode opens a normal
window. Desktop mode uses the whole X11 root screen and asks the window
manager to keep the surface below normal windows.

=head1 METHODS

=head2 new(%options)

Make a desktop without opening a window. C<preview> defaults to 1.
Set it to 0 only on a display where you want to manage the desktop.
C<width> and C<height> set the initial preview size (960 by 600).
C<theme_dir> names a folder with desktop.rml and desktop.rcss.
Omit it to use the bundled theme. C<watch> defaults to 1 and reloads
these files and local SVG includes when they are saved.

=head2 run

Open the window and run until it closes or receives SIGINT or SIGTERM.
SIGHUP asks the desktop to reload its theme. Run this on the main
thread. The method owns the RmlUi runtime and Linux::Event loop.

=head1 LIMITS

This is an early prototype. It supports one X11 root screen, not
independent monitor surfaces. Desktop manager detection is best effort.
Use a private Xephyr display for desktop mode. RML, RCSS and same-folder SVG includes
are watched. Other external images and malformed style recovery still need work.
SDL needs a short fallback event check. Unchanged content is not
intentionally redrawn on each check. There is no HUD overlay yet.

=head1 LICENSE

MIT. See LICENSE.

=cut
