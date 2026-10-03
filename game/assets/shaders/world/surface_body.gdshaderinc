// Stone, wood, iron, clay and wax in the 3D picture of a floor: walls, ground, pits, doors,
// stairs and furniture, lit by the scene's lights and blacked out wherever the player
// cannot see.
//
// Shared by `surface.gdshader`, for the stone and doors, and `prop.gdshader`, for the
// furniture standing on it, which differ only in how light falls across them.
//
// A surface the player cannot see is drawn with no colour and no shine at all, so no
// light can put anything on it: black, exactly as the shadow overlay paints it in 2D.

#include "res://assets/shaders/world/vision.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_map : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
// How many metres one repeat of the textures covers.
uniform float metres_per_repeat = 4.0;
uniform float normal_depth = 1.0;
uniform float specular_level = 0.4;
uniform float roughness_scale = 1.0;
// How far in front of an upright face its sight is judged, in metres.
uniform float sight_reach = 0.25;
// Light a surface gives off itself, for a glowing veil or embers: multiplied by what
// the player sees like everything else.
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float glow_energy = 0.0;
// Whether this surface is cut away where it hides floor the player can see: walls and
// doors are, the ground and furniture never are.
uniform bool cut_away = true;
#ifdef SEE_THROUGH
// How much of what is behind it is hidden, for a surface drawn see-through.
uniform float opacity = 1.0;
#endif

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	// Stone hiding floor the player can see is cut away, leaving a ghost of itself so the
	// wall is still read as there.
	float cut = cut_away ? cut_for_sight(world_position, CAMERA_POSITION_WORLD) : 0.0;
	if (cut > 0.0 && cut * 0.85 > dither_at(FRAGCOORD.xy)) {
		discard;
	}

	vec2 uv = UV / metres_per_repeat;
	float seen = vision_of_surface(world_position, world_normal, sight_reach);
	ALBEDO = texture(albedo_map, uv).rgb * tint.rgb * seen;
	SPECULAR = specular_level * seen;
	ROUGHNESS = clamp(texture(roughness_map, uv).r * roughness_scale, 0.0, 1.0);
	NORMAL_MAP = texture(normal_map, uv).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	EMISSION = glow.rgb * glow_energy * seen;
#ifdef SEE_THROUGH
	ALPHA = opacity;
#endif
}
