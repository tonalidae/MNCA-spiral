// Point class - represents a particle injected into the background automaton

class Punto {
  float x, y;
  int estado;
  float hue, sat, bri;
  
  Punto(float x_, float y_, int estado_, float hue_, float sat_, float bri_) {
    x = x_;
    y = y_;
    estado = estado_;
    hue = hue_;
    sat = sat_;
    bri = bri_;
  }
}
