// Stone, wood and iron in the 3D picture of a floor: walls, ground, pits, doors and stairs.
// Everything about a surface is in `surface_body.gdshaderinc`.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/world/surface_body.gdshaderinc"
