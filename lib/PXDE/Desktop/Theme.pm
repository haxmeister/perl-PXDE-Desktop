package PXDE::Desktop::Theme;
use v5.36;
use File::Basename qw(dirname);
use File::Spec;
use Encode qw(decode FB_CROAK);

sub default_dir ($class) {
    my $base = dirname(__FILE__);
    my $installed = File::Spec->catdir($base, 'share', 'default');
    return File::Spec->rel2abs($installed) if -d $installed;
    return File::Spec->rel2abs(File::Spec->catdir($base, '..', '..', '..', 'share', 'default'));
}

sub new ($class, $dir = undef) {
    if (!defined($dir) && defined(my $root = $ENV{PXDE_THEME_DIR})) {
        die "PXDE_THEME_DIR must be an absolute directory\n"
            unless File::Spec->file_name_is_absolute($root) && -d $root;
        my $override = File::Spec->catdir($root, 'desktop');
        $dir = $override if -e $override || -l $override;
    }
    $dir = File::Spec->rel2abs($dir // $class->default_dir);
    die "Theme directory not found: $dir\n" unless -d $dir;
    return bless { dir => $dir, generation => 0 }, $class;
}

sub dir ($self) { $self->{dir} }

sub _read ($path) {
    die "Not a regular theme file: $path\n" unless -f $path;
    open my $fh, '<:raw', $path or die "Cannot open $path: $!\n";
    my $bytes = '';
    while (1) {
        my $n = read($fh, my $part, 65536);
        die "Cannot read $path: $!\n" unless defined $n;
        last unless $n;
        $bytes .= $part;
        die "Theme file exceeds 1 MiB: $path\n" if length($bytes) > 1048576;
    }
    close $fh or die "Cannot close $path: $!\n";
    return decode('UTF-8', $bytes, FB_CROAK);
}

sub _svg ($dir, $name) {
    die "SVG include must be a local .svg filename\n" unless $name =~ /\A[A-Za-z0-9_-][A-Za-z0-9_.-]*\.svg\z/;
    my $svg = _read(File::Spec->catfile($dir, $name));
    $svg =~ s/\A\s*<\?xml[^?]*\?>\s*//;
    die "Invalid SVG include: $name\n" unless $svg =~ /\A\s*<svg\b[\s\S]*<\/svg>\s*\z/;
    return $svg;
}

sub source ($self) {
    my $rml = _read(File::Spec->catfile($self->dir, 'desktop.rml'));
    my $css = _read(File::Spec->catfile($self->dir, 'desktop.rcss'));
    # A fresh inline sheet avoids reusing a cached external RCSS file.
    # Use a fresh source name in the same directory for relative assets.
    die "RCSS must not contain a closing style tag\n" if $css =~ m{</style}i;
    my $count = () = $rml =~ /<!-- PXDE_STYLE -->/g;
    die "desktop.rml must contain exactly one PXDE_STYLE marker\n" unless $count == 1;
    $rml =~ s/<!-- PXDE_STYLE -->/<style type="text\/rcss">$css<\/style>/;
    $rml =~ s{<!-- PXDE_SVG ([^<>]+) -->}{_svg($self->dir, $1)}ge;
    my $url = File::Spec->catfile($self->dir, '.pxde-document-' . ++$self->{generation} . '.rml');
    return ($rml, $url);
}
1;
