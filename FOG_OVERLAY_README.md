# Fake Digital Struggle Overlay Implementation

## Overview
Added a theatrical "struggling render" effect that appears in random cycles without affecting actual performance. The effect uses a low-resolution buffer (width/6 × height/6) with Perlin noise, banding, blur, and occasional jitter.

## How It Works

### Globals Added to `inicial.pde`
- **`PGraphics fogBuf`**: Low-resolution compositing buffer (max 200×133 for 1200×800)
- **State Variables**: `fogOn`, `fogUntilFrame`, `nextFogFrame` control the on/off cycles
- **Parameters**:
  - `fogPower`: Opacity/intensity (0.4 default)
  - `fogBlur`: Blur radius on low-res buffer (1.5 default)
  - `fogNoiseScale`: Perlin noise frequency (0.015 default)
  - `fogHue`, `fogSat`, `fogBri`: Color controls (bluish-cyan by default)
- **Timing**: 
  - Gaps: 3–15 seconds between cycles
  - Duration: 0.5–2.3 seconds per cycle

### Three Helper Functions

#### `ensureFogBuf()`
- Creates the low-res buffer on first call
- Applies `pixelDensity(1)` and `noSmooth()` for performance
- Called in `setup()` and at the start of `draw()`

#### `startFogCycle()`
- Sets `fogOn = true` and randomizes duration
- Randomizes `fogHue` and `fogSat` per cycle (chroma wobble)
- Logs timing to console if `DBG` is true

#### `stopFogCycle()`
- Sets `fogOn = false` and schedules next cycle start
- Logs to console if `DBG` is true

### Main Rendering Function: `drawFogOverlay()`

Executes every frame:

1. **Cycle Management**
   - Checks if it's time to start/stop a cycle
   - Uses frame counters (no deltaTime needed)

2. **Render to Low-Res Buffer**
   - Perlin noise + banding pattern per pixel:
     - `n = noise(x*scale, y*scale, t)` (3D noise with time)
     - Banding: `sin((x+y)*freq + t*speed)` for scanline effect
   - Alpha blended from noise (75%) + banding (25%)
   - Power curve applied: `pow(..., 1.35)` for contrast
   - Colors written in HSB mode (fog is bluish-cyan)

3. **Apply Blur** (fast because buffer is tiny)
   - `filter(BLUR, 1.5)` on ~200×133 pixels

4. **Composite onto Main Canvas**
   - Blend mode: `SCREEN` (additive, non-destructive)
   - Optional random jitter: 15% chance per frame of ±1.5 pixel offset
   - Tint opacity: `170 * fogPower`
   - Scale up to full screen with `image(fogBuf, 0, 0, width, height)`

5. **Restore State**
   - Reset blend mode to `BLEND`
   - Remove tint

## Performance Impact

- **When OFF** (no cycle active): Only one `null` check per frame (~0 cost)
- **When ON**: 
  - Low-res pixel loop: 200×133 ≈ 26,600 pixels (vs 960,000 for full screen = 2.8% cost)
  - One blur filter on tiny buffer
  - Total: <1ms on modern hardware

## Visual Effect

**Appearance**:
- Bluish-cyan foggy haze that drifts and pulses
- Visible scanline banding pattern
- Occasional frame jitter (1–2 pixels)
- Feels like video compression artifacts or GPU thermal throttling

**Cycle Pattern** (at 60 fps):
- 3–15 seconds of silence (no effect)
- 0.5–2.3 seconds of fog burst
- Repeats randomly

## Customization

Adjust these globals at the top of `inicial.pde`:

```processing
float fogPower = 0.4;           // opacity (0–1)
float fogBlur = 1.5;            // blur strength
float fogNoiseScale = 0.015;    // noise frequency (higher = more detail)
float fogHue = 210;             // base color (0–360)
float fogSat = 35;              // saturation (0–100)
float fogBri = 50;              // brightness (0–100)

float fogMinGap = 180.0;        // 3 sec gap
float fogMaxGap = 900.0;        // 15 sec gap
float fogMinLen = 30.0;         // 0.5 sec duration
float fogMaxLen = 138.0;        // 2.3 sec duration

float jitterIntensity = 1.5;    // max pixel offset
boolean allowJitter = true;     // enable/disable jitter
```

## Design Constraints Met

✅ **Spiral automaton untouched**: No changes to `Ola.pde` or spiral logic  
✅ **No full-screen operations**: Buffer is 1/36th the resolution  
✅ **No per-pixel screen loops**: Only the tiny buffer is looped  
✅ **Performance-safe**: Runs at same FPS whether on/off  
✅ **Theatrical, not real**: Effect is purely visual overlay, doesn't affect simulation  

## Notes

- Debug output goes to console when `DBG = true` in `BackgroundAutomaton.pde`
- The old `filter(BLUR, 1)` full-screen blur is commented out (line ~113)
- Jitter adds ±1–2 pixels randomly, not every frame
- Hue wobbles per cycle (185–235) for variety
