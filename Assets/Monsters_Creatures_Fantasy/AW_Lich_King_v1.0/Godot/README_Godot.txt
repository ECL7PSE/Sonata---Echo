AW - LICH KING: GODOT 4 FILES (tested in Godot 4.7.2)

HOW TO USE
1. Copy the WHOLE pack folder (AW_Lich_King_v1.0) anywhere inside your Godot project.
   Keep the folder structure: these files point to ../<Palette>/... with relative paths.
2. Project Settings > Rendering > Textures > Default Texture Filter = Nearest (pixel art).
3. Open Godot/Lich_Example.tscn and press F6: it plays all 10 animations, fires the Soul Bolt and opens the
   Summon Circle on the right frames.

FILES
Lich_<Palette>.tres      SpriteFrames, the 10 body animations   (Soul, Frost, Ember, Blood)
Lich_<Palette>_FX.tres   SpriteFrames, SoulBolt (loop), SoulBolt_Impact, SummonCircle
Lich_Shadow.tres         SpriteFrames, shadow: draw it below the body, modulate alpha ~0.35
Lich_Example.tscn / lich_example.gd   example scene

SETUP OF AN AnimatedSprite2D
- Body and shadow: centered = Off, offset = (-96, -164): the node position is then the ground pivot, for every animation.
- Effects: centered = Off, offset = -(effect pivot) from Data/lich.json ("effects").
- Every animation runs at 100 FPS with a per-frame duration = ms / 10, so the variable frame times of
  Data/lich.json are already applied.
- Loop is on for Idle, Float and SoulBolt only. Use the animation_finished signal for the rest.
- Float: move the node at 70 px/s. Projectile frame, hitboxes and the combo window: Data/lich.json and
  Animation_Guide.txt.
