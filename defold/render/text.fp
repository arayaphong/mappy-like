varying highp vec2 glyph_uv;
varying highp vec2 mask_uv;
varying lowp vec4 ink;
uniform lowp sampler2D texture0;
uniform lowp sampler2D visibility;
uniform lowp vec4 masked;

void main()
{
    lowp float a = texture2D(texture0, glyph_uv).a;
    if (masked.x > 0.5) a *= texture2D(visibility, mask_uv).r;
    gl_FragColor = vec4(ink.rgb, ink.a * a);
}
