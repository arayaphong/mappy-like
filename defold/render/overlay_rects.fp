// The overlay rectangles (pause menu), blended the way SDL's software renderer does it, so the
// picture matches the reference exactly (SDL_blendfillrect.c, DRAW_MUL truncates):
//   v = floor(v * (255 - a) / 255) + floor(c * a / 255)
// A GPU blend rounds instead, hence this pass: texture0 is a copy of the picture so far, and the
// rectangles (up to 16, in draw order) come as constants from main/drawlist_renderer.lua.
//   rects[i]  = x0, y0, x1, y1 in picture pixels (top-left origin, x1/y1 excluded)
//   colors[i] = r, g, b, a (0..255);  count.x = number of rectangles
varying highp vec2 var_texcoord0;

uniform highp sampler2D texture0;
uniform highp vec4 rects[16];
uniform highp vec4 colors[16];
uniform highp vec4 count;

void main()
{
    highp vec2 size = vec2(224.0, 288.0);
    // Rectangles are in logical units, while the source can be 1x or 2x.
    highp vec2 p = floor(vec2(var_texcoord0.x, 1.0 - var_texcoord0.y) * size);
    highp vec3 v = floor(texture2D(texture0, var_texcoord0).rgb * 255.0 + 0.5);
    for (int i = 0; i < 16; ++i) {
        if (float(i) < count.x) {
            highp vec4 r = rects[i];
            if (p.x >= r.x && p.x < r.z && p.y >= r.y && p.y < r.w) {
                highp vec4 c = colors[i];
                // +0.001: the exact values are whole or k/255 apart, so this only undoes a
                // division that lands a hair under a whole number.
                v = floor(v * (255.0 - c.a) / 255.0 + 0.001) + floor(c.rgb * c.a / 255.0 + 0.001);
            }
        }
    }
    gl_FragColor = vec4(v / 255.0, 1.0);
}
