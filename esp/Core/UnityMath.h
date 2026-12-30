#pragma once

#import <Foundation/Foundation.h>
#include <cstdint>
#include "Vector3.h"

#ifndef TMATRIX_DEFINED
#define TMATRIX_DEFINED
struct TMatrix {
    Vector3 position;
    int pad0;
    struct {
        float x;
        float y;
        float z;
        float w;
    } rotation;
    Vector3 scale;
    int pad1;
};
#endif

Vector3 WorldToScreen(Vector3 obj, float *matrix, float screenX, float screenY);
Vector3 getPositionExt(uint64_t transObj2);
NSString *GetNickName(uint64_t PawnObject);
