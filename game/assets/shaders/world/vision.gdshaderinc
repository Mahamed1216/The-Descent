// What the player can see, as a mask laid over the floor. Written by VisionMask from the
// same sight polygon that hides creatures and fills the map, so a 3D surface is drawn
// only where the game already admits the player sees.
//
// Black is the safe answer. Off the mask, before the first sweep, or with the mask
// switched on and nothing in it, every surface is black: nothing here ever falls back
// to showing the level.

// White where the player sees, black everywhere else.
global uniform sampler2D vision_mask;
// Where the mask lies on the floor, in metres: x and z of its corner, then its size.
global uniform vec4 vision_mask_rect;
// 1.0 while a floor is being drawn through the mask. 0.0 draws everything, for a scene
// that has no darkness at all.
global uniform float vision_mask_on;

// How much of the ground at xz, in metres, the player sees.
float vision_at(vec2 xz) {
	if (vision_mask_on < 0.5) {
		return 1.0;
	}
	vec2 uv = (xz - vision_mask_rect.xy) / max(vision_mask_rect.zw, vec2(0.001));
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	return texture(vision_mask, uv).r;
}

// Where the camera the player looks through is, so stone cut away for that camera is not
// cut away for a light's shadow camera too.
global uniform vec3 view_camera_position;
// 1.0 while stone hiding what the player can see is cut away.
global uniform float cutaway_on;

// A 4 by 4 ordered dither threshold for the pixel at fragment, from 0 to 1.
float dither_at(vec2 fragment) {
	int x = int(mod(fragment.x, 4.0));
	int y = int(mod(fragment.y, 4.0));
	int index = x + y * 4;
	float pattern[16] = float[](
		0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0
	);
	return (pattern[index] + 0.5) / 16.0;
}

// How much open floor the player actually sees at xz: the sight polygon, which stops at
// the faces of walls, rather than the display polygon, which reaches into them.
float sight_at(vec2 xz) {
	if (vision_mask_on < 0.5) {
		return 0.0;
	}
	vec2 uv = (xz - vision_mask_rect.xy) / max(vision_mask_rect.zw, vec2(0.001));
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	return texture(vision_mask, uv).g;
}

// How much of a surface at world_position is cut away for hiding floor the player can see
// from a camera at eye: the floor the eye's ray through it would reach were it not there.
// A room's back wall hides only the next room, which the player does not see, and stays
// whole; its front wall hides the room itself, and opens. Never in a shadow pass, whose
// camera is a light: stone cut away for the eye still stops light.
float cut_for_sight(vec3 world_position, vec3 eye) {
	if (cutaway_on < 0.5 || distance(eye, view_camera_position) > 0.01) {
		return 0.0;
	}
	vec3 ray = world_position - eye;
	if (world_position.y < 0.05 || ray.y > -0.0001) {
		return 0.0;
	}
	vec3 hidden = eye + ray * (-eye.y / ray.y);
	return smoothstep(0.35, 0.8, sight_at(hidden.xz));
}

// Whether a surface at world_position facing world_normal is seen. A level surface is
// seen where its own ground is. An upright face is seen from the ground in front of it,
// reach metres out: a wall is looked at from the room it faces, never from behind.
float vision_of_surface(vec3 world_position, vec3 world_normal, float reach) {
	vec2 at = world_position.xz;
	vec2 facing = world_normal.xz;
	if (abs(world_normal.y) < 0.7 && dot(facing, facing) > 0.0001) {
		at += normalize(facing) * reach;
	}
	return vision_at(at);
}
