// The sand of the opening. The same arithmetic runs on Android (OpenGL ES 2) and on iPhone (Metal).
attribute vec3 aFrom;      // the ring of dust
attribute vec3 aTo;        // the hourglass, or the name
attribute vec4 aSeed;
uniform mat4 uFrom;        // where the ring stands now
uniform vec3 uTo;          // where the shape stands: x, y, z
uniform vec4 uMove;        // progress, time, swirl, order
uniform vec4 uLook;        // alpha, size, heat, jitter
uniform vec4 uEye;         // camera x, y, distance, pixels per unit at distance one
uniform vec4 uScreen;      // width, height, centre x, centre y (pixels, y down)
varying vec4 vColor;       // colour, strength
void main() {
  float p = uMove.x, t = uMove.y, swirl = uMove.z;
  vec3 a = (uFrom * vec4(aFrom, 1.0)).xyz, b = aTo + uTo;
  float late = mix(aSeed.x, clamp(0.5 - a.x * 0.11, 0.0, 1.0), uMove.w);
  float q = clamp(p * 1.65 - late * 0.65, 0.0, 1.0);
  float e = q * q * q * (q * (q * 6.0 - 15.0) + 10.0), k = sin(3.14159 * q);
  vec3 v = mix(a, b, e);
  vec3 w = vec3(sin(v.y * 1.7 + t * 1.3 + aSeed.y * 6.28) + sin(v.z * 2.3 + aSeed.z * 5.0),
                cos(v.x * 1.5 - t * 1.1 + aSeed.z * 6.28) + 0.6 * sin(t + aSeed.x * 9.0),
                sin(v.x * 1.9 + v.y + t + aSeed.w * 6.28));
  v += w * k * swirl * (0.25 + aSeed.w * 0.75);
  float an = k * swirl * 2.2 * (0.4 + aSeed.y), c = cos(an), s = sin(an);
  v = vec3(v.x * c - v.z * s, v.y, v.x * s + v.z * c);
  v += vec3(sin(t * 2.1 + aSeed.x * 40.0), cos(t * 1.7 + aSeed.y * 40.0), sin(t * 1.9 + aSeed.z * 40.0)) * uLook.w;
  float depth = max(0.4, uEye.z - v.z), px = uEye.w / depth;
  float x = uScreen.z + (v.x - uEye.x) * px, y = uScreen.w - (v.y - uEye.y) * px;
  gl_Position = vec4(x / uScreen.x * 2.0 - 1.0, 1.0 - y / uScreen.y * 2.0, 0.0, 1.0);
  float twinkle = 0.55 + 0.45 * sin(t * (3.0 + aSeed.w * 7.0) + aSeed.x * 60.0), big = aSeed.w > 0.985 ? 2.6 : 1.0;
  gl_PointSize = clamp(uLook.y * big * (0.65 + aSeed.z * 0.9) * px * 0.0125, 1.0, 40.0);
  float light = (0.45 + 0.75 * twinkle) * (1.0 + k * 0.6) * uLook.z;
  vec3 gold = mix(vec3(0.93, 0.62, 0.32), vec3(1.0, 0.87, 0.64), min(1.0, aSeed.y * 0.7 + light * 0.3));
  vColor = vec4(mix(gold, vec3(1.0, 0.87, 0.62), e * e * 0.75), min(1.0, light + e * 0.35) * uLook.x);
}
