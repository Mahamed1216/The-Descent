// A character in the 3D picture of a floor: the delver and the dead that walk, as rigged and
// animated models with their own painted colour, relief and roughness.
//
// Lit as the furniture is, with the light wrapped round each face (see `prop.gdshader`): the
// fires burn at about a man's height, and a body turned from the only torch in the room
// would otherwise be a black cut-out against the floor it lights. It is only ever light from
// the fires, kept to their reach and stopped by walls.
//
// Darkness is kept as the painted cards kept it. A creature hides itself whole when the
// player cannot see it (see [Concealable]), so its model is drawn or not with it and needs
// no mask. Anything that does not hide itself is masked at the spot it stands on, so it is
// black wherever the floor under it is.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

#include "res://assets/shaders/world/vision.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
// glTF's metallic and roughness in one texture: roughness in green, metal in blue.
uniform sampler2D metal_rough_map : hint_default_white, filter_linear_mipmap;
uniform bool has_normal_map = false;
uniform bool has_metal_rough_map = false;
uniform vec4 albedo_colour : source_color = vec4(1.0);
uniform float roughness_value = 0.85;
uniform float metallic_value = 0.0;
// Metal shows what it reflects, and with no sky and no ambient a dungeon gives it nothing:
// armour at full metal is black. It is kept mostly diffuse, as the painted sheets drew it.
uniform float metal_kept = 0.35;
uniform float specular_level = 0.4;
// How far round a body light wraps; see `prop.gdshader`.
uniform float light_wrap = 0.7;

// Where the character stands, in metres, and in w how its darkness is kept: 0 drawn whole
// while it is drawn at all, 1 masked at the spot it stands on.
instance uniform vec4 anchor = vec4(0.0);
// The colour the 2D world tints the character, as a hit flashes it.
instance uniform vec4 tint : source_color = vec4(1.0);

// A look (decision 0072): which of the body is leather, metal and skin, from a mask made of its own
// texture, in red, green and blue, cloth being what is left; and the colour each is worn in, with
// its alpha how much, nought for the body's own. Each part keeps the light and shade painted on it and takes only its
// hue and depth from its colour.
uniform sampler2D look_mask_map : hint_default_black, filter_linear_mipmap;
uniform bool has_look_mask = false;
instance uniform vec4 look_cloth : source_color = vec4(0.0);
instance uniform vec4 look_leather : source_color = vec4(0.0);
instance uniform vec4 look_metal : source_color = vec4(0.0);
instance uniform vec4 look_skin : source_color = vec4(0.0);

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

// The painted brightness a worn colour is shown at its own: lighter paint shows it lighter, darker
// paint darker, so the folds and wear painted on a part stay while its colour and depth change.
const float LIGHT_REFERENCE = 0.36;

// [painted] worn in [worn]: the worn colour, lit as the painted one is.
vec3 recolour(vec3 painted, vec4 worn, float weight) {
	float light = dot(painted, LUMA);
	vec3 dyed = clamp(worn.rgb * (light / LIGHT_REFERENCE), 0.0, 1.0);
	return mix(painted, dyed, clamp(weight * worn.a, 0.0, 1.0));
}

void fragment() {
	vec4 colour = texture(albedo_map, UV) * albedo_colour;
	if (has_look_mask) {
		vec3 parts = texture(look_mask_map, UV).rgb;
		float cloth = clamp(1.0 - parts.r - parts.g - parts.b, 0.0, 1.0);
		colour.rgb = recolour(colour.rgb, look_cloth, cloth);
		colour.rgb = recolour(colour.rgb, look_leather, parts.r);
		colour.rgb = recolour(colour.rgb, look_metal, parts.g);
		colour.rgb = recolour(colour.rgb, look_skin, parts.b);
	}
	colour *= tint;
	float seen = 1.0;
	if (anchor.w > 0.5) {
		seen = vision_at(anchor.xz);
	}
	ALBEDO = colour.rgb * seen;
	if (has_metal_rough_map) {
		vec3 packed = texture(metal_rough_map, UV).rgb;
		ROUGHNESS = packed.g;
		METALLIC = packed.b * metal_kept;
	} else {
		ROUGHNESS = roughness_value;
		METALLIC = metallic_value * metal_kept;
	}
	SPECULAR = specular_level * seen;
	if (has_normal_map) {
		NORMAL_MAP = texture(normal_map, UV).rgb;
	}
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float wrapped = max(0.0, (facing + light_wrap) / (1.0 + light_wrap));
	DIFFUSE_LIGHT += wrapped * ATTENUATION * LIGHT_COLOR / PI;
	vec3 halfway = normalize(VIEW + LIGHT);
	float shine = pow(max(dot(NORMAL, halfway), 0.0), mix(6.0, 64.0, 1.0 - ROUGHNESS));
	float strength = shine * clamp(facing, 0.0, 1.0) * SPECULAR_AMOUNT * 0.15;
	SPECULAR_LIGHT += strength * ATTENUATION * LIGHT_COLOR / PI;
}
