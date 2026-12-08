# Flight deck

Set PXDE_THEME_DIR to this absolute directory before starting PXDE.
The component folders are independent. Edit their RML to change layout
or RCSS to change appearance. RML and RCSS reload automatically in all four components. The radar SVG
is also included inline, so saving radar.svg requests a reload.
Use <!-- PXDE_SVG filename.svg --> for editable SVG files in any component.
Keep the SVG file in the same component folder. Ordinary external image
references may still be cached.

Keep the required IDs and comment markers in the RML. The example uses
the same colors across the four components. This is a visual demo only.
