varying highp vec2 var_texcoord0;
varying lowp vec4 var_color;
uniform lowp sampler2D texture0;
uniform lowp vec4 pass_mode;

void main()
{
    bool text = var_texcoord0.x < 0.0;
    // In the visibility pass a glyph opens its cell. Later sprites cover it.
    if (pass_mode.x > 1.5) {
        if (text) gl_FragColor = vec4(1.0);
        else gl_FragColor = vec4(0.0, 0.0, 0.0, texture2D(texture0, var_texcoord0).a * var_color.a);
    } else {
        if (text && pass_mode.x > 0.5) discard;
        gl_FragColor = texture2D(texture0, var_texcoord0 + vec2(text ? 1.0 : 0.0, 0.0)) * var_color;
    }
}
