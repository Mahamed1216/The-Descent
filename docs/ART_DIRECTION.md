# Art Direction

## Style

The world is drawn in real time 3D, seen from above and to the south through a fixed perspective camera, in the manner of the owner's reference: stone with depth, walls that stand up, and light that throws shadows. The interface stays detailed dark fantasy pixel art. See [decision 0020](decisions/0020-the-floor-is-drawn-in-3d.md). Characters should be readable through silhouette, class color accents, held equipment, and animation. The environment should feel old, wet, dangerous, and physically constructed from stone, wood, iron, bone, cloth, wax, ash, blood, roots, webs, and monster remains.

## Lighting

Black space is part of the composition. Do not fill the dungeon with global ambient visibility.

Torches use warm orange light with a tight readable center and irregular falloff. Magical light should have distinct colors and gameplay meanings. Unlit rooms must conceal enemies, items, traps, doors beyond range, and architectural detail. Light must stop at solid walls and closed doors.

The player may retain a subtle immediate silhouette so controls remain usable, but this must not reveal the surrounding room.

## Scale and surfaces

A metre is one 32 pixel tile of the game's plane. Walls stand three metres and pits drop four. Surfaces are physically based: every material has colour, relief and roughness, and relief carries the look, because raking torchlight across worn stone is where the depth comes from. Keep stone cold and dark so light supplies the warmth. Bloom belongs to fire and magic, not to stone.

The interface keeps one internal pixel resolution, 960 by 540, with nearest neighbor filtering and integer scaling. Avoid smooth vector UI beside the pixel interface.

Stone that stands between the camera and floor the player can see is dissolved rather than allowed to hide it. A room's back wall stays whole.

## Character sets

Create clear silhouettes for Knight, Assassin, Ranger, Thief, Berserker, Cleric, and Mystic. Each needs idle, walk, attack, hit, block or class action, downed, and death animations in the directions required by gameplay.

In the world, characters and monsters are drawn as rendered figures, not pixel art: full colour, soft edged and drawn smoothly, so they belong to the rendered room they stand in. Each is drawn from a detailed sheet cut from the same rendered pictures as its pixel sheet, which stays the measure of its hands, poses and lighting. See [decision 0022](decisions/0022-characters-are-drawn-from-detailed-sheets.md).

## Weapons and equipment

Weapons must remain recognizable at gameplay scale. Use shape, length, head profile, glow, trail color, and carrying stance. Rare items gain restrained distinctive effects rather than excessive particles.

## Rooms

Rooms should communicate gameplay purpose through shape: choke point, arena, ambush, shrine, treasure room, trap room, vertical crossing, flooded route, secret passage, extraction chamber, and boss space.

Furniture in the world is solid: modelled in code from the same stone, wood, iron, clay and wax the floor is painted in, at the size of the real thing, lit by the fires and never casting a shadow, since a prop blocks no light in the game. See [decision 0023](decisions/0023-furniture-is-modelled-in-code.md). So is what lies on the floor: remains, clutter, loot, gold, keys, trap plates and the extraction gate; a trap reads by its shape, teeth up while armed. See [decision 0025](decisions/0025-what-lies-on-the-floor-is-modelled.md).

## Monsters

Enemies need readable silhouettes and anticipation frames. Darkness may hide identity until the creature crosses into light, but players should be able to learn sound cues, eye reflections, movement patterns, and environmental signs.

The cast in the world are rigged, animated 3D models generated from their approved concept views, at their real height among the furniture, holding their gear in their hands. An attack is played so its blow lands when the game's can, which keeps the anticipation readable on the model. See [decision 0024](decisions/0024-the-cast-are-rigged-models.md).

## Reference images

The separate art package contains the approved direction for characters, weapons, armor sets, monsters, rooms, first person mood exploration, and top down pixel art. Use it for mood and system intent, then create original production assets with consistent scale and animation requirements. For the look of the world, the owner's 3D reference (an isometric dungeon of lit stone, blue and lava red) takes precedence over the pixel art references.

