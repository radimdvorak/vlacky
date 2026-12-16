# UI icons

```text
assets/icons/
  custom/       vlastní SVG používané ve hře
    train.svg   parní lokomotiva
    wagon.svg   osobní vagon
  tabler/       převzatá sada, vlastní README a licence MIT
```

The shared catalogue and rendering: `scripts/ui/icons.gd`. The game's small pictures of figures, landscape, stations and houses remain drawn by their own scripts.

## Adding another icon

1. Put your own vector into `custom/`; put a newly adopted set into a separate folder with its licence and origin. The file name is in English, in lowercase, with hyphens.
2. The SVG must have a transparent background, a valid `viewBox`, and the specific white colour `#ffffff` for strokes and any fills. When drawn, it is tinted according to the look of the UI. Do not use embedded bitmaps, external references, fonts, CSS or scripts.
3. Set the default width and height according to the aspect ratio, roughly 96–192 px. Godot rasterises the SVG on import; this size is enough for the control icons used here. For a significantly larger use, raise the import size instead of adding PNGs.
4. Add one `preload` under a stable semantic key to `TEXTURES` in `scripts/ui/icons.gd`. Buttons refer to the key, not directly to the file. The drawing rectangle must keep the aspect ratio of the SVG.
5. Open the project in Godot, add the resulting `.svg.import` file to Git, and verify the real render in the light and dark look and in a narrow window.

Do not add working drafts to the repository unless they are your own; the Tabler licence (MIT) applies only to the files in `tabler/`.

## Origin of the train and wagon icons

`custom/train.svg` and `custom/wagon.svg` were redrawn by hand into editable paths, arcs, rectangles and circles, based on two images created with the generative tool of OpenAI (November 2026; the C2PA metadata documents this). The original PNG drafts do not belong in the repository, and the game does not use them. The SVGs are part of the project under the MIT licence; the other icons come from Tabler (MIT).
