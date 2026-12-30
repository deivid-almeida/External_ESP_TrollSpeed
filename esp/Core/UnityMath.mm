#import "UnityMath.h"
#include <cstring>

#pragma mark - Function Unity

namespace {
    template <typename T>
    inline T ReadAddrFallback(uint64_t address) {
        T value{};
        if (address != 0) {
            _read(address, &value, sizeof(T));
        }
        return value;
    }
}

#ifndef READ_ADDR_DEFINED
#define READ_ADDR_DEFINED
template <typename T>
inline T ReadAddr(uint64_t address) {
    return ReadAddrFallback<T>(address);
}
#endif

Vector3 WorldToScreen(Vector3 obj, float *matrix, float screenX, float screenY) {
    Vector3 screen{};
    if (matrix == nullptr) {
        return screen;
    }

    float w = matrix[3] * obj.x + matrix[7] * obj.y + matrix[11] * obj.z + matrix[15];
    if (w < 0.5f) {
        w = 0.5f;
    }

    float x = (screenX / 2.0f) + (matrix[0] * obj.x + matrix[4] * obj.y + matrix[8] * obj.z + matrix[12]) / w * (screenX / 2.0f);
    float y = (screenY / 2.0f) - (matrix[1] * obj.x + matrix[5] * obj.y + matrix[9] * obj.z + matrix[13]) / w * (screenY / 2.0f);
    screen.x = x;
    screen.y = y;
    screen.z = w;
    return screen;
}

Vector3 getPositionExt(uint64_t transObj2) {
    Vector3 zeroResult{};
    if (transObj2 == 0) {
        return zeroResult;
    }

    uint64_t transObj = ReadAddr<uint64_t>(transObj2 + 0x10);
    if (transObj == 0) {
        return zeroResult;
    }

    uint64_t matrix = ReadAddr<uint64_t>(transObj + 0x38);
    uint64_t index = ReadAddr<uint64_t>(transObj + 0x40);
    if (matrix == 0) {
        return zeroResult;
    }

    uint64_t matrix_list = ReadAddr<uint64_t>(matrix + 0x18);
    uint64_t matrix_indices = ReadAddr<uint64_t>(matrix + 0x20);
    if (matrix_list == 0 || matrix_indices == 0) {
        return zeroResult;
    }

    Vector3 result = ReadAddr<Vector3>(matrix_list + sizeof(TMatrix) * static_cast<size_t>(index));
    int transformIndex = ReadAddr<int>(matrix_indices + sizeof(int) * static_cast<size_t>(index));

    int safetyCounter = 0;
    while (transformIndex >= 0 && safetyCounter < 256) {
        safetyCounter++;

        TMatrix tMatrix = ReadAddr<TMatrix>(matrix_list + sizeof(TMatrix) * static_cast<size_t>(transformIndex));

        float rotX = tMatrix.rotation.x;
        float rotY = tMatrix.rotation.y;
        float rotZ = tMatrix.rotation.z;
        float rotW = tMatrix.rotation.w;

        float scaleX = result.x * tMatrix.scale.x;
        float scaleY = result.y * tMatrix.scale.y;
        float scaleZ = result.z * tMatrix.scale.z;

        result.x = tMatrix.position.x + scaleX +
                    (scaleX * ((rotY * rotY * -2.0f) - (rotZ * rotZ * 2.0f))) +
                    (scaleY * ((rotW * rotZ * -2.0f) - (rotY * rotX * -2.0f))) +
                    (scaleZ * ((rotZ * rotX * 2.0f) - (rotW * rotY * -2.0f)));
        result.y = tMatrix.position.y + scaleY +
                    (scaleX * ((rotX * rotY * 2.0f) - (rotW * rotZ * -2.0f))) +
                    (scaleY * ((rotZ * rotZ * -2.0f) - (rotX * rotX * 2.0f))) +
                    (scaleZ * ((rotW * rotX * -2.0f) - (rotZ * rotY * -2.0f)));
        result.z = tMatrix.position.z + scaleZ +
                    (scaleX * ((rotW * rotY * -2.0f) - (rotX * rotZ * -2.0f))) +
                    (scaleY * ((rotY * rotZ * 2.0f) - (rotW * rotX * -2.0f))) +
                    (scaleZ * ((rotX * rotX * -2.0f) - (rotY * rotY * 2.0f)));

        transformIndex = ReadAddr<int>(matrix_indices + sizeof(int) * static_cast<size_t>(transformIndex));
    }

    return result;
}

NSString *GetNickName(uint64_t PawnObject) {
    if (PawnObject == 0) {
        return @"";
    }

    uint64_t name = ReadAddr<uint64_t>(PawnObject + 0x358);
    if (name == 0) {
        return @"";
    }

    UTF8 PlayerName[32];
    std::memset(PlayerName, 0, sizeof(PlayerName));
    UTF16 buf16[16] = {0};

    _read(name + 0x14, buf16, 28);
    Utf16_To_Utf8(buf16, PlayerName, 28, strictConversion);

    NSString *result = [NSString stringWithUTF8String:(const char *)PlayerName];
    return result ?: @"";
}
