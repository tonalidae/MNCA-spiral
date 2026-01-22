// Utility functions

// Growth constraint function for spiral petal shaping
float growthConstraint(float ang, float r, float petals) {
  float petalShape = pow(abs(cos(ang * petals * 0.5)), 1.5);
  float radialDrop = exp(-pow(r / (width * 0.9), 3.0));
  float nx = cos(ang) * r / width;
  float ny = sin(ang) * r / height;
  float noiseField = noise(nx * 3.0, ny * 3.0, millis() * 0.00005);
  return petalShape * radialDrop * (0.8 + 0.2 * noiseField);
}
