// Main file - Entry point and draw loop
// Two chained cellular automata system:
// 1. Spiral automaton (linear CA in spiral form) - seeds the background
// 2. Background automaton (Conway-like) - creates evolving patterns

int frameCounter = 0;
ArrayList<Ola> olas = new ArrayList<Ola>();
ArrayList<Punto> puntosGlobales = new ArrayList<Punto>();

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
    if (frameCount % 30 == 0) filter(BLUR, 1);
  } catch (Throwable e) {
    println("[CRASH] filter(BLUR) @ frame " + frameCount);
    e.printStackTrace();
    noLoop();
    return;
  }
}



