attribute vec2 aAt;
uniform vec4 uBox;         // left, top, right, bottom in clip space
varying vec2 vAt;
void main() { vAt = aAt; gl_Position = vec4(mix(uBox.x, uBox.z, aAt.x), mix(uBox.y, uBox.w, aAt.y), 0.0, 1.0); }
