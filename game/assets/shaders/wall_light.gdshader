// Light on the tops of walls: dimmer and colder than on anything else.
//
// In the references a torch warms the floor and the faces of the walls around it,
// while the stone on top of those walls stays dark blue grey. That contrast is
// most of what outlines a lit room against the dark. Measured on the torchlit
// hall: a lit wall face averages (72, 51, 37), the cap stones above it (24, 26, 35).
// A light shines across a wall's top rather than onto it, so the top takes only
// part of the light's brightness and less of its colour.
//
// It still takes the light by which way each stone faces, as everything with a
// normal map does: the bevel of a cap stone that faces the fire catches it and the
// far one does not. The light's texture is made for exactly that, so a level stone
// here comes out as it did before the tiles had normal maps; see LightFalloff.
//
// This changes how much light a wall top shows and in what hue, nothing more.
// Where light reaches, and so what darkness conceals, is decided by the light and
// its occluders before this runs.
shader_type canvas_item;

// How much of a light's own colour reaches the stone. At zero a torch lights it
// in plain grey; at one it behaves like any other surface.
uniform float warmth : hint_range(0.0, 1.0) = 0.25;

// How much of a light's brightness reaches the stone.
uniform float response : hint_range(0.0, 1.0) = 0.6;

void light() {
	vec3 colour = LIGHT_COLOR.rgb;
	float grey = dot(colour, vec3(0.299, 0.587, 0.114));
	colour = mix(vec3(grey), colour, warmth);
	float facing = max(dot(NORMAL, LIGHT_DIRECTION), 0.0);
	LIGHT = vec4(COLOR.rgb * colour * LIGHT_ENERGY * response * facing, LIGHT_COLOR.a);
}
