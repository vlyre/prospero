#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include "out.c"

int main() {
  FILE* f = fopen("out.ppm", "wb");
  int w = 1024, h = 1024;
  fprintf(f, "P5\n%d %d\n255\n", w, h);

  char* img = malloc(w * h);
  #pragma omp parallel for 
  for (int y = 0; y < h; ++y) {
    for (int x = 0; x < w; ++x) {
      img[y * w + x] = pixel(x / (float)(w) * 2 - 1, -(y / (float)(h) * 2 - 1)) > 0 ? 0 : 255;
    }
  }
  fwrite(img, w * h, 1, f);
  fflush(f);
  fclose(f);
  free(img);
}
