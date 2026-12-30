class_name Cockpit
extends Node3D
## (Dec 24) The inside of the capsule, seen from the pilot's seat. The pilot's eyes are at (0, 0, 0),
## the nose is -z, the right side +x. Built at the size of the suit and scaled up with it.
## Padded walls, a big window with real sunlight falling through it, a dashboard with three working
## screens, switches, a throttle, a window wiper, a horn on a cord, a fan, the orbs of your animals
## in their rack, a patch for every planet you freed - and Pip, the little plush unicorn on a
## string: like on real spaceships it shows when you are weightless.
## Used on the planets (ExploreScreen) and on the way there (LoadingScreen).

const S := 1.365                          # same size as the explorer's body
const C := Vector3(0.0, -0.10, -0.02)     # middle of the cabin
const R := Vector3(0.68, 0.56, 0.86)
const E := 2.6                            # how boxy the cabin is

# windows and door in angles: yaw, pitch of the middle, half sizes, round corners (degrees)
# (Dec 27: the big window goes much further down - it ended at the height of your eyes, and of the land you saw only
# a narrow strip. The pilot's eyes are higher, the dashboard and the seat lower. The two numbers in the shaders below
# are the same window)
const WIN := [0.0, 20.5, 77.0, 37.0, 17.0]
const FOOT := -16.5                       # the lower edge of the big window
const EYE_UP := 0.115
var sit := 1.0                            # 1: you sit up and look down over the dashboard .. 0: pressed into the seat (the films of the
                                          # flights reach 14 degrees below the horizon, no further: there you sit low)
const LOW := Vector3(0.0, -0.055, 0.0)    # so much lower stand the seat and what belongs to it
const DOOR := [112.0, -4.0, 25.0, 42.0, 14.0]
const PORT_D := [112.0, 13.0, 11.5]       # the round window in the door
const PORT_L := [-108.0, 12.0, 15.0]

const WALL := "shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform int part = 0;            // 0 wall, 1 door, 2 glass
uniform float lit = 1.0;
varying vec3 lp;
varying vec3 dn;
float rr(vec2 p, vec4 b, float r) { vec2 q = abs(p - b.xy) - b.zw + r; return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r; }
float n3(vec3 p) { return texture(noise3, p).r; }
void vertex() { lp = VERTEX; dn = CUSTOM0.xyz; }
vec3 bump(vec3 n, vec3 v, float h, float k) {
	vec3 dx = dFdx(v); vec3 dy = dFdy(v);
	float hx = dFdx(h); float hy = dFdy(h);
	vec3 r1 = cross(dy, n); vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (hx * r1 + hy * r2);
	return normalize(abs(det) * n - k * g + n * 1e-7);
}
void fragment() {
	vec3 d = normalize(dn);
	float pitch = degrees(asin(clamp(d.y, -1.0, 1.0)));
	float yaw = degrees(atan(d.x, -d.z));
	float cp = max(cos(radians(pitch)), 0.2);
	float dw = rr(vec2(yaw, pitch), vec4(0.0, 20.5, 77.0, 37.0), 17.0);
	vec2 dq = vec2((yaw - 112.0), pitch);
	float dd = rr(dq, vec4(0.0, -4.0, 25.0, 42.0), 14.0);
	float pd = length(vec2((yaw - 112.0) * cp, pitch - 13.0)) - 11.5;
	float pl = length(vec2((yaw + 108.0) * cp, pitch - 12.0)) - 15.0;
	if (part == 0 && (dw < 0.0 || dd < 0.0 || pl < 0.0)) { discard; }
	if (part == 1 && (dd > -0.6 || pd < 0.0)) { discard; }
	// padded panels with sewn seams above, hard shells below
	float low = smoothstep(-26.0, -28.0, pitch);
	vec2 cell = mix(vec2(17.0, 15.0), vec2(34.0, 22.0), low);
	vec2 q = vec2(yaw + 8.5, pitch + 2.0) / cell;
	if (part == 1) { q = vec2(yaw - 112.0 + 12.5, pitch + 26.0) / vec2(25.0, 15.0); }
	vec2 id = floor(q);
	vec2 f = (fract(q) - 0.5) * cell;
	float seam = min(cell.x * 0.5 - abs(f.x), cell.y * 0.5 - abs(f.y));
	float edge = min(min(abs(dw), part == 1 ? abs(dd) : abs(dd)), min(abs(pl), abs(pd)));
	float puff = 1.0 - exp(-seam * 0.55);
	float fw = length(fwidth(lp)) + 1e-5;
	float w = clamp(1.0 - fw * 1500.0, 0.0, 1.0);
	float nn = n3(lp * 2.3);
	float n2 = n3(lp * 9.0);
	// little pulls in the cloth next to the seams
	float pull = n3(vec3(q * vec2(9.0, 2.0), 0.3)) * exp(-seam * 0.5);
	float hgt = mix(puff * 0.0105 + pull * 0.0035 + n2 * 0.0012, smoothstep(0.0, 0.7, seam) * 0.003, low);
	hgt += sin(lp.x * 1900.0) * sin(lp.y * 1900.0 + lp.z * 1900.0) * 0.00012 * w * (1.0 - low);
	float stitch = (smoothstep(0.35, 0.2, abs(seam - 1.0)) * step(0.45, fract((abs(f.x) < cell.x * 0.5 - 1.6 ? f.x : f.y) * 0.9))) * (1.0 - low);
	// (Dec 24) above: padded leatherette, once white; below: enamelled steel plates with rivets
	vec3 cloth = vec3(0.54, 0.525, 0.465);
	float hv = fract(sin(dot(id, vec2(12.9, 78.2))) * 43758.5);
	cloth *= 0.88 + 0.20 * hv;
	vec3 hard = vec3(0.375, 0.365, 0.315) * (0.88 + 0.20 * hv);
	vec3 c = mix(cloth, hard, low);
	// a red-orange belt all around
	float belt = smoothstep(0.35, 0.0, abs(pitch + 24.6) - 1.5);
	c = mix(c, vec3(0.40, 0.085, 0.028), belt * (1.0 - low));
	c = mix(c, c * 1.30, stitch * 0.7);
	c *= mix(0.50, 1.0, smoothstep(0.0, 0.9, seam));
	c *= 0.86 + 0.24 * nn;
	// --- thirty years
	float n5 = n3(lp * 5.1 + 0.3); float n14 = n3(lp * 15.0 + 0.6);
	// yellow and grey stains, dark where backs and gloves rub
	c = mix(c, c * vec3(0.76, 0.70, 0.60), smoothstep(0.50, 0.74, nn * 0.55 + n5 * 0.45) * 0.55);
	c = mix(c, c * vec3(0.50, 0.46, 0.40), smoothstep(0.58, 0.80, n5) * smoothstep(10.0, -14.0, pitch) * (1.0 - low) * 0.5);
	// rust runs down from the seams of the steel
	float run = n3(vec3(lp.x * 9.0, lp.y * 0.8, lp.z * 9.0));
	c = mix(c, vec3(0.24, 0.115, 0.055), low * smoothstep(0.60, 0.82, run) * 0.34);
	// rivets along the seams
	vec2 rq = vec2(abs(f.x) - (cell.x * 0.5 - 1.5), mod(f.y + 1.8, 3.6) - 1.8);
	vec2 rq2 = vec2(mod(f.x + 1.8, 3.6) - 1.8, abs(f.y) - (cell.y * 0.5 - 1.5));
	float rv = min(length(rq), length(rq2));
	hgt += low * smoothstep(0.62, 0.30, rv) * 0.0022;
	c = mix(c, c * 0.45, low * smoothstep(0.95, 0.62, rv) * smoothstep(0.45, 0.62, rv));
	// chipped paint: at the seams, around the rivets and at the door frame
	float cv = n14 * 0.36 + n5 * 0.40 + low * (smoothstep(1.4, 0.1, seam) * 0.22 + smoothstep(1.3, 0.5, rv) * 0.10) + belt * 0.05 + smoothstep(3.0, 0.0, edge) * 0.10;
	float hardp = max(low, belt);
	float chip = smoothstep(0.585, 0.605, cv) * hardp;
	float bare = smoothstep(0.612, 0.635, cv) * hardp;
	c = mix(c, vec3(0.060, 0.044, 0.035), chip * 0.90);
	c = mix(c, vec3(0.205, 0.198, 0.185), bare);
	// cracks in the old leatherette
	float cr = abs(n3(lp * 6.2 + 0.15) - 0.5);
	c = mix(c, vec3(0.11, 0.075, 0.05), (1.0 - low) * smoothstep(0.010, 0.0, cr) * smoothstep(0.54, 0.68, n14 * 0.4 + nn * 0.6) * 0.65);
	// darker around the openings and near the floor
	c *= mix(0.62, 1.0, smoothstep(0.0, 5.0, edge));
	c *= mix(0.55, 1.0, smoothstep(-0.66, -0.35, lp.y));
	NORMAL = bump(normalize(NORMAL), VERTEX, hgt, 1.0);
	ALBEDO = c;
	ROUGHNESS = mix(0.66, 0.44, low) + 0.12 * nn;
	SPECULAR = 0.4;
	METALLIC = bare * 0.5;
	AO = 0.30 + 0.22 * smoothstep(-0.5, 0.2, lp.y);
}
"

## Window glass: a faint reflection of the lit instruments, smudges and fine scratches in the sun,
## rain, frost and dust from outside - and the arc the wiper keeps clean
const GLASS := "shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler3D noise3 : repeat_enable, filter_linear;
uniform vec3 sun_l = vec3(0.0, 1.0, 0.0);
uniform vec4 sun_c : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float day = 1.0;
uniform float rain = 0.0;
uniform float frost = 0.0;
uniform vec4 dust : source_color = vec4(0.6, 0.5, 0.4, 0.0);
uniform int part = 0;            // 0 the big window and the left one, 1 the one in the door
uniform float clean = 0.0;       // how clean the wiped arc is
uniform float heat = 0.0;        // glow of the air when you come down
uniform vec4 cloud : source_color = vec4(1.0, 1.0, 1.0, 0.0);      // flying up through clouds: a = how thick they are
varying vec3 lp;
varying vec3 dn;
varying vec3 vd;
float rr(vec2 p, vec4 b, float r) { vec2 q = abs(p - b.xy) - b.zw + r; return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r; }
float n3(vec3 p) { return texture(noise3, p).r; }
vec3 h3(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yxz + 33.33); return fract((q.xxy + q.yzz) * q.zyx); }
void vertex() { lp = VERTEX; dn = CUSTOM0.xyz; vd = VERTEX - (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz; }
void fragment() {
	vec3 d = normalize(dn);
	float pitch = degrees(asin(clamp(d.y, -1.0, 1.0)));
	float yaw = degrees(atan(d.x, -d.z));
	float cp = max(cos(radians(pitch)), 0.2);
	float dw = rr(vec2(yaw, pitch), vec4(0.0, 20.5, 77.0, 37.0), 17.0);
	float pd = length(vec2((yaw - 112.0) * cp, pitch - 13.0)) - 11.5;
	float pl = length(vec2((yaw + 108.0) * cp, pitch - 12.0)) - 15.0;
	float e = part == 1 ? pd : min(dw, pl);
	if (e > 0.0) { discard; }
	vec3 v = normalize(vd);
	float sd = clamp(dot(v, sun_l), 0.0, 1.0);
	float glare = pow(sd, 24.0) * 0.55 + pow(sd, 5.0) * 0.16;
	float sm = n3(vec3(yaw * 0.012, pitch * 0.014, 0.2));
	// hair-fine scratches, only next to the sun
	float scr = pow(n3(vec3(yaw * 0.11 + pitch * 0.45, pitch * 0.02, 0.6)), 9.0) + pow(n3(vec3(yaw * 0.02, pitch * 0.33 - yaw * 0.21, 0.1)), 9.0);
	vec3 col = sun_c.rgb * (glare * (0.25 + sm * 0.7) + scr * pow(sd, 14.0) * 1.1) * day;
	float a = clamp(max(col.r, col.g) * 0.9, 0.0, 0.55);
	col = a > 0.001 ? col / max(max(col.r, col.g), 0.001) : vec3(0.0);
	vec4 o = vec4(col, a);
	// cool reflections of the instruments near the lower edge
	float fr = smoothstep(0.0, -16.0, pitch) * smoothstep(80.0, 20.0, abs(yaw));
	o = mix(o, vec4(0.35, 0.75, 0.9, 1.0), fr * 0.05 * (1.2 - day));
	// the wiped part: an arc around the foot of the wiper
	vec2 wq = vec2(yaw * cp, pitch + 15.0);
	float wr = length(wq);
	float arc = smoothstep(39.0, 37.5, wr) * smoothstep(4.0, 5.5, wr) * smoothstep(-1.0, 1.0, wq.y) * clean;
	if (dust.a > 0.01) {
		float n = n3(vec3(yaw * 0.02, pitch * 0.02, 0.8)) * 0.6 + n3(vec3(yaw * 0.09, pitch * 0.09, 0.4)) * 0.4;
		float m = smoothstep(0.7 - dust.a * 0.45, 0.95, n + smoothstep(-9.0, 0.0, e) * 0.35) * dust.a;
		m *= 1.0 - arc * 0.93;
		o = mix(o, vec4(dust.rgb * mix(0.10, 0.9, day), 1.0), m * 0.72);
	}
	if (cloud.a > 0.0) {
		float s1 = n3(vec3(yaw * 0.011, pitch * 0.006 + TIME * 0.55, 0.35)); float s2 = n3(vec3(yaw * 0.027, pitch * 0.013 + TIME * 0.95, 0.7));
		float al = clamp((cloud.a * 2.05 - 1.0) + (0.55 * s1 + 0.45 * s2) * 1.5, 0.0, 1.0) * min(1.0, cloud.a * 3.0); al = cloud.a > 0.995 ? 1.0 : al * al * (3.0 - 2.0 * al);
		o = mix(o, vec4(cloud.rgb * (0.74 + 0.24 * s1 + 0.14 * s2) * mix(0.35, 1.0, day), 1.0), al);
	}
	if (frost > 0.01) {
		float b = n3(vec3(yaw * 0.03, pitch * 0.03, 0.15)); float g = n3(vec3(yaw * 0.12, pitch * 0.12, b));
		float m = smoothstep(-16.0 - frost * 16.0, 2.0, e + (b - 0.5) * 16.0);
		float ice = m * (0.35 + 0.65 * smoothstep(0.24, 0.0, abs(g - 0.5) * 2.0)) * (0.7 + 0.5 * g) * (1.0 - arc * 0.9);
		o = mix(o, vec4(vec3(0.80, 0.90, 1.0) * mix(0.14, 1.0, day), 1.0), clamp(ice, 0.0, 0.93));
	}
	if (rain > 0.01) {
		float wet = 0.0; vec2 bend = vec2(0.0);
		for (int l = 0; l < 2; l++) {
			float n = l == 0 ? 0.28 : 0.52;
			vec2 g = vec2(yaw * cp, pitch) * n;
			vec2 id = floor(g); vec2 f = fract(g) - 0.5;
			vec3 h = h3(id + float(l) * 71.0);
			float life = fract(h.x * 7.0 + TIME * (0.12 + h.y * 0.15));
			float r = (0.10 + 0.22 * h.y) * smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.7, 1.0, life)) * step(h.z, rain * 0.85);
			vec2 q = f - (h.xy - 0.5) * 0.5;
			float m = smoothstep(r, r * 0.55, length(q)) * step(0.01, r);
			wet = max(wet, m); bend += q / max(r, 0.01) * m;
		}
		vec2 g = vec2(yaw * cp * 0.16, pitch * 0.035);
		float cx = floor(g.x); vec3 hc = h3(vec2(cx, 5.0));
		g.y += TIME * (0.14 + 0.2 * hc.x) + hc.y * 9.0;
		vec3 h = h3(vec2(cx, floor(g.y)));
		if (h.z < rain * 0.8) {
			vec2 f = fract(g) - 0.5;
			float x = f.x - (n3(vec3(cx * 0.13, pitch * 0.02, 0.5)) - 0.5) * 0.5;
			float tr = smoothstep(0.08, 0.02, abs(x)) * step(-0.3, f.y) * smoothstep(0.5, -0.2, f.y);
			float hd = smoothstep(0.14, 0.07, length(vec2(x, (f.y + 0.3) * 4.5)));
			wet = max(wet, max(tr * 0.6, hd)); bend += vec2(x / 0.08, 0.0) * tr * 0.5 + vec2(x, (f.y + 0.3) * 4.5) / 0.14 * hd;
		}
		wet *= 1.0 - arc * 0.95;
		float hl = smoothstep(0.35, 0.9, dot(bend, vec2(-0.5, 0.75)));
		float dk = smoothstep(0.2, 1.0, dot(bend, vec2(0.3, -0.9)));
		o = mix(o, vec4(mix(vec3(0.05, 0.07, 0.09), vec3(0.85, 0.92, 1.0), hl) * mix(0.2, 1.0, day), 1.0), wet * (0.16 + hl * 0.6 + dk * 0.35));
	}
	if (heat > 0.01) {
		// glowing air streams up around the window
		float n = n3(vec3(yaw * 0.025, pitch * 0.012 - TIME * 1.6, TIME * 0.4)) * 0.6 + n3(vec3(yaw * 0.08, pitch * 0.03 - TIME * 3.1, 0.3)) * 0.4;
		float m = smoothstep(0.62 - heat * 0.30, 1.0, n + smoothstep(-30.0, 0.0, e) * 0.4 + smoothstep(40.0, 0.0, pitch) * 0.12) * heat;
		vec3 fc = mix(vec3(1.0, 0.22, 0.04), vec3(1.0, 0.78, 0.42), smoothstep(0.55, 1.0, n));
		o = mix(o, vec4(fc * 1.3, 1.0), clamp(m * 0.85, 0.0, 0.72));
	}
	// darker towards the seal
	o = mix(o, vec4(0.0, 0.0, 0.0, 1.0), smoothstep(-2.2, 0.0, e) * 0.5);
	ALBEDO = o.rgb; ALPHA = o.a;
}
"

## The screens: glowing picture, fine lines, glass on top
const SCREEN := "shader_type spatial;
render_mode cull_back;
uniform sampler2D pic : source_color, filter_linear;
uniform vec4 rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float on = 1.0;
uniform float glitch = 0.0;
uniform vec2 px = vec2(800.0, 516.0);
uniform float round_ = 0.0;       // 1 = a round tube
uniform vec3 tint = vec3(0.0);    // a one-colour tube: black = its own colours
float h(float n) { return fract(sin(n) * 43758.5453); }
void fragment() {
	// the bulging glass
	vec2 q = UV * 2.0 - 1.0;
	vec2 b = q * (1.0 + dot(q, q) * 0.035);
	vec2 uv = b * 0.5 + 0.5;
	float g = glitch * step(0.82, h(floor(uv.y * 28.0) + floor(TIME * 14.0)));
	uv.x = clamp(uv.x + (h(floor(TIME * 20.0) + floor(uv.y * 28.0)) - 0.5) * 0.12 * g, 0.0, 1.0);
	vec2 at = clamp(uv, 0.002, 0.998);
	vec3 c = texture(pic, rect.xy + at * rect.zw).rgb;
	// the phosphor bleeds a little
	vec2 st = rect.zw / px * 2.2;
	vec3 bl = texture(pic, rect.xy + at * rect.zw + vec2(st.x, 0.0)).rgb + texture(pic, rect.xy + at * rect.zw - vec2(st.x, 0.0)).rgb + texture(pic, rect.xy + at * rect.zw + vec2(0.0, st.y)).rgb + texture(pic, rect.xy + at * rect.zw - vec2(0.0, st.y)).rgb;
	c = c * 0.86 + bl * 0.085;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, l * tint * 1.25 + (c - l) * 0.30, step(0.01, tint.x));
	// switching on: a line that opens up
	float o = smoothstep(0.0, 0.35, on);
	float y = abs(UV.y - 0.5) * 2.0;
	float open = smoothstep(o + 0.02, o - 0.02, y);
	c = c * open + vec3(0.85, 0.95, 0.75) * smoothstep(0.03, 0.0, abs(y - o)) * step(o, 0.99) * step(0.01, on);
	c *= 0.86 + 0.14 * sin(uv.y * px.y * 2.09);
	// a pale bar wanders over the picture
	c *= 1.0 + 0.07 * smoothstep(0.16, 0.0, abs(fract(uv.y - TIME * 0.11) - 0.5));
	vec2 aq = abs(q) - vec2(1.0) + vec2(0.20 * px.y / px.x, 0.20);
	aq.x *= px.x / px.y;
	float d = round_ > 0.5 ? length(q) - 0.985 : length(max(aq, vec2(0.0))) + min(max(aq.x, aq.y), 0.0) - 0.20;
	if (d > 0.0) { discard; }
	float rim = smoothstep(0.0, -0.10, d);
	ALBEDO = vec3(0.020, 0.024, 0.019);
	EMISSION = c * mix(0.35, 1.0, rim) * 1.15 + vec3(0.006, 0.009, 0.005) * on;
	// the glass is a dome: it mirrors the window
	NORMAL = normalize(NORMAL + (TANGENT * q.x - BINORMAL * q.y) * 0.22);
	ROUGHNESS = 0.20; SPECULAR = 0.10;
	AO = 0.35;
}
"

## The printed faces of the panels: the print, and on top of it thirty years of gloves, boots,
## coffee and tools. UV2 = place on the face in metres, COLOR = half its size and a number
const PANEL_SH := "shader_type spatial;
render_mode cull_back;
uniform sampler2D pic : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D wear_t : repeat_enable, filter_linear_mipmap;
uniform float back = 1.0;
void fragment() {
	vec3 c = texture(pic, UV).rgb;
	vec2 p = UV2;
	vec2 hs = COLOR.rg;
	float d = min(hs.x - abs(p.x), hs.y - abs(p.y));
	vec3 w = texture(wear_t, p * 3.3 + COLOR.b * 7.0).rgb;
	vec3 w2 = texture(wear_t, p.yx * 9.7 + COLOR.b * 3.0 + 0.37).rgb;
	vec3 w3 = texture(wear_t, p * 23.0 + 0.71).rgb;
	float cv = w.g * 0.42 + w2.g * 0.36 + w3.g * 0.22;
	float e = smoothstep(0.013, 0.0, d);
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	float light = smoothstep(0.10, 0.35, lum);
	c *= 0.90 + 0.16 * w2.r;
	c = mix(c, c * vec3(0.74, 0.67, 0.54), smoothstep(0.45, 0.95, w.r) * 0.55);
	c = mix(c, c * vec3(0.42, 0.36, 0.29), smoothstep(0.022, 0.0, d) * 0.60);
	c = mix(c, c * 0.62, w.b * 0.40 * light);
	c = mix(c, vec3(0.30), w.b * 0.22 * (1.0 - light));
	float chip = smoothstep(0.0, 0.025, cv + e * 0.30 - 0.875);
	float bare = smoothstep(0.0, 0.025, cv + e * 0.30 - 0.925);
	c = mix(c, vec3(0.050, 0.038, 0.030), chip * 0.90);
	c = mix(c, vec3(0.19, 0.183, 0.172), bare * 0.95);
	ALBEDO = c;
	EMISSION = c * 0.035 * back;
	METALLIC = bare * 0.55;
	ROUGHNESS = 0.44 + 0.22 * w.r; SPECULAR = 0.45;
	AO = 0.46;
}
"
var kit := Suit.Kit.new()
var mat: ShaderMaterial
var wall_m: ShaderMaterial
var door_m: ShaderMaterial
var glass_m: ShaderMaterial
var glass_dm: ShaderMaterial
var suit: Suit
var door: Node3D
var panes: Array = []            # the glass (rain, frost and dust are on it)
const CABIN := 2                 # the render layer of the cabin: its lamps only light what is in it
var door_k := 0.0                # 0 closed, 1 open
var lever: Node3D
var vp: SubViewport              # the three screens
var hud: CockpitHud
var screens: Array = []
var panel_vp: SubViewport
var controls: Array = []         # the things you can press: [id, node, reach point, radius, label]
var hot := -1
var lights: Array = []
var alarm: OmniLight3D
var light_mode := 0
var wiper: Node3D
var wipe_t := -1.0
var clean := 0.0
var fan: Node3D
var fan_v := 14.0
var throttle: Node3D
var thr := 0.0
var cover: Node3D
var launch_b: Node3D
var cover_k := 0.0
var cover_want := 0.0
var dial: Node3D
var dial_want := 0.0
var cord: Node3D
var pull := 0.0
var pip: Node3D
var pip_p := Vector3(0.0, -0.13, 0.0)
var pip_v := Vector3.ZERO
var pip_line: MeshInstance3D
var orb_nodes: Array = []
var power := 0.0                 # the instruments are booting
var power_want := 1.0
var t := 0.0
var look := Vector2.ZERO         # yaw, pitch of the head
var shake := 0.0
var g_vec := Vector3.DOWN        # which way things fall in here (0 = weightless)
var reach_t := [1.0, 1.0]        # left, right hand: 0..1 on the way to a button and back
var reach_p := [Vector3.ZERO, Vector3.ZERO]
var sun_dir := Vector3.UP
var press_node: Node3D = null
var press_t := 1.0
var flight := 0.0                # 1 while the engine runs: hands on the sticks
signal pressed(id: String)


# ================================================================== the shape of the cabin
## (Dec 25) Making a cockpit takes a fifth of a second: two are kept ready (made on the map while the mouse
## rests), and the one of the landing film is used again for the way up
static var spare: Array = []
static func stock(parent: Node) -> bool:
	if spare.size() >= 2:
		return false
	var t0 := Time.get_ticks_usec()
	var v := SubViewport.new()
	v.own_world_3d = true
	v.size = Vector2i(2, 2)
	v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(v)
	var c := Cockpit.new()
	v.add_child(c)
	v.remove_child(c)
	v.queue_free()
	spare.append(c)
	Prof.took("cabin", t0)
	return true


static func take() -> Cockpit:
	while not spare.is_empty():
		var c := spare.pop_back() as Cockpit
		if is_instance_valid(c):
			return c
	return Cockpit.new()


static func give(c: Cockpit) -> void:
	if not is_instance_valid(c) or spare.size() >= 2:
		return
	if c.get_parent() != null:
		c.get_parent().remove_child(c)
	c.thr = 0.0
	c.shake = 0.0
	c.door_k = 0.0
	c.look = Vector2.ZERO
	c.sit = 1.0
	c.in_cloud(Color.WHITE, 0.0)
	spare.append(c)


static func drop() -> void:
	for c: Variant in spare:
		if is_instance_valid(c):
			(c as Node).free()
	spare.clear()


static func dir(yaw: float, pitch: float) -> Vector3:
	var a := deg_to_rad(yaw)
	var b := deg_to_rad(pitch)
	return Vector3(sin(a) * cos(b), sin(b), -cos(a) * cos(b))


static func on_wall(d: Vector3) -> Vector3:
	var s := pow(pow(absf(d.x), E) + pow(absf(d.y), E) + pow(absf(d.z), E), -1.0 / E)
	return C + R * d * s


## Into the cabin
static func wall_n(d: Vector3) -> Vector3:
	return -Vector3(signf(d.x) * pow(absf(d.x), E - 1.0) / R.x, signf(d.y) * pow(absf(d.y), E - 1.0) / R.y, signf(d.z) * pow(absf(d.z), E - 1.0) / R.z).normalized()


static func pt(yaw: float, pitch: float, inside := 0.0) -> Vector3:
	var d := dir(yaw, pitch)
	return on_wall(d) + wall_n(d) * inside


static func _outline(b: Array, inside: float, n := 96) -> Array:
	var o := []
	var rc := float(b[4])
	var hx := float(b[2]) - rc
	var hy := float(b[3]) - rc
	var per := 4.0 * (hx + hy) + TAU * rc
	for i in n:
		var s := per * i / n
		var p := Vector2.ZERO
		var segs := [2.0 * hy, PI * 0.5 * rc, 2.0 * hx, PI * 0.5 * rc, 2.0 * hy, PI * 0.5 * rc, 2.0 * hx, PI * 0.5 * rc]
		var k := 0
		while k < 7 and s > float(segs[k]):
			s -= float(segs[k])
			k += 1
		var a := s / rc
		match k:
			0: p = Vector2(hx + rc, -hy + s)
			1: p = Vector2(hx + cos(a) * rc, hy + sin(a) * rc)
			2: p = Vector2(hx - s, hy + rc)
			3: p = Vector2(-hx - sin(a) * rc, hy + cos(a) * rc)
			4: p = Vector2(-hx - rc, hy - s)
			5: p = Vector2(-hx - cos(a) * rc, -hy - sin(a) * rc)
			6: p = Vector2(-hx + s, -hy - rc)
			7: p = Vector2(hx + sin(a) * rc, -hy - cos(a) * rc)
		o.append(pt(float(b[0]) + p.x, float(b[1]) + p.y, inside))
	return o


static func _circle(b: Array, inside: float, n := 40) -> Array:
	var o := []
	for i in n:
		var a := TAU * i / n
		var pi2 := float(b[1]) + sin(a) * float(b[2])
		o.append(pt(float(b[0]) + cos(a) * float(b[2]) / maxf(cos(deg_to_rad(pi2)), 0.2), pi2, inside))
	return o


## The whole wall as one smooth mesh (the shader cuts the openings out of it)
static var _shell: ArrayMesh
static func _shell_mesh() -> ArrayMesh:
	if _shell != null:
		return _shell
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cu := PackedFloat32Array()
	var id := PackedInt32Array()
	var nx := 108
	var ny := 52
	for j in ny + 1:
		for i in nx + 1:
			var d := dir(-180.0 + 360.0 * i / nx, -89.9 + 179.8 * j / ny)
			vs.append(on_wall(d))
			ns.append(wall_n(d))
			cu.append_array(PackedFloat32Array([d.x, d.y, d.z, 0.0]))
	for j in ny:
		for i in nx:
			var o := j * (nx + 1) + i
			id.append_array(PackedInt32Array([o, o + 1, o + nx + 1, o + 1, o + nx + 2, o + nx + 1]))
	# the right way round: seen from inside
	for i in range(0, id.size(), 3):
		if (vs[id[i + 1]] - vs[id[i]]).cross(vs[id[i + 2]] - vs[id[i]]).dot(ns[id[i]]) > 0.0:
			var q := id[i + 1]
			id[i + 1] = id[i + 2]
			id[i + 2] = q
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_CUSTOM0] = cu
	a[Mesh.ARRAY_INDEX] = id
	_shell = ArrayMesh.new()
	_shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return _shell


static var _codes := {}
static func _sm(code: String) -> ShaderMaterial:
	if not _codes.has(code):
		var s := ShaderStore.of(code)
		_codes[code] = s
	var m := ShaderMaterial.new()
	m.shader = _codes[code]
	m.set_shader_parameter("noise3", Looks.noise3())
	if code == PANEL_SH:
		m.set_shader_parameter("wear_t", load("res://art/ui/wear.png"))
	return m


func _mi(m: Mesh, mt: Material, parent: Node3D = null, at := Transform3D.IDENTITY) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = mt
	n.transform = at
	(parent if parent else self as Node3D).add_child(n)
	return n


func _node(p: Vector3, parent: Node3D = null) -> Node3D:
	var n := Node3D.new()
	n.position = p
	(parent if parent else self as Node3D).add_child(n)
	return n


## A strip that goes from the wall outwards: the depth of a window frame
func _reveal(o: Array, i: Array) -> void:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var id := PackedInt32Array()
	var n := o.size()
	var mid := Vector3.ZERO
	for p: Vector3 in o:
		mid += p / n
	for k in n:
		for q: Vector3 in [o[k], i[k]]:
			vs.append(q)
			ns.append((mid - q).normalized())
	for k in n:
		var a := k * 2
		var b := ((k + 1) % n) * 2
		id.append_array(PackedInt32Array([a, b, a + 1, b, b + 1, a + 1]))
	kit.add(Suit._plain(vs, ns, id), Suit.DARK, Suit.RUBBER)


# ================================================================== building it
func _ready() -> void:
	scale = Vector3.ONE * S
	mat = Suit.make_mat()
	mat.set_shader_parameter("indoor", 1.0)
	_walls()
	_dash()
	_overhead()
	_seat()
	_things()
	var mi := _mi(kit.mesh(), mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_pilot()
	_lamps()
	in_cabin(self)


## (Dec 24: the hull is open while you climb in - without this the lamps shone through it onto the wings)
static func in_cabin(n: Node) -> void:
	var gi := n as GeometryInstance3D
	if gi != null:
		gi.layers = CABIN
	for c in n.get_children():
		in_cabin(c)


func _walls() -> void:
	wall_m = _sm(WALL)
	door_m = _sm(WALL)
	door_m.set_shader_parameter("part", 1)
	glass_m = _sm(GLASS)
	var w := _mi(_shell_mesh(), wall_m)
	# (sunlight only comes in through the windows)
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var g := _mi(_shell_mesh(), glass_m)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.sorting_offset = -4.0
	panes.append(g)
	# window frames: how thick the wall is, a rubber seal, a metal ring with bolts
	for f: Array in [[_outline(WIN, 0.0), _outline(WIN, -0.05), _outline(WIN, 0.006)], [_circle(PORT_L, 0.0), _circle(PORT_L, -0.05), _circle(PORT_L, 0.006)]]:
		_reveal(f[0], f[1])
		kit.add(Suit.hose(f[2], 0.0135, 8, 1.0, true), Suit.DARK, Suit.RUBBER)
	var big := [WIN[0], WIN[1], WIN[2] + 3.4, WIN[3] + 3.4, WIN[4] + 2.0]
	kit.add(Suit.hose(_outline(big, 0.002), 0.011, 8, 0.6, true), Suit.GREY, Suit.METAL)
	var bolts := _outline([WIN[0], WIN[1], WIN[2] + 3.4, WIN[3] + 3.4, WIN[4] + 2.0], 0.010, 40)
	for p: Vector3 in bolts:
		kit.add(Suit.ball(0.0055, 8, 5), Suit.GOLD, Suit.METAL, Suit.at(p, Vector3.ZERO, Vector3(1, 1, 0.8)))
	kit.add(Suit.hose(_circle([PORT_L[0], PORT_L[1], PORT_L[2] + 2.6], 0.004), 0.010, 8, 0.7, true), Suit.GOLD, Suit.METAL)
	for p: Vector3 in _circle([PORT_L[0], PORT_L[1], PORT_L[2] + 2.6], 0.012, 12):
		kit.add(Suit.ball(0.006, 8, 5), Suit.GREY, Suit.METAL, Suit.at(p))
	# two curved bars divide the big window
	for sx: float in [-1.0, 1.0]:
		var bar := []
		var bar2 := []
		for i in 17:
			bar.append(pt(sx * (31.0 - 3.0 * i / 16.0), FOOT + (58.5 - FOOT) * i / 16.0, 0.0))
			bar2.append(pt(sx * (31.0 - 3.0 * i / 16.0), FOOT + (58.5 - FOOT) * i / 16.0, 0.012))
		kit.add(Suit.hose(bar, 0.0155, 10), Color("#b9b5a7"), Suit.SHELL)
		kit.add(Suit.hose(bar2, 0.0075, 8), Suit.DARK, Suit.RUBBER)
		for i: int in [2, 5, 8, 11, 14]:
			kit.add(Suit.ball(0.0052, 8, 5), Suit.GOLD, Suit.METAL, Suit.at((bar2[i] as Vector3) + wall_n(dir(sx * 30.0, 30.0)) * 0.006))
	# ribs of the hull behind the windows
	for yw: float in [-84.0, -136.0, 84.0, 140.0]:
		var rib := []
		for i in 25:
			var pi2 := -60.0 + 130.0 * i / 24.0
			rib.append(pt(yw, pi2, 0.004))
		kit.add(Suit.hose(rib, 0.017, 8, 0.8), Color("#b5b0a1"), Suit.SHELL)
		kit.add(Suit.hose(_shift(rib, 0.013), 0.005, 6), Suit.ORANGE, Suit.SHELL)
	# cables and pipes along the walls
	for q: Array in [[-1.0, -38.0, 0.012, Suit.DARK], [-1.0, -34.5, 0.007, Suit.ORANGE], [-1.0, -32.5, 0.007, Color("#8e8b80")], [1.0, 47.0, 0.010, Suit.DARK], [1.0, 50.0, 0.006, Color("#8f2f24")]]:
		var ca := []
		for i in 26:
			var yw2 := (82.0 + 96.0 * i / 25.0) * float(q[0])
			ca.append(pt(yw2, float(q[1]) + sin(i * 0.9) * 0.6, 0.016))
		kit.add(Suit.hose(ca, float(q[2]), 7), q[3], Suit.RUBBER)
		for i: int in [4, 11, 18, 24]:
			kit.add(Suit.rbox(Vector3(0.010, 0.012, 0.010), 0.004), Suit.GREY, Suit.METAL, Suit.at(ca[i]))
	# floor plate with a grip pattern
	kit.add(Suit.rbox(Vector3(0.44, 0.012, 0.62), 0.03, 3), Color("#7d7c75"), Suit.SHELL, Suit.at(Vector3(0, -0.650, 0.0)))
	for i in 11:
		kit.add(Suit.rbox(Vector3(0.38, 0.004, 0.008), 0.003), Color("#282522"), Suit.RUBBER, Suit.at(Vector3(0, -0.636, -0.48 + i * 0.095)))
	_door()


static func _shift(path: Array, k: float) -> Array:
	var o := []
	for p: Vector3 in path:
		var q := (p - C) / R
		o.append(p + wall_n(q.normalized()) * k)
	return o


func _door() -> void:
	kit.add(Suit.hose(_outline([DOOR[0], DOOR[1], DOOR[2] + 1.4, DOOR[3] + 1.4, DOOR[4] + 1.0], 0.003), 0.0125, 8, 1.0, true), Suit.ORANGE, Suit.RUBBER)
	_reveal(_outline(DOOR, 0.0), _outline(DOOR, -0.05))
	var hinge := pt(float(DOOR[0]) - float(DOOR[2]), -4.0)
	door = _node(hinge)
	var leaf := _node(-hinge, door)
	var dm := _mi(_shell_mesh(), door_m, leaf)
	dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	glass_dm = _sm(GLASS)
	glass_dm.set_shader_parameter("part", 1)
	var gd := _mi(_shell_mesh(), glass_dm, leaf)
	gd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panes.append(gd)
	var k := Suit.Kit.new()
	k.add(Suit.hose(_circle(PORT_D, 0.006), 0.012, 8, 1.0, true), Suit.DARK, Suit.RUBBER)
	k.add(Suit.hose(_circle([PORT_D[0], PORT_D[1], PORT_D[2] + 2.4], 0.005), 0.010, 8, 0.7, true), Suit.GOLD, Suit.METAL)
	for p: Vector3 in _circle([PORT_D[0], PORT_D[1], PORT_D[2] + 2.4], 0.013, 10):
		k.add(Suit.ball(0.006, 8, 5), Suit.GREY, Suit.METAL, Suit.at(p))
	k.add(Suit.hose(_outline([DOOR[0], DOOR[1], DOOR[2] - 1.6, DOOR[3] - 1.6, DOOR[4] - 1.0], 0.004), 0.008, 8, 0.7, true), Suit.DARK, Suit.RUBBER)
	# locking bolts around the edge
	for i in 6:
		var pi3 := -34.0 + i * 12.5
		k.add(Suit.rbox(Vector3(0.012, 0.012, 0.022), 0.005), Suit.GREY, Suit.METAL, Suit.at(pt(133.0, pi3, 0.012), Vector3(0, deg_to_rad(20.0), 0)))
	# the pocket net at the bottom with a bottle and a rolled-up map
	for i in 7:
		k.add(Suit.hose([pt(97.0 + i * 5.0, -36.0, 0.02), pt(97.0 + i * 5.0, -28.0, 0.05), pt(97.0 + i * 5.0, -20.0, 0.024)], 0.0022, 5), Suit.DARK, Suit.RUBBER)
	for i in 3:
		k.add(Suit.hose([pt(96.0, -35.0 + i * 7.0, 0.02), pt(104.0, -35.0 + i * 7.0, 0.05), pt(120.0, -35.0 + i * 7.0, 0.05), pt(128.0, -35.0 + i * 7.0, 0.02)], 0.0022, 5), Suit.DARK, Suit.RUBBER)
	k.add(Suit.turned([Vector2(0.001, 0.075), Vector2(0.012, 0.074), Vector2(0.013, 0.058), Vector2(0.024, 0.048), Vector2(0.026, -0.05), Vector2(0.022, -0.056), Vector2(0.001, -0.057)], 16), Color("#9c3327"), Suit.SHELL, Suit.at(pt(104.0, -26.0, 0.030), Vector3(0.1, 0, 0.1)))
	k.add(Suit.turned([Vector2(0.001, 0.10), Vector2(0.017, 0.098), Vector2(0.018, -0.09), Vector2(0.001, -0.092)], 14), Color("#c9bb93"), Suit.FABRIC, Suit.at(pt(117.0, -24.0, 0.028), Vector3(0.25, 0, -0.5)))
	_mi(k.mesh(), mat, leaf)
	# the lever that opens it
	var lp := pt(116.0, -9.0, 0.022)
	lever = _node(lp, leaf)
	var ln := wall_n(dir(116.0, -9.0))
	lever.basis = Basis.looking_at(-ln, Vector3.UP)
	var h := Suit.Kit.new()
	h.add(Suit.turned([Vector2(0.001, 0.018), Vector2(0.030, 0.016), Vector2(0.034, 0.0), Vector2(0.034, -0.02), Vector2(0.001, -0.021)], 22), Suit.GREY, Suit.METAL, Suit.at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	h.add(Suit.hose([Vector3(0, 0, 0.014), Vector3(0.015, -0.003, 0.028), Vector3(0.06, -0.012, 0.034), Vector3(0.118, -0.022, 0.034)], 0.0095, 10), Suit.ORANGE, Suit.SHELL)
	h.add(Suit.ball(0.0135, 12, 8), Suit.ORANGE, Suit.SHELL, Suit.at(Vector3(0.121, -0.0225, 0.034)))
	_mi(h.mesh(), mat, lever)
	_ctl("door", lever, Vector3(0.09, -0.016, 0.036), 0.10, "Open the door")


## Something to press: `at` = the point the finger goes to, in the node's own space
func _ctl(id: String, n: Node3D, at: Vector3, r: float, label: String) -> void:
	controls.append([id, n, at, r, label])


# ------------------------------------------------------------------ the panels
## The printed panels are one picture; each face shows a piece of it. px = place in that piece.
const ATLAS := Vector2(2048, 1280)
const FACES := {
	"mid": [Rect2(0, 0, 900, 560), 0.0004667],
	"left": [Rect2(900, 0, 560, 560), 0.0004667],
	"right": [Rect2(1460, 0, 560, 560), 0.0004667],
	"top": [Rect2(0, 560, 1000, 420), 0.00044],
	"desk": [Rect2(1000, 560, 1040, 420), 0.000635],
}
var faces := {}


func _face(id: String, at: Vector3, normal: Vector3, pm: Material) -> void:
	var rc: Rect2 = FACES[id][0]
	var k: float = FACES[id][1]
	var z := normal.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var tr := Transform3D(Basis(x, z.cross(x), z), at)
	faces[id] = tr
	var w := rc.size.x * k * 0.5
	var h := rc.size.y * k * 0.5
	# body behind the face
	kit.add(Suit.rbox(Vector3(w + 0.012, h + 0.012, 0.02), 0.012, 3), Color("#c0bbac"), Suit.SHELL, tr * Suit.at(Vector3(0, 0, -0.0215)))
	kit.add(Suit.rbox(Vector3(w + 0.004, h + 0.004, 0.012), 0.006, 2), Suit.DARK, Suit.RUBBER, tr * Suit.at(Vector3(0, 0, -0.0125)))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-w, h, 0), Vector3(w, h, 0), Vector3(w, -h, 0), Vector3(-w, -h, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var u0 := rc.position / ATLAS
	var u1 := rc.end / ATLAS
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([u0, Vector2(u1.x, u0.y), u1, Vector2(u0.x, u1.y)])
	a[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(-w, h), Vector2(w, h), Vector2(w, -h), Vector2(-w, -h)])
	var fc := Color(w, h, fmod(faces.size() * 0.137, 1.0), 1.0)
	a[Mesh.ARRAY_COLOR] = PackedColorArray([fc, fc, fc, fc])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := _mi(m, pm, null, tr)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# screws in the corners
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			kit.add(Suit.turned([Vector2(0.001, 0.0022), Vector2(0.0042, 0.002), Vector2(0.0052, 0.0)], 12), Suit.GREY, Suit.METAL, tr * Suit.at(Vector3(sx * (w - 0.009), sy * (h - 0.009), 0), Vector3(PI * 0.5, 0, 0)))


## A point on a panel from its place in the picture (pixels), `up` metres above it
func on(id: String, x: float, y: float, up := 0.0) -> Transform3D:
	var rc: Rect2 = FACES[id][0]
	var k: float = FACES[id][1]
	var tr: Transform3D = faces[id]
	return tr * Transform3D(Basis.IDENTITY, Vector3((x - rc.size.x * 0.5) * k, (rc.size.y * 0.5 - y) * k, up))


func _screen(id: String, x: float, y: float, w: float, h: float, part: Rect2, tube := false, tint := Vector3.ZERO) -> void:
	var k: float = FACES[id][1]
	var m := PlaneMesh.new()
	m.orientation = PlaneMesh.FACE_Z
	m.size = Vector2(w, h) * k
	var sm := _sm(SCREEN)
	sm.set_shader_parameter("pic", vp.get_texture())
	var full := Vector2(vp.size)
	sm.set_shader_parameter("rect", Vector4(part.position.x / full.x, part.position.y / full.y, part.size.x / full.x, part.size.y / full.y))
	sm.set_shader_parameter("px", part.size)
	sm.set_shader_parameter("round_", 1.0 if tube else 0.0)
	sm.set_shader_parameter("tint", tint)
	var tr := on(id, x + w * 0.5, y + h * 0.5, 0.0035)
	var mi := _mi(m, sm, null, tr)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screens.append(sm)
	# the frame around it
	if tube:
		var rr := w * k * 0.5
		kit.add(Suit.turned([Vector2(rr * 0.985, -0.003), Vector2(rr * 0.99, 0.004), Vector2(rr * 1.03, 0.0065), Vector2(rr * 1.09, 0.004), Vector2(rr * 1.10, -0.004)], 60), Retro.BAKELITE, Suit.SHELL, tr * Suit.at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
		return
	var hw := w * k * 0.5 + 0.004
	var hh := h * k * 0.5 + 0.004
	for q: Array in [[Vector3(0, hh, 0), Vector3(hw + 0.006, 0.0072, 0.008)], [Vector3(0, -hh, 0), Vector3(hw + 0.006, 0.0072, 0.008)], [Vector3(hw, 0, 0), Vector3(0.0072, hh + 0.006, 0.008)], [Vector3(-hw, 0, 0), Vector3(0.0072, hh + 0.006, 0.008)]]:
		kit.add(Suit.rbox(q[1], 0.005, 2), Retro.BAKELITE, Suit.SHELL, tr * Suit.at(q[0]))
	# the corners of the glass are round: black behind it
	kit.add(Suit.rbox(Vector3(hw, hh, 0.002), 0.001, 1), Color("#141311"), Suit.RUBBER, tr * Suit.at(Vector3(0, 0, -0.003)))


func _toggle(tr: Transform3D, up: bool, tip := Suit.GREY, k: Suit.Kit = null) -> void:
	var kk := k if k else kit
	kk.add(Suit.turned([Vector2(0.001, 0.003), Vector2(0.0062, 0.0026), Vector2(0.0072, 0.0), Vector2(0.0072, -0.002)], 12), Suit.GREY, Suit.METAL, tr * Suit.at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	var b := Basis(Vector3.RIGHT, 0.95 if up else 2.1)
	kk.add(Suit.turned([Vector2(0.001, 0.021), Vector2(0.0034, 0.020), Vector2(0.0036, 0.013), Vector2(0.0021, 0.0), Vector2(0.002, -0.001)], 10), tip, Suit.METAL if tip == Suit.GREY else Suit.SHELL, tr * Transform3D(b, Vector3(0, 0, 0.001)))


## The print on the number keys: little pieces of the panel picture
var _caps := []
func _key_print() -> void:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var id := PackedInt32Array()
	for q: Array in _caps:
		var tr: Transform3D = q[0]
		var c := Vector2(1640 + (int(q[1]) % 6) * 60, 1078 + (int(q[1]) / 6) * 60)
		var o := vs.size()
		for e: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			vs.append(tr * Vector3(e.x * 0.0088, e.y * 0.0078, 0.0))
			ns.append(tr.basis.z.normalized())
			uv.append((c + Vector2(e.x * 27.0, -e.y * 24.0)) / ATLAS)
		id.append_array(PackedInt32Array([o, o + 1, o + 2, o, o + 2, o + 3]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = id
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = panel_vp.get_texture()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.roughness = 0.8
	var mi := _mi(m, sm)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _button(tr: Transform3D, col: Color, w := 0.0085, glow := true, k: Suit.Kit = null) -> void:
	var kk := k if k else kit
	kk.add(Suit.rbox(Vector3(w + 0.0028, 0.0085 + 0.0028, 0.0022), 0.002), Color("#2b2926"), Suit.SHELL, tr)
	kk.add(Suit.rbox(Vector3(w, 0.0085, 0.005), 0.0022, 2), col, Suit.PLASTIC if glow else Suit.RUBBER, tr * Suit.at(Vector3(0, 0, 0.002)))


func _knob(tr: Transform3D, r: float, a: float, k: Suit.Kit = null) -> void:
	var kk := k if k else kit
	kk.add(Suit.turned([Vector2(0.001, 0.014), Vector2(r * 0.8, 0.0138), Vector2(r * 0.88, 0.012), Vector2(r * 0.92, 0.002), Vector2(r * 1.12, 0.0012), Vector2(r * 1.15, 0.0)], 24), Color("#2b2825"), Suit.SHELL, tr * Suit.at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	for i in 14:
		var g := TAU * i / 14.0
		kk.add(Suit.rbox(Vector3(0.0011, 0.0011, 0.0055), 0.0008, 1), Color("#1c1a18"), Suit.RUBBER, tr * Suit.at(Vector3(cos(g) * r * 0.92, sin(g) * r * 0.92, 0.0068)))
	kk.add(Suit.rbox(Vector3(0.0012, r * 0.36, 0.0006), 0.0005, 1), Color("#ffffff"), Suit.GLOW, tr * Transform3D(Basis(Vector3.BACK, a), Vector3(0, 0, 0.0143)) * Suit.at(Vector3(0, r * 0.44, 0)))


func _dash() -> void:
	# pictures of the instruments
	vp = SubViewport.new()
	vp.size = Vector2i(1640, 516)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	hud = CockpitHud.new()
	hud.size = Vector2(vp.size)
	vp.add_child(hud)
	panel_vp = SubViewport.new()
	panel_vp.size = Vector2i(ATLAS)
	panel_vp.disable_3d = true
	panel_vp.transparent_bg = true
	panel_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(panel_vp)
	var art := CockpitPanels.new()
	art.size = ATLAS
	panel_vp.add_child(art)
	var pm := _sm(PANEL_SH)
	pm.set_shader_parameter("pic", panel_vp.get_texture())
	_face("mid", Vector3(0, -0.268, -0.562), Vector3(0, 0.55, 0.835), pm)
	_face("left", Vector3(-0.333, -0.268, -0.480), Vector3(0.446, 0.55, 0.706), pm)
	_face("right", Vector3(0.333, -0.268, -0.480), Vector3(-0.446, 0.55, 0.706), pm)
	_face("desk", Vector3(0, -0.405, -0.405), Vector3(0, 0.97, 0.24), pm)
	_screen("mid", 140, 46, 620, 400, Rect2(0, 0, 800, 516))
	_screen("left", 116, 42, 328, 328, Rect2(800, 0, 420, 420), true)
	_screen("right", 120, 46, 320, 320, Rect2(1220, 0, 420, 420), false, Vector3(0.93, 0.95, 0.86))
	# the glare shield above the instruments: dark, sewn, with a soft edge
	kit.add(Suit.rbox(Vector3(0.245, 0.010, 0.056), 0.010, 3), Color("#4a3d31"), Suit.FABRIC, Suit.at(Vector3(0, -0.148, -0.640), Vector3(-0.16, 0, 0)))
	for sx: float in [-1.0, 1.0]:
		kit.add(Suit.rbox(Vector3(0.175, 0.010, 0.056), 0.010, 3), Color("#4a3d31"), Suit.FABRIC, Suit.at(Vector3(sx * 0.372, -0.148, -0.552), Vector3(-0.16, -sx * 0.56, 0)))
		kit.add(Suit.hose([Vector3(0, -0.139, -0.584), Vector3(sx * 0.215, -0.139, -0.582), Vector3(sx * 0.31, -0.139, -0.527), Vector3(sx * 0.49, -0.139, -0.411)], 0.0085, 8), Color("#3a3029"), Suit.RUBBER)
		# cheeks that close the dashboard to the walls
		var bx := Suit.at(Vector3(sx * 0.505, -0.305, -0.400), Vector3(0, -sx * 0.5, 0))
		kit.add(Suit.rbox(Vector3(0.05, 0.16, 0.15), 0.012, 3), Color("#6c7c7e"), Suit.SHELL, bx)
		kit.add(Suit.rbox(Vector3(0.0515, 0.012, 0.151), 0.006, 2), Suit.ORANGE, Suit.SHELL, bx * Suit.at(Vector3(0, -0.10, 0)))
		# a grab handle, vents and a little lamp on the box
		var ix := -sx * 0.052
		kit.add(Suit.hose([bx * Vector3(ix, 0.10, -0.06), bx * Vector3(ix - sx * 0.030, 0.10, -0.055), bx * Vector3(ix - sx * 0.034, 0.10, 0.0), bx * Vector3(ix - sx * 0.030, 0.10, 0.075), bx * Vector3(ix, 0.10, 0.08)], 0.0072, 10), Suit.GREY, Suit.METAL)
		for i in 6:
			kit.add(Suit.rbox(Vector3(0.0022, 0.0032, 0.048), 0.002, 1), Color("#1f1d1b"), Suit.RUBBER, bx * Suit.at(Vector3(ix, 0.040 - i * 0.0145, 0.045)))
		kit.add(Suit.ball(0.0085, 12, 8), Color("#c2923a") if sx > 0.0 else Color("#64884e"), Suit.PLASTIC, bx * Suit.at(Vector3(ix, 0.030, -0.075), Vector3.ZERO, Vector3(0.6, 1, 1)))
		kit.add(Suit.rbox(Vector3(0.0018, 0.016, 0.026), 0.0015, 1), Retro.RED, Suit.SHELL, bx * Suit.at(Vector3(ix, -0.020, -0.070)))
	kit.add(Suit.rbox(Vector3(0.42, 0.16, 0.10), 0.04, 3), Color("#aba798"), Suit.SHELL, Suit.at(Vector3(0, -0.345, -0.700)))
	kit.add(Suit.rbox(Vector3(0.20, 0.10, 0.05), 0.03, 3), Color("#99958a"), Suit.SHELL, Suit.at(Vector3(0, -0.525, -0.520)))
	# rows of buttons under and beside the screens
	var cols := [Color("#c2923a"), Retro.KEY, Retro.KEY, Color("#64884e"), Retro.KEY, Color("#3f8a84"), Retro.KEY, Color("#b03a2c"), Retro.KEY, Color("#c2923a")]
	for i in 10:
		_button(on("mid", 176 + i * 61, 494, 0.002), cols[i], 0.0105, i in [0, 3, 5, 7])
	for i in 5:
		_button(on("mid", 70, 92 + i * 74, 0.002), Retro.KEY if i != 2 else Color("#3f8a84"), 0.0115, i == 2)
		_toggle(on("mid", 830, 92 + i * 74), i % 2 == 0)
	for i in 3:
		_knob(on("left", 130 + i * 108, 462), 0.0145, 0.7 - i * 1.1)
	for i in 4:
		_toggle(on("left", 52, 100 + i * 72), i != 1)
	for j in 3:
		for i in 4:
			var kt := on("right", 170 + i * 62, 420 + j * 46, 0.002)
			_button(kt, Retro.KEY, 0.0095, false)
			_caps.append([kt * Suit.at(Vector3(0, 0, 0.0074)), j * 4 + i])
	for i in 4:
		_button(on("right", 508, 100 + i * 72, 0.002), [Color("#64884e"), Color("#64884e"), Color("#c2923a"), Retro.KEY][i], 0.0105, i < 3)
	_key_print()
	_desk()


func _desk() -> void:
	# --- the launch button under its cover
	var tr := on("desk", 716, 200)
	kit.add(Suit.rbox(Vector3(0.050, 0.046, 0.006), 0.005, 2), Color("#b98a2c"), Suit.SHELL, tr)
	kit.add(Suit.turned([Vector2(0.030, 0.010), Vector2(0.034, 0.012), Vector2(0.037, 0.010), Vector2(0.038, 0.0)], 30), Suit.GREY, Suit.METAL, tr * Suit.at(Vector3(0, 0, 0.004), Vector3(PI * 0.5, 0, 0)))
	launch_b = _node(Vector3.ZERO)
	launch_b.transform = tr
	var b := Suit.Kit.new()
	b.add(Suit.turned([Vector2(0.001, 0.0225), Vector2(0.016, 0.0215), Vector2(0.0255, 0.0175), Vector2(0.0275, 0.012), Vector2(0.0278, 0.004)], 30), Color("#a8281a"), Suit.PLASTIC, Suit.at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	_mi(b.mesh(), mat, launch_b)
	_ctl("launch", launch_b, Vector3(0, 0, 0.026), 0.062, "Launch")
	cover = _node(Vector3.ZERO)
	cover.transform = tr * Transform3D(Basis.IDENTITY, Vector3(0, 0.044, 0.006))
	var gl := StandardMaterial3D.new()
	gl.albedo_color = Color(1.0, 0.55, 0.45, 0.20)
	gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gl.roughness = 0.08
	gl.metallic_specular = 0.8
	gl.rim_enabled = true
	gl.rim = 0.6
	var gc := _mi(Suit.rbox(Vector3(0.042, 0.040, 0.016), 0.008, 3), gl, cover, Suit.at(Vector3(0, -0.042, 0.016)))
	gc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ck := Suit.Kit.new()
	ck.add(Suit.hose([Vector3(-0.043, 0, 0.002), Vector3(0.043, 0, 0.002)], 0.004, 8), Suit.GREY, Suit.METAL)
	for sx: float in [-1.0, 1.0]:
		ck.add(Suit.hose([Vector3(sx * 0.043, 0.0, 0.003), Vector3(sx * 0.043, -0.004, 0.030), Vector3(sx * 0.043, -0.080, 0.030), Vector3(sx * 0.043, -0.083, 0.004)], 0.0026, 6), Suit.GREY, Suit.METAL)
	_mi(ck.mesh(), mat, cover)
	# --- where to: a heavy dial
	var dt := on("desk", 470, 196)
	kit.add(Suit.turned([Vector2(0.034, 0.004), Vector2(0.041, 0.003), Vector2(0.043, 0.0)], 30), Suit.GREY, Suit.METAL, dt * Suit.at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	dial = _node(Vector3.ZERO)
	dial.transform = dt
	var dk := Suit.Kit.new()
	dk.add(Suit.turned([Vector2(0.001, 0.024), Vector2(0.022, 0.0235), Vector2(0.026, 0.021), Vector2(0.027, 0.006), Vector2(0.031, 0.003), Vector2(0.031, 0.0)], 30), Color("#2b2825"), Suit.SHELL, Suit.at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	for i in 18:
		var g := TAU * i / 18.0
		dk.add(Suit.rbox(Vector3(0.0016, 0.0016, 0.008), 0.001, 1), Suit.DARK, Suit.RUBBER, Suit.at(Vector3(cos(g) * 0.0272, sin(g) * 0.0272, 0.013)))
	dk.add(Suit.rbox(Vector3(0.0022, 0.009, 0.001), 0.0008, 1), Color("#e6d9b8"), Suit.PLASTIC, Suit.at(Vector3(0, 0.014, 0.0242)))
	_mi(dk.mesh(), mat, dial)
	_ctl("dest", dial, Vector3(0, -0.01, 0.026), 0.052, "Choose where to fly")
	# --- switches you can use
	_live_button("lab", on("desk", 330, 120), Color("#b03a2c"), 0.021, "Fusion lab", 0.034)
	_live_button("wiper", on("desk", 330, 208), Color("#3f8a84"), 0.021, "Wiper", 0.034)
	_live_button("lights", on("desk", 330, 296), Color("#c79a38"), 0.021, "Cabin light", 0.034)
	_live_button("radio", on("desk", 596, 314), Color("#64884e"), 0.019, "Call the ship", 0.030)
	# --- left stick, right throttle
	var st := on("desk", 104, 236)
	kit.add(Suit.rbox(Vector3(0.036, 0.036, 0.007), 0.006, 2), Color("#8f8c81"), Suit.SHELL, st)
	kit.add(Suit.turned([Vector2(0.010, 0.030), Vector2(0.017, 0.022), Vector2(0.014, 0.018), Vector2(0.022, 0.012), Vector2(0.019, 0.008), Vector2(0.029, 0.0)], 20), Suit.DARK, Suit.RUBBER, st * Suit.at(Vector3(0, 0, 0.006), Vector3(PI * 0.5, 0, 0)))
	kit.add(Suit.hose([st * Vector3(0, 0, 0.03), st * Vector3(0, 0.004, 0.055), st * Vector3(0, 0.000, 0.085), st * Vector3(0, -0.012, 0.112)], 0.0125, 12), Color("#282522"), Suit.RUBBER)
	kit.add(Suit.ball(0.0145, 12, 8), Color("#282522"), Suit.RUBBER, Suit.at(st * Vector3(0, -0.013, 0.114)))
	kit.add(Suit.ball(0.0052, 8, 6), Color("#b03020"), Suit.PLASTIC, Suit.at(st * Vector3(0, -0.012, 0.128)))
	var tt := on("desk", 934, 236)
	kit.add(Suit.rbox(Vector3(0.034, 0.072, 0.007), 0.006, 2), Color("#8f8c81"), Suit.SHELL, tt)
	kit.add(Suit.rbox(Vector3(0.006, 0.060, 0.0082), 0.004, 2), Color("#171513"), Suit.RUBBER, tt)
	throttle = _node(Vector3.ZERO)
	throttle.transform = tt * Transform3D(Basis.IDENTITY, Vector3(0, -0.035, 0))
	var tk := Suit.Kit.new()
	tk.add(Suit.hose([Vector3(0, 0, 0.0), Vector3(0, 0, 0.055)], 0.005, 8), Suit.GREY, Suit.METAL)
	tk.add(Suit.rbox(Vector3(0.027, 0.012, 0.012), 0.010, 3), Suit.ORANGE, Suit.SHELL, Suit.at(Vector3(0, 0, 0.062)))
	_mi(tk.mesh(), mat, throttle)


func _live_button(id: String, tr: Transform3D, col: Color, r: float, label: String, reach: float) -> void:
	var n := _node(Vector3.ZERO)
	n.transform = tr
	kit.add(Suit.turned([Vector2(r * 0.86, 0.006), Vector2(r * 1.05, 0.0065), Vector2(r * 1.14, 0.004), Vector2(r * 1.16, 0.0)], 26), Suit.GREY, Suit.METAL, tr * Suit.at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	var k := Suit.Kit.new()
	k.add(Suit.turned([Vector2(0.001, 0.0125), Vector2(r * 0.6, 0.012), Vector2(r * 0.8, 0.010), Vector2(r * 0.84, 0.004), Vector2(r * 0.84, 0.0)], 26), col, Suit.PLASTIC, Suit.at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	_mi(k.mesh(), mat, n)
	_ctl(id, n, Vector3(0, 0, 0.014), reach, label)


func _overhead() -> void:
	var pm := _sm(PANEL_SH)
	pm.set_shader_parameter("pic", panel_vp.get_texture())
	_face("top", Vector3(0, 0.385, -0.235), Vector3(0, -0.78, 0.62), pm)
	for j in 3:
		for i in 12:
			var tr := on("top", 96 + i * 73.5, 108 + j * 118)
			if (i + j * 5) % 7 == 3:
				_button(tr * Suit.at(Vector3(0, 0, 0.002)), [Color("#c2923a"), Color("#64884e"), Color("#b03a2c")][j], 0.0095)
			else:
				_toggle(tr, (i * 7 + j * 3) % 4 != 0, Suit.GREY if (i + j) % 5 != 0 else Suit.ORANGE)
	# guards between the switches, so that nobody hits them with a sleeve
	for j in 3:
		for i in 13:
			if i % 3 == 0:
				var g := on("top", 59 + i * 73.5, 108 + j * 118)
				kit.add(Suit.hose([g * Vector3(0, 0.016, 0), g * Vector3(0, 0.012, 0.019), g * Vector3(0, -0.012, 0.019), g * Vector3(0, -0.016, 0)], 0.0021, 6), Suit.GREY, Suit.METAL)
	# rails to hold on to
	for sx: float in [-1.0, 1.0]:
		kit.add(Suit.hose([pt(sx * 88.0, 60.0, 0.0), pt(sx * 90.0, 60.0, 0.045), pt(sx * 98.0, 60.5, 0.052), pt(sx * 112.0, 60.5, 0.052), pt(sx * 120.0, 60.0, 0.045), pt(sx * 122.0, 60.0, 0.0)], 0.010, 10), Suit.ORANGE, Suit.SHELL)
	# reading lamps
	for sx: float in [-1.0, 1.0]:
		kit.add(Suit.turned([Vector2(0.001, 0.02), Vector2(0.022, 0.018), Vector2(0.026, 0.0), Vector2(0.024, -0.012), Vector2(0.019, -0.013)], 20), Color("#b9b5a7"), Suit.SHELL, Suit.at(Vector3(sx * 0.17, 0.425, -0.06)))
		kit.add(Suit.ball(0.0185, 12, 8), Color("#e8c48c"), Suit.GLOW, Suit.at(Vector3(sx * 0.17, 0.412, -0.06), Vector3.ZERO, Vector3(1, 0.35, 1)))


func _seat() -> void:
	var s := Transform3D(Basis.IDENTITY, LOW)
	var cu := Color("#96742f")            # mustard cloth
	kit.add(Suit.rbox(Vector3(0.20, 0.035, 0.18), 0.032, 3), cu, Suit.FABRIC, s * Suit.at(Vector3(0, -0.515, 0.00), Vector3(0.06, 0, 0)))
	for sx: float in [-1.0, 1.0]:
		kit.add(Suit.rbox(Vector3(0.028, 0.045, 0.19), 0.026, 3), Color("#37302a"), Suit.RUBBER, s * Suit.at(Vector3(sx * 0.205, -0.500, 0.00), Vector3(0.06, 0, 0)))
		kit.add(Suit.rbox(Vector3(0.022, 0.012, 0.13), 0.011, 3), Color("#37302a"), Suit.RUBBER, s * Suit.at(Vector3(sx * 0.285, -0.355, 0.04)))
		kit.add(Suit.hose([Vector3(sx * 0.285, -0.365, 0.06), Vector3(sx * 0.285, -0.48, 0.10), Vector3(sx * 0.25, -0.56, 0.10)], 0.011, 8), Suit.GREY, Suit.METAL, s)
	kit.add(Suit.rbox(Vector3(0.18, 0.24, 0.04), 0.038, 3), cu, Suit.FABRIC, s * Suit.at(Vector3(0, -0.27, 0.25), Vector3(-0.12, 0, 0)))
	kit.add(Suit.rbox(Vector3(0.085, 0.055, 0.032), 0.031, 3), Color("#37302a"), Suit.RUBBER, s * Suit.at(Vector3(0, 0.035, 0.29), Vector3(-0.12, 0, 0)))
	kit.add(Suit.turned([Vector2(0.05, 0.05), Vector2(0.07, 0.0), Vector2(0.12, -0.05)], 20), Suit.DARK, Suit.SHELL, s * Suit.at(Vector3(0, -0.60, 0.02)))


# ------------------------------------------------------------------ the personal things
func _things() -> void:
	# --- the wiper, outside at the foot of the window
	var wp := pt(0.0, FOOT + 1.5, -0.045)
	wiper = _node(wp)
	var wn := wall_n(dir(0.0, FOOT + 14.0))
	wiper.basis = Basis.looking_at(wn, Vector3.UP)
	var wk := Suit.Kit.new()
	wk.add(Suit.turned([Vector2(0.001, 0.012), Vector2(0.012, 0.010), Vector2(0.014, -0.004)], 14), Suit.GREY, Suit.METAL, Suit.at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	var arm := []
	var blade := []
	for i in 9:
		var a := FOOT + 1.5 + 36.0 * i / 8.0
		arm.append(wiper.basis.inverse() * (pt(0.0, a, -0.040) - wp))
		if i > 1:
			blade.append(wiper.basis.inverse() * (pt(0.0, a, -0.026) - wp))
	wk.add(Suit.hose(arm, 0.0048, 6), Suit.DARK, Suit.METAL)
	wk.add(Suit.hose(blade, 0.0042, 6, 1.0), Color("#1a1816"), Suit.RUBBER)
	_mi(wk.mesh(), mat, wiper)
	wiper.set_meta("rest", wiper.basis)
	wiper.set_meta("n", wn)
	# --- the little fan on the left bar
	var fp0 := pt(-31.0, 16.0, 0.035)
	fan = _node(fp0)
	fan.basis = Basis.looking_at(fp0 * 0.9, Vector3.UP)
	var fk := Suit.Kit.new()
	fk.add(Suit.ball(0.009, 12, 8), Color("#b9532c"), Suit.SHELL)
	for i in 3:
		var g := TAU * i / 3.0
		fk.add(Suit.rbox(Vector3(0.013, 0.024, 0.0014), 0.0014, 2), Color("#b9532c"), Suit.SHELL, Transform3D(Basis(Vector3.BACK, g), Vector3.ZERO) * Suit.at(Vector3(0, 0.028, 0), Vector3(0, 0.45, 0)))
	_mi(fk.mesh(), mat, fan)
	var ft := Transform3D(Basis.looking_at(fp0 * 0.9, Vector3.UP), fp0)
	for i in 8:
		var g2 := TAU * i / 8.0
		kit.add(Suit.hose([ft * Vector3(0, 0, -0.016), ft * Vector3(cos(g2) * 0.03, sin(g2) * 0.03, -0.018), ft * Vector3(cos(g2) * 0.060, sin(g2) * 0.060, 0.0)], 0.0011, 5), Suit.GREY, Suit.METAL)
	kit.add(CMesh.ring(0.058, 0.062, 30), Color("#b9532c"), Suit.SHELL, ft * Suit.at(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)))
	kit.add(Suit.turned([Vector2(0.001, 0.02), Vector2(0.013, 0.018), Vector2(0.015, -0.008), Vector2(0.001, -0.01)], 14), Suit.DARK, Suit.SHELL, ft * Suit.at(Vector3(0, 0, -0.024), Vector3(-PI * 0.5, 0, 0)))
	_ctl("fan", fan, Vector3.ZERO, 0.062, "Fan")
	# --- the horn: pull the cord
	cord = _node(Vector3(-0.135, 0.285, -0.44))
	var ck := Suit.Kit.new()
	ck.add(Suit.hose([Vector3(0, 0.13, 0), Vector3(0.002, 0.06, 0), Vector3(0, 0.0, 0)], 0.0022, 6), Color("#b7a77f"), Suit.FABRIC)
	ck.add(Suit.turned([Vector2(0.001, 0.0), Vector2(0.007, -0.002), Vector2(0.010, -0.012), Vector2(0.0125, -0.030), Vector2(0.009, -0.038), Vector2(0.001, -0.040)], 16), Color("#b5482a"), Suit.SHELL)
	_mi(ck.mesh(), mat, cord)
	_ctl("horn", cord, Vector3(0, -0.02, 0.008), 0.045, "Horn")
	# --- Pip on the string
	pip_line = MeshInstance3D.new()
	pip_line.mesh = Suit.hose([Vector3.ZERO, Vector3(0, -0.5, 0), Vector3(0, -1, 0)], 0.0011, 5)
	pip_line.material_override = WorldProps.std(Color("#d8c9a8"), 0.9)
	add_child(pip_line)
	pip = _node(Vector3.ZERO)
	_plush(pip)
	_ctl("pip", pip, Vector3.ZERO, 0.045, "Pip")
	# --- a cactus in a cup: the only plant on board
	var cp := Vector3(0.335, -0.134, -0.555)
	kit.add(Suit.turned([Vector2(0.018, 0.034), Vector2(0.0225, 0.034), Vector2(0.0205, 0.0), Vector2(0.0165, -0.006), Vector2(0.001, -0.006)], 20), Color("#b5482a"), Suit.SHELL, Suit.at(cp))
	kit.add(Suit.ball(0.0185, 14, 8), Color("#4a3a2c"), Suit.FABRIC, Suit.at(cp + Vector3(0, 0.030, 0), Vector3.ZERO, Vector3(1, 0.3, 1)))
	kit.add(Suit.turned([Vector2(0.001, 0.062), Vector2(0.010, 0.058), Vector2(0.0155, 0.042), Vector2(0.0165, 0.020), Vector2(0.012, 0.0)], 14), Color("#4d8a45"), Suit.FABRIC, Suit.at(cp + Vector3(0, 0.030, 0)))
	kit.add(Suit.ball(0.0085, 10, 8), Color("#589a4e"), Suit.FABRIC, Suit.at(cp + Vector3(0.017, 0.070, 0.0), Vector3.ZERO, Vector3(0.9, 1.4, 0.9)))
	kit.add(Suit.ball(0.0055, 8, 6), Color("#c9788a"), Suit.SHELL, Suit.at(cp + Vector3(0.001, 0.094, 0.002)))
	for i in 26:
		var a3 := i * 2.4
		var y3 := 0.034 + 0.052 * fmod(i * 0.37, 1.0)
		var dv := Vector3(cos(a3), 0.25, sin(a3))
		var q := cp + Vector3(cos(a3) * 0.0150, y3, sin(a3) * 0.0150)
		kit.add(Suit.hose([q, q + dv * 0.007], 0.0005, 3), Color("#e8e2cc"), Suit.SHELL)
	# --- sticky notes
	_note("DON'T PET\nTHE BOARS", Color("#dcc57e"), on("right", 512, 398, 0.002), 0.08)
	_note("water\nKevin!", Color("#d6ab9d"), on("left", 470, 420, 0.002), -0.10)
	# --- the rack behind the seat: every animal on board shines in its orb
	for i in 6:
		var yw := 152.0 + (i % 3) * 13.0
		var pi4 := 6.0 - (i / 3) * 17.0
		var p := pt(yw, pi4, 0.050)
		var nn := wall_n(dir(yw, pi4))
		var bt := Transform3D(Basis.looking_at(-nn, Vector3.UP), p)
		kit.add(CMesh.ring(0.036, 0.044, 24), Suit.GREY, Suit.METAL, bt * Suit.at(Vector3(0, 0, -0.012), Vector3(PI * 0.5, 0, 0)))
		kit.add(Suit.rbox(Vector3(0.05, 0.05, 0.008), 0.008, 2), Color("#9b978b"), Suit.SHELL, bt * Suit.at(Vector3(0, 0, -0.040)))
		var o := _mi(Suit.ball(0.036, 20, 14), WorldProps.std(Color("#1f1d1a"), 0.3), null, bt)
		orb_nodes.append(o)
	# --- luggage net on the left wall behind you
	for i in 3:
		var p2 := pt(-150.0 + i * 13.0, -12.0 + (i % 2) * 5.0, 0.07)
		kit.add(Suit.rbox(Vector3(0.07, 0.05, 0.05), 0.022, 3), [Color("#7d8768"), Color("#a6824c"), Color("#7c888c")][i], Suit.FABRIC, Suit.at(p2, Vector3(0.1 * i, 0.5 - i * 0.2, 0.05)))
		kit.add(Suit.rbox(Vector3(0.012, 0.052, 0.052), 0.004), Suit.DARK, Suit.RUBBER, Suit.at(p2, Vector3(0.1 * i, 0.5 - i * 0.2, 0.05)))
	# --- fire extinguisher at the door
	var ex := pt(76.0, -40.0, 0.055)
	kit.add(Suit.turned([Vector2(0.001, 0.105), Vector2(0.012, 0.10), Vector2(0.013, 0.085), Vector2(0.033, 0.070), Vector2(0.036, 0.055), Vector2(0.036, -0.09), Vector2(0.030, -0.10), Vector2(0.001, -0.101)], 22), Retro.RED, Suit.SHELL, Suit.at(ex))
	kit.add(Suit.rbox(Vector3(0.010, 0.008, 0.026), 0.004), Suit.DARK, Suit.METAL, Suit.at(ex + Vector3(0, 0.112, 0.008)))
	kit.add(Suit.hose([ex + Vector3(0, 0.10, 0.012), ex + Vector3(-0.03, 0.08, 0.036), ex + Vector3(-0.038, 0.0, 0.034), ex + Vector3(-0.034, -0.05, 0.030)], 0.006, 8), Suit.DARK, Suit.RUBBER)
	kit.add(Suit.turned([Vector2(0.0372, 0.02), Vector2(0.0376, 0.018), Vector2(0.0376, -0.03), Vector2(0.0372, -0.032)], 22), Color("#e6e0d0"), Suit.SHELL, Suit.at(ex))
	_patches()


func _note(text: String, col: Color, at: Transform3D, turn: float) -> void:
	var q := PlaneMesh.new()
	q.orientation = PlaneMesh.FACE_Z
	q.size = Vector2(0.040, 0.040)
	var m := StandardMaterial3D.new()
	m.albedo_color = col.darkened(0.12)
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.ao_enabled = false
	var tr := at * Transform3D(Basis(Vector3.BACK, turn) * Basis(Vector3.RIGHT, -0.10), Vector3(0, 0, 0.0025))
	_mi(q, m, null, tr)
	var l := Label3D.new()
	l.text = text
	l.font = UI.head_font()
	l.font_size = 44
	l.pixel_size = 0.00012
	l.modulate = Color("#2a2a38")
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.line_spacing = -6
	l.transform = tr * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0006))
	add_child(l)


## A mission patch on the wall for every planet you freed
func _patches() -> void:
	for i in 8:
		var yw := -88.0 - (i % 4) * 12.5
		var pi5 := -5.5 - (i / 4) * 13.0
		if i >= 4:
			yw -= 4.0
		var d := dir(yw, pi5)
		var n := wall_n(d)
		var q := PlaneMesh.new()
		q.orientation = PlaneMesh.FACE_Z
		q.size = Vector2.ONE * 0.092
		var m := StandardMaterial3D.new()
		m.albedo_texture = panel_vp.get_texture()
		m.uv1_scale = Vector3(200.0 / ATLAS.x, 200.0 / ATLAS.y, 1)
		m.uv1_offset = Vector3(i * 200.0 / ATLAS.x, 1040.0 / ATLAS.y, 0)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.roughness = 0.9
		var mi := _mi(q, m, null, Transform3D(Basis.looking_at(-n, Vector3.UP), on_wall(d) + n * 0.014))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Pip: a small sewn unicorn
static func _plush(n: Node3D) -> void:
	var k := Suit.Kit.new()
	var w := Color("#ece6dc")
	var F := Suit.FABRIC
	k.add(Suit.ball(1.0, 18, 12), w, F, Suit.at(Vector3(0, -0.022, 0), Vector3(0.1, 0, 0), Vector3(0.0155, 0.0165, 0.021)))
	k.add(Suit.ball(1.0, 18, 12), w, F, Suit.at(Vector3(0, 0.006, 0.013), Vector3(0.25, 0, 0), Vector3(0.0145, 0.0140, 0.0150)))
	k.add(Suit.ball(1.0, 14, 10), Color("#d9a5a4"), F, Suit.at(Vector3(0, 0.0015, 0.0265), Vector3.ZERO, Vector3(0.0088, 0.0072, 0.0075)))
	k.add(Suit.turned([Vector2(0.0002, 0.021), Vector2(0.0018, 0.012), Vector2(0.0024, 0.008), Vector2(0.0030, 0.004), Vector2(0.0036, 0.0)], 12), Color("#d9a94e"), Suit.METAL, Suit.at(Vector3(0, 0.0185, 0.017), Vector3(0.45, 0, 0)))
	for sx: float in [-1.0, 1.0]:
		k.add(Suit.ball(1.0, 10, 8), w, F, Suit.at(Vector3(sx * 0.0095, 0.019, 0.008), Vector3(0, 0, -sx * 0.5), Vector3(0.0036, 0.0075, 0.0026)))
		k.add(Suit.ball(0.0021, 10, 8), Color("#15161c"), Suit.SHELL, Suit.at(Vector3(sx * 0.0078, 0.0075, 0.0252)))
		k.add(Suit.ball(0.0007, 6, 4), Color.WHITE, Suit.GLOW, Suit.at(Vector3(sx * 0.0072, 0.0085, 0.0270)))
		for z: float in [-0.012, 0.010]:
			k.add(Suit.ball(1.0, 12, 8), w, F, Suit.at(Vector3(sx * 0.0088, -0.037, z), Vector3(-z * 14.0, 0, sx * 0.18), Vector3(0.0062, 0.0112, 0.0062)))
			k.add(Suit.ball(1.0, 10, 6), Color("#d9a441"), F, Suit.at(Vector3(sx * 0.0106, -0.0465, z * 1.25), Vector3.ZERO, Vector3(0.0060, 0.0034, 0.0060)))
	var hair := [Color("#cc7a86"), Color("#cf9450"), Color("#dcc884"), Color("#8fb088"), Color("#7ea2b8"), Color("#9a8cb0")]
	for i in 6:
		var a := -0.2 + i * 0.42
		k.add(Suit.ball(1.0, 10, 8), hair[i], F, Suit.at(Vector3(0.0012 * (i % 2 * 2 - 1), 0.0215 - i * 0.0062 - 0.002 * i * 0.3, 0.0085 - sin(a) * 0.0125), Vector3(a, 0, 0), Vector3(0.0044, 0.0056, 0.0062)))
		k.add(Suit.ball(1.0, 8, 6), hair[i], F, Suit.at(Vector3((i - 2.5) * 0.0011, -0.020 - i * 0.0035, -0.0215 - sin(i * 0.6) * 0.005), Vector3(0.5, 0, 0), Vector3(0.0030, 0.0050, 0.0034)))
	var m := Suit.make_mat()
	m.set_shader_parameter("indoor", 0.7)
	var mi := MeshInstance3D.new()
	mi.mesh = k.mesh()
	mi.material_override = m
	mi.scale = Vector3.ONE * 1.15
	n.add_child(mi)


# ------------------------------------------------------------------ the pilot and the lamps
func _pilot() -> void:
	suit = Suit.new()
	add_child(suit)
	suit.build()
	suit.rotation.y = PI
	suit.position = Vector3(0, -0.455 - Suit.L_LEG, 0.045) + LOW
	suit.set_first(true)
	for m: MeshInstance3D in suit.trunk:      # (sitting you look down at your chest and your lap)
		m.visible = true
	for m: ShaderMaterial in [suit.mat, suit.mat_l, suit.mat_r, suit.mat_s, suit.boots]:
		m.set_shader_parameter("indoor", 0.9)
	suit.seat_pose()


func _lamp(p: Vector3, col: Color, e: float, r: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = p
	l.light_color = col
	l.light_energy = e
	l.omni_range = r * S
	l.omni_attenuation = 1.3
	l.light_specular = 0.25
	l.light_cull_mask = CABIN
	l.set_meta("e", e)
	add_child(l)
	return l


func _lamps() -> void:
	lights = [
		_lamp(Vector3(0.0, 0.33, 0.02), Color("#ffe2b8"), 0.72, 1.2),
		_lamp(Vector3(0.0, -0.15, -0.40), Color("#cfe0b4"), 0.20, 0.55),
		_lamp(Vector3(-0.33, 0.02, 0.38), Color("#ffb070"), 0.30, 0.75),
	]
	alarm = _lamp(Vector3(0.22, 0.30, -0.30), Color("#ff2a18"), 0.0, 1.3)


# ================================================================== using it
## What you look at (index into controls)
func aim(cam: Camera3D) -> int:
	var o := cam.global_position
	var d := -cam.global_basis.z
	var best := -1
	var bs := 1e9
	for i in controls.size():
		var c: Array = controls[i]
		var n: Node3D = c[1]
		var p := n.global_transform * (c[2] as Vector3)
		var v := p - o
		var along := v.dot(d)
		if along < 0.02:
			continue
		var off := (v - d * along).length() / S
		if off < float(c[3]) and off / float(c[3]) < bs:
			bs = off / float(c[3])
			best = i
	return best


func index_of(id: String) -> int:
	for i in controls.size():
		if str(controls[i][0]) == id:
			return i
	return -1


## The nearer hand reaches out and presses it; `pressed` follows when the finger is there
func press(i: int) -> void:
	if i < 0:
		return
	var c: Array = controls[i]
	var p := global_transform.affine_inverse() * ((c[1] as Node3D).global_transform * (c[2] as Vector3))
	var h := 1 if p.x > -0.02 else 0
	reach_p[h] = p
	reach_t[h] = 0.0
	var id := str(c[0])
	get_tree().create_timer(0.24).timeout.connect(func() -> void:
		if not is_inside_tree():
			return
		press_node = c[1] if not id in ["pip", "horn", "door", "fan"] else null
		press_t = 0.0
		pressed.emit(id))


func set_cargo(cols: Array) -> void:
	for i in orb_nodes.size():
		var mi: MeshInstance3D = orb_nodes[i]
		if i < cols.size():
			mi.material_override = WorldProps.std((cols[i] as Color).lerp(Color.WHITE, 0.15), 0.12, 0.0, cols[i], 0.7)
		else:
			mi.material_override = WorldProps.std(Color("#1f1d1a"), 0.25)


## weather on the glass and the light outside
func outside(sun: Vector3, sun_col: Color, day: float, rain: float, frost: float, dust: Color, heat: float) -> void:
	sun_dir = sun
	var l := (global_basis.orthonormalized().inverse() * sun).normalized()
	for m: ShaderMaterial in [glass_m, glass_dm]:
		m.set_shader_parameter("sun_l", l)
		m.set_shader_parameter("sun_c", sun_col)
		m.set_shader_parameter("day", day)
		m.set_shader_parameter("rain", rain)
		m.set_shader_parameter("frost", frost)
		m.set_shader_parameter("dust", dust)
		m.set_shader_parameter("heat", heat)


## Flying into clouds (Dec 25)
func in_cloud(col: Color, a: float) -> void:
	for m: ShaderMaterial in [glass_m, glass_dm]:
		m.set_shader_parameter("cloud", Color(col, a))


func wipe() -> void:
	if wipe_t < 0.0:
		wipe_t = 0.0


## Where the eyes are (global)
func eye() -> Transform3D:
	var b := Basis.from_euler(Vector3(look.y, look.x, 0), EULER_ORDER_YXZ)
	# turning the head moves the eyes a little, looking down moves them forward over the chest
	var p := Vector3(-sin(look.x) * 0.055, EYE_UP * smoothstep(0.0, 1.0, sit), 0.03 - 0.055 * cos(look.x))
	# looking behind you, you lean past the headrest
	var back := smoothstep(1.7, 2.6, absf(look.x))
	p += Vector3(-signf(look.x) * 0.20, 0.05, 0.02) * back
	p += Vector3(0, -0.02, -0.07) * smoothstep(0.3, 1.1, -look.y)
	var sh := Vector3(sin(t * 61.0) + sin(t * 37.0) * 0.6, sin(t * 53.0) + sin(t * 43.0) * 0.6, 0) * shake * 0.004
	return Transform3D(global_basis.orthonormalized() * b * Basis(Vector3.BACK, sin(t * 47.0) * shake * 0.004), global_transform * (p + sh))


func turn(rel: Vector2) -> void:
	look.x = clampf(look.x - rel.x * 0.0028, -2.9, 2.9)
	look.y = clampf(look.y - rel.y * 0.0028, -1.15, 1.05)


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	t += delta
	power = move_toward(power, power_want, delta * 0.8)
	for i in screens.size():
		(screens[i] as ShaderMaterial).set_shader_parameter("on", clampf(power * 1.6 - i * 0.22, 0.0, 1.0))
	# the pictures on the screens change ten times a second - that is enough
	hud.clock += delta
	if hud.clock > 0.1:
		hud.clock = 0.0
		hud.t = t
		hud.queue_redraw()
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	# door
	var dk := smoothstep(0.0, 1.0, door_k)
	door.transform = Transform3D(Basis(Vector3.UP, dk * 1.75), pt(float(DOOR[0]) - float(DOOR[2]), -4.0) + Vector3(0.05, 0, 0) * dk)
	# lamps: the cabin light, dim red light for the night, off
	var lk: Array = [[1.0, 1.0, 1.0], [0.0, 1.0, 0.25], [0.0, 0.7, 0.0]][light_mode]
	for i in 3:
		var l: OmniLight3D = lights[i]
		l.light_energy = lerpf(l.light_energy, float(l.get_meta("e")) * float(lk[i]) * (0.35 + 0.65 * power), minf(1.0, delta * 7.0))
	(lights[2] as OmniLight3D).light_color = Color("#ffb070") if light_mode == 0 else Color("#ff4030")
	_moving(delta)
	_pip(delta)
	_hands(delta)


func _moving(delta: float) -> void:
	if wipe_t >= 0.0:
		wipe_t += delta
		clean = maxf(clean, smoothstep(0.2, 1.2, wipe_t))
		var k := sin(wipe_t * 3.6) * smoothstep(0.0, 0.3, wipe_t) * (1.0 - smoothstep(3.0, 3.5, wipe_t))
		wiper.basis = Basis(wiper.get_meta("n") as Vector3, k * 1.25) * (wiper.get_meta("rest") as Basis)
		if wipe_t > 3.5:
			wipe_t = -1.0
	else:
		clean = move_toward(clean, 0.0, delta * 0.02)
	glass_m.set_shader_parameter("clean", clean)
	fan.rotate_object_local(Vector3.BACK, fan_v * delta)
	thr = clampf(thr, 0.0, 1.0)
	var tt := on("desk", 934, 236)
	throttle.transform = tt * Transform3D(Basis(Vector3.RIGHT, 0.45 - thr * 0.9), Vector3(0, -0.034 + thr * 0.068, 0))
	cover_k = move_toward(cover_k, cover_want, delta * 4.0)
	cover.transform = on("desk", 716, 200) * Transform3D(Basis(Vector3.RIGHT, smoothstep(0.0, 1.0, cover_k) * 1.9), Vector3(0, 0.044, 0.006))
	dial.transform = on("desk", 470, 196) * Transform3D(Basis(Vector3.BACK, dial_a), Vector3.ZERO)
	dial_a = lerp_angle(dial_a, dial_want, minf(1.0, delta * 9.0))
	pull = move_toward(pull, 0.0, delta * 1.6)
	cord.position = Vector3(-0.135, 0.285 - 0.045 * smoothstep(0.0, 0.6, pull), -0.44)
	cord.rotation.x = sin(t * 9.0) * 0.12 * pull
	press_t += delta
	if press_node != null and is_instance_valid(press_node):
		var c := press_node.get_child(0) as Node3D
		c.position.z = -0.005 * sin(clampf(press_t / 0.22, 0.0, 1.0) * PI) if press_t < 0.22 else 0.0


var dial_a := 0.0


## Pip hangs, swings with every push of the engine - and floats when you are weightless
func _pip(delta: float) -> void:
	var a := pt(31.0, 34.0, 0.03)
	var ln := 0.125
	var gk := g_vec.length()
	pip_v += g_vec * 1.6 * delta
	pip_v += Vector3(sin(t * 23.0), cos(t * 19.0), sin(t * 29.0)) * shake * 0.22 * delta
	pip_v *= 1.0 - minf(1.0, delta * (0.9 if gk > 0.2 else 0.35))
	if gk < 0.2:
		# drifting: a slow push now and then, held back by the string
		pip_v += Vector3(sin(t * 0.7), 0.35 + sin(t * 0.9 + 1.0) * 0.6, cos(t * 0.6)) * 0.012 * delta
	pip_p += pip_v * delta
	var l := pip_p.length()
	if l > ln:
		var n := pip_p / l
		pip_p = n * ln
		var out := pip_v.dot(n)
		if out > 0.0:
			pip_v -= n * out * 1.15
	# (not through the window)
	var w := a + pip_p
	if w.z < -0.62:
		pip_p.z += -0.62 - w.z
		pip_v.z = absf(pip_v.z) * 0.4
	pip.position = a + pip_p
	var up := (-pip_p).normalized()
	if gk < 0.2:
		pip.rotate(Vector3(0.3, 1.0, 0.2).normalized(), delta * 0.5)
	else:
		var fwd := Vector3(sin(t * 0.4) * 0.5, 0, 1.0)
		var x := up.cross(fwd).normalized()
		var want := Basis(x, up, x.cross(up))
		pip.basis = pip.basis.orthonormalized().slerp(want.orthonormalized(), minf(1.0, delta * 6.0))
	pip.position += up * -0.028
	var top := pip.position + pip.basis.y.normalized() * 0.024
	var d := top - a
	pip_line.transform = Transform3D(Basis(Quaternion(Vector3.DOWN, d.normalized())) * Basis.from_scale(Vector3(1, d.length(), 1)), a)


func poke_pip() -> void:
	pip_v += Vector3(randf_range(-0.3, 0.3), randf_range(0.1, 0.4), -0.5)


func _hands(delta: float) -> void:
	suit.fp.global_transform = Transform3D(global_basis, global_position)
	for i in 2:
		var right := i == 1
		var sx := 1.0 if right else -1.0
		var rest := throttle.position + throttle.basis * Vector3(0, 0, 0.062) if right else (on("desk", 104, 236) * Vector3(0, 0.002, 0.085))
		var dirf := Vector3(-sx * 0.10, -0.12, -1.0).normalized()
		var hand := rest - dirf * 0.075 + Vector3(sx * 0.012, 0.018, 0.0)
		var br := sin(t * 1.7 + i) * 0.0016
		hand.y += br
		hand += Vector3(sin(t * 57.0 + i), sin(t * 49.0), 0) * shake * 0.0022
		var elbow := Vector3(sx * 0.30, -0.36, 0.02) + LOW
		var roll := 0.95
		reach_t[i] = minf(1.0, float(reach_t[i]) + delta / 0.62)
		var x := float(reach_t[i])
		var k := smoothstep(0.0, 0.40, x) * (1.0 - smoothstep(0.55, 1.0, x))
		if k > 0.0:
			var p: Vector3 = reach_p[i]
			var sh := Vector3(sx * 0.19, -0.19, 0.06) + LOW
			var dv := (p - sh).normalized()
			var h2 := p - dv * 0.115
			hand = hand.lerp(h2, k)
			elbow = elbow.lerp(sh.lerp(h2, 0.42) + Vector3(sx * 0.05, -0.08, 0.0), k)
			roll = lerpf(roll, 0.55, k)
		suit.place_arm(right, elbow, hand, roll, 1.12)
		var m := suit.mat_r if right else suit.mat_l
		m.set_shader_parameter("curl", lerpf(0.95, 0.10, k))
		m.set_shader_parameter("curl_i", lerpf(0.75, 0.0, k))
		m.set_shader_parameter("curl_t", lerpf(0.55, 0.3, k))
