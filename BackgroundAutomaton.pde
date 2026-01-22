// Background cellular automaton (Conway-like)

// Grid data
int cols, rows;

float[][] grid;
float[][] next;
float[][] hueGrid;
float[][] satGrid;
float[][] briGrid;

// Smoothed field + edge for blob rendering
float[][] fieldGrid;
float[][] edgeGrid;

// Persistent elevation field for "geography" (slow memory of activity)
float[][] geoGrid;

// Geography tuning
float geoMix = 0.06;        // how fast elevation follows the field
float geoDecay = 0.9965;    // how slowly elevation fades
float geoSatMin = 0.20;     // lowland saturation multiplier
float geoSatMax = 1.05;     // highland saturation multiplier
float geoBriMin = 0.35;     // lowland brightness multiplier
float geoBriMax = 1.20;     // highland brightness multiplier
float geoEdgeLift = 0.18;   // make ridges read as cliffs

// Tube-TV rectangle bloom tuning
float tubeBloomX = 1.45;    // horizontal bloom factor
float tubeBloomY = 0.85;    // vertical bloom factor

// Heat / refractory field: speeds recovery after strong injection
float[][] heatGrid;
float heatGain = 0.55;     // how much injected energy increases heat
float heatDecay = 0.90;    // per-update decay (smaller = faster recovery)
float heatResist = 0.65;   // reduces further injection when already hot

// Cooling while hot (pushes fast toward the calm "stage 2")
float coolLife = 0.12;     // extra life damping when hot
float coolSat = 0.94;      // saturation multiplier at heat=1
float coolBri = 0.92;      // brightness multiplier at heat=1

// Blend amount for injected color (avoid hard-locking to max sat/bri)
float injectColorBlend = 0.45;

// --- Blob / Lenia-style MNCA tuning ---
float blobDiffusion = 0.05;   // slight diffusion = stable blobs, still many individuals
float blobThr = 0.44;         // higher threshold -> smaller cores (more individuals)
float blobSoft = 0.030;       // thinner edge transition
float blobWallBoost = 18;     // slimmer/less dominant membranes

// More individuals + size diversity
float seedChance = 0.020;     // chance per cell to nucleate when conditions allow
float seedLife = 0.18;        // initial life for new seeds
float splitErode = 0.035;     // erodes large blobs at high-curvature edges -> encourages splitting
float sizeVarAmt = 0.22;      // per-cell threshold variation (0..0.4)

// Lenia-ish growth parameters (multi-neighborhood)
float leniaMu = 0.31;         // slightly lower target density -> more pockets
float leniaSigma = 0.060;     // narrower viable band -> smaller structures
float leniaDt = 0.20;         // slightly faster dynamics

// --- MNCA (Multiple-Neighborhood Cellular Automaton) ---
// We use 3 concentric Chebyshev rings: r=1, r=2, r=3..4
IntList nb1Dx = new IntList();
IntList nb1Dy = new IntList();
IntList nb2Dx = new IntList();
IntList nb2Dy = new IntList();
IntList nb3Dx = new IntList();
IntList nb3Dy = new IntList();

// MNCA tuning (density ranges are averages in [0..1])
float mncaMix = 0.35;        // how fast life moves toward the MNCA target
float mncaIdleDecay = 0.992; // extra decay when target is near zero
float mncaFeedGain = 0.006;  // slow reinforcement when target is active

// Birth / survival bands (tuned for organic blobs + filaments)
float b2Lo = 0.18, b2Hi = 0.34, b2K = 0.045;   // mid ring band (r=2)
float b3Lo = 0.09, b3Hi = 0.23, b3K = 0.050;   // far ring band (r=3..4)
float s1Lo = 0.16, s1Hi = 0.58, s1K = 0.060;   // near ring band (r=1)
float s2Lo = 0.10, s2Hi = 0.44, s2K = 0.060;   // mid ring band (r=2)

// Initialize the background automaton grids
void initBackgroundAutomaton() {
  cols = width / cellWidth;
  rows = height / cellHeight;
  grid = new float[cols][rows];
  next = new float[cols][rows];
  hueGrid = new float[cols][rows];
  satGrid = new float[cols][rows];
  briGrid = new float[cols][rows];

  fieldGrid = new float[cols][rows];
  edgeGrid = new float[cols][rows];
  geoGrid = new float[cols][rows];
  heatGrid = new float[cols][rows];

  initMNCAOffsets();
}

// Precompute offset lists for 3 concentric Chebyshev rings:
// r=1 (8 cells), r=2 (16 cells), r=3..4 (56 cells)
void initMNCAOffsets() {
  nb1Dx.clear(); nb1Dy.clear();
  nb2Dx.clear(); nb2Dy.clear();
  nb3Dx.clear(); nb3Dy.clear();

  int rMax = 4;
  for (int dx = -rMax; dx <= rMax; dx++) {
    for (int dy = -rMax; dy <= rMax; dy++) {
      if (dx == 0 && dy == 0) continue;
      int cheb = max(abs(dx), abs(dy));
      if (cheb == 1) {
        nb1Dx.append(dx); nb1Dy.append(dy);
      } else if (cheb == 2) {
        nb2Dx.append(dx); nb2Dy.append(dy);
      } else if (cheb == 3 || cheb == 4) {
        nb3Dx.append(dx); nb3Dy.append(dy);
      }
    }
  }
}

float smoothstep(float e0, float e1, float x) {
  float t = constrain((x - e0) / (e1 - e0), 0, 1);
  return t * t * (3 - 2 * t);
}

// Stable 0..1 hash per cell (no temporal shimmer)
float hash01(int x, int y) {
  float s = sin(x * 12.9898 + y * 78.233) * 43758.5453;
  return s - floor(s);
}

// Soft band-pass: near 1 inside [lo..hi], fades smoothly across width k
float band(float x, float lo, float hi, float k) {
  float a = smoothstep(lo - k, lo + k, x);
  float b = 1.0 - smoothstep(hi - k, hi + k, x);
  return constrain(a * b, 0, 1);
}

float neighborhoodAvg(int x, int y, IntList dxs, IntList dys) {
  float sum = 0;
  int n = dxs.size();
  for (int i = 0; i < n; i++) {
    int nx = (x + dxs.get(i) + cols) % cols;
    int ny = (y + dys.get(i) + rows) % rows;
    sum += grid[nx][ny];
  }
  return (n == 0) ? 0 : (sum / n);
}

// Inject points from spiral automaton into background grid
void injectPointsToAutomata() {
  for (Punto p : puntosGlobales) {
    int cx = int(p.x / cellWidth);
    int cy = int(p.y / cellHeight);
    if (cx >= 0 && cx < cols && cy >= 0 && cy < rows) {
      float energia = map(p.bri * p.sat, 0, 10000, 0, 1.0);

      // Refractory: hot cells accept less new energy (prevents permanent blowout)
      float heat = heatGrid[cx][cy];
      float accept = 1.0 - heatResist * heat;
      accept = constrain(accept, 0.10, 1.0);

      grid[cx][cy] = constrain(grid[cx][cy] + energia * 0.5 * accept, 0, 1);

      // Heat rises with injection and will decay in updateAutomata()
      heatGrid[cx][cy] = constrain(heat + energia * heatGain, 0, 1);

      // Blend injected color rather than hard-assigning (helps recovery)
      hueGrid[cx][cy] = lerp(hueGrid[cx][cy], p.hue, injectColorBlend);
      satGrid[cx][cy] = lerp(satGrid[cx][cy], p.sat, injectColorBlend);
      briGrid[cx][cy] = lerp(briGrid[cx][cy], p.bri, injectColorBlend);
    }
  }
  puntosGlobales.clear();
}

// Update the background automaton state (MNCA)
void updateAutomata() {
  for (int x = 0; x < cols; x++) {
    for (int y = 0; y < rows; y++) {
      float life = grid[x][y];
      float heat = heatGrid[x][y];

      // Multiple neighborhood densities (averages in [0..1])
      float n1 = neighborhoodAvg(x, y, nb1Dx, nb1Dy); // r=1
      float n2 = neighborhoodAvg(x, y, nb2Dx, nb2Dy); // r=2
      float n3 = neighborhoodAvg(x, y, nb3Dx, nb3Dy); // r=3..4

      // --- Lenia-ish MNCA growth (multi-neighborhood) ---
      // Combine multiple rings into a single neighborhood signal u.
      // We bias toward near/mid densities to form thick membranes and big blobs.
      float u = 0.56 * n1 + 0.34 * n2 + 0.10 * n3;

      // Edge/curvature proxy (used to gently erode big blobs so they split)
      float roughEdge = constrain(abs(n1 - n2) * 2.2 + abs(n2 - n3) * 1.6, 0, 1);

      // Gaussian growth peak around leniaMu (0..1), then map to [-1..1]
      float gauss = exp(-sq(u - leniaMu) / (2.0 * leniaSigma * leniaSigma));
      float growth = gauss * 2.0 - 1.0;

      // Gentle spatial-temporal modulation to avoid static tiling
      float nn = noise(x * 0.05, y * 0.05, frameCount * 0.01);
      growth *= map(nn, 0, 1, 0.92, 1.08);

      // Integrate growth (continuous CA)
      life = constrain(life + leniaDt * growth, 0, 1);

      
      float avg1 = (n1 * nb1Dx.size() + life) / (nb1Dx.size() + 1.0);
      life = lerp(life, avg1, blobDiffusion);

      // Fragmentation: nibble big blobs at boundaries -> more individual blobs
      float big = smoothstep(0.55, 0.92, life);
      life *= (1.0 - splitErode * big * roughEdge);

      if (gauss < 0.18) {
        life *= mncaIdleDecay;
      } else {
        life = min(1.0, life + mncaFeedGain * gauss);
      }

      // Nucleation: more frequent seeds -> higher blob count
      if (life < 0.02 && gauss > 0.90 && random(1) < seedChance) {
        life = seedLife;
      }

      // Precompute a smoothed field + an edge signal for blob rendering
      float field = constrain(0.62 * life + 0.28 * n1 + 0.10 * n2, 0, 1);
      float edge = roughEdge;
      fieldGrid[x][y] = field;
      edgeGrid[x][y] = edge;

      // --- Geography / elevation memory ---
      // Elevation follows the smoothed field and keeps a long-lived "terrain" feel.
      float geoTarget = constrain(field + geoEdgeLift * edge, 0, 1);
      float prevGeo = geoGrid[x][y] * geoDecay;
      geoGrid[x][y] = constrain(lerp(prevGeo, geoTarget, geoMix), 0, 1);

      // When life is low, drift color toward the muted background palette (existing behavior)
      if (life < 0.1) {
        hueGrid[x][y] = lerp(hueGrid[x][y], random(20, 100), 0.02);
        satGrid[x][y] = lerp(satGrid[x][y], 30, 0.03);
        briGrid[x][y] = lerp(briGrid[x][y], 40, 0.03);
      }

      // Local flicker / texture (keep existing tube-TV feel)
      float noiseFactor = noise(x * 0.05, y * 0.05, millis() * 0.0003);
      satGrid[x][y] *= map(noiseFactor, 0, 1, 0.9, 1.1);
      briGrid[x][y] *= map(noiseFactor, 0, 1, 0.85, 1.15);

      // Faster recovery to the calm stage: hot areas cool and desaturate quickly
      life *= (1.0 - coolLife * heat);
      satGrid[x][y] *= lerp(1.0, coolSat, heat);
      briGrid[x][y] *= lerp(1.0, coolBri, heat);

      // Heat decays over time
      heatGrid[x][y] = heat * heatDecay;

      next[x][y] = constrain(life, 0, 1);
    }
  }

  float[][] temp = grid;
  grid = next;
  next = temp;
}

// Draw the background automaton
void drawAutomata() {
  loadPixels();
  for (int x = 0; x < cols; x++) {
    for (int y = 0; y < rows; y++) {
      float life = fieldGrid[x][y];

      // Per-cell threshold variation -> many individual blobs with different sizes
      float hv = hash01(x, y);
      float thrLocal = blobThr * (1.0 - sizeVarAmt * 0.5 + sizeVarAmt * hv);
      float softLocal = blobSoft * (0.85 + 0.35 * hv);

      // Thresholded core for metaball/amoeba look (Slackermanz-ish)
      float core = smoothstep(thrLocal - softLocal, thrLocal + softLocal, life);
      float edge = edgeGrid[x][y];

      if (core > 0.01) {
        float colorHue = hueGrid[x][y];
        float colorSat = satGrid[x][y];

        // Geography: per-cell elevation controls saturation + brightness to form "terrain"
        float geo = geoGrid[x][y];
        float geoSatMul = lerp(geoSatMin, geoSatMax, geo);
        float geoBriMul = lerp(geoBriMin, geoBriMax, geo);

        // Solid interiors + bright "cell wall" boundaries
        float colorBri = (briGrid[x][y] * (0.18 + 0.95 * core) + blobWallBoost * edge) * geoBriMul;
        colorBri = constrain(colorBri, 0, 100);

        colorSat *= geoSatMul;

        // Slightly desaturate at walls to read as bright membranes
        colorSat = lerp(colorSat, 0, constrain(edge * 0.55, 0, 1));

        float grayHue = 0;
        float graySat = 0;
        float grayBri = colorBri;

        float h = lerp(grayHue, colorHue, interaction);
        float s = lerp(graySat, colorSat, interaction);
        float b = grayBri;

        // --- Tube-TV / pseudo-3D block rendering ---
        // Brighter cells appear larger and emit a soft halo.
        float intensity = constrain((b / 100.0) * core, 0, 1);

        // Rectangular bloom (tube-TV): bloom more horizontally than vertically
        float aspect = (cellHeight == 0) ? 1.0 : (float)cellWidth / (float)cellHeight;
        int growX = int(constrain(floor(map(intensity, 0, 1, 0, 3.2) * tubeBloomX * max(0.85, aspect)), 0, 7));
        int growY = int(constrain(floor(map(intensity, 0, 1, 0, 2.4) * tubeBloomY * max(0.85, 1.0/aspect)), 0, 5));

        float coreA = map(core, 0, 1, 25, 75);
        float haloA = map(core, 0, 1, 6, 28);

        int cCore = color(h, s, b, coreA);
        int cHalo1 = color(h, s * 0.75, min(100, b * 1.10), haloA);
        int cHalo2 = color(h, s * 0.65, min(100, b * 1.15), haloA * 0.55);
        int cHalo3 = color(h, s * 0.55, min(100, b * 1.20), haloA * 0.30);

        int baseX = x * cellWidth;
        int baseY = y * cellHeight;
        int x0 = baseX - growX;
        int y0 = baseY - growY;
        int x1 = baseX + cellWidth + growX;
        int y1 = baseY + cellHeight + growY;

        for (int py = y0; py < y1; py++) {
          if (py < 0 || py >= height) continue;
          int rowIndex = py * width;
          for (int px = x0; px < x1; px++) {
            if (px < 0 || px >= width) continue;

            boolean inCore = (px >= baseX && px < baseX + cellWidth && py >= baseY && py < baseY + cellHeight);
            if (inCore) {
              pixels[rowIndex + px] = cCore;
            } else if (growX > 0 || growY > 0) {
              int dx = 0;
              if (px < baseX) dx = baseX - px;
              else if (px >= baseX + cellWidth) dx = px - (baseX + cellWidth - 1);

              int dy = 0;
              if (py < baseY) dy = baseY - py;
              else if (py >= baseY + cellHeight) dy = py - (baseY + cellHeight - 1);

              // Anisotropic distance so halos stretch into rectangles
              float sx = 3.0 / max(1, growX);
              float sy = 3.0 / max(1, growY);
              int d = int(round(max(dx * sx, dy * sy)));
              if (d == 1) pixels[rowIndex + px] = cHalo1;
              else if (d == 2) pixels[rowIndex + px] = cHalo2;
              else if (d == 3) pixels[rowIndex + px] = cHalo3;
            }
          }
        }
      }
    }
  }
  updatePixels();
}

// Count live neighbors for a cell
int countNeighbors(int x, int y) {
  int count = 0;
  for (int dx = -1; dx <= 1; dx++) {
    for (int dy = -1; dy <= 1; dy++) {
      if (dx == 0 && dy == 0) continue;
      int nx = (x + dx + cols) % cols;
      int ny = (y + dy + rows) % rows;
      if (grid[nx][ny] > 0.5) count++;
    }
  }
  return count;
}
