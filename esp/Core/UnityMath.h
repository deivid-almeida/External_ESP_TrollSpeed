#import "UnityMath.h"

#pragma once

#include <cstdint>
#include <cmath>
#include "Vector3.h"
// Se TMatrix estiver em outro header, inclua-o aqui também:
// #include "TMatrix.h"
#pragma mark - Function Unity

Vector3 WorldToScreen(Vector3 obj, float *matrix, float screenX, float screenY) {
    if (!matrix || screenX <= 0.0f || screenY <= 0.0f) {
        return Vector3::zero();
    }

    float w = matrix[3] * obj.x + matrix[7] * obj.y + matrix[11] * obj.z + matrix[15];
    if (w < 0.5f) {
        w = 0.5f;
    }

    const float halfW = screenX * 0.5f;
    const float halfH = screenY * 0.5f;
    const float invW = 1.0f / w;

    const float x = halfW + (matrix[0] * obj.x + matrix[4] * obj.y + matrix[8] * obj.z + matrix[12]) * invW * halfW;
    const float y = halfH - (matrix[1] * obj.x + matrix[5] * obj.y + matrix[9] * obj.z + matrix[13]) * invW * halfH;

    return Vector3(x, y, w);
}

Vector3 getPositionExt(uint64_t transObj2) {
    uint64_t transObj = 0;
    if (!TryReadAddr(transObj2 + 0x10, transObj) || !isValidPtr(transObj)) {
        return Vector3::zero();
    }

    uint64_t matrix = 0;
    uint64_t index = 0;
    if (!TryReadAddr(transObj + 0x38, matrix) || !TryReadAddr(transObj + 0x40, index)) {
        return Vector3::zero();
    }

    if (!isValidPtr(matrix)) {
        return Vector3::zero();
    }

    uint64_t matrixList = 0;
    uint64_t matrixIndices = 0;
    if (!TryReadAddr(matrix + 0x18, matrixList) || !TryReadAddr(matrix + 0x20, matrixIndices)) {
        return Vector3::zero();
    }

    if (!isValidPtr(matrixList) || !isValidPtr(matrixIndices)) {
        return Vector3::zero();
    }

    Vector3 result{};
    if (!_read(matrixList + sizeof(TMatrix) * index, &result, sizeof(Vector3))) {
        return Vector3::zero();
    }

    int32_t transformIndex = -1;
    if (!TryReadAddr(matrixIndices + sizeof(int32_t) * index, transformIndex)) {
        return Vector3::zero();
    }

    constexpr int maxDepth = 256;
    int depth = 0;

    while (transformIndex >= 0 && depth < maxDepth) {
        ++depth;

        TMatrix tMatrix{};
        if (!_read(matrixList + sizeof(TMatrix) * static_cast<uint64_t>(transformIndex), &tMatrix, sizeof(TMatrix))) {
            break;
        }

        const float rotX = tMatrix.rotation.x;
        const float rotY = tMatrix.rotation.y;
        const float rotZ = tMatrix.rotation.z;
        const float rotW = tMatrix.rotation.w;

        const float scaleX = result.x * tMatrix.scale.x;
        const float scaleY = result.y * tMatrix.scale.y;
        const float scaleZ = result.z * tMatrix.scale.z;

        const float x = tMatrix.position.x + scaleX +
                        (scaleX * ((rotY * rotY * -2.0f) - (rotZ * rotZ * 2.0f))) +
                        (scaleY * ((rotW * rotZ * -2.0f) - (rotY * rotX * -2.0f))) +
                        (scaleZ * ((rotZ * rotX * 2.0f) - (rotW * rotY * -2.0f)));

        const float y = tMatrix.position.y + scaleY +
                        (scaleX * ((rotX * rotY * 2.0f) - (rotW * rotZ * -2.0f))) +
                        (scaleY * ((rotZ * rotZ * -2.0f) - (rotX * rotX * 2.0f))) +
                        (scaleZ * ((rotW * rotX * -2.0f) - (rotZ * rotY * -2.0f)));

        const float z = tMatrix.position.z + scaleZ +
                        (scaleX * ((rotW * rotY * -2.0f) - (rotX * rotZ * -2.0f))) +
                        (scaleY * ((rotY * rotZ * 2.0f) - (rotW * rotX * -2.0f))) +
                        (scaleZ * ((rotX * rotX * -2.0f) - (rotY * rotY * 2.0f)));

        result = Vector3(x, y, z);

        int32_t nextIndex = -1;
        if (!TryReadAddr(matrixIndices + sizeof(int32_t) * static_cast<uint64_t>(transformIndex), nextIndex)) {
            break;
        }
        transformIndex = nextIndex;
    }

    return result;
}

NSString *GetNickName(uint64_t PawnObject) {
    uint64_t namePtr = 0;
    if (!TryReadAddr(PawnObject + 0x358, namePtr) || !isValidPtr(namePtr)) {
        return @"";
    }

    constexpr size_t utf16Capacity = 16;
    constexpr size_t utf8Capacity = 64;
    UTF16 buf16[utf16Capacity] = {0};
    UTF8 playerName[utf8Capacity] = {0};

    if (!_read(namePtr + 0x14, buf16, (utf16Capacity - 1) * sizeof(UTF16))) {
        return @"";
    }
    buf16[utf16Capacity - 1] = 0;

    Utf16_To_Utf8(buf16, playerName, utf8Capacity, lenientConversion);
    NSString *result = [NSString stringWithUTF8String:reinterpret_cast<const char *>(playerName)];
    return result ? result : @"";
}
