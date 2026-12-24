// The overlay rectangles (pause menu), blended the way SDL's software renderer does it, so the
// picture matches the reference exactly (SDL_blendfillrect.c, DRAW_MUL truncates):
//   v = floor(v * (255 - a) / 255) + floor(c * a / 255)
// A GPU blend rounds instead, hence this pass: texture0 is a copy of the picture so far, and the
// rectangles (up to 16, in draw order) come as constants from main/drawlist_renderer.lua.
//   rects[i]  = x0, y0, x1, y1 in picture pixels (top-left origin, x1/y1 excluded)
//   colors[i] = r, g, b, a (0..255);  count.x = number of rectangles
varying mediump vec2 var_texcoord0;

uniform highp sampler2D texture0;
uniform highp vec4 rects[16];
uniform highp vec4 colors[16];
uniform highp vec4 count;
uniform lowp vec4 pass_mode;

void main()
{
    highp vec2 size = vec2(224.0, 288.0);
    highp vec2 p = vec2(floor(gl_FragCoord.x), size.y - 1.0 - floor(gl_FragCoord.y));
    highp vec3 v = floor(texture2D(texture0, gl_FragCoord.xy / size).rgb * 255.0 + 0.5);
    highp float visibility = 1.0;
    for (int i = 0; i < 16; ++i) {
        if (float(i) < count.x) {
            highp vec4 r = rects[i];
            if (p.x >= r.x && p.x < r.z && p.y >= r.y && p.y < r.w) {
                highp vec4 c = colors[i];
                visibility *= 1.0 - c.a / 255.0;
                // +0.001: the exact values are whole or k/255 apart, so this only undoes a
                // division that lands a hair under a whole number.
                v = floor(v * (255.0 - c.a) / 255.0 + 0.001) + floor(c.rgb * c.a / 255.0 + 0.001);
            }
        }
    }
    gl_FragColor = pass_mode.x > 1.5 ? vec4(0.0, 0.0, 0.0, 1.0 - visibility) : vec4(v / 255.0, 1.0);
}
