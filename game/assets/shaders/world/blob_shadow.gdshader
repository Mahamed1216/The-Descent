// The patch of floor a body keeps the light off, under its feet: the 3D counterpart of
// [ContactShadow]. Black at part strength and soft at the rim, so it only darkens floor
// some light already reaches. In the dark, and outside what the player sees, it is black
// on black.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

#include "res://assets/shaders/world/vision.gdshaderinc"

// How much of the light the middle of the patch takes away.
uniform float strength = 0.55;
// How much of the radius stays at full strength before the rim fades out.
uniform float core = 0.45;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float distance_out = length(UV * 2.0 - 1.0);
	float fade = 1.0 - smoothstep(core, 1.0, distance_out);
	ALBEDO = vec3(0.0);
	ALPHA = strength * fade * vision_at(world_position.xz);
}
