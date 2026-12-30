#pragma once

#include <cstdint>
#include <cmath>
#include "Vector3.h"

// Caso TMatrix já exista em outro header do seu projeto, inclua-o aqui e remova este bloco.
#ifndef TMATRIX_DEFINED
#define TMATRIX_DEFINED
struct TMatrix {
    float m[4][4];
};
#endif

// Ajuste conforme a sua função real de leitura de memória se já existir em MemoryUtils.h
#ifndef _read
template <typename T>
inline bool _read(uint64_t address, T *out, size_t size = sizeof(T)) {
    if (address == 0 || out == nullptr || size == 0) {
        return false;
    }
    return false;
}
#endif

inline Vector3 WorldToScreen(Vector3 obj, float *matrix, float screenX, float screenY) {
    if (matrix == nullptr || screenX <= 0.0f || screenY <= 0.0f) {
        return Vector3::zero();
    }

    float w = matrix[3] * obj.X + matrix[7] * obj.Y + matrix[11] * obj.Z + matrix[15];
    if (w < 0.01f) {
        return Vector3::zero();
    }

    float x = matrix[0] * obj.X + matrix[4] * obj.Y + matrix[8] * obj.Z + matrix[12];
    float y = matrix[1] * obj.X + matrix[5] * obj.Y + matrix[9] * obj.Z + matrix[13];

    x /= w;
    y /= w;

    float screenPxX = (screenX * 0.5f) + (0.5f * x * screenX);
    float screenPxY = (screenY * 0.5f) - (0.5f * y * screenY);

    return Vector3(screenPxX, screenPxY, w);
}

inline Vector3 getPositionExt(uint64_t transObj2) {
    if (transObj2 == 0) {
        return Vector3::zero();
    }

    // Substitua os deslocamentos e o layout de TMatrix pelos do seu projeto/dump
    uint64_t matrix = 0;
    uint64_t matrixList = 0;
    int index = 0;

    if (!_read(transObj2 + 0x10, &matrix, sizeof(matrix)) || matrix == 0) {
        return Vector3::zero();
    }
    if (!_read(matrix + 0x20, &matrixList, sizeof(matrixList)) || matrixList == 0) {
        return Vector3::zero();
    }
    if (!_read(matrix + 0x28, &index, sizeof(index)) || index < 0) {
        return Vector3::zero();
    }

    TMatrix tMatrix{};
    if (!_read(matrixList + sizeof(TMatrix) * static_cast<size_t>(index), &tMatrix, sizeof(TMatrix))) {
        return Vector3::zero();
    }

    return Vector3(tMatrix.m[3][0], tMatrix.m[3][1], tMatrix.m[3][2]);
}
