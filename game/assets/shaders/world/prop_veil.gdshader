// What hangs in the air of a floor and can be seen through: a cloud of the warrens' foul air.
// Furniture's shader in every other way, so it is lit by the fires alone and blacked out
// wherever the player cannot see, but drawn see-through by `opacity`.
//
// Furniture in the 3D picture of a floor: crates, urns, coffins, statues, braziers.
//
// Lit with the light wrapped round each surface, as the painted cards were. The lights of a
// floor burn at about a man's height, so the lid of a coffin or the head of a statue only
// ever catches them at a grazing angle, and the face of a statue between the camera and the
// player's torch looks straight away from it. With no light at all but the fires, which the
// darkness rule insists on, a model lit as the walls are reads as a black hole in a lit
// room. Wrapped, a face turned partly away from a fire still takes some of it, so a shape
// reads, and a face turned fully away is still dark.
//
// It is only ever light from the fires: each light's own falloff, range and shadows decide
// how much arrives, so nothing beyond a fire's reach or behind a wall is lit, and the mask
// still blacks out whatever the player cannot see. Everything else about a surface is in
// `surface_body.gdshaderinc`.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

#define SEE_THROUGH
#include "res://assets/shaders/world/surface_body.gdshaderinc"

// How far round a surface light wraps: nought is plain Lambert, one is half Lambert, where a
// face side on to a fire takes half its light and only a face turned fully away takes none.
uniform float light_wrap = 0.85;

void light() {
	float facing = dot(NORMAL, LIGHT);
	float wrapped = max(0.0, (facing + light_wrap) / (1.0 + light_wrap));
	DIFFUSE_LIGHT += wrapped * ATTENUATION * LIGHT_COLOR / PI;
	// A soft highlight where a face looks towards both the fire and the eye: iron and wax
	// shine, stone and clay barely. A highlight is not darkened by the surface's colour, so
	// it is kept faint, or black soot a hand under a fire glares white. Nothing the player
	// cannot see shines, because the surface's specular is nought there.
	vec3 halfway = normalize(VIEW + LIGHT);
	float shine = pow(max(dot(NORMAL, halfway), 0.0), mix(6.0, 48.0, 1.0 - ROUGHNESS));
	float strength = shine * clamp(facing, 0.0, 1.0) * SPECULAR_AMOUNT * 0.12;
	SPECULAR_LIGHT += strength * ATTENUATION * LIGHT_COLOR / PI;
}
