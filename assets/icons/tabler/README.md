# Tabler Icons

Source: https://github.com/tabler/tabler-icons
Revision: ed177a085b652fe04ec4f37ced867c94621e7840
License: MIT, see LICENSE in this directory.

Selected outline SVGs are vendored; no runtime network or package dependency.
Adaptations: stroke currentColor replaced with white for Godot tinting; image
dimensions raised from 24 to 96 pixels, preserving the 24 x 24 viewBox.
Godot imports each SVG as a texture, reused in both light and dark controls.

trash-body.svg and trash-lid.svg split the paths of the original trash.svg
so the remove target can lift the lid on hover. They retain the source geometry.
