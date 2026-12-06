#version 330

in vec3 fragNormal;

out vec4 finalColor;

void main() {
    finalColor = vec4(0.5 * normalize(fragNormal) + 0.5, 1.0);
}
