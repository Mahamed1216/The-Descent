// Painted art standing in the 3D picture: a creature, a brazier, the torch in a hand, a
// crate. Each card is a piece of an atlas held up to the camera and lit by the scene's
// lights through the art's own normal map.
//
// Shared by `card.gdshader`, which samples pixel art pixel by pixel, and
// `card_smooth.gdshader`, which samples the detailed character sheets smoothly through
// their mipmaps. Each declares `albedo_map` and `normal_map` with its own filter before
// including this, and nothing else differs.
//
// A card leans back with the camera, so the art is seen exactly as it was painted, but
// it is tested against the scene as if it stood upright where its owner meets the
// floor. Leaning, the head of a delver two steps from a wall would sink into the stone
// behind them.
//
// Whether the player is allowed to see a card is decided in one of three ways, set per
// card: not at all here, for anything that hides itself through [Concealable]; by the
// mask at the point it stands on, for dressing that never hides itself; or fragment by
// fragment, for anything lying flat on the floor.

#include "res://assets/shaders/world/vision.gdshaderinc"

uniform float alpha_cut = 0.5;
uniform float specular_level = 0.25;
uniform float roughness_level = 0.8;
// How brightly anything that burns by its own light burns, and the colour fire burns in:
// the painted flame's own light and dark, pushed towards orange so it blooms as fire
// rather than burning out to a pale egg.
uniform float glow_energy = 2.4;
uniform vec3 fire_colour : source_color = vec3(1.0, 0.5, 0.16);

// The part of the atlas this card shows: its corner and size, as fractions of the atlas.
instance uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
instance uniform vec4 tint : source_color = vec4(1.0);
// Where the card's owner meets the floor, in world metres, and in w how far towards the
// camera this card is drawn, so one owner's layers stack in the order they are painted.
instance uniform vec4 anchor = vec4(0.0);
// x: 1 draws the art mirrored.
// y: 0 is never masked, 1 is masked at the anchor, 2 is masked fragment by fragment.
// z: 1 is tested as standing upright at the anchor.
// w: 1 burns by its own light, like a flame, and no lamp changes it.
instance uniform vec4 flags = vec4(0.0, 1.0, 1.0, 0.0);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 local = UV;
	bool mirrored = flags.x > 0.5;
	if (mirrored) {
		local.x = 1.0 - local.x;
	}
	vec2 uv = region.xy + local * region.zw;
	vec4 colour = texture(albedo_map, uv) * tint;
	vec3 normal = texture(normal_map, uv).rgb;
	if (mirrored) {
		// A mirrored picture faces the other way across, so its normals do too.
		normal.r = 1.0 - normal.r;
	}

	float seen = 1.0;
	if (flags.y > 1.5) {
		seen = vision_at(world_position.xz);
	} else if (flags.y > 0.5) {
		seen = vision_at(anchor.xz);
	}

	ALPHA = colour.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	if (flags.w > 0.5) {
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		// The flame's brightest pixels burn nearly white at the core, the rest in orange.
		float heat = dot(colour.rgb, vec3(0.3, 0.5, 0.2));
		vec3 fire = mix(fire_colour, vec3(1.0, 0.85, 0.6), heat * heat);
		EMISSION = fire * heat * glow_energy * seen;
	} else {
		ALBEDO = colour.rgb * seen;
		SPECULAR = specular_level * seen;
		ROUGHNESS = roughness_level;
		NORMAL_MAP = normal;
	}

	// Depth is written on every path: a shader that writes it anywhere must write it
	// everywhere, or the graphics API leaves it undefined.
	if (flags.z > 0.5) {
		// Where the ray from the eye through this fragment meets the upright plane at the
		// anchor, a little towards the camera for each layer above the first.
		vec3 eye = CAMERA_POSITION_WORLD;
		vec3 ray = world_position - eye;
		float plane = anchor.z + anchor.w;
		float along = abs(ray.z) > 0.0001 ? (plane - eye.z) / ray.z : 1.0;
		vec3 upright = eye + ray * along;
		vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(upright, 1.0);
		DEPTH = clip.z / clip.w;
	} else {
		DEPTH = FRAGCOORD.z;
	}
}
