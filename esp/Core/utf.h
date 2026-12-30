inline int Utf16_To_Utf8(const UTF16 *sourceStart, UTF8 *targetStart, size_t outLen, ConversionFlags flags) {
    if (!sourceStart || !targetStart || outLen == 0) {
        return conversionFailed;
    }

    int result = conversionOK;
    const UTF16 *source = sourceStart;
    UTF8 *target = targetStart;
    // Reserva 1 byte para o terminador nulo '\0'
    UTF8 *const targetEnd = targetStart + outLen - 1;

    while (*source) {
        UTF32 ch = 0;
        unsigned short bytesToWrite = 0;
        constexpr UTF32 byteMask = 0xBF;
        constexpr UTF32 byteMark = 0x80;
        const UTF16 *oldSource = source;

        ch = *source++;
        if (ch >= UNI_SUR_HIGH_START && ch <= UNI_SUR_HIGH_END) {
            if (*source) {
                const UTF32 ch2 = *source;
                if (ch2 >= UNI_SUR_LOW_START && ch2 <= UNI_SUR_LOW_END) {
                    ch = ((ch - UNI_SUR_HIGH_START) << halfShift) + (ch2 - UNI_SUR_LOW_START) + halfBase;
                    ++source;
                } else if (flags == strictConversion) {
                    --source;
                    result = sourceIllegal;
                    break;
                }
            } else {
                --source;
                result = sourceExhausted;
                break;
            }
        } else if (flags == strictConversion) {
            if (ch >= UNI_SUR_LOW_START && ch <= UNI_SUR_LOW_END) {
                --source;
                result = sourceIllegal;
                break;
            }
        }

        if (ch < 0x80) {
            bytesToWrite = 1;
        } else if (ch < 0x800) {
            bytesToWrite = 2;
        } else if (ch < 0x10000) {
            bytesToWrite = 3;
        } else if (ch < 0x110000) {
            bytesToWrite = 4;
        } else {
            bytesToWrite = 3;
            ch = UNI_REPLACEMENT_CHAR;
        }

        if (target + bytesToWrite > targetEnd) {
            source = oldSource;
            result = targetExhausted;
            break;
        }

        target += bytesToWrite;
        switch (bytesToWrite) {
            case 4: *--target = static_cast<UTF8>((ch | byteMark) & byteMask); ch >>= 6;
            case 3: *--target = static_cast<UTF8>((ch | byteMark) & byteMask); ch >>= 6;
            case 2: *--target = static_cast<UTF8>((ch | byteMark) & byteMask); ch >>= 6;
            case 1: *--target = static_cast<UTF8>(ch | firstByteMark[bytesToWrite]);
        }
        target += bytesToWrite;
    }

    *target = '\0';
    return result;
}
