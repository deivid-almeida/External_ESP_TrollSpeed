#import "GameLogic.h"

#pragma mark - Function Game

namespace {
    constexpr uint64_t kGameFacadeTypeInfoOffset = 0x9985B70;
    constexpr uint64_t kStaticFieldsOffset       = 0xB8;
    constexpr uint64_t kMatchOffset              = 0x90;
    constexpr uint64_t kCameraManagerOffset      = 0xD8;
    constexpr uint64_t kCameraMainOffset         = 0x18;
    constexpr uint64_t kCameraDataOffset         = 0x10;
    constexpr uint64_t kViewMatrixOffset         = 0xD8;
    constexpr uint64_t kTransNodeOffset          = 0x10;
    constexpr uint64_t kHeadBodyPartOffset       = 0x550;
    constexpr uint64_t kRightToeBodyPartOffset   = 0x5A0;
    constexpr uint64_t kLocalPlayerOffset        = 0x58;
    constexpr uint64_t kPlayerIdOffset           = 0x2D0;
    constexpr uint64_t kPriDataPoolOffset        = 0x68;

    // Caso COW_GamePlay_PlayerID_o já esteja declarada em GameLogic.h ou outro header,
    // remova este bloco para evitar redefinição.
#ifndef COW_GAMEPLAY_PLAYERID_O_DEFINED
#define COW_GAMEPLAY_PLAYERID_O_DEFINED
    struct COW_GamePlay_PlayerID_o {
        int32_t m_TeamID = 0;
    };
#endif
}

uint64_t getMatchGame(uint64_t moduleBase) {
    if (!isValidPtr(moduleBase)) {
        return 0;
    }

    uint64_t gameFacadeTypeInfo = 0;
    uint64_t gameFacadeStatic = 0;
    uint64_t matchGame = 0;

    if (!TryReadAddr(moduleBase + kGameFacadeTypeInfoOffset, gameFacadeTypeInfo) || !isValidPtr(gameFacadeTypeInfo)) {
        return 0;
    }
    if (!TryReadAddr(gameFacadeTypeInfo + kStaticFieldsOffset, gameFacadeStatic) || !isValidPtr(gameFacadeStatic)) {
        return 0;
    }
    if (!TryReadAddr(gameFacadeStatic, matchGame) || !isValidPtr(matchGame)) {
        return 0;
    }

    return matchGame;
}

uint64_t getMatch(uint64_t matchgame) {
    uint64_t match = 0;
    return (isValidPtr(matchgame) && TryReadAddr(matchgame + kMatchOffset, match)) ? match : 0;
}

uint64_t CameraMain(uint64_t matchgame) {
    uint64_t cameraControllerManager = 0;
    uint64_t cameraMain = 0;

    if (!isValidPtr(matchgame) || !TryReadAddr(matchgame + kCameraManagerOffset, cameraControllerManager)) {
        return 0;
    }
    if (!isValidPtr(cameraControllerManager) || !TryReadAddr(cameraControllerManager + kCameraMainOffset, cameraMain)) {
        return 0;
    }

    return cameraMain;
}

float* GetViewMatrix(uint64_t cameraMain) {
    static float matrix[16] = {0};

    uint64_t v1 = 0;
    if (!isValidPtr(cameraMain) || !TryReadAddr(cameraMain + kCameraDataOffset, v1) || !isValidPtr(v1)) {
        return matrix;
    }

    // Lê os 16 floats (64 bytes) em uma única chamada de memória
    _read(v1 + kViewMatrixOffset, matrix, sizeof(matrix));
    return matrix;
}

uint64_t getTransNode(uint64_t BodyPart) {
    uint64_t transNode = 0;
    return (isValidPtr(BodyPart) && TryReadAddr(BodyPart + kTransNodeOffset, transNode)) ? transNode : 0;
}

uint64_t getHead(uint64_t player) {
    uint64_t bodyPart = 0;
    if (!isValidPtr(player) || !TryReadAddr(player + kHeadBodyPartOffset, bodyPart)) {
        return 0;
    }
    return getTransNode(bodyPart);
}

uint64_t getRightToeNode(uint64_t player) {
    uint64_t bodyPart = 0;
    if (!isValidPtr(player) || !TryReadAddr(player + kRightToeBodyPartOffset, bodyPart)) {
        return 0;
    }
    return getTransNode(bodyPart);
}

uint64_t getLocalPlayer(uint64_t match) {
    uint64_t localPlayer = 0;
    return (isValidPtr(match) && TryReadAddr(match + kLocalPlayerOffset, localPlayer)) ? localPlayer : 0;
}

bool isLocalTeamMate(uint64_t localPlayer, uint64_t Player) {
    if (!isValidPtr(localPlayer) || !isValidPtr(Player)) {
        return false;
    }

    COW_GamePlay_PlayerID_o myPlayerID{};
    COW_GamePlay_PlayerID_o targetPlayerID{};

    if (!TryReadAddr(localPlayer + kPlayerIdOffset, myPlayerID) ||
        !TryReadAddr(Player + kPlayerIdOffset, targetPlayerID)) {
        return false;
    }

    return myPlayerID.m_TeamID == targetPlayerID.m_TeamID;
}

int GetDataUInt16(uint64_t player, int varID) {
    if (!isValidPtr(player) || varID < 0) {
        return 0;
    }

    uint64_t ipriDataPool = 0;
    if (!TryReadAddr(player + kPriDataPoolOffset, ipriDataPool) || !isValidPtr(ipriDataPool)) {
        return 0;
    }

    uint64_t v2 = 0;
    uint64_t v4 = 0;
    int32_t value = 0;

    if (!TryReadAddr(ipriDataPool + 0x10, v2) || !isValidPtr(v2)) {
        return 0;
    }
    if (!TryReadAddr(v2 + static_cast<uint64_t>(varID) * 0x8ULL + 0x20ULL, v4) || !isValidPtr(v4)) {
        return 0;
    }
    if (!TryReadAddr(v4 + 0x18ULL, value)) {
        return 0;
    }

    return value;
}

int get_CurHP(uint64_t Player) {
    return GetDataUInt16(Player, 0);
}

int get_MaxHP(uint64_t Player) {
    return GetDataUInt16(Player, 1);
}
