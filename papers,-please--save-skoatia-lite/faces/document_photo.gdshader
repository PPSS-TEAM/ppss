shader_type canvas_item;

uniform bool use_paper_filter = true;
uniform vec4 paper_bg_color : source_color = vec4(0.6314, 0.5804, 0.5647, 1.0);
uniform vec4 ink_light_color : source_color = vec4(0.6314, 0.5804, 0.5647, 1.0);
uniform vec4 ink_mid_color : source_color = vec4(0.6314, 0.5804, 0.5647, 1.0);
uniform vec4 ink_dark_color : source_color = vec4(0.3373, 0.2824, 0.2824, 1.0);

uniform float dark_threshold : hint_range(0.0, 1.0) = 0.34;
uniform float mid_threshold : hint_range(0.0, 1.0) = 0.58;
uniform bool enable_silhouette_outline = true; // 1px контур вокруг силуэта

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a < 0.5) {
		COLOR = paper_bg_color;
	} else if (!use_paper_filter) {
		COLOR = vec4(tex.rgb, 1.0);
	} else {
		bool is_edge = false;
		if (enable_silhouette_outline) {
			vec2 px = TEXTURE_PIXEL_SIZE;
			if (UV.x + px.x <= 1.0 && texture(TEXTURE, UV + vec2(px.x, 0.0)).a < 0.5) is_edge = true;
			if (UV.x - px.x >= 0.0 && texture(TEXTURE, UV - vec2(px.x, 0.0)).a < 0.5) is_edge = true;
			if (UV.y + px.y <= 1.0 && texture(TEXTURE, UV + vec2(0.0, px.y)).a < 0.5) is_edge = true;
			if (UV.y - px.y >= 0.0 && texture(TEXTURE, UV - vec2(0.0, px.y)).a < 0.5) is_edge = true;
		}

		if (is_edge) {
			COLOR = ink_dark_color;
		} else {
			float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
			if (lum < dark_threshold) {
				COLOR = ink_dark_color;
			} else if (lum < mid_threshold) {
				COLOR = ink_mid_color;
			} else {
				COLOR = ink_light_color;
			}
		}
	}
}
