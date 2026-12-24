# House interior description

Taken from the reference photos in `pictures/`. Coordinates are layout metres (see `scripts/house_layout.gd`): x runs west (0) to east (18), z runs north/back yard (0) to south/street (14.85), and y is up. Level bases are y = 0 (ground), 3 (1st floor) and 6 (2nd floor, under the roof). Each value below gives a hex colour, then the texture key in `scripts/psx_textures.gd`.

## Overall feel
A 70s German family house, lived in and lit warmly. Most walls are white to warm-white plaster. The doors are dark walnut wood in thick dark frames. The floors on the lower two levels are beige limestone in the hallways and wood laminate in the rooms. The 1st-floor bathroom is a dark, fully tiled brown 70s room with ochre/mustard sanitary ware. The attic is bright white, with a slanted ceiling and honey-brown exposed timber.

## Exterior (already modelled)
- **Walls:** white stucco `#E6E3D9` `stucco`. The balcony walls are a coarser roughcast in the same white.
- **Roof and gables:** fish-scale slate shingles, blue-grey `#4D5259` `slate`. The gable ends stick out as boxes, with a dark-wood underside.
- **Soffits and eave undersides:** dark brown tongue-and-groove wood `#3D2414` `soffit`. The ceiling above the 1st-floor balcony is this wood too.
- **Balcony:** terracotta tiles `#B86A45` `tiles`, with a dark brown plank railing `wood` and a black metal top rail `metal`.
- **Window frames:** dark brown or black.

## Ground floor (base 0)
- **Hallway** [3.9, 5.7, 13.2, 9.75] **and Entrance** [0, 9.75, 5.1, 12.0] (photo `lower_hallway`)
  - Walls: warm white `#E9E4DA` `plaster`. Ceiling: white.
  - Floor: beige limestone `#D9CCB5`, 60×30 cm tiles with light grout `stone_floor`.
  - Door frames: dark walnut `#3B2616` `door`.
  - Pieces:
    - A low dark-wood sideboard with two glass doors (`door` body, `glass` panes), about 1.4 m wide × 0.45 m deep × 0.85 m tall, against the hallway side of the z = 9.75 wall, east of the kitchen doorway (doorway x 8.775–10.125).
    - Above the sideboard, a large black-framed whiteboard (about 1.0 × 0.65 m, `frosted` face, `metal` frame), a small lamp, and a white wall switch.
    - A tall white fridge (`radiator`-white box, plain) stands just west of the doorway.
- **Kitchen** [7.15, 9.7, 12.55, 14.8] (photo `Kitchen`; `interior/kitchen.gd` + `props/kitchen.gd`). Locked; the key lies on top of the hallway fridge (`door.gd`, group `kitchen_door`).
  - Floor, skirting and splashback: 10 cm white tiles with grey joints. Walls warm white. No curtain at the window.
  - Units: black ribbed fronts, recessed handles, white worktops. West run from the window: corner cupboard, double sink (trash bags in the cupboard below), dishwasher, oven with glass hob, drawers; wall cupboards with extractor panel, slanted hood. East run: tall cupboard, tall unit with oven, hob, drawer units.
  - Window wall: white radiator, shelf with steel pots, ceiling beam with warm light behind it. The middle floor (4 m) stays free.

## 1st floor (base 3)
- **Hallway** [3.9, 5.7, 13.2, 9.75] (photo `middle_hallway`, looking east toward the Room 6 door on x = 13.2)
  - Walls: white `#EEEDE8` `plaster`. Ceiling: white, slightly textured.
  - Floor: the same beige limestone `stone_floor`.
  - Door leaves: mid-brown oak look; frames dark.
  - Pieces:
    - A built-in two-door oak wardrobe `#80552E` `oak` with a top cupboard, about 1.2 m wide × 0.6 m deep × 2.75 m tall to the ceiling. It sits against the end wall (x = 13.2) in the corner at z = 5.7, north of the Room 6 door (door z 7.05–8.4).
    - A white panel radiator `radiator`, about 1.4 × 0.6 m, on the z = 9.75 side between the two doors there.
    - A black shaggy rug `rug`, about 1.5 × 2.3 m, in the middle.
    - A small round wooden plant stool by the north wall.
    - A black ceiling spot bar with 3 spots (`metal`) near the middle of the ceiling.
- **Bathroom** [0, 9.75, 7.5, 14.85] (photos `middle_bathroom`, `middle_bathroom2`)
  - Walls: every wall fully tiled to the ceiling with 70s mottled amber-brown 15 cm tiles `#7A4A22` speckled with `#A8703A`, dark grout `bath_wall`.
  - Floor: dark chocolate 10 cm tiles `#3A2618` `bath_floor`. Ceiling: white.
  - Sanitary ware: ochre/mustard `#D9A030` `ceramic`.
  - Layout as seen from the door (north wall, x 5.325–6.675) looking south:
    - The window is on the right wall (x = 0, z 11.85–12.75). It has frosted glass `frosted` in a dark frame, with a white radiator under it.
    - Two wall-hung sinks are on the same west wall, north of the window. A wide mirror cabinet `mirror` hangs above them, with a light strip on top.
    - The bathtub runs along the back wall (z = 14.85) with a tiled partition pillar.
    - A corner shower with a glass door (`glass`) is in the south-west corner.
    - The toilet is on the left wall (x = 7.5) near the door.

## 2nd floor: attic (base 6)
- **Living room** [3.9, 5.7, 16.5, 14.85] (photo `living_room`). No furniture yet.
  - Walls: bright white `#F2F1EE` `plaster`.
  - Ceiling: **slanted white plaster** following the roof (already built by `house_builder._build_roof`, 0.12 m under the slate: `ceiling_y(x) = _roof_y(x) - 0.12`).
    - At the east knee wall (x = 16.5) the ceiling is about 3.7 m above the floor.
    - The slope changes at the gambrel break x = 15.9 (4.68 m above the floor).
    - It rises to the ridge at x = 9.0 (7.68 m above the floor).
  - Floor: low-pile grey carpet `#8E8E8A` `carpet`.
  - **Wooden supports:** honey-brown pine `#9A5A2A` `beam`, with sharp-edged rectangular sections.
    - A heavy purlin (about 0.2 m wide × 0.25 m tall) runs north–south along the gambrel break just under the ceiling.
    - A few cross ties of the same section run east–west.
    - A low row of square posts (0.12 m) with a top rail at about 1.1 m stands in front of the knee wall. The space behind it is a low nook.
  - Openings to keep clear:
    - Door to Room 8 on z = 5.7 (x 7.575–8.925).
    - Door to the bathroom on x = 3.9 (z 11.7–12.9).
    - Stair arrival at x = 3.9 (z 5.7–7.725).
    - Railing over the stair void at x = 3.9 (z 7.725–9.75).
    - Chimney block [13.2, 13.35, 16.5, 14.85].
    - South gable window x 9.3–11.1, y 7.0–8.3.

## 1st-floor balcony (base 3) [14.175, 0, 18, 5.7] (photos `Bar_on_top_balcony`, `bar_again`)
- **Walls:** white roughcast (`stucco`). Glass door to Room 5 on x = 14.175 (z 1.65–4.05). Solid wall on z = 5.7. Railings on z = 0 and x = 18.
- **Floor:** terracotta tiles (already built). **Ceiling:** dark-wood soffit (the underside of the slab above, y = 5.8).
- **Pallet bar:** light pine `#C08A4A` `pine`, built from stacked pallets, about 1.05 m tall. It sits in the south-west corner, with space behind it for a bartender along the z = 5.7 wall.
- **Above and around the bar:**
  - A 3-tier wooden wall shelf full of bottles on the x = 14.175 wall, south of the glass door.
  - A mirror or dark TV panel on the z = 5.7 wall.
  - A bristle doormat in front of the glass door.
  - A string of fairy-light bulbs hung across the balcony.

## Modelling conventions (all interior scripts)
- Each area lives in its own file, `scripts/interior/<area>.gd`, as `static func build(h)`. `h` is the House node; use its helpers:
  - `h._box(a: Vector3, b: Vector3, mat: String, collide := true)`: an axis-aligned box between two corners (any order). It is auto-subdivided into 1.2 m pieces.
  - `h._flat(poly: PackedVector2Array, to3: Callable, mat: String, collide := false)`: a flat double-sided panel. `to3` maps 2D to 3D.
  - `h._tri_mesh(tris: PackedVector3Array, mat: String, collide: bool)`: free triangles.
  - `h._roof_y(x)`: the slate height at x. The ceiling under the roof is `_roof_y(x) - 0.12`.
  - `h.tint(kind, Color) -> String`: the material key of `kind` multiplied by a colour. Do not tint `"glass"`.
  - `h.mats[key]`: materials, for your own `MeshInstance3D`s (cylinders, rotated parts), added with `h.add_child(mi)`.
  - Constants from `const L = preload("res://scripts/house_layout.gd")`.
- **Floor finishes** are non-colliding boxes from `base` to `base + 0.01` over the room rectangle (to the wall centrelines). The player still walks on the slab.
- **Never put two faces on the same plane** (z-fighting with the PS1 vertex snapping). Stand trim and cladding 1 cm or more proud, and let pieces **interpenetrate** rather than just touch (touching seams crack). Wall cladding is 1 cm proud of the wall face and skips door and window openings.
- **Furniture and fixtures collide; small decor does not.** Keep every door swing clear. Doors hinge at the opening's lower coordinate and swing up to 95° to **either** side, with a radius equal to the opening width. Keep door openings and stair landings walkable (the player is a capsule of radius 0.3 and height 1.7).
- Keep the PS1 look: low-poly boxes, 6–8-sided cylinders, chunky shapes.
