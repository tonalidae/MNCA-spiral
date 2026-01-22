// Configuration constants

// --- Cell dimensions (CRT-style rectangular pixels) ---
int cellWidth = 2;
int cellHeight = 3;

// --- Cellular automaton parameters ---
int states = 3;
int vecindad = 1;

// --- Visual parameters ---
float globalSaturation = 1;
float globalDeep = 0.2;

// --- Color interaction parameters ---
float interaction = 1.0; // Always show full colors
float interactionDecay = 0.0; // No decay needed

// --- Background fallback / recovery palette (HSB) ---
// Used by BackgroundAutomaton: low-interaction tint + low-life recovery drift
float fallbackHue = 210;
float fallbackSat = 40;
float fallbackBri = 30;

float dormantHue = 210;
float dormantSat = 50;
float dormantBri = 25;

// --- Automata update settings ---
int updateInterval = 4;
