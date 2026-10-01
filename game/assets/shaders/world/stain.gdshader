// A stain on the floor of the 3D picture: blood, grime or slime, laid over the stone.
//
// Each is a shape from the stain atlas, coloured as it is laid. Thicker blood is darker,
// and wet blood shines where a light catches it. Masked like the floor it lies on, so a
// stain the player cannot see is black on black.
//
// Laid many at once through a MultiMesh: each stain's colour is its instance colour, and
// its instance data says which cell of the atlas it is, how wet it is and how strong.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/world/vision.gdshaderinc"

uniform sampler2D stain_map : filter_linear_mipmap, repeat_disable;
// How much of the atlas one cell is, across and down.
uniform float cell = 0.25;

varying vec3 world_position;
varying vec4 stain;
varying vec4 colour;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	stain = INSTANCE_CUSTOM;
	colour = COLOR;
}

void fragment() {
	vec4 shape = texture(stain_map, stain.xy + UV * cell);
	float thick = shape.r;
	float seen = vision_at(world_position.xz);
	ALBEDO = colour.rgb * mix(1.0, 0.5, thick) * seen;
	ALPHA = shape.a * stain.w * colour.a;
	float wet = stain.z * thick;
	ROUGHNESS = mix(0.85, 0.15, wet);
	SPECULAR = mix(0.2, 0.65, wet) * seen;
}
