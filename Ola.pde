// Spiral wave class - implements the linear cellular automaton in spiral form
// Color palette: Pink (#FF4AFD), Orange (#FF7143), Cyan (#31CCFF), Green (#09B63E), Dark Blue (#0250AA)

class Ola {
  float x, y;
  int radio;
  // Color palette in HSB
  float[] paletteHues = {194, 300, 194, 138, 212}; // Cyan, Pink, Cyan (for sprinkles), Green, Dark Blue
  float[] paletteSats = {100, 100, 100, 90, 97};
  float[] paletteBris = {59, 64, 59, 37, 33};
  char[] ring;
  HashMap<String, Character> rules;
  char[] characters;
  int puntosPorAnillo = 250;
  float petals;
  float goldenAngle;
  float goldenVariation;
  
  Ola(float x_, float y_) {
    x = x_;
    y = y_;
    goldenVariation = random(0.85, 1.15);
    goldenAngle = radians(137.50776 * goldenVariation);
    radio = 0;

    characters = new char[states];
    for (int i = 0; i < states; i++) characters[i] = (char)(i + 48);

    ring = new char[puntosPorAnillo];
    for (int i = 0; i < puntosPorAnillo; i++) ring[i] = characters[int(random(states))];

    rules = new HashMap<String, Character>();
    generateRules("", vecindad * 2 + 1);
    petals = random(3, 40);
  }

  void display() {
    float animatedAngle = goldenAngle + 0.05 * sin(millis() * 0.0003);

    for (int i = 0; i < puntosPorAnillo; i++) {
      float angS = i * animatedAngle;
      float angP = map(i, 0, puntosPorAnillo, 0, TWO_PI);
      float spiralOffset = i * cellWidth * 0.03 * goldenVariation;
      float r = radio + spiralOffset;

      float px = x + cos(angS) * r;
      float py = y + sin(angS) * r;

      float g = growthConstraint(angP, r, petals);
      if (random(2) > g) continue;

      // Color distribution using noise for larger chunks (tube TV aesthetic)
      // Use spatial noise based on position and angle for clustering
      float noiseVal = noise(px * 0.01, py * 0.01, angP * 2.0);
      float angleNoise = noise(angP * 4.0, radio * 0.003);
      float combinedNoise = (noiseVal * 0.7 + angleNoise * 0.3);
      
      float hue, sat, bri;
      
      if (combinedNoise < 0.20) {
        // Blue sparkle dots (Cyan - primary) - larger chunks
        hue = paletteHues[0];
        sat = paletteSats[0];
        bri = paletteBris[0] * 2.5; // Brighter, more glowy
      } else if (combinedNoise < 0.40) {
        // Pink sprinkles - medium chunks
        hue = paletteHues[1];
        sat = paletteSats[1];
        bri = paletteBris[1] * 2.3;
      } else if (combinedNoise < 0.60) {
        // Moderate blue (Cyan variation) - larger chunks
        hue = paletteHues[2] + noise(px * 0.02, py * 0.02) * 20 - 10;
        sat = paletteSats[2] * 0.8;
        bri = paletteBris[2] * 2.0;
      } else if (combinedNoise < 0.80) {
        // Green-blue sprinkles - medium chunks
        hue = paletteHues[3];
        sat = paletteSats[3];
        bri = paletteBris[3] * 2.8; // Extra bright for sprinkles
      } else {
        // Dark blue background - larger chunks
        hue = paletteHues[4];
        sat = paletteSats[4];
        bri = paletteBris[4] * 1.8;
      }

      // Always show full color - no monochrome mode
      float h = hue;
      float s = sat;

      float profundidad = map(r, 0, width, 1.0, 0.3) * globalDeep;
      float z = sin((r + i) * 0.05 + millis() * 0.002) * 5;
      // Brighter pixels look "bigger" (tube-TV / pseudo-3D feel)
      float briNorm = constrain(bri / 100.0, 0, 1);
      float sizeBoost = 0.65 + 1.35 * briNorm;
      float size3D = (cellWidth * profundidad * 3 + z * 0.4) * sizeBoost;

      // Multi-layer glow for halo effect with increased size and transparency
      // Outer atmospheric glow - very large and transparent
      fill(h, s * 0.4, bri * 1.6, 8);
      rect(px - size3D*1.5, py - size3D*1.5, size3D*3.5, size3D*3.5);
      
      // Mid-range glow - creates the halo
      fill(h, s * 0.5, bri * 1.5, 15);
      rect(px - size3D*0.9, py - size3D*0.9, size3D*2.2, size3D*2.2);
      
      // Bright halo ring
      fill(h, s * 0.7, bri * 1.3, 30);
      rect(px - size3D*0.6, py - size3D*0.6, size3D*1.4, size3D*1.4);

      // Inner bright core with strong sparkle variation
      float sparkle = noise(px * 0.05, py * 0.05, millis() * 0.001) * 0.5 + 0.5;
      fill(h, s, bri * sparkle, 95);
      rect(px, py, size3D, size3D);

      puntosGlobales.add(new Punto(px, py, int(combinedNoise * 5), hue, sat, bri));
    }
  }

  void update() {
    char[] newr = new char[puntosPorAnillo];
    for (int i = 0; i < puntosPorAnillo; i++) {
      String str = "";
      for (int dx = -vecindad; dx <= vecindad; dx++) {
        int idx = (i + dx + puntosPorAnillo) % puntosPorAnillo;
        str += ring[idx];
      }
      newr[i] = rules.get(str);
    }
    arrayCopy(newr, ring);
    radio += cellWidth;
  }

  void generateRules(String str, int l) {
    if (l == 0) {
      rules.put(str, characters[int(random(states))]);
      return;
    }
    for (char c : characters) generateRules(str + c, l - 1);
  }
}
