#pragma once

namespace motion {
// Una fila por fotograma. XZ local, -Z hacia delante. Cada par de la
// trayectoria expresa desplazamiento / tiempo en unidades de marcha.
constexpr int width = 28;
inline float square(float x) { return x * x; }

inline int nearest(const float *rows, int count, const float *q, int current) {
    int best = -1;
    float limit = 1.0e30f;
    for (int i = 0; i < count; ++i) {
        const float *r = rows + i * width;
        // Descartar colas sin horizonte y pequeños saltos de tiempo en el mismo paso.
        if (r[27] < 0.5f || (current >= 0 && i != current &&
                             i > current - 6 && i < current + 6)) continue;
        // El reposo prolongado solo debe reproducir Neutral_ID.
        if ((q[26] == 0) != (r[26] == 0)) continue;
        if (r[26] == 0 && current != i && r[27] < 6.0f) continue;
        // Las trayectorias rápidas producen errores absolutos mayores.
        float cost = (i == current || current < 0) ? 0.0f : (q[26] == 2 ? 2.45f : 1.1f);
        // 3 = transiciones, válidas para ambas marchas. Con 0,8 casi nunca se
        // elegían; por debajo de 0,3 retienen la marcha estable y dan tirones.
        if (r[26] != q[26]) cost += r[26] == 3 ? 0.4f : 2.6f;
        // Trayectoria a 0,2 / 0,4 / 0,6 s y orientación prevista.
        for (int j = 0; j < 6; ++j) {
            cost += square(r[j] - q[j]) * (j < 2 ? 1.2f : 0.85f);
            cost += square(r[6+j] - q[6+j]) * 0.65f;
        }
        if (cost >= limit) continue;
        cost += 0.55f * (square(r[24] - q[24]) + square(r[25] - q[25]));
        // Ambos tobillos en el espacio del personaje, en metros y m/s.
        for (int j = 12; j < 18; ++j) {
            cost += 4.0f * square(r[j] - q[j]) + 0.035f * square(r[j+6] - q[j+6]);
        }
        if (cost < limit) {
            limit = cost;
            best = i;
        }
    }
    return best;
}
}
