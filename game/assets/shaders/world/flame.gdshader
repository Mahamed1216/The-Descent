// Fire in the 3D picture: the flame in a brazier, on a sconce, at the head of a torch.
//
// The painted flames were drawn to be lit orange by the light standing in them. Burning
// by their own light they came out as pale eggs, so fire here is drawn rather than
// painted: a teardrop that rises and wavers, white at the root and orange to red at its
// tips, added onto whatever is behind it so it blooms.
//
// It is masked like the card it stands in for, and tested as standing upright at its
// owner's feet, so a flame on a sconce is not swallowed by the wall behind it.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

#include "res://assets/shaders/world/vision.gdshaderinc"

uniform float energy = 2.6;
uniform vec3 root_colour : source_color = vec3(1.0, 0.86, 0.55);
uniform vec3 body_colour : source_color = vec3(1.0, 0.48, 0.12);
uniform vec3 tip_colour : source_color = vec3(0.7, 0.14, 0.03);

instance uniform vec4 anchor = vec4(0.0);
instance uniform vec4 flags = vec4(0.0, 1.0, 1.0, 1.0);
// A phase of its own, so a room of braziers does not dance in step.
instance uniform float phase = 0.0;

varying vec3 world_position;

float hash(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 part = fract(point);
	vec2 blend = part * part * (3.0 - 2.0 * part);
	return mix(
		mix(hash(cell), hash(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), blend.x),
		blend.y
	);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float rise = 1.0 - UV.y;
	float across = (UV.x - 0.5) * 2.0;
	float time = TIME * 1.7 + phase;
	float slow = noise(vec2(UV.x * 3.0, UV.y * 2.2 + time * 1.4));
	float quick = noise(vec2(UV.x * 7.0 + 11.0, UV.y * 5.0 + time * 2.9));
	// The flame bends more the higher it rises, and licks at its edges.
	across += (slow - 0.5) * 0.55 * rise + (quick - 0.5) * 0.18;
	float width = mix(0.96, 0.06, pow(rise, 0.62)) * (0.85 + 0.3 * quick);
	float body = 1.0 - smoothstep(width * 0.45, width, abs(across));
	body *= smoothstep(0.0, 0.1, rise);
	body *= 1.0 - smoothstep(0.55 + slow * 0.35, 1.0, rise);
	float root = body * (1.0 - smoothstep(0.05, 0.5, rise)) * (1.0 - smoothstep(0.0, width * 0.6, abs(across)));
	vec3 colour = mix(tip_colour, body_colour, smoothstep(0.0, 0.6, body));
	colour = mix(colour, root_colour, root);

	float seen = 1.0;
	if (flags.y > 1.5) {
		seen = vision_at(world_position.xz);
	} else if (flags.y > 0.5) {
		seen = vision_at(anchor.xz);
	}
	ALBEDO = colour * energy * (0.6 + 0.4 * body);
	ALPHA = body * seen;

	if (flags.z > 0.5) {
		vec3 eye = CAMERA_POSITION_WORLD;
		vec3 ray = world_position - eye;
		float plane = anchor.z + anchor.w;
		float along = abs(ray.z) > 0.0001 ? (plane - eye.z) / ray.z : 1.0;
		vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(eye + ray * along, 1.0);
		DEPTH = clip.z / clip.w;
	} else {
		DEPTH = FRAGCOORD.z;
	}
}
