// Background cellular automaton (Conway-like)

// Grid data (background automaton runs on its own coarse grid)
int cols, rows;
int bgScale = 2;        // 1 = full res, 2 = 4x fewer cells (recommended), 3 = 9x fewer
int bgCellW, bgCellH;   // effective cell size for background only

// --- Debug ---
boolean DBG = true;
int DBG_EVERY = 120;           // frames between debug prints
int dbgFrame = 0;
float dbgMaxLife = 0;
float dbgMaxHeat = 0;
int dbgNaNs = 0;
String dbgLast = "";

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
// Lava-lamp flow fields (cell-space velocities)
float[][] velX, velY;
float[][] velX2, velY2;

// Buffers for advection (life/heat/color/field)
float[][] advLife;
float[][] heatNextGrid;
float[][] advHeat;
float[][] advHue;
float[][] advSat;
float[][] advBri;
float[][] advField;

float[][] advEdge;

// Fast rendering: draw at CA resolution (cols x rows) and scale up
PGraphics caLayer;
PGraphics caGlow;
int glowEvery = 2;          // update glow buffer every N frames (>=1)
float glowBlur = 2.0;       // blur radius on the low-res buffer
float glowAlpha = 90;       // 0..255, strength of glow layer

// Flow tuning (cells per updateAutomata step)
float advectDt = 0.90;       // advection step in cell units
float velDamp = 0.93;        // viscous drag (lower = more gooey)
float velMax = 1.25;         // max speed in cells/update
float buoyStrength = 0.55;   // upward push from heat
float ambientHeat = 0.12;    // baseline heat (above this rises)
float swirlStrength = 0.35;  // small sideways wobble
float tension = 0.16;        // surface-tension-like pull from density gradients
float velAdvectDamp = 0.98;  // how much velocity survives self-advection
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
  bgCellW = max(1, cellWidth * bgScale);
  bgCellH = max(1, cellHeight * bgScale);
  cols = width / bgCellW;
  rows = height / bgCellH;
  grid = new float[cols][rows];
  next = new float[cols][rows];
  hueGrid = new float[cols][rows];
  satGrid = new float[cols][rows];
  briGrid = new float[cols][rows];

  fieldGrid = new float[cols][rows];
  edgeGrid = new float[cols][rows];
  geoGrid = new float[cols][rows];
  heatGrid = new float[cols][rows];

  velX = new float[cols][rows];
  velY = new float[cols][rows];
  velX2 = new float[cols][rows];
  velY2 = new float[cols][rows];

  advLife = new float[cols][rows];
  heatNextGrid = new float[cols][rows];
  advHeat = new float[cols][rows];
  advHue = new float[cols][rows];
  advSat = new float[cols][rows];
  advBri = new float[cols][rows];
  advField = new float[cols][rows];
  advEdge = new float[cols][rows];

  // Low-res render buffers (cheap to blur)
  caLayer = createGraphics(cols, rows);
  caGlow  = createGraphics(cols, rows);
  caLayer.noSmooth();
  caGlow.noSmooth();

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

int wrapi(int i, int n) {
  int r = i % n;
  return (r < 0) ? (r + n) : r;
}

float sampleBilinear(float[][] a, float fx, float fy) {
  // Robust wrap to [0, cols) and [0, rows)
  if (cols <= 0 || rows <= 0) return 0;

  fx = fx - floor(fx / (float)cols) * cols;
  fy = fy - floor(fy / (float)rows) * rows;
  if (fx < 0) fx += cols;
  if (fy < 0) fy += rows;
  // Guard against rare float edge cases where fx==cols or fy==rows
  if (fx >= cols) fx = 0;
  if (fy >= rows) fy = 0;

  int x0 = (int)fx;
  int y0 = (int)fy;
  int x1 = (x0 + 1) % cols;
  int y1 = (y0 + 1) % rows;

  float tx = fx - x0;
  float ty = fy - y0;

  float v00 = a[x0][y0];
  float v10 = a[x1][y0];
  float v01 = a[x0][y1];
  float v11 = a[x1][y1];

  float a0 = lerp(v00, v10, tx);
  float a1 = lerp(v01, v11, tx);
  return lerp(a0, a1, ty);
}

float sampleHueBilinear(float[][] h, float fx, float fy) {
  // Hue wraps around, so sample on the unit circle.
  if (cols <= 0 || rows <= 0) return 0;

  fx = fx - floor(fx / (float)cols) * cols;
  fy = fy - floor(fy / (float)rows) * rows;
  if (fx < 0) fx += cols;
  if (fy < 0) fy += rows;
  if (fx >= cols) fx = 0;
  if (fy >= rows) fy = 0;

  int x0 = (int)fx;
  int y0 = (int)fy;
  int x1 = (x0 + 1) % cols;
  int y1 = (y0 + 1) % rows;

  float tx = fx - x0;
  float ty = fy - y0;

  float h00 = radians(h[x0][y0]);
  float h10 = radians(h[x1][y0]);
  float h01 = radians(h[x0][y1]);
  float h11 = radians(h[x1][y1]);

  float c00 = cos(h00), s00 = sin(h00);
  float c10 = cos(h10), s10 = sin(h10);
  float c01 = cos(h01), s01 = sin(h01);
  float c11 = cos(h11), s11 = sin(h11);

  float c0 = lerp(c00, c10, tx);
  float c1 = lerp(c01, c11, tx);
  float s0 = lerp(s00, s10, tx);
  float s1 = lerp(s01, s11, tx);

  float c = lerp(c0, c1, ty);
  float s = lerp(s0, s1, ty);

  float ang = degrees(atan2(s, c));
  if (ang < 0) ang += 360;
  return ang;
}

void dbgPrint(String msg) {
  if (DBG) println("[DBG] " + msg);
}

void dbgPrintStats(String tag) {
  if (!DBG) return;
  dbgFrame++;
  if (dbgFrame % DBG_EVERY != 0) return;

  Runtime rt = Runtime.getRuntime();
  long used = (rt.totalMemory() - rt.freeMemory()) / (1024 * 1024);
  long total = rt.totalMemory() / (1024 * 1024);
  long max = rt.maxMemory() / (1024 * 1024);

  println("[DBG] " + tag
    + " | frame=" + frameCount
    + " fps=" + nf(frameRate, 0, 1)
    + " cols=" + cols + " rows=" + rows
    + " puntos=" + (puntosGlobales == null ? -1 : puntosGlobales.size())
    + " maxLife=" + nf(dbgMaxLife, 0, 3)
    + " maxHeat=" + nf(dbgMaxHeat, 0, 3)
    + " NaNs=" + dbgNaNs
    + " memUsedMB=" + used + "/" + total + " (max " + max + ")"
    + (dbgLast.length() > 0 ? (" last=" + dbgLast) : "")
  );

  // reset rolling stats
  dbgMaxLife = 0;
  dbgMaxHeat = 0;
  dbgNaNs = 0;
  dbgLast = "";
}

void dbgCheckFinite(float v, String name, int x, int y) {
  if (!DBG) return;
  if (Float.isNaN(v) || Float.isInfinite(v)) {
    dbgNaNs++;
    dbgLast = name + "@(" + x + "," + y + ")=" + v;
  }
}

void dbgValidateBuffers() {
  if (!DBG) return;
  if (cols <= 0 || rows <= 0) {
    dbgPrint("Invalid grid size cols=" + cols + " rows=" + rows);
  }
  int n = cols * rows;
  if (caLayer != null && caLayer.pixels != null) {
    int pd = max(1, caLayer.pixelDensity);
    int expected = n * pd * pd;
    if (caLayer.pixels.length != expected) {
      dbgPrint("caLayer.pixels length mismatch: " + caLayer.pixels.length + " vs " + expected + " (pd=" + pd + ")");
    }
  }
  if (caGlow != null && caGlow.pixels != null) {
    int pd = max(1, caGlow.pixelDensity);
    int expected = n * pd * pd;
    if (caGlow.pixels.length != expected) {
      dbgPrint("caGlow.pixels length mismatch: " + caGlow.pixels.length + " vs " + expected + " (pd=" + pd + ")");
    }
  }
}

// Inject points from spiral automaton into background grid
void injectPointsToAutomata() {
  for (Punto p : puntosGlobales) {
    int cx = int(p.x / bgCellW);
    int cy = int(p.y / bgCellH);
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
  if (grid == null || next == null || heatGrid == null) {
    dbgPrint("updateAutomata called before init");
    return;
  }
  dbgValidateBuffers();

  // rolling stats
  float localMaxLife = 0;
  float localMaxHeat = 0;

  for (int x = 0; x < cols; x++) {
    for (int y = 0; y < rows; y++) {
      float life = grid[x][y];
      float heat = heatGrid[x][y];
      dbgCheckFinite(life, "life", x, y);
      dbgCheckFinite(heat, "heat", x, y);
      if (life > localMaxLife) localMaxLife = life;
      if (heat > localMaxHeat) localMaxHeat = heat;

      // --- Flow forces (lava lamp) ---
      int xm = (x - 1 + cols) % cols;
      int xp = (x + 1) % cols;
      int ym = (y - 1 + rows) % rows;
      int yp = (y + 1) % rows;

      // Surface-tension-ish pull from density gradients (keeps blobs rounded)
      float gradx = grid[xp][y] - grid[xm][y];
      float grady = grid[x][yp] - grid[x][ym];

      float vx = velX[x][y];
      float vy = velY[x][y];

      float act = 0.20 + 0.80 * max(life, heat); // only move where something exists

      vx += -tension * gradx * act;
      vy += -tension * grady * act;

      // Buoyancy: hot rises, cool sinks slightly
      float buoy = (heat - ambientHeat);
      vy += -buoyStrength * buoy * act;

      // Small swirl/wobble to get lava-lamp drift
      float t = frameCount * 0.02;
      float nA = noise(x * 0.08, y * 0.08, t);
      float nB = noise((x + 37) * 0.08, (y + 91) * 0.08, t);
      vx += (nA - 0.5) * 2.0 * swirlStrength * act;
      vy += (nB - 0.5) * 2.0 * (swirlStrength * 0.35) * act;

      // Viscous drag + clamp
      vx *= velDamp;
      vy *= velDamp;
      vx = constrain(vx, -velMax, velMax);
      vy = constrain(vy, -velMax, velMax);

      velX[x][y] = vx;
      velY[x][y] = vy;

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
      heatNextGrid[x][y] = heatGrid[x][y];
      // --- Geography / elevation memory ---
      // (Moved after advection)
    }
  }

  // --- Semi-Lagrangian advection (proper lava-lamp melt) ---
  for (int x = 0; x < cols; x++) {
    for (int y = 0; y < rows; y++) {
      float vx = velX[x][y];
      float vy = velY[x][y];

      float sx = x - vx * advectDt;
      float sy = y - vy * advectDt;
      dbgCheckFinite(sx, "sx", x, y);
      dbgCheckFinite(sy, "sy", x, y);

      // Advect the evolved life/heat and the visual fields
      advLife[x][y] = sampleBilinear(next, sx, sy);
      advHeat[x][y] = sampleBilinear(heatNextGrid, sx, sy);

      advSat[x][y] = sampleBilinear(satGrid, sx, sy);
      advBri[x][y] = sampleBilinear(briGrid, sx, sy);
      advHue[x][y] = sampleHueBilinear(hueGrid, sx, sy);

      advField[x][y] = sampleBilinear(fieldGrid, sx, sy);
      advEdge[x][y] = sampleBilinear(edgeGrid, sx, sy);

      // Self-advect velocity for smoother flow
      velX2[x][y] = sampleBilinear(velX, sx, sy) * velAdvectDamp;
      velY2[x][y] = sampleBilinear(velY, sx, sy) * velAdvectDamp;
    }
  }

  // Swap in advected fields
  float[][] tmp;

  tmp = grid; grid = advLife; advLife = tmp;
  tmp = heatGrid; heatGrid = advHeat; advHeat = tmp;

  tmp = hueGrid; hueGrid = advHue; advHue = tmp;
  tmp = satGrid; satGrid = advSat; advSat = tmp;
  tmp = briGrid; briGrid = advBri; advBri = tmp;

  tmp = fieldGrid; fieldGrid = advField; advField = tmp;
  tmp = edgeGrid; edgeGrid = advEdge; advEdge = tmp;

  tmp = velX; velX = velX2; velX2 = tmp;
  tmp = velY; velY = velY2; velY2 = tmp;

  // Update geography AFTER advection so terrain follows the melted shapes
  for (int x = 0; x < cols; x++) {
    for (int y = 0; y < rows; y++) {
      float field = fieldGrid[x][y];
      float edge = edgeGrid[x][y];
      float geoTarget = constrain(field + geoEdgeLift * edge, 0, 1);
      float prevGeo = geoGrid[x][y] * geoDecay;
      geoGrid[x][y] = constrain(lerp(prevGeo, geoTarget, geoMix), 0, 1);
    }
  }
  dbgMaxLife = max(dbgMaxLife, localMaxLife);
  dbgMaxHeat = max(dbgMaxHeat, localMaxHeat);
  dbgPrintStats("updateAutomata");
}

// Draw the background automaton (fast path: render low-res and scale up)
void drawAutomata() {
  if (caLayer == null || caGlow == null) {
    dbgPrint("drawAutomata: caLayer/caGlow not initialized");
    return;
  }
  dbgValidateBuffers();
  dbgPrintStats("drawAutomata");
  // Draw base layer at CA resolution
  caLayer.beginDraw();
  caLayer.colorMode(HSB, 360, 100, 100, 255);
  caLayer.noSmooth();
  caLayer.loadPixels();

  // Clear to transparent
  java.util.Arrays.fill(caLayer.pixels, 0);

  for (int x = 0; x < cols; x++) {
    for (int y = 0; y < rows; y++) {
      float life = fieldGrid[x][y];

      // Per-cell threshold variation -> many individual blobs with different sizes
      float hv = hash01(x, y);
      float thrLocal = blobThr * (1.0 - sizeVarAmt * 0.5 + sizeVarAmt * hv);
      float softLocal = blobSoft * (0.85 + 0.35 * hv);

      float core = smoothstep(thrLocal - softLocal, thrLocal + softLocal, life);
      if (core <= 0.01) continue;

      float edge = edgeGrid[x][y];

      float colorHue = hueGrid[x][y];
      float colorSat = satGrid[x][y];

      // Geography: per-cell elevation controls saturation + brightness to form "terrain"
      float geo = geoGrid[x][y];
      float geoSatMul = lerp(geoSatMin, geoSatMax, geo);
      float geoBriMul = lerp(geoBriMin, geoBriMax, geo);

      float colorBri = (briGrid[x][y] * (0.18 + 0.95 * core) + blobWallBoost * edge) * geoBriMul;
      colorBri = constrain(colorBri, 0, 100);

      colorSat *= geoSatMul;
      colorSat = lerp(colorSat, 0, constrain(edge * 0.55, 0, 1));

      float grayHue = 0;
      float graySat = 0;
      float grayBri = colorBri;

      float h = lerp(grayHue, colorHue, interaction);
      float s = lerp(graySat, colorSat, interaction);
      float b = grayBri;

      // Core pixel at CA resolution
      float coreA = map(core, 0, 1, 35, 180);
      int cCore = caLayer.color(h, s, b, coreA);
      int idx = y * cols + x;
      caLayer.pixels[idx] = cCore;

      // Cheap halo at CA resolution (a few neighbor cells only)
      float intensity = constrain((b / 100.0) * core, 0, 1);
      float aspect = (bgCellH == 0) ? 1.0 : (float)bgCellW / (float)bgCellH;
      int rx = int(constrain(floor(map(intensity, 0, 1, 0, 2.6) * tubeBloomX * max(0.85, aspect)), 0, 3));
      int ry = int(constrain(floor(map(intensity, 0, 1, 0, 1.9) * tubeBloomY * max(0.85, 1.0/aspect)), 0, 2));

      if (rx > 0 || ry > 0) {
        float haloA = map(core, 0, 1, 10, 70);
        int cHalo = caLayer.color(h, s * 0.70, min(100, b * 1.15), haloA);
        for (int dx = -rx; dx <= rx; dx++) {
          int xx = (x + dx + cols) % cols;
          for (int dy = -ry; dy <= ry; dy++) {
            if (dx == 0 && dy == 0) continue;
            int yy = (y + dy + rows) % rows;
            int j = yy * cols + xx;
            // Only write halo if empty (keeps cores crisp)
            if (caLayer.pixels[j] == 0) caLayer.pixels[j] = cHalo;
          }
        }
      }
    }
  }

  caLayer.updatePixels();
  caLayer.endDraw();

  // Update glow buffer occasionally (cheap because low-res)
  if (frameCount % glowEvery == 0) {
    caGlow.beginDraw();
    caGlow.clear();
    caGlow.image(caLayer, 0, 0);
    caGlow.filter(BLUR, glowBlur);
    caGlow.endDraw();
  }

  // Composite to main canvas (scale up)
  noSmooth();
  blendMode(ADD);
  tint(255, glowAlpha);
  image(caGlow, 0, 0, width, height);
  noTint();
  blendMode(BLEND);

  image(caLayer, 0, 0, width, height);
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
