// Main file - Entry point and draw loop
// Two chained cellular automata system:
// 1. Spiral automaton (linear CA in spiral form) - seeds the background
// 2. Background automaton (Conway-like) - creates evolving patterns

int frameCounter = 0;
ArrayList<Ola> olas = new ArrayList<Ola>();
ArrayList<Punto> puntosGlobales = new ArrayList<Punto>();

// ===== STRUGGLE OVERLAY (Fake digital distress effect) =====
PGraphics fogBuf;
int fogW, fogH;

// Cycle state
boolean fogOn = false;
int fogUntilFrame = 0;
int nextFogFrame = 0;

// Fog parameters
float fogPower = 0.6;        // overall opacity/intensity
float fogBlur = 2;         // blur radius on low-res buffer
float fogNoiseScale = 0.015; // Perlin noise frequency
float fogHue = 210;          // base hue (bluish-cyan)
float fogSat = 35;           // low saturation for subtlety
float fogBri = 50;           // brightness
float banding = 0.35;        // scanline-like banding strength

// Timing ranges
float fogMinGap = 180.0;     // 3 sec gap at 60fps
float fogMaxGap = 900.0;     // 15 sec gap
float fogMinLen = 30.0;      // 0.5 sec duration
float fogMaxLen = 138.0;     // 2.3 sec duration

// Jitter & chroma wobble
float jitterIntensity = 1.5;
boolean allowJitter = true;

// Occasional freeze (simulated dropped frames)
float fogFreezeChance = 0.06; // probability per frame to start a freeze while active
int fogFreezeMin = 2;
int fogFreezeMax = 6;
int fogFreezeFramesLeft = 0;

void settings() {
  size(1200, 800);
  pixelDensity(1); // big perf win on Retina/high-DPI
  noSmooth();      // must be called in settings() in Processing 4
}

void setup() {
  // Use HSB for the simulation, but keep alpha in the standard 0–255 range
  colorMode(HSB, 360, 100, 100, 255);
  noStroke();
  initBackgroundAutomaton();
  olas.add(new Ola(width/2, height/2));
  // Set the background using the exact intended RGB hex color.
  // Temporarily switch to RGB so this is unambiguous.
  colorMode(RGB, 255, 255, 255, 255);
  background(#070813);
 
  colorMode(HSB, 360, 100, 100, 255);
  
  // Initialize fog overlay
  ensureFogBuf();
  nextFogFrame = frameCount + (int)random(fogMinGap, fogMaxGap);
}

void mousePressed() {
  olas.add(new Ola(mouseX, mouseY));
  interaction = min(1.0, interaction + 0.05);
}

void draw() {
  interaction = max(0.0, interaction - interactionDecay);
  // Fade overlay using the same exact background color.
  // Alpha is now 0–255 because we set colorMode(..., 255) in setup.
  fill(#070813, 10);
  rect(0, 0, width, height);

  frameCounter++;
  
  // Ensure fog buffer exists
  ensureFogBuf();

  try {
    if (frameCounter % updateInterval == 0) updateAutomata();
  } catch (Throwable e) {
    println("[CRASH] updateAutomata @ frame " + frameCount);
    e.printStackTrace();
    noLoop();
    return;
  }

  try {
    drawAutomata();
  } catch (Throwable e) {
    println("[CRASH] drawAutomata @ frame " + frameCount);
    e.printStackTrace();
    noLoop();
    return;
  }

  try {
    for (Ola o : olas) {
      o.display();
      o.update();
    }
  } catch (Throwable e) {
    println("[CRASH] Ola display/update @ frame " + frameCount);
    e.printStackTrace();
    noLoop();
    return;
  }

  try {
    injectPointsToAutomata();
  } catch (Throwable e) {
    println("[CRASH] injectPointsToAutomata @ frame " + frameCount);
    e.printStackTrace();
    noLoop();
    return;
  }

  try {
    if (frameCount % 30 == 0) {
      // Overlay struggle effect instead of real blur
      // filter(BLUR, 1);
    }
  } catch (Throwable e) {
    println("[CRASH] filter(BLUR) @ frame " + frameCount);
    e.printStackTrace();
    noLoop();
    return;
  }

  // === Apply fog overlay at the very end ===
  try {
    drawFogOverlay();
  } catch (Throwable e) {
    println("[CRASH] drawFogOverlay @ frame " + frameCount);
    e.printStackTrace();
    noLoop();
    return;
  }
}


// ===== STRUGGLE OVERLAY IMPLEMENTATION =====

void ensureFogBuf() {
  if (fogBuf == null) {
    fogW = max(64, width / 6);
    fogH = max(64, height / 6);
    fogBuf = createGraphics(fogW, fogH);
    fogBuf.noSmooth();
    if (DBG) println("[FOG] Buffer created: " + fogW + "x" + fogH);
  }
}

void startFogCycle() {
  fogOn = true;
  float len = random(fogMinLen, fogMaxLen);
  fogUntilFrame = frameCount + (int)len;
  
  // Randomize hue & sat per cycle for chroma wobble
  fogHue = random(185, 235);
  fogSat = random(25, 45);
  
  if (DBG) println("[FOG] Cycle started @ frame " + frameCount + ", lasting " + (int)len + " frames");
}

void stopFogCycle() {
  fogOn = false;
  float gap = random(fogMinGap, fogMaxGap);
  nextFogFrame = frameCount + (int)gap;
  
  if (DBG) println("[FOG] Cycle stopped @ frame " + frameCount + ", next in " + (int)gap + " frames");
}

void drawFogOverlay() {
  // Check and manage fog cycle state
  if (!fogOn && frameCount >= nextFogFrame) {
    startFogCycle();
  }
  if (fogOn && frameCount >= fogUntilFrame) {
    stopFogCycle();
  }
  
  // If fog is not active, skip rendering
  if (!fogOn) {
    return;
  }

  // Decide whether to freeze (skip buffer update) to simulate dropped frames
  if (fogFreezeFramesLeft > 0) {
    fogFreezeFramesLeft--;
  } else if (random(1) < fogFreezeChance) {
    fogFreezeFramesLeft = (int)random(fogFreezeMin, fogFreezeMax + 1);
  }
  boolean skipUpdate = fogFreezeFramesLeft > 0;
  
  // Render fog to low-res buffer
  if (!skipUpdate) {
    fogBuf.beginDraw();
    fogBuf.colorMode(HSB, 360, 100, 100, 255);
    fogBuf.loadPixels();
    
    float t = frameCount * 0.008; // slow time for noise
    
    for (int y = 0; y < fogH; y++) {
      for (int x = 0; x < fogW; x++) {
        // Perlin noise base
        float n = noise(x * fogNoiseScale, y * fogNoiseScale, t);
        
        // Banding pattern (scanlines)
        float bandFreq = 8.0;
        float bandSpeed = 0.15;
        float band = abs(sin((x + y) * bandFreq * 0.01 + t * bandSpeed));
        
        // Combine: mostly noise, some banding
        float alpha = pow(constrain(n * 0.75 + band * 0.25 - 0.35, 0, 1), 1.35) * fogPower;
        alpha = constrain(alpha * 255, 0, 255);
        
        // Write as bluish-cyan fog (HSB)
        int col = color(fogHue, fogSat, fogBri, alpha);
        fogBuf.pixels[y * fogW + x] = col;
      }
    }
    
    fogBuf.updatePixels();
    
    // Apply blur to the tiny buffer (cheap operation)
    fogBuf.filter(BLUR, fogBlur);
    fogBuf.endDraw();
  }
  
  // Composite onto main canvas
  blendMode(SCREEN);
  
  // Optional jitter (occasional frame freeze or small offset)
  float jx = 0, jy = 0;
  if (allowJitter && random(1) < 0.15) {
    jx = random(-jitterIntensity, jitterIntensity);
    jy = random(-jitterIntensity, jitterIntensity);
  }
  
  pushMatrix();
  translate(jx, jy);
  
  // Tint for opacity control
  tint(255, 170 * fogPower);
  image(fogBuf, 0, 0, width, height);
  
  popMatrix();
  
  // Restore blend mode
  blendMode(BLEND);
  noTint();
}




