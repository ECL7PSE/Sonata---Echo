AW - LICH KING
by artistworld

Floating lich boss for side-view 2D games: 10 animations, 124 frames, variable frame timing,
+ 3 separate spell effects (Soul Bolt projectile, its impact, a summoning circle).
Palettes: Soul, Frost, Ember, Blood. Separate shadow. Godot 4 SpriteFrames included.

------------------------------------------------------------
SIZE
------------------------------------------------------------
Character: ~115 px tall, floating. Cell height 168 px, common pivot (96, 164) in every body animation.
Recommended tiles: 16 or 32 px. Looks right in games rendered at 384x216, 480x270 or 640x360
(scale up by whole numbers).
Suggested collision: about 50x90 px above the pivot (exact per-frame boxes in Data/lich.json).

------------------------------------------------------------
FOLDERS
------------------------------------------------------------
<Palette>/Strips/      one horizontal strip per animation (equal cells, 1 row)
<Palette>/Frames/      the same as single PNG frames
<Palette>/Sheet.png    all animations, one row each (row layout in Data/lich.json)
FX/<Palette>/          Soul Bolt, Soul Bolt Impact and Summon Circle (strips + frames)
Shadow/Strips/         shadow strips (same for every palette)
Previews/              one GIF per animation (3x, real timing) + all palettes
Data/lich.json         frame times, pivot, loops, hurtbox / hitbox, projectile spawn point
Animation_Guide.txt    frame-by-frame notes (projectile frame, combo window, float speed)
Godot/                 ready-made SpriteFrames (.tres) + example scene (tested in Godot 4.7.2)
Palettes.png           the 4 palettes

------------------------------------------------------------
HOW TO IMPORT
------------------------------------------------------------
1. Nearest-neighbour / point filtering, no compression, no mipmaps.
   Godot 4: Project Settings > Rendering > Textures > Default Texture Filter = Nearest.
2. Slice each strip by its cell size (in the file name: _<W>x<H>_<N>f).
3. Use the per-frame ms in Animation_Guide.txt / lich.json (or about 10 fps if your engine needs a fixed rate).
4. Place the node at the pivot (96, 164 inside the cell). All body animations line up.

All sprites: PNG, transparent background, no semi-transparent pixels.
Version 1.0. More: https://artistworld.itch.io
License: see LICENSE.txt
