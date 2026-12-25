precision mediump float;
varying vec2 vAt;
uniform sampler2D uPicture;
uniform vec4 uTint;        // colour, and 1 when the picture is only a mask of light
void main() { vec4 c = texture2D(uPicture, vAt); gl_FragColor = vec4(mix(c.rgb, vec3(c.a), uTint.a) * uTint.rgb, mix(1.0, c.a * uTint.r * 0.75, uTint.a)); }
