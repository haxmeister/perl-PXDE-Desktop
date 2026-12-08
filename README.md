# PXDE::Desktop

A programmable X11 desktop surface for PXDE. Perl handles the behavior.
RML describes the layout, and RCSS controls how it looks.

## Build

Requires Linux, Perl 5.36+, RmlUi 0.06, Linux::Event 0.122 and
PXDE::XCB 0.002. Install these first from CPAN or their GitHub releases.

    perl Makefile.PL
    make
    make test

## Try the theme

Run this in your normal XFCE desktop. It opens an ordinary window:

    perl -Mblib bin/pxde-desktop --preview --theme-dir share/default

Edit share/default/desktop.rcss or desktop.rml and save. The preview
attempts to reload after a short delay. Try the test control in the window.
The demo numbers and artwork are not real system readings.

You can copy share/default into another folder and point --theme-dir to
that folder. Without --theme-dir the app uses the bundled files. Put
the marker `<!-- PXDE_STYLE -->` inside the RML head. PXDE reads the
external RCSS file and inserts it at this point. Relative asset paths
are based on the theme folder. Use trusted local files.

Use --no-watch to turn off automatic reloading. SIGHUP requests a
manual reload. --check checks file readability, size and the style
marker without opening a window; it does not validate RmlUi syntax.

## Try a real desktop surface

Start your existing PXDE Xephyr session. In a terminal inside that
session, run the built program (use the absolute path to the checkout):

    cd /path/to/perl-PXDE-Desktop
    perl -Mblib bin/pxde-desktop --desktop --theme-dir share/default

Open and move normal windows, change workspaces, and try Show Desktop.
The desktop should stay underneath normal windows. Ctrl+C stops it.
Do not use --desktop on your regular XFCE display while xfdesktop runs.
We check for existing managed desktop windows, but this is not a full
desktop-manager ownership protocol.

## Tests

Run make test for tests that do not open a window. Install Xvfb, xauth,
xfwm4, xprop and dbus-run-session for the native test:

    sh tools/test-window.sh

The script starts a private X server and window manager. It does not
use your live desktop. The test checks preview and desktop windows,
all-workspace placement, size, and shutdown.

## Status

Early development prototype, not a release. The desktop uses one X11
root screen; individual monitor layouts and HUD overlays are future
work. The fallback SDL event pump does not redraw unless events or
scheduled updates request it. Root size changes trigger resize requests.
Live RML/RCSS reload is experimental: rejected document loads preserve
the previous document, but RmlUi can accept invalid CSS with warnings.
SVG files included with a PXDE_SVG comment are watched and read into the
new document. Ordinary external image references may still be cached. No automatic session startup yet.

MIT license.

## Theme the whole desktop

Set PXDE_THEME_DIR to the absolute path of a theme root. This works with
the shared-theme branches of PXDE::Panel and PXDE::Launcher too. Each
component reads its own folder. Missing component folders use their
bundled defaults. An explicit desktop --theme-dir still selects a single
desktop folder, taking priority over the shared setting.

The coordinated flight-deck example is in themes/flightdeck. Copy it to
a folder outside the source tree if you want to keep your edits across
git updates. Start a nested PXDE session from the host shell with:

    export PXDE_THEME_DIR=/absolute/path/to/themes/flightdeck
    cd /path/to/perl-PXDE-Session
    sh tools/nested-session.sh 100 1600x900

Use the theme-aware versions of the panel and launcher. Start the desktop
from the terminal inside Xephyr with the command above, without
--theme-dir so it reads PXDE_THEME_DIR. All three will use the same theme.
The desktop, panel, launcher and session menu reload RML and RCSS on save.
Use the current shared-theme branches for all three. A hidden launcher
applies pending changes when shown. To use live SVG art, put a comment
such as <!-- PXDE_SVG radar.svg --> in RML and keep radar.svg in the same
component folder. The SVG is inserted into the document on load, so new
contents are not tied to the old external SVG cache. Style the inline SVG
using its parent or an SVG selector. Other image caches are not reset. No install is
needed after editing the theme itself. Theme files can be outside the
nested session's temporary HOME. They are trusted local files, not a sandbox.

Keep the IDs and comment markers in the example files. The panel and
launcher use them to insert current tasks, workspaces and application
lists. You can move or style these elements. The demo is not a real
instrument panel.
