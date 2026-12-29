shader_type canvas_item;

uniform sampler2D parts_mask : filter_nearest, repeat_disable;
uniform int part_mode = 0; // 0 = Body, 1 = Head, 2 = Eyes, 3 = NoseMouth
uniform int anim_extra_line_px : hint_range(0, 5) = 4;   // Доп. 2px лайна на шее ТОЛЬКО во время анимации
uniform float anim_line_active : hint_range(0.0, 1.0) = 0.0;

uniform bool use_recolor = true;
uniform vec4 cheeks_color : source_color = vec4(0.871, 0.839, 0.675, 1.0);      // 0. Щёки / блики / белки глаз
uniform vec4 skin_color : source_color = vec4(0.518, 0.541, 0.420, 1.0);        // 1. Основная кожа
uniform vec4 hair_color : source_color = vec4(0.239, 0.314, 0.263, 1.0);        // 2. Волосы / контур / тени
uniform vec4 cloth_light_color : source_color = vec4(0.537, 0.173, 0.153, 1.0); // 3. Светлый тон одежды
uniform vec4 cloth_dark_color : source_color = vec4(0.333, 0.106, 0.094, 1.0);  // 4. Тёмный тон одежды

uniform float walk_monotone_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec4 walk_monotone_color : source_color = vec4(0.11, 0.09, 0.09, 1.0);

uniform bool use_shutter_cut = false;
uniform float shutter_bottom_y = -10000.0;
uniform vec4 shutter_monotone_color : source_color = vec4(0.18, 0.09, 0.14, 1.0);

varying vec2 v_canvas_pos;

// Точные 5 исходных цветов листов
const vec3 ORIG_CHEEKS      = vec3(0.8706, 0.8392, 0.6745); // #DED6AC
const vec3 ORIG_SKIN        = vec3(0.5176, 0.5412, 0.4196); // #848A6B
const vec3 ORIG_HAIR        = vec3(0.2392, 0.3137, 0.2627); // #3D5043
const vec3 ORIG_CLOTH_LIGHT = vec3(0.5373, 0.1725, 0.1529); // #892C27
const vec3 ORIG_CLOTH_DARK  = vec3(0.3333, 0.1059, 0.0941); // #551B18

void vertex() {
	v_canvas_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

bool is_black(vec4 c) { return c.a > 0.5 && c.r < 0.15 && c.g < 0.15 && c.b < 0.15; }
bool is_green(vec4 c) { return c.a > 0.5 && c.g > 0.40 && c.r < 0.25 && c.b < 0.25; }
bool is_blue(vec4 c)  { return c.a > 0.5 && c.b > 0.30 && c.r < 0.25 && c.g < 0.25; }
bool is_white(vec4 c) { return c.a > 0.5 && c.r > 0.80 && c.g > 0.80 && c.b > 0.80; }

int match_palette_index(vec3 rgb) {
	vec3 d0 = rgb - ORIG_CHEEKS;
	vec3 d1 = rgb - ORIG_SKIN;
	vec3 d2 = rgb - ORIG_HAIR;
	vec3 d3 = rgb - ORIG_CLOTH_LIGHT;
	vec3 d4 = rgb - ORIG_CLOTH_DARK;

	float best_dist = dot(d0, d0);
	int idx = 0;

	float dist1 = dot(d1, d1);
	if (dist1 < best_dist) { best_dist = dist1; idx = 1; }

	float dist2 = dot(d2, d2);
	if (dist2 < best_dist) { best_dist = dist2; idx = 2; }

	float dist3 = dot(d3, d3);
	if (dist3 < best_dist) { best_dist = dist3; idx = 3; }

	float dist4 = dot(d4, d4);
	if (dist4 < best_dist) { best_dist = dist4; idx = 4; }

	return idx;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	if (base.a <= 0.01) {
		discard;
	}

	vec4 m = texture(parts_mask, UV);
	vec2 px = TEXTURE_PIXEL_SIZE;
	float tex_h = float(textureSize(TEXTURE, 0).y);
	float local_y = mod(UV.y * tex_h, 120.0);
	bool keep = false;
	bool force_skin_tone = false;

	if (part_mode == 0) {
		keep = is_black(m);
		// Доп. 2px на шее добавляются ТОЛЬКО во время анимации движения, не трогая IDLE и сэндбокс
		int extra_up = (anim_line_active > 0.5) ? anim_extra_line_px : 0;
		if (!keep && extra_up > 0) {
			for (int dy = 1; dy <= 5; dy++) {
				if (dy > extra_up) {
					break;
				}
				if (local_y + float(dy) < 120.0) {
					vec4 m_below = texture(parts_mask, UV + vec2(0.0, px.y * float(dy)));
					if (is_black(m_below)) {
						keep = true;
						break;
					}
				}
			}
		}
	} else if (part_mode == 1) {
		if (local_y >= 114.0) {
			discard;
		}

		keep = !is_black(m);

		if (keep) {
			bool is_old_feature = is_green(m) || is_blue(m);
			if (!is_old_feature && is_white(m)) {
				vec4 ml = texture(parts_mask, UV - vec2(px.x, 0.0));
				vec4 mr = texture(parts_mask, UV + vec2(px.x, 0.0));
				is_old_feature = (is_green(ml) && is_green(mr)) || (is_blue(ml) && is_blue(mr));
			}
			force_skin_tone = is_old_feature;
		}
	} else if (part_mode == 2) {
		keep = is_green(m);
		if (!keep && is_white(m)) {
			keep = is_green(texture(parts_mask, UV + vec2(px.x, 0.0)))
				&& is_green(texture(parts_mask, UV - vec2(px.x, 0.0)));
		}
	} else if (part_mode == 3) {
		keep = is_blue(m);
		if (!keep && is_white(m)) {
			keep = is_blue(texture(parts_mask, UV + vec2(px.x, 0.0)))
				&& is_blue(texture(parts_mask, UV - vec2(px.x, 0.0)));
		}
	}

	if (!keep) {
		discard;
	}

	int color_idx = force_skin_tone ? 1 : match_palette_index(base.rgb);

	vec3 out_rgb;
	if (!use_recolor) {
		if (color_idx == 0) out_rgb = ORIG_CHEEKS;
		else if (color_idx == 1) out_rgb = ORIG_SKIN;
		else if (color_idx == 2) out_rgb = ORIG_HAIR;
		else if (color_idx == 3) out_rgb = ORIG_CLOTH_LIGHT;
		else out_rgb = ORIG_CLOTH_DARK;
	} else {
		if (color_idx == 0) out_rgb = cheeks_color.rgb;
		else if (color_idx == 1) out_rgb = skin_color.rgb;
		else if (color_idx == 2) out_rgb = hair_color.rgb;
		else if (color_idx == 3) out_rgb = cloth_light_color.rgb;
		else out_rgb = cloth_dark_color.rgb;
	}

	if (walk_monotone_mix > 0.001) {
		out_rgb = mix(out_rgb, walk_monotone_color.rgb, clamp(walk_monotone_mix, 0.0, 1.0));
	}
	if (use_shutter_cut && v_canvas_pos.y <= shutter_bottom_y) {
		out_rgb = shutter_monotone_color.rgb;
	}

	COLOR = vec4(out_rgb, 1.0);
}
