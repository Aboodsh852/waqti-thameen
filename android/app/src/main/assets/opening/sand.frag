precision mediump float;
varying vec4 vColor;
void main() {
  float a = vColor.a * smoothstep(1.0, 0.15, length(gl_PointCoord - 0.5) * 2.0);
  gl_FragColor = vec4(vColor.rgb * a, a * 0.8);
}
