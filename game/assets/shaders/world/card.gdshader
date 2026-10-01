// Painted pixel art standing in the 3D picture, sampled pixel by pixel so a pixel stays a
// pixel however close the camera is. Everything else about a card is in
// `card_body.gdshaderinc`.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;

uniform sampler2D albedo_map : source_color, filter_nearest, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_nearest, repeat_disable;

#include "res://assets/shaders/world/card_body.gdshaderinc"
