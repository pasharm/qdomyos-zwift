// Baum A of the reconstruction lab (docs/nachbau-baum.md): bark and leaf cards in one material, like nature.gdshader,
// but the leaves have a light of their own (light() below): a hard step between light and shadow, warm yellow green
// on the sunlit side, deep dark olive in the shade, darker towards the inside of the crown, and light from behind at
// the rim. The leaf picture is neutral (tiny leaves in a few greens, no light painted in, tools/nachbau_laub_blender.py);
// the normals come from the tiers of the crown (tools/nachbau_krone_blender.py, Kit.hero_tiers), so the crown is lit
// like its tiers and not like single cards. The cards turn to the camera and stay upright (CUSTOM0, see Kit.Builder).
// COLOR.a = 1: leaf card (COLOR.r = shade inside the crown, COLOR.g = how high in its tuft it sits, 0 at the bottom,
// COLOR.b = 0 on the underside of the crown, where no light comes from above).
// COLOR.a = 0: bark in the vertex colour.
// UV2.x: how much the wind moves the vertex. INSTANCE_CUSTOM: rgb = leaf tint, a = wind phase.
// No gloss from the sun (specular_disabled, see nature.gdshader: the Adreno 740 turns it black).
shader_type spatial;
render_mode cull_disabled, world_vertex_coords, specular_disabled;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap, repeat_disable;
uniform float alpha_cut = 0.45;
// the relief of the single leaves: it breaks the step between light and shadow into a leafy edge
uniform float normal_strength = 0.3;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float wind_strength = 1.0;
uniform vec3 eye = vec3(0.0);
uniform float view_ahead = 528.0;
uniform float view_side = 264.0;
uniform vec3 haze : source_color = vec3(0.74, 0.82, 0.88);
// how far the leaves move away from the sun in its shadow pass: further than in nature.gdshader, so the cards of a tier
// do not shade each other and its top stays lit, while the tiers still shade those below them
uniform float leaf_push = 2.0;
// how much darker the crown gets towards its inside: exponent on the shade in COLOR.r (the light mood sets it)
uniform float crown_depth = 1.0;
// how dark the bottom of each tuft gets (1: not at all): it only darkens; the sun's step stays, so the evening sun
// still lights the tufts from the side
uniform float layer_low = 0.65;
// the light of the leaves: colour on the sunlit side and in the shade (times the sun), where the step lies (N·L), how
// soft it is, and how much light comes through at the rim when the sun stands behind the crown
uniform vec3 toon_light : source_color = vec3(1.15, 1.05, 0.3);
uniform vec3 toon_dark : source_color = vec3(0.3, 0.25, 0.14);
// the middle step (mid green) between light and dark olive, and where it begins (N·L); shaded parts that face the sun
// fall half way to dark
uniform vec3 toon_mid : source_color = vec3(0.5, 0.48, 0.22);
uniform float toon_edge_mid = -0.35;
// the top light: cards whose pad does not face down (world normal y above toon_top) and that sit in the upper part of
// their tuft (COLOR.g above toon_top_from) get the light step, whatever side of the crown the sun is on: every tuft is
// light on top, as seen from the camera. The sun's step stays on top of it, so the evening sun still works. toon_top
// above 1 switches it off.
uniform float toon_top = 0.55;
uniform float toon_top_from = 0.55;
// how much the leaves' own shadows take from the light on top of a tuft (0: none, the top of every tuft stays light and
// the shadows fall below it and inside the crown; 1: all)
uniform float toon_top_shadow = 0.33;
// how soft the fall from the light top of a tuft over mid green to its dark bottom is (in the height in the tuft)
uniform float toon_top_soft = 0.3;
uniform float toon_edge = 0.1;
uniform float toon_soft = 0.03;
uniform float toon_back = 0.6;
// how much of the light from the sky reaches the leaves (1: as on everything else): the sky lit the shaded side grey and
// bright; the sun's light stays as it is (light() divides by it again)
uniform float toon_ambient = 0.9;
// how much of the colour of the leaf picture stays (1: all of it): the greens of the picture are strong, and the leaves
// of the still are a greyer olive in the shade and an ochre yellow in the light
uniform float toon_sat = 0.6;
uniform bool face_camera = true;
// how far leaf cards thin out that the camera sees almost from their edge (0: not at all), as in nature.gdshader: fixed
// cards (Weg C) seen like that show as streaks. Only for the camera, not for the shadows.
uniform float edge_fade = 0.0;
// from how much of its face the camera sees (|cos| of the angle) a card begins to thin out, and from where it is whole
uniform float edge_fade_from = 0.08;
uniform float edge_fade_to = 0.45;
// how much the shadows fall on the leaves (1: as on everything else, 0: none). The leaves still cast shadows on the
// ground; with 0 one sees whether the crown darkens itself (the light mood: self_shadow)
uniform float leaf_self_shadow = 1.0;
// from how far (metres) a crown turns into the distance and from where it is there: one calm mass, light on top and
// dark below, without dark patches (docs/entscheidungen-look.md, Toon-Look in der Ferne). The leaves no longer shade
// themselves, and the cards take the normal of the whole crown (Kit.Builder.crown_normal) instead of that of their tuft.
uniform float far_from = 30.0;
uniform float far_to = 40.0;
// the even shade of the leaves in the distance, instead of darker inside the crown and at the bottom of each tuft
uniform float far_shade = 0.8;
// a little variation from tuft to tuft (data/laubfarben.json): the cards whose middle lies in the same cell of
// tuft_cell metres share it; tuft_light is the share of brightness, tuft_hue tilts towards yellow (+) or blue green (-)
uniform float tuft_cell = 2.5;
uniform float tuft_light = 0.0;
uniform float tuft_hue = 0.0;
const float SHADOW_LOD = 5.0;
instance uniform float lod_role = 0.0;
instance uniform float lod_mix = 1.0;

varying vec3 v_col;
varying float v_leaf;
varying vec3 v_n;
varying float v_haze;
varying float v_height;
varying float v_facing_up;
varying float v_dist;

void vertex() {
	vec3 centre = VERTEX;
	if (face_camera && CUSTOM0.z > 0.5) {
		VERTEX += normalize(INV_VIEW_MATRIX[0].xyz) * CUSTOM0.x + normalize(INV_VIEW_MATRIX[1].xyz) * CUSTOM0.y;
	}
	vec3 root = MODEL_MATRIX[3].xyz;
	float w = UV2.x * wind_strength;
	float ph = INSTANCE_CUSTOM.a * 6.2831;
	float sway = 0.5 + 0.5 * sin(TIME * 0.8 + ph + root.x * 0.02);
	VERTEX.xz += wind_dir * (0.05 + 0.14 * sway) * w;
	VERTEX += vec3(sin(TIME * 3.9 + VERTEX.x * 2.1 + VERTEX.y * 1.3),
			sin(TIME * 3.1 + VERTEX.z * 1.9) * 0.6,
			cos(TIME * 4.4 + VERTEX.y * 1.7)) * 0.028 * w * COLOR.a;
	if (PROJECTION_MATRIX[3][3] > 0.5 && COLOR.a > 0.5) {
		VERTEX -= normalize(INV_VIEW_MATRIX[2].xyz) * leaf_push;
	}
	v_haze = max(smoothstep(view_ahead - 70.0, view_ahead - 5.0, eye.z - root.z),
			smoothstep(view_side - 45.0, view_side - 5.0, abs(root.x - eye.x)));
	v_leaf = COLOR.a;
	v_height = COLOR.g;
	v_facing_up = COLOR.b;
	v_dist = length((VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float far = smoothstep(far_from, far_to, v_dist);
	// the darkening towards the inside of the crown and the bottom of each tuft gives way to one even shade in the
	// distance, so the crown is one calm mass there
	v_col = COLOR.a > 0.5 ? INSTANCE_CUSTOM.rgb
			* mix(pow(max(COLOR.r, 0.0), crown_depth) * mix(layer_low, 1.0, smoothstep(0.0, 0.85, COLOR.g)), far_shade, far)
			: COLOR.rgb;
	if (COLOR.a > 0.5) {
		vec3 cell = floor(centre / tuft_cell);
		float h1 = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float h2 = fract(sin(dot(cell, vec3(39.346, 11.135, 83.155))) * 24634.6345);
		float tilt = (h2 * 2.0 - 1.0) * tuft_hue;
		v_col *= (1.0 + (h1 * 2.0 - 1.0) * tuft_light) * vec3(1.0 + tilt, 1.0, 1.0 - tilt);
	}
	v_n = NORMAL;
	if (COLOR.a > 0.5 && CUSTOM0.z > 0.5) {
		// the normal of the whole crown, folded flat into CUSTOM0.w and UV2.y (octahedral), turned with the tree
		vec2 e = vec2(CUSTOM0.w, UV2.y);
		vec3 c = vec3(e, 1.0 - abs(e.x) - abs(e.y));
		float t = max(-c.z, 0.0);
		c.xy += vec2(c.x >= 0.0 ? -t : t, c.y >= 0.0 ? -t : t);
		vec3 crown = normalize((MODEL_MATRIX * vec4(normalize(c), 0.0)).xyz);
		v_n = normalize(mix(NORMAL, crown, far));
	}
}

void fragment() {
	vec3 c = v_col;
	vec3 n = v_n;
	float n_len = length(n);
	n = n_len > 0.0001 ? n / n_len : vec3(0.0, 1.0, 0.0);
	if (v_leaf > 0.5) {
		vec4 t = texture(leaf_tex, UV);
		vec2 relief = texture(leaf_normal, UV).rg * 2.0 - 1.0;
		vec2 sz = vec2(textureSize(leaf_tex, 0));
		vec2 dx = dFdx(UV * sz);
		vec2 dy = dFdy(UV * sz);
		float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
		float a = t.a * (1.0 + lod * 0.25);
		if (PROJECTION_MATRIX[3][3] > 0.5) {
			a = textureLod(leaf_tex, UV, SHADOW_LOD).a * (1.0 + SHADOW_LOD * 0.25);
		} else if (edge_fade > 0.0) {
			// the plane of the card from the change of the position from pixel to pixel, built with care (see
			// nature.gdshader)
			vec3 face = cross(dFdx(VERTEX), dFdy(VERTEX));
			float face_len = length(face);
			float eye_len = length(VERTEX);
			float facing = face_len > 1e-12 && eye_len > 1e-4 ? abs(dot(face / face_len, VERTEX / eye_len)) : 1.0;
			a *= mix(1.0, smoothstep(edge_fade_from, edge_fade_to, facing), edge_fade);
		}
		if (a < alpha_cut) {
			discard;
		}
		c *= mix(vec3(dot(t.rgb, vec3(0.2126, 0.7152, 0.0722))), t.rgb, toon_sat);
		vec3 side = cross(vec3(0.0, 1.0, 0.0), n);
		float side_len = length(side);
		side = side_len > 0.0001 ? side / side_len : vec3(1.0, 0.0, 0.0);
		n = normalize(n + (side * relief.x + cross(n, side) * relief.y) * normal_strength);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	if (v_leaf > 0.5) {
		c *= toon_ambient;
	}
	ALBEDO = c * (1.0 - v_haze);
	EMISSION = haze * v_haze;
	if (lod_role != 0.0) {
		float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if ((lod_role > 0.0) == (dither >= lod_mix)) {
			discard;
		}
	}
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (v_leaf > 0.5) {
		// the hard step: lit where the leaves face the sun and no shadow falls on them, else the dark olive
		float shade_by = mix(1.0, ATTENUATION, leaf_self_shadow * (1.0 - smoothstep(far_from, far_to, v_dist)));
		// a level of light from 0 (dark olive) over 0.5 (mid green) to 1 (light). The sun gives hard steps: mid where
		// the leaves half face it, light where they face it and lie in the sun
		float lit = smoothstep(toon_edge - toon_soft, toon_edge + toon_soft, ndl) * shade_by;
		float half_lit = smoothstep(toon_edge_mid - toon_soft, toon_edge_mid + toon_soft, ndl) * mix(1.0, shade_by, 0.5);
		float level = max(lit, half_lit * 0.5);
		// the light from above: a soft fall over each tuft by the height in it, from light on top over mid green to dark
		// below, where the pad does not face down and not on the underside of the crown; shadows from above take
		// toon_top_shadow of it
		float up = v_n.y / max(length(v_n), 0.0001);
		float top = smoothstep(toon_top_from - toon_top_soft, toon_top_from + toon_top_soft, v_height)
				* smoothstep(toon_top - toon_soft, toon_top + toon_soft, up) * v_facing_up * mix(1.0, shade_by, toon_top_shadow);
		level = max(level, top);
		vec3 col = level < 0.5 ? mix(toon_dark, toon_mid, level * 2.0) : mix(toon_mid, toon_light, level * 2.0 - 1.0);
		// light from behind at the rim: the sun behind the crown, the leaf seen from its edge
		float behind = clamp(dot(LIGHT, -VIEW), 0.0, 1.0);
		float rim = 1.0 - abs(dot(NORMAL, VIEW));
		col += toon_light * toon_back * behind * behind * rim * rim * shade_by;
		DIFFUSE_LIGHT += col * LIGHT_COLOR / PI / toon_ambient;
	} else {
		// bark: the light wraps around a little, as with diffuse_lambert_wrap and a roughness of 0.5 in nature.gdshader
		float d = max(0.0, (ndl + 0.5) / 2.25);
		DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
	}
}
