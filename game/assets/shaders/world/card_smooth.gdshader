// A detailed character standing in the 3D picture: a rendered figure rather than pixel
// art, so it is sampled smoothly through its mipmaps and reads as part of the rendered
// room around it at any distance. Its normal map is the pixel sheet's, four times
// coarser, and is sampled smoothly too, so the light rolls round the body rather than
// stepping across it. Everything else about a card is in `card_body.gdshaderinc`.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear, repeat_disable;

#include "res://assets/shaders/world/card_body.gdshaderinc"
