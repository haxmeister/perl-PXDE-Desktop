use v5.36;
use ExtUtils::MakeMaker;
WriteMakefile(
    NAME => 'PXDE::Desktop',
    VERSION_FROM => 'lib/PXDE/Desktop.pm',
    ABSTRACT => 'Programmable X11 desktop surface for PXDE',
    AUTHOR => 'Joshua S. Day',
    LICENSE => 'mit',
    MIN_PERL_VERSION => '5.036',
    EXE_FILES => ['bin/pxde-desktop'],
    PREREQ_PM => {
        'Linux::Event' => '0.122',
        'RmlUi' => '0.06',
        'PXDE::XCB' => '0.002',
    },
    META_MERGE => { resources => {
        repository => { type => 'git', url => 'https://github.com/haxmeister/perl-PXDE-Desktop.git',
            web => 'https://github.com/haxmeister/perl-PXDE-Desktop' },
        bugtracker => { web => 'https://github.com/haxmeister/perl-PXDE-Desktop/issues' },
    } },
    PM => {
        'lib/PXDE/Desktop.pm' => '$(INST_LIB)/PXDE/Desktop.pm',
        'lib/PXDE/Desktop/Theme.pm' => '$(INST_LIB)/PXDE/Desktop/Theme.pm',
        'lib/PXDE/Desktop/X11.pm' => '$(INST_LIB)/PXDE/Desktop/X11.pm',
        'share/default/desktop.rml' => '$(INST_LIB)/PXDE/Desktop/share/default/desktop.rml',
        'share/default/desktop.rcss' => '$(INST_LIB)/PXDE/Desktop/share/default/desktop.rcss',
        'share/default/radar.svg' => '$(INST_LIB)/PXDE/Desktop/share/default/radar.svg',
    },
);
