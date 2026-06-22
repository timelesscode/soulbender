package main

import rl "vendor:raylib"
import "core:math"
import "core:math/rand"
import "core:strings"
import "core:fmt"
import "core:time"
import "core:mem"

SCREEN_W :: 1280
SCREEN_H :: 720
TILE_SIZE :: 32
MAP_W :: 25
MAP_H :: 18

MAX_SPIRITS :: 6
DIALOG_LINES :: 4
DIALOG_LEN :: 80
BATTLE_LOG_SIZE :: 8

Scene :: enum {
    SCENE_OVERWORLD,
    SCENE_BATTLE,
    SCENE_MENU,
    SCENE_SPIRIT_LIST,
    SCENE_GAMEOVER,
    SCENE_WIN,
}

BattlePhase :: enum {
    BATTLE_PLAYER_TURN,
    BATTLE_SPIRIT_SELECT,
    BATTLE_SPIRIT_ACTION,
    BATTLE_ANIM,
    BATTLE_ENEMY_TURN,
    BATTLE_NEGOTIATE,
    BATTLE_RESULT,
    BATTLE_END,
    BATTLE_ITEM_SELECT,
}

BattleAction :: enum {
    ACTION_NONE,
    ACTION_STRIKE,
    ACTION_SPIRIT_ATTACK,
    ACTION_SPIRIT_SKILL,
    ACTION_BIND,
    ACTION_PLEAD,
    ACTION_BRIBE,
    ACTION_FLEE,
}

Element :: enum {
    ELEM_FIRE,
    ELEM_WATER,
    ELEM_EARTH,
    ELEM_WIND,
    ELEM_DARK,
    ELEM_HOLY,
    ELEM_BEAST,
    ELEM_GHOST,
    ELEM_COUNT,
}

Area :: enum {
    AREA_VILLAGE,
    AREA_FOREST,
    AREA_RUINS,
    AREA_COUNT,
}

StatusEffect :: enum {
    STATUS_NONE = 0,
    STATUS_BURN,
    STATUS_PARALYZE,
}

ItemType :: enum {
    ITEM_HEAL_S,
    ITEM_HEAL_M,
    ITEM_MP_VIAL,
    ITEM_ANTIDOTE,
    ITEM_ESCAPE_DUST,
    ITEM_SPIRIT_CANDY,
}

ITEM_TYPE_COUNT :: 6

SkillType :: enum {
    SKILL_NONE,
    SKILL_BASIC_ATTACK,
    SKILL_ELEMENTAL_BLAST,
    SKILL_HEAL,
    SKILL_BUFF,
    SKILL_DEBUFF,
    SKILL_DRAIN,
}

SpiritSkill :: struct {
    name: [24]u8,
    type: SkillType,
    mpCost: i32,
    power: i32,
    buffTarget: i32,
    accuracy: f32,
    statusChance: f32,
    applyStatus: StatusEffect,
    description: [48]u8,
    techLevel: i32,
    techXp: i32,
}

Spirit :: struct {
    name: [32]u8,
    hp, maxHp: i32,
    mp, maxMp: i32,
    atk, def, spd: i32,
    level: i32,
    xp: i32,
    elem: Element,
    alive: bool,
    greed, pride, pity: i32,
    status: StatusEffect,
    atkStage: i32,
    defStage: i32,
    skill1: SpiritSkill,
    skill2: SpiritSkill,
    currentMp: i32,
}

Player :: struct {
    x, y: i32,
    facing: i32,
    animTimer: f32,
    animFrame: i32,
    party: [MAX_SPIRITS]Spirit,
    partyCount: i32,
    currentSpirit: i32,
    hp, maxHp: i32,
    mp, maxMp: i32,
    gold: i32,
    currentArea: Area,
    movedThisTick: bool,
    itemQty: [ITEM_TYPE_COUNT]i32,
    playerTechs: [3]bool,
    stepsSinceItem: i32,
}

Dialog :: struct {
    lines: [DIALOG_LINES][DIALOG_LEN]u8,
    lineCount: i32,
    displayedChars: i32,
    typeTimer: f32,
    active: bool,
    finished: bool,
}

ELEM_COUNT :: 8
AREA_COUNT :: 3

ELEM_EFFECT := [ELEM_COUNT][ELEM_COUNT]f32{
    {0.5, 2.0, 1.0, 1.0, 1.0, 1.0, 1.5, 1.0},
    {2.0, 0.5, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0},
    {1.0, 1.0, 0.5, 2.0, 1.0, 1.0, 1.0, 1.0},
    {1.0, 1.0, 2.0, 0.5, 1.0, 1.0, 1.0, 1.5},
    {1.0, 1.0, 1.0, 1.0, 0.5, 2.0, 1.0, 1.5},
    {1.0, 1.0, 1.0, 1.0, 2.0, 0.5, 1.0, 1.0},
    {1.5, 1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 1.0},
    {1.0, 1.0, 1.0, 1.5, 1.5, 1.0, 1.0, 0.5},
}

gMaps: [AREA_COUNT][MAP_H][MAP_W]i32 = {
    {
        {1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1},
        {1,0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,1,1,0,0,0,0,0,1,0,0,1,1,1,0,0,0,0,0,1,1,0,1},
        {1,0,0,1,1,0,0,0,0,0,1,0,0,1,1,1,0,0,0,0,0,1,1,0,1},
        {1,0,0,0,0,0,2,2,2,2,2,2,2,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,2,0,0,0,0,0,2,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,2,0,4,0,0,0,2,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,2,0,0,0,0,0,2,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,2,2,2,2,2,2,2,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,3,3,3,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,3,3,3,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,1,1,1,1,1,1,1,1,1,1,1,2,2,1,1,1,1,1,1,1,1,1,1,1},
    },
    {
        {1,1,1,1,1,1,2,2,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1},
        {1,0,0,0,0,1,0,0,1,0,0,0,1,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,1,1,0,1,0,0,1,0,1,0,1,0,1,1,0,0,1,1,0,0,0,0,1},
        {1,0,1,1,0,0,0,0,0,0,1,0,0,0,1,1,0,0,1,1,0,0,0,0,1},
        {1,0,0,0,0,1,0,0,1,0,0,0,1,0,0,0,0,0,0,0,0,1,0,0,1},
        {1,1,0,0,1,1,0,0,1,1,0,0,1,1,0,0,1,1,0,0,1,1,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,1,0,0,1,0,1,0,0,1,0,0,1,0,0,0,1,0,0,1,0,0,1,1},
        {1,0,0,0,3,3,3,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,3,3,3,0,0,0,1,1,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,1,0,0,0,0,0,0,0,1,1,0,0,0,0,0,1,0,0,0,0,1,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,1,1,0,0,0,0,0,0,0,0,0,0,1,1,0,0,0,0,0,4,0,1},
        {1,0,0,1,1,0,0,0,0,0,0,0,0,0,0,1,1,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,1,0,0,1,0,0,1,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,1,1,1,1,1,1,1,1,1,1,1,2,2,1,1,1,1,1,1,1,1,1,1,1},
    },
    {
        {1,1,1,1,1,1,2,2,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,1,1,1,0,0,0,0,0,1,1,0,0,0,0,0,0,1,0,0,0,0,0,1},
        {1,0,1,0,1,0,0,0,0,0,1,1,0,0,0,0,0,0,1,0,0,0,0,0,1},
        {1,0,1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,1,0,0,0,0,0,0,0,1,0,0,0,0,0,1,0,0,0,1},
        {1,0,0,0,0,0,1,0,0,0,0,0,0,0,1,0,0,0,0,0,1,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,1,0,0,0,0,0,0,1,1,1,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,1,0,0,0,0,0,0,1,4,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,1,0,0,0,0,0,0,1,1,1,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,1,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,1,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1},
        {1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1},
    },
}

make_spirit :: proc(name: string, hp, maxHp, mp, maxMp, atk, def, spd, level, xp: i32, elem: Element, alive: bool, greed, pride, pity: i32) -> Spirit {
    s: Spirit
    copy(s.name[:], name)
    s.hp = hp
    s.maxHp = maxHp
    s.mp = mp
    s.maxMp = maxMp
    s.atk = atk
    s.def = def
    s.spd = spd
    s.level = level
    s.xp = xp
    s.elem = elem
    s.alive = alive
    s.greed = greed
    s.pride = pride
    s.pity = pity
    s.status = .STATUS_NONE
    s.atkStage = 0
    s.defStage = 0
    s.currentMp = maxMp
    return s
}

gVillageSpirits := []Spirit{
    make_spirit("Emberkid", 18, 18, 8, 8, 5, 3, 6, 3, 0, .ELEM_FIRE, true, 3, 5, 7),
    make_spirit("Mistwraith", 14, 14, 12, 12, 3, 4, 8, 2, 0, .ELEM_WATER, true, 2, 3, 8),
    make_spirit("Stoneback", 20, 20, 6, 6, 4, 6, 3, 3, 0, .ELEM_EARTH, true, 4, 7, 4),
    make_spirit("Leafsoul", 12, 12, 14, 14, 4, 3, 9, 2, 0, .ELEM_WIND, true, 5, 4, 6),
    make_spirit("Gloomshade", 16, 16, 10, 10, 6, 3, 7, 4, 0, .ELEM_DARK, true, 6, 6, 5),
}

gForestSpirits := []Spirit{
    make_spirit("Thornhound", 24, 24, 8, 8, 7, 5, 6, 5, 0, .ELEM_BEAST, true, 4, 6, 4),
    make_spirit("Willowisp", 18, 18, 14, 14, 5, 3, 10, 5, 0, .ELEM_GHOST, true, 2, 4, 9),
    make_spirit("Bogreek", 28, 28, 6, 6, 8, 7, 4, 6, 0, .ELEM_WATER, true, 5, 7, 3),
    make_spirit("Cinderhawk", 22, 22, 10, 10, 9, 4, 8, 6, 0, .ELEM_FIRE, true, 3, 8, 5),
    make_spirit("Mosscreep", 20, 20, 12, 12, 6, 6, 6, 5, 0, .ELEM_EARTH, true, 6, 5, 6),
    make_spirit("Shadowfang", 25, 25, 8, 8, 8, 5, 7, 7, 0, .ELEM_DARK, true, 7, 5, 4),
}

gRuinsSpirits := []Spirit{
    make_spirit("Ashrevenant", 32, 32, 12, 12, 10, 6, 7, 9, 0, .ELEM_GHOST, true, 3, 8, 6),
    make_spirit("Ironbound", 38, 38, 8, 8, 11, 9, 4, 9, 0, .ELEM_EARTH, true, 5, 9, 3),
    make_spirit("Voidkite", 28, 28, 16, 16, 9, 4, 11, 8, 0, .ELEM_DARK, true, 2, 5, 9),
    make_spirit("Solarwing", 30, 30, 14, 14, 10, 5, 9, 10, 0, .ELEM_HOLY, true, 4, 7, 7),
    make_spirit("Dreadmaw", 40, 40, 10, 10, 12, 8, 5, 10, 0, .ELEM_BEAST, true, 6, 8, 4),
    make_spirit("Oblivion", 35, 35, 18, 18, 11, 6, 8, 12, 0, .ELEM_DARK, true, 1, 6, 8),
}

COL_BG := rl.Color{12, 8, 20, 255}
COL_PANEL := rl.Color{22, 15, 38, 255}
COL_PANEL2 := rl.Color{32, 22, 55, 255}
COL_BORDER := rl.Color{90, 60, 140, 255}
COL_BORDER2 := rl.Color{160, 100, 220, 255}
COL_TEXT := rl.Color{230, 220, 255, 255}
COL_TEXT_DIM := rl.Color{120, 100, 160, 255}
COL_ACCENT := rl.Color{200, 80, 255, 255}
COL_FIRE := rl.Color{255, 100, 40, 255}
COL_WATER := rl.Color{60, 160, 255, 255}
COL_EARTH := rl.Color{90, 180, 60, 255}
COL_WIND := rl.Color{140, 230, 200, 255}
COL_DARK := rl.Color{100, 50, 180, 255}
COL_HOLY := rl.Color{255, 240, 100, 255}
COL_BEAST := rl.Color{180, 100, 60, 255}
COL_GHOST := rl.Color{160, 200, 220, 255}
COL_HP_BAR := rl.Color{80, 220, 120, 255}
COL_HP_LOW := rl.Color{220, 80, 60, 255}
COL_MP_BAR := rl.Color{80, 140, 255, 255}
COL_GRASS := rl.Color{20, 50, 25, 255}
COL_TREE := rl.Color{15, 35, 18, 255}
COL_PATH := rl.Color{70, 60, 45, 255}
COL_WATER_TILE := rl.Color{20, 50, 100, 255}
COL_RUIN := rl.Color{55, 45, 70, 255}
COL_PLAYER := rl.Color{255, 220, 100, 255}
COL_SPECIAL := rl.Color{200, 150, 255, 255}
COL_BURN := rl.Color{255, 130, 30, 255}
COL_PARALYZE := rl.Color{200, 240, 80, 255}

gPlayer: Player
gScene: Scene = .SCENE_OVERWORLD
gDialog: Dialog
gEnemy: Spirit
gPhase: BattlePhase = .BATTLE_PLAYER_TURN
gSelected: BattleAction = .ACTION_NONE
gMenuCursor: i32 = 0
gBattleCursor: i32 = 0
gSpiritCursor: i32 = 0
gSpiritActionCursor: i32 = 0
gBattleAnim: f32 = 0.0
gBattleAnimHitPlayer: bool = false
gBattleAnimHitEnemy: bool = false
gEncounterCooldown: f32 = 0.0
gCanCapture: bool = false
gNegotiateResult: i32 = 0
gNegotiateAnim: f32 = 0.0
gResultMsg: [DIALOG_LEN]u8
gNextArea: Area = .AREA_VILLAGE
gAreaTransition: bool = false
gStepCounter: i32 = 0
gBossDefeated: [AREA_COUNT]bool = {false, false, false}
gBossTriggered: bool = false
gBoss: Spirit
gCamX, gCamY: f32 = 0, 0
gBattleLog: [BATTLE_LOG_SIZE][DIALOG_LEN]u8
gBattleLogHead: i32 = 0
gBattleLogCount: i32 = 0
gBattleItemCursor: i32 = 0
gBattleTurnCount: i32 = 0

elem_color :: proc(e: Element) -> rl.Color {
    switch e {
    case .ELEM_FIRE: return COL_FIRE
    case .ELEM_WATER: return COL_WATER
    case .ELEM_EARTH: return COL_EARTH
    case .ELEM_WIND: return COL_WIND
    case .ELEM_DARK: return COL_DARK
    case .ELEM_HOLY: return COL_HOLY
    case .ELEM_BEAST: return COL_BEAST
    case .ELEM_GHOST: return COL_GHOST
    case .ELEM_COUNT: return COL_TEXT
    }
    return COL_TEXT
}

elem_name :: proc(e: Element) -> cstring {
    switch e {
    case .ELEM_FIRE: return "FIRE"
    case .ELEM_WATER: return "WATER"
    case .ELEM_EARTH: return "EARTH"
    case .ELEM_WIND: return "WIND"
    case .ELEM_DARK: return "DARK"
    case .ELEM_HOLY: return "HOLY"
    case .ELEM_BEAST: return "BEAST"
    case .ELEM_GHOST: return "GHOST"
    case .ELEM_COUNT: return "???"
    }
    return "???"
}

stage_multiplier :: proc(stage: i32) -> f32 {
    mults := [7]f32{0.50, 0.67, 0.80, 1.00, 1.25, 1.50, 2.00}
    s := stage
    if s < -3 { s = -3 }
    if s > 3 { s = 3 }
    return mults[s + 3]
}

status_name :: proc(s: StatusEffect) -> cstring {
    switch s {
    case .STATUS_BURN: return "BRN"
    case .STATUS_PARALYZE: return "PAR"
    case .STATUS_NONE: return ""
    }
    return ""
}

status_color :: proc(s: StatusEffect) -> rl.Color {
    switch s {
    case .STATUS_BURN: return COL_BURN
    case .STATUS_PARALYZE: return COL_PARALYZE
    case .STATUS_NONE: return COL_TEXT
    }
    return COL_TEXT
}

add_battle_log :: proc(msg: cstring) {
    len := len(msg)
    if len >= DIALOG_LEN - 1 {
        len = DIALOG_LEN - 1
    }
    mem.copy(&gBattleLog[gBattleLogHead][0], rawptr(msg), len)
    gBattleLog[gBattleLogHead][len] = 0
    gBattleLogHead = (gBattleLogHead + 1) % BATTLE_LOG_SIZE
    if gBattleLogCount < BATTLE_LOG_SIZE {
        gBattleLogCount += 1
    }
}

dialog_set :: proc(line1, line2, line3, line4: cstring) {
    gDialog.lineCount = 0
    gDialog.displayedChars = 0
    gDialog.typeTimer = 0.0
    gDialog.active = true
    gDialog.finished = false
    
    if line1 != nil && (cast([^]u8)line1)[0] != 0 {
        len := len(line1)
        if len >= DIALOG_LEN - 1 { len = DIALOG_LEN - 1 }
        mem.copy(&gDialog.lines[gDialog.lineCount][0], rawptr(line1), len)
        gDialog.lines[gDialog.lineCount][len] = 0
        gDialog.lineCount += 1
    }
    if line2 != nil && (cast([^]u8)line2)[0] != 0 {
        len := len(line2)
        if len >= DIALOG_LEN - 1 { len = DIALOG_LEN - 1 }
        mem.copy(&gDialog.lines[gDialog.lineCount][0], rawptr(line2), len)
        gDialog.lines[gDialog.lineCount][len] = 0
        gDialog.lineCount += 1
    }
    if line3 != nil && (cast([^]u8)line3)[0] != 0 {
        len := len(line3)
        if len >= DIALOG_LEN - 1 { len = DIALOG_LEN - 1 }
        mem.copy(&gDialog.lines[gDialog.lineCount][0], rawptr(line3), len)
        gDialog.lines[gDialog.lineCount][len] = 0
        gDialog.lineCount += 1
    }
    if line4 != nil && (cast([^]u8)line4)[0] != 0 {
        len := len(line4)
        if len >= DIALOG_LEN - 1 { len = DIALOG_LEN - 1 }
        mem.copy(&gDialog.lines[gDialog.lineCount][0], rawptr(line4), len)
        gDialog.lines[gDialog.lineCount][len] = 0
        gDialog.lineCount += 1
    }
}

total_dialog_chars :: proc() -> i32 {
    total := 0
    for i in 0..<gDialog.lineCount {
        total += len(cstring(&gDialog.lines[i][0]))
    }
    return i32(total)
}

init_spirit_skills :: proc(s: ^Spirit) {
    s.currentMp = s.maxMp
    s.status = .STATUS_NONE
    s.atkStage = 0
    s.defStage = 0
    
    name := "Spirit Strike"
    mem.copy(&s.skill1.name[0], raw_data(name), len(name))
    s.skill1.type = .SKILL_BASIC_ATTACK
    s.skill1.mpCost = 0
    s.skill1.power = s.atk
    s.skill1.buffTarget = 0
    s.skill1.accuracy = 0.95
    s.skill1.statusChance = 0.0
    s.skill1.applyStatus = .STATUS_NONE
    s.skill1.techLevel = 1
    s.skill1.techXp = 0
    desc := "Basic physical attack"
    mem.copy(&s.skill1.description[0], raw_data(desc), len(desc))

    mem.zero(&s.skill2, size_of(SpiritSkill))
    s.skill2.type = .SKILL_NONE
    
    if s.level < 2 { return }
    
    switch s.elem {
    case .ELEM_FIRE:
        name2 := "Flame Burst"
        mem.copy(&s.skill2.name[0], raw_data(name2), len(name2))
        s.skill2.type = .SKILL_ELEMENTAL_BLAST
        s.skill2.mpCost = 6
        s.skill2.power = s.atk * 2
        s.skill2.accuracy = 0.85
        s.skill2.statusChance = 0.30
        s.skill2.applyStatus = .STATUS_BURN
        desc2 := "Blazing hit, 30% Burn"
        mem.copy(&s.skill2.description[0], raw_data(desc2), len(desc2))
    case .ELEM_WATER:
        name2 := "Healing Rain"
        mem.copy(&s.skill2.name[0], raw_data(name2), len(name2))
        s.skill2.type = .SKILL_HEAL
        s.skill2.mpCost = 8
        s.skill2.power = s.maxHp / 3 + 2
        s.skill2.accuracy = 1.0
        desc2 := "Restore HP"
        mem.copy(&s.skill2.description[0], raw_data(desc2), len(desc2))
    case .ELEM_EARTH:
        name2 := "Rock Shield"
        mem.copy(&s.skill2.name[0], raw_data(name2), len(name2))
        s.skill2.type = .SKILL_BUFF
        s.skill2.mpCost = 5
        s.skill2.power = 1
        s.skill2.buffTarget = 1
        s.skill2.accuracy = 1.0
        desc2 := "Raise own DEF"
        mem.copy(&s.skill2.description[0], raw_data(desc2), len(desc2))
    case .ELEM_WIND:
        name2 := "Gust Strike"
        mem.copy(&s.skill2.name[0], raw_data(name2), len(name2))
        s.skill2.type = .SKILL_ELEMENTAL_BLAST
        s.skill2.mpCost = 5
        s.skill2.power = i32(f32(s.atk) * 1.5)
        s.skill2.accuracy = 0.90
        s.skill2.statusChance = 0.35
        s.skill2.applyStatus = .STATUS_PARALYZE;        desc2 := "Wind slash, 35% Paralyze"
        mem.copy(&s.skill2.description[0], raw_data(desc2), len(desc2))
    case .ELEM_DARK:
        name2 := "Life Drain"
        mem.copy(&s.skill2.name[0], raw_data(name2), len(name2))
        s.skill2.type = .SKILL_DRAIN
        s.skill2.mpCost = 7
        s.skill2.power = s.atk
        s.skill2.accuracy = 0.80
        desc2 := "Steal HP from enemy"
        mem.copy(&s.skill2.description[0], raw_data(desc2), len(desc2))
    case .ELEM_HOLY:
        name2 := "Holy Mend"
        mem.copy(&s.skill2.name[0], raw_data(name2), len(name2))
        s.skill2.type = .SKILL_HEAL
        s.skill2.mpCost = 6
        s.skill2.power = s.maxHp / 2
        s.skill2.accuracy = 1.0
        desc2 := "Major HP restore"
        mem.copy(&s.skill2.description[0], raw_data(desc2), len(desc2))
    case .ELEM_BEAST:
        name2 := "Feral Rage"
        mem.copy(&s.skill2.name[0], raw_data(name2), len(name2))
        s.skill2.type = .SKILL_BUFF
        s.skill2.mpCost = 4
        s.skill2.power = 1
        s.skill2.buffTarget = 0
        s.skill2.accuracy = 1.0
        desc2 := "Raise own ATK"
        mem.copy(&s.skill2.description[0], raw_data(desc2), len(desc2))
    case .ELEM_GHOST:
        name2 := "Soul Curse"
        mem.copy(&s.skill2.name[0], raw_data(name2), len(name2))
        s.skill2.type = .SKILL_DEBUFF
        s.skill2.mpCost = 6
        s.skill2.power = 1
        s.skill2.buffTarget = 1
        s.skill2.accuracy = 0.80
        s.skill2.statusChance = 0.25
        s.skill2.applyStatus = .STATUS_PARALYZE
        desc2 := "Lower enemy DEF, 25% Paralyze"
        mem.copy(&s.skill2.description[0], raw_data(desc2), len(desc2))
    case .ELEM_COUNT:
        return
    }
    s.skill2.techLevel = 1
    s.skill2.techXp = 0
}

get_element_multiplier :: proc(attacker, defender: Element) -> f32 {
    return ELEM_EFFECT[attacker][defender]
}

perform_spirit_attack :: proc(attacker, defender: ^Spirit, power: i32) -> i32 {
    elemMult := get_element_multiplier(attacker.elem, defender.elem)
    atkMult := stage_multiplier(attacker.atkStage)
    defMult := stage_multiplier(defender.defStage)
    damage := i32(f32(power) * elemMult * atkMult / defMult)
    damage += (rand.int31_max(damage/4 + 1) - damage/8)
    if damage < 1 { damage = 1 }
    defender.hp -= damage
    if defender.hp < 0 { defender.hp = 0 }
    return damage
}

apply_burn_damage :: proc(s: ^Spirit) {
    dmg := (s.maxHp * 5) / 100
    if dmg < 1 { dmg = 1 }
    s.hp -= dmg
    if s.hp < 1 { s.hp = 1 }
    msg: [DIALOG_LEN]u8
    fmt.bprintf(msg[:], "%s is hurt by burn! -%d HP", cstring(&s.name[0]), dmg)
    add_battle_log(cstring(&msg[0]))
}

perform_spirit_skill :: proc(spirit, target: ^Spirit, skill: ^SpiritSkill) -> bool {
    if spirit.currentMp < skill.mpCost {
        msg: [DIALOG_LEN]u8
        fmt.bprintf(msg[:], "%s has no MP for %s!", cstring(&spirit.name[0]), cstring(&skill.name[0]))
        dialog_set(cstring(&msg[0]), "", "", "")
        add_battle_log(cstring(&msg[0]))
        return false
    }
    
    spirit.currentMp -= skill.mpCost
    msg: [DIALOG_LEN]u8
    
    if f32(rand.uint32()) / f32(0x7fffffff) > skill.accuracy {
        fmt.bprintf(msg[:], "%s used %s... but missed!", cstring(&spirit.name[0]), cstring(&skill.name[0]))
        dialog_set(cstring(&msg[0]), "", "", "")
        add_battle_log(cstring(&msg[0]))
        return false
    }
    
    targetKO := false
    
    switch skill.type {
    case .SKILL_BASIC_ATTACK, .SKILL_ELEMENTAL_BLAST:
        damage := perform_spirit_attack(spirit, target, skill.power)
        fmt.bprintf(msg[:], "%s: %s - %d dmg!", cstring(&spirit.name[0]), cstring(&skill.name[0]), damage)
        gBattleAnimHitEnemy = true
        targetKO = (target.hp <= 0)
    case .SKILL_HEAL:
        heal := skill.power
        spirit.hp += heal
        if spirit.hp > spirit.maxHp { spirit.hp = spirit.maxHp }
        fmt.bprintf(msg[:], "%s: %s - +%d HP!", cstring(&spirit.name[0]), cstring(&skill.name[0]), heal)
    case .SKILL_BUFF:
        stage := skill.buffTarget == 0 ? &spirit.atkStage : &spirit.defStage
        stage^ += skill.power
        if stage^ > 3 { stage^ = 3 }
        fmt.bprintf(msg[:], "%s: %s - %s rose!", cstring(&spirit.name[0]), cstring(&skill.name[0]), skill.buffTarget==0 ? "ATK" : "DEF")
    case .SKILL_DEBUFF:
        stage := skill.buffTarget == 0 ? &target.atkStage : &target.defStage
        stage^ -= skill.power
        if stage^ < -3 { stage^ = -3 }
        fmt.bprintf(msg[:], "%s: %s - enemy %s fell!", cstring(&spirit.name[0]), cstring(&skill.name[0]), skill.buffTarget==0 ? "ATK" : "DEF")
    case .SKILL_DRAIN:
        damage := perform_spirit_attack(spirit, target, skill.power)
        heal := damage / 2
        spirit.hp += heal
        if spirit.hp > spirit.maxHp { spirit.hp = spirit.maxHp }
        fmt.bprintf(msg[:], "%s drained %d HP!", cstring(&spirit.name[0]), damage)
        gBattleAnimHitEnemy = true
        targetKO = (target.hp <= 0)
    case .SKILL_NONE:
        return false
    }
    
    dialog_set(cstring(&msg[0]), "", "", "")
    add_battle_log(cstring(&msg[0]))

    if skill.statusChance > 0.0 && target.status == .STATUS_NONE && !targetKO {
        if f32(rand.uint32()) / f32(0x7fffffff) < skill.statusChance {
            target.status = skill.applyStatus
            s2: [DIALOG_LEN]u8
            if skill.applyStatus == .STATUS_BURN {
                fmt.bprintf(s2[:], "%s was burned!", cstring(&target.name[0]))
            } else {
                fmt.bprintf(s2[:], "%s was paralyzed!", cstring(&target.name[0]))
            }
            add_battle_log(cstring(&s2[0]))
            dialog_set(cstring(&msg[0]), cstring(&s2[0]), "", "")
        }
    }

    gain_tech_xp(skill)
    return targetKO
}

item_name :: proc(t: ItemType) -> cstring {
    switch t {
    case .ITEM_HEAL_S:       return "Herb"
    case .ITEM_HEAL_M:       return "Spirit Draught"
    case .ITEM_MP_VIAL:      return "Ether Vial"
    case .ITEM_ANTIDOTE:     return "Purifier"
    case .ITEM_ESCAPE_DUST:  return "Smoke Dust"
    case .ITEM_SPIRIT_CANDY: return "Spirit Candy"
    }
    return "???"
}

item_desc :: proc(t: ItemType) -> cstring {
    switch t {
    case .ITEM_HEAL_S:       return "Restore 20 HP"
    case .ITEM_HEAL_M:       return "Restore 50% max HP"
    case .ITEM_MP_VIAL:      return "Restore 15 MP"
    case .ITEM_ANTIDOTE:     return "Cure all status"
    case .ITEM_ESCAPE_DUST:  return "Escape battle safely"
    case .ITEM_SPIRIT_CANDY: return "Restore all spirits HP/4"
    }
    return ""
}

give_item :: proc(t: ItemType) {
    if gPlayer.itemQty[int(t)] < 9 {
        gPlayer.itemQty[int(t)] += 1
    }
}

try_enemy_drop :: proc() {
    drop_rate: u32 = 30
    if gBossTriggered { drop_rate = 100 }
    if rand.uint32() % 100 >= drop_rate { return }
    roll := rand.uint32() % 6
    t: ItemType
    switch roll {
    case 0: t = .ITEM_HEAL_S
    case 1: t = .ITEM_HEAL_M
    case 2: t = .ITEM_MP_VIAL
    case 3: t = .ITEM_ANTIDOTE
    case 4: t = .ITEM_ESCAPE_DUST
    case: t = .ITEM_SPIRIT_CANDY
    }
    if gPlayer.itemQty[int(t)] < 9 {
        gPlayer.itemQty[int(t)] += 1
        msg: [DIALOG_LEN]u8
        fmt.bprintf(msg[:], "Dropped: %s!", item_name(t))
        add_battle_log(cstring(&msg[0]))
    }
}

try_find_overworld_item :: proc() {
    gPlayer.stepsSinceItem += 1
    if gPlayer.stepsSinceItem < 15 { return }
    if rand.uint32() % 10 != 0 { return }
    gPlayer.stepsSinceItem = 0
    roll := rand.uint32() % 4
    t: ItemType
    switch roll {
    case 0: t = .ITEM_HEAL_S
    case 1: t = .ITEM_MP_VIAL
    case 2: t = .ITEM_ANTIDOTE
    case: t = .ITEM_SPIRIT_CANDY
    }
    give_item(t)
    msg: [DIALOG_LEN]u8
    fmt.bprintf(msg[:], "You found a %s!", item_name(t))
    dialog_set(cstring(&msg[0]), "", "", "")
}

use_battle_item :: proc(t: ItemType) {
    if gPlayer.itemQty[int(t)] <= 0 {
        dialog_set("None left!", "", "", "")
        gPhase = .BATTLE_PLAYER_TURN
        return
    }
    gPlayer.itemQty[int(t)] -= 1
    msg: [DIALOG_LEN]u8
    switch t {
    case .ITEM_HEAL_S:
        gPlayer.hp = min(gPlayer.maxHp, gPlayer.hp + 20)
        fmt.bprintf(msg[:], "Herb used! Player +20 HP.")
    case .ITEM_HEAL_M:
        heal := gPlayer.maxHp / 2
        gPlayer.hp = min(gPlayer.maxHp, gPlayer.hp + heal)
        fmt.bprintf(msg[:], "Spirit Draught! Player +%d HP.", heal)
    case .ITEM_MP_VIAL:
        gPlayer.mp = min(gPlayer.maxMp, gPlayer.mp + 15)
        fmt.bprintf(msg[:], "Ether Vial! +15 MP.")
    case .ITEM_ANTIDOTE:
        for i in 0..<gPlayer.partyCount {
            gPlayer.party[i].status = .STATUS_NONE
        }
        fmt.bprintf(msg[:], "Purifier! Status cleared.")
    case .ITEM_ESCAPE_DUST:
        fmt.bprintf(msg[:], "Smoke Dust! Escaped!")
        dialog_set(cstring(&msg[0]), "", "", "")
        add_battle_log(cstring(&msg[0]))
        gPhase = .BATTLE_RESULT
        gNegotiateResult = -1
        return
    case .ITEM_SPIRIT_CANDY:
        for i in 0..<gPlayer.partyCount {
            s := &gPlayer.party[i]
            s.hp = min(s.maxHp, s.hp + max(i32(1), s.maxHp / 4))
        }
        fmt.bprintf(msg[:], "Spirit Candy! Spirits restored.")
    }
    dialog_set(cstring(&msg[0]), "", "", "")
    add_battle_log(cstring(&msg[0]))
    gPhase = .BATTLE_ENEMY_TURN
}

gain_tech_xp :: proc(skill: ^SpiritSkill) {
    if skill.techLevel >= 5 { return }
    xp: i32 = 10 + skill.techLevel * 5
    skill.techXp += xp
    threshold := (skill.techLevel + 1) * 25
    if skill.techXp < threshold { return }
    skill.techXp -= threshold
    skill.techLevel += 1
    skill.power = i32(f32(skill.power) * 1.18)
    if skill.accuracy < 1.0 {
        skill.accuracy = min(f32(1.0), skill.accuracy + 0.04)
    }
    if skill.statusChance > 0 {
        skill.statusChance = min(f32(0.8), skill.statusChance + 0.05)
    }
    nm: [DIALOG_LEN]u8
    fmt.bprintf(nm[:], "TECH LV.%d: %s!", skill.techLevel, cstring(&skill.name[0]))
    add_battle_log(cstring(&nm[0]))
    check_player_tech_unlock()
}

check_player_tech_unlock :: proc() {
    totalLevels: i32 = 0
    maxLevel: i32 = 0
    for i in 0..<gPlayer.partyCount {
        s := &gPlayer.party[i]
        tl1 := s.skill1.techLevel
        tl2 := s.skill2.techLevel
        totalLevels += tl1 + tl2
        if tl1 > maxLevel { maxLevel = tl1 }
        if tl2 > maxLevel { maxLevel = tl2 }
    }
    if maxLevel >= 2 && !gPlayer.playerTechs[0] {
        gPlayer.playerTechs[0] = true
        dialog_set("Technique absorbed!", "FOCUS STRIKE learned!", "(5 MP, 2x strike damage)", "")
    }
    if totalLevels >= 6 && !gPlayer.playerTechs[1] {
        gPlayer.playerTechs[1] = true
        dialog_set("Resonance unlocked!", "INSPIRE learned!", "(4 MP, boost active spirit ATK)", "")
    }
    if totalLevels >= 15 && !gPlayer.playerTechs[2] {
        gPlayer.playerTechs[2] = true
        dialog_set("Ultimate awakened!", "SPIRIT BOMB learned!", "(12 MP, all-spirit combined damage)", "")
    }
}

use_player_tech :: proc(techIdx: i32) {
    msg: [DIALOG_LEN]u8
    ko := false
    switch techIdx {
    case 0:
        if gPlayer.mp < 5 { dialog_set("Not enough MP! (need 5)", "", "", ""); gPhase = .BATTLE_PLAYER_TURN; return }
        gPlayer.mp -= 5
        dmg := (10 + gPlayer.partyCount * 4 + i32(rand.uint32() % 6)) * 2
        gEnemy.hp -= dmg
        if gEnemy.hp < 0 { gEnemy.hp = 0 }
        fmt.bprintf(msg[:], "FOCUS STRIKE! -%d HP!", dmg)
        gBattleAnimHitEnemy = true
        gBattleAnim = 0.0
        ko = gEnemy.hp <= 0
    case 1:
        if gPlayer.mp < 4 { dialog_set("Not enough MP! (need 4)", "", "", ""); gPhase = .BATTLE_PLAYER_TURN; return }
        if gPlayer.partyCount == 0 { dialog_set("No spirits to inspire!", "", "", ""); gPhase = .BATTLE_PLAYER_TURN; return }
        gPlayer.mp -= 4
        best := gPlayer.currentSpirit
        gPlayer.party[best].atkStage = min(i32(3), gPlayer.party[best].atkStage + 1)
        fmt.bprintf(msg[:], "INSPIRE! %s ATK rose!", cstring(&gPlayer.party[best].name[0]))
    case 2:
        if gPlayer.mp < 12 { dialog_set("Not enough MP! (need 12)", "", "", ""); gPhase = .BATTLE_PLAYER_TURN; return }
        gPlayer.mp -= 12
        totalAtk: i32 = 0
        for i in 0..<gPlayer.partyCount { totalAtk += gPlayer.party[i].atk }
        dmg := totalAtk * 2 + i32(rand.uint32() % u32(max(i32(1), totalAtk)))
        if dmg < 5 { dmg = 5 }
        gEnemy.hp -= dmg
        if gEnemy.hp < 0 { gEnemy.hp = 0 }
        fmt.bprintf(msg[:], "SPIRIT BOMB! -%d HP!", dmg)
        gBattleAnimHitEnemy = true
        gBattleAnim = 0.0
        ko = gEnemy.hp <= 0
    }
    dialog_set(cstring(&msg[0]), "", "", "")
    add_battle_log(cstring(&msg[0]))
    if ko {
        earned := 5 + i32(rand.uint32() % 10)
        gPlayer.gold += earned
        m2: [DIALOG_LEN]u8
        fmt.bprintf(m2[:], "%s dissipated. +%d gold.", cstring(&gEnemy.name[0]), earned)
        dialog_set(cstring(&msg[0]), cstring(&m2[0]), "Check log for XP!", "")
        add_battle_log(cstring(&m2[0]))
        try_enemy_drop()
        gPhase = .BATTLE_RESULT
        gNegotiateResult = -1
        grant_battle_xp()
    } else {
        gPhase = .BATTLE_ENEMY_TURN
    }
}

is_walkable :: proc(area: Area, tx, ty: i32) -> bool {
    if tx < 0 || ty < 0 || tx >= MAP_W || ty >= MAP_H { return false }
    t := gMaps[area][ty][tx]
    return t == 0 || t == 2 || t == 4
}

make_wild_spirit :: proc(area: Area) -> Spirit {
    s: Spirit
    switch area {
    case .AREA_VILLAGE:
        s = gVillageSpirits[int(rand.uint32() % 5)]
    case .AREA_FOREST:
        s = gForestSpirits[int(rand.uint32() % 6)]
    case .AREA_RUINS:
        s = gRuinsSpirits[int(rand.uint32() % 6)]
    case .AREA_COUNT:
        s = gVillageSpirits[0]
    }
    var := i32(rand.uint32() % 5) - 2
    s.hp = s.maxHp + var
    s.maxHp = s.hp
    init_spirit_skills(&s)
    return s
}

make_boss :: proc(area: Area) -> Spirit {
    b: Spirit = {}
    switch area {
    case .AREA_VILLAGE:
        name := "ELDER SPECTER"
        mem.copy(&b.name[0], raw_data(name), len(name))
        b.hp = 60; b.maxHp = 60
        b.mp = 20; b.maxMp = 20
        b.atk = 10; b.def = 5; b.spd = 7; b.level = 8
        b.elem = .ELEM_GHOST; b.greed = 2; b.pride = 9; b.pity = 3
    case .AREA_FOREST:
        name := "GREAT THORNLORD"
        mem.copy(&b.name[0], raw_data(name), len(name))
        b.hp = 90; b.maxHp = 90
        b.mp = 16; b.maxMp = 16
        b.atk = 14; b.def = 8; b.spd = 6; b.level = 14
        b.elem = .ELEM_BEAST; b.greed = 5; b.pride = 7; b.pity = 2
    case .AREA_RUINS:
        name := "KETHARA REVENANT"
        mem.copy(&b.name[0], raw_data(name), len(name))
        b.hp = 130; b.maxHp = 130
        b.mp = 24; b.maxMp = 24
        b.atk = 18; b.def = 10; b.spd = 9; b.level = 20
        b.elem = .ELEM_DARK; b.greed = 1; b.pride = 8; b.pity = 5
    case .AREA_COUNT:
        return b
    }
    b.xp = 0
    b.alive = true
    init_spirit_skills(&b)
    return b
}

grant_battle_xp :: proc() {
    xpGain := gEnemy.level * 8
    for i in 0..<gPlayer.partyCount {
        s := &gPlayer.party[i]
        s.xp += xpGain
        lm: [DIALOG_LEN]u8
        fmt.bprintf(lm[:], "%s +%d XP", cstring(&s.name[0]), xpGain)
        add_battle_log(cstring(&lm[0]))
        
        for s.xp >= s.level * 15 {
            s.xp -= s.level * 15
            s.level += 1
            s.atk += 1 + i32(rand.uint32() % 2)
            s.def += i32(rand.uint32() % 2)
            s.maxHp += 2 + i32(rand.uint32() % 3)
            s.maxMp += 1
            s.hp = s.maxHp
            s.mp = s.maxMp
            init_spirit_skills(s)
            fmt.bprintf(lm[:], ">>> %s Lv.%d! LEVEL UP! <<<", cstring(&s.name[0]), s.level)
            add_battle_log(cstring(&lm[0]))
        }
    }
    
    mpBack := 3 + gPlayer.partyCount
    gPlayer.mp += mpBack
    if gPlayer.mp > gPlayer.maxMp { gPlayer.mp = gPlayer.maxMp }
    
    for i in 0..<gPlayer.partyCount {
        gPlayer.party[i].atkStage = 0
        gPlayer.party[i].defStage = 0
    }
}

draw_panel :: proc(x, y, w, h: i32) {
    rl.DrawRectangle(x, y, w, h, COL_PANEL)
    rl.DrawRectangleLinesEx(rl.Rectangle{f32(x), f32(y), f32(w), f32(h)}, 2, COL_BORDER)
    rl.DrawRectangleLinesEx(rl.Rectangle{f32(x+2), f32(y+2), f32(w-4), f32(h-4)}, 1, rl.Color{60, 40, 100, 120})
}

draw_bar :: proc(x, y, w, h: i32, pct: f32, col: rl.Color) {
    rl.DrawRectangle(x, y, w, h, rl.Color{30, 20, 50, 200})
    filled := i32(f32(w) * pct)
    if filled > 0 {
        rl.DrawRectangle(x, y, filled, h, col)
    }
    rl.DrawRectangleLinesEx(rl.Rectangle{f32(x), f32(y), f32(w), f32(h)}, 1, COL_BORDER)
}

draw_spirit_glyph :: proc(cx, cy, size: i32, s: ^Spirit, pulse: f32) {
    ec := elem_color(s.elem)
    p := f32(math.sin_f32(pulse)) * 0.5 + 0.5
    r := size / 2
    
    rl.DrawCircleLines(cx, cy, f32(r) + 2 + p*4, rl.Color{ec.r, ec.g, ec.b, 100})
    rl.DrawCircleLines(cx, cy, f32(r), ec)
    
    switch s.elem {
    case .ELEM_FIRE:
        for i in 0..<6 {
            a := f32(i) * 60.0 * math.PI / 180.0 + pulse * 0.5
            rl.DrawLineEx(
                rl.Vector2{f32(cx) + math.cos_f32(a) * f32(r) * 0.3, f32(cy) + math.sin_f32(a) * f32(r) * 0.3},
                rl.Vector2{f32(cx) + math.cos_f32(a) * f32(r) * 0.9, f32(cy) + math.sin_f32(a) * f32(r) * 0.9},
                2, ec)
        }
        rl.DrawCircle(cx, cy, f32(r) * 0.2, ec)
    case .ELEM_WATER:
        rl.DrawCircleLines(cx, cy, f32(r) * 0.5, ec)
        rl.DrawCircleLines(cx, cy, f32(r) * 0.3, ec)
    case .ELEM_EARTH:
        rl.DrawRectangleLinesEx(rl.Rectangle{f32(cx - r/2), f32(cy - r/2), f32(r), f32(r)}, 2, ec)
    case .ELEM_WIND:
        for i in 0..<8 {
            a := f32(i) * 45.0 * math.PI / 180.0 + pulse
            a2 := a + 0.5
            rl.DrawLineEx(
                rl.Vector2{f32(cx) + math.cos_f32(a) * f32(r) * 0.2, f32(cy) + math.sin_f32(a) * f32(r) * 0.2},
                rl.Vector2{f32(cx) + math.cos_f32(a2) * f32(r) * 0.8, f32(cy) + math.sin_f32(a2) * f32(r) * 0.8},
                1.5, ec)
        }
    case .ELEM_DARK:
        for i in 0..<5 {
            a := f32(i) * 72.0 * math.PI / 180.0 - 90.0 * math.PI / 180.0 + pulse * 0.3
            a2 := f32(i+2) * 72.0 * math.PI / 180.0 - 90.0 * math.PI / 180.0 + pulse * 0.3
            rl.DrawLineEx(
                rl.Vector2{f32(cx) + math.cos_f32(a) * f32(r) * 0.8, f32(cy) + math.sin_f32(a) * f32(r) * 0.8},
                rl.Vector2{f32(cx) + math.cos_f32(a2) * f32(r) * 0.8, f32(cy) + math.sin_f32(a2) * f32(r) * 0.8},
                2, ec)
        }
    case .ELEM_HOLY:
        rl.DrawLineEx(rl.Vector2{f32(cx), f32(cy) - f32(r) * 0.8}, rl.Vector2{f32(cx), f32(cy) + f32(r) * 0.8}, 2, ec)
        rl.DrawLineEx(rl.Vector2{f32(cx) - f32(r) * 0.8, f32(cy)}, rl.Vector2{f32(cx) + f32(r) * 0.8, f32(cy)}, 2, ec)
        rl.DrawCircleLines(cx, cy, f32(r) * 0.4, ec)
    case .ELEM_BEAST:
        for i: i32 = -1; i <= 1; i += 1 {
            rl.DrawLineEx(
                rl.Vector2{f32(cx + i*10 - i32(f32(r) * 0.4)), f32(cy) - f32(r) * 0.7},
                rl.Vector2{f32(cx + i*10 + i32(f32(r) * 0.4)), f32(cy) + f32(r) * 0.7},
                2, ec)
        }
    case .ELEM_GHOST:
        for i in 0..<12 {
            a := f32(i) * 30.0 * math.PI / 180.0 + pulse
            dist := f32(r) * (0.4 + 0.4 * math.sin_f32(f32(i) * 0.8))
            rl.DrawPixel(i32(cx) + i32(math.cos_f32(a) * dist), i32(cy) + i32(math.sin_f32(a) * dist), ec)
            rl.DrawPixel(i32(cx) + i32(math.cos_f32(a) * dist) + 1, i32(cy) + i32(math.sin_f32(a) * dist), ec)
        }
    case .ELEM_COUNT:
        return
    }
    
    name_len := rl.MeasureText(cstring(&s.name[0]), 9)
    rl.DrawText(cstring(&s.name[0]), i32(cx) - name_len/2, i32(cy) + r + 6, 9, ec)
    
    if s.status != .STATUS_NONE {
        status := status_name(s.status)
        status_len := rl.MeasureText(status, 9)
        rl.DrawText(status, i32(cx) - status_len/2, i32(cy) + r + 18, 9, status_color(s.status))
    }
}

draw_player_sprite :: proc(px, py, frame: i32) {
    rl.DrawRectangle(px-5, py-14, 10, 14, COL_PLAYER)
    rl.DrawCircle(px, py-18, 6, COL_PLAYER)
    rl.DrawLineEx(rl.Vector2{f32(px-8), f32(py-24)}, rl.Vector2{f32(px-8), f32(py+2)}, 2, rl.Color{180, 160, 80, 255})
    rl.DrawCircle(px-8, py-26, 4, COL_ACCENT)
    if frame == 0 {
        rl.DrawRectangle(px-5, py, 4, 8, COL_PLAYER)
        rl.DrawRectangle(px+1, py, 4, 8, COL_PLAYER)
    } else {
        rl.DrawRectangle(px-5, py, 4, 10, COL_PLAYER)
        rl.DrawRectangle(px+1, py-2, 4, 10, COL_PLAYER)
    }
}

    init_game :: proc() {
    rand.set_global_seed(u64(time.now()._nsec))
    
    gPlayer.x = 6
    gPlayer.y = 8
    gPlayer.hp = 40
    gPlayer.maxHp = 40
    gPlayer.mp = 30
    gPlayer.maxMp = 30
    gPlayer.gold = 0
    gPlayer.partyCount = 0
    gPlayer.currentArea = .AREA_VILLAGE
    gPlayer.facing = 0
    gPlayer.currentSpirit = 0
    
    gScene = .SCENE_OVERWORLD
    gEncounterCooldown = 2.0
    gStepCounter = 0
    gBattleLogCount = 0
    gBattleLogHead = 0
    gPlayer.stepsSinceItem = 0
    for i in 0..<ITEM_TYPE_COUNT { gPlayer.itemQty[i] = 0 }
    for i in 0..<3 { gPlayer.playerTechs[i] = false }
    
    for i in 0..<AREA_COUNT {
        gBossDefeated[i] = false
    }
    
    dialog_set("Welcome, young Summoner.", "Bind spirits to fight alongside you!", "Shrines restore HP/MP after clearing each area.", "[Z] interact  [Arrows] move  [X] spirit list")
}

start_battle :: proc(enemy: Spirit, isBoss: bool) {
    gEnemy = enemy
    gPhase = .BATTLE_PLAYER_TURN
    gBattleCursor = 0
    gSpiritCursor = 0
    gSpiritActionCursor = 0
    gScene = .SCENE_BATTLE
    gCanCapture = false
    gNegotiateResult = 0
    gBattleAnim = 0.0
    gBossTriggered = isBoss
    gSelected = .ACTION_NONE
    gBattleLogCount = 0
    gBattleLogHead = 0
    gBattleTurnCount = 0
    gBattleItemCursor = 0

    for i in 0..<gPlayer.partyCount {
        gPlayer.party[i].currentMp = gPlayer.party[i].maxMp
        gPlayer.party[i].atkStage = 0
        gPlayer.party[i].defStage = 0
    }
    
    msg1: [DIALOG_LEN]u8
    msg2: [DIALOG_LEN]u8
    fmt.bprintf(msg1[:], "A wild %s appeared!", cstring(&gEnemy.name[0]))
    fmt.bprintf(msg2[:], "[%s] HP:%d  Elem:%s", cstring(&gEnemy.name[0]), gEnemy.hp, elem_name(gEnemy.elem))
    dialog_set(cstring(&msg1[0]), cstring(&msg2[0]), "What will you do?", "")
    add_battle_log(cstring(&msg1[0]))
}

do_negotiate :: proc(act: BattleAction) {
    mpCost: i32 = 0
    msg: [DIALOG_LEN]u8
    chance: f32 = 0.0
    
    switch act {
    case .ACTION_BIND:
        mpCost = 8
        if gPlayer.mp < mpCost {
            dialog_set("Not enough MP!", "", "", "")
            gPhase = .BATTLE_PLAYER_TURN
            return
        }
        gPlayer.mp -= mpCost
        chance = 0.2 + f32(gEnemy.pride) * 0.06
        if f32(gEnemy.hp) / f32(gEnemy.maxHp) > 0.5 {
            chance *= 0.4
        }
        if f32(rand.uint32()) / f32(0x7fffffff) < chance {
            gNegotiateResult = 1
            fmt.bprintf(msg[:], "%s feels your spiritual dominance!", cstring(&gEnemy.name[0]))
        } else {
            gNegotiateResult = 2
            fmt.bprintf(msg[:], "%s resists your binding!", cstring(&gEnemy.name[0]))
        }
    case .ACTION_PLEAD:
        mpCost = 4
        if gPlayer.mp < mpCost {
            dialog_set("Not enough MP!", "", "", "")
            gPhase = .BATTLE_PLAYER_TURN
            return
        }
        gPlayer.mp -= mpCost
        chance = 0.15 + f32(gEnemy.pity) * 0.07
        if f32(gEnemy.hp) / f32(gEnemy.maxHp) > 0.7 {
            chance *= 0.3
        }
        if f32(rand.uint32()) / f32(0x7fffffff) < chance {
            gNegotiateResult = 1
            fmt.bprintf(msg[:], "%s takes pity on you...", cstring(&gEnemy.name[0]))
        } else {
            gNegotiateResult = 2
            fmt.bprintf(msg[:], "%s ignores your pleas!", cstring(&gEnemy.name[0]))
        }
    case .ACTION_BRIBE:
        if gPlayer.gold < 10 {
            dialog_set("No gold to offer!", "", "", "")
            gPhase = .BATTLE_PLAYER_TURN
            return
        }
        mpCost = 2
        gPlayer.mp -= mpCost
        gPlayer.gold -= 10
        chance = 0.2 + f32(gEnemy.greed) * 0.08
        if f32(rand.uint32()) / f32(0x7fffffff) < chance {
            gNegotiateResult = 1
            fmt.bprintf(msg[:], "%s accepts your offering!", cstring(&gEnemy.name[0]))
        } else {
            gNegotiateResult = 2
            fmt.bprintf(msg[:], "%s takes the gold... and attacks!", cstring(&gEnemy.name[0]))
            dmg := gEnemy.atk - gPlayer.partyCount
            if dmg < 1 { dmg = 1 }
            gPlayer.hp -= dmg
            if gPlayer.hp < 0 { gPlayer.hp = 0 }
        }
    case .ACTION_NONE, .ACTION_STRIKE, .ACTION_SPIRIT_ATTACK, .ACTION_SPIRIT_SKILL, .ACTION_FLEE:
        return
    }
    
    add_battle_log(cstring(&msg[0]))
    if gNegotiateResult == 1 {
        if gPlayer.partyCount < MAX_SPIRITS {
            init_spirit_skills(&gEnemy)
            gPlayer.party[gPlayer.partyCount] = gEnemy
            gPlayer.partyCount += 1
            msg2: [DIALOG_LEN]u8
            fmt.bprintf(msg2[:], "%s joined your party! (%d/6)", cstring(&gEnemy.name[0]), gPlayer.partyCount)
            dialog_set(cstring(&msg[0]), cstring(&msg2[0]), "Spirit bound!", "")
            add_battle_log(cstring(&msg2[0]))
        } else {
            dialog_set(cstring(&msg[0]), "Party full! Spirit could not join.", "", "")
        }
        gPhase = .BATTLE_RESULT
    } else {
        dialog_set(cstring(&msg[0]), "", "", "")
        gPhase = .BATTLE_ENEMY_TURN
    }
    gNegotiateAnim = 0.0
}

do_enemy_turn :: proc() {
    gBattleTurnCount += 1

    if gEnemy.status == .STATUS_BURN {
        apply_burn_damage(&gEnemy)
        if gEnemy.hp <= 0 {
            earned := 5 + i32(rand.uint32() % 10)
            gPlayer.gold += earned
            km: [DIALOG_LEN]u8
            fmt.bprintf(km[:], "%s burned out. +%d gold.", cstring(&gEnemy.name[0]), earned)
            dialog_set(cstring(&km[0]), "", "", "")
            add_battle_log(cstring(&km[0]))
            try_enemy_drop()
            gPhase = .BATTLE_RESULT
            gNegotiateResult = -1
            grant_battle_xp()
            return
        }
    }

    if gEnemy.status == .STATUS_PARALYZE && f32(rand.uint32())/f32(0x7fffffff) < 0.35 {
        pm: [DIALOG_LEN]u8
        fmt.bprintf(pm[:], "%s is paralyzed!", cstring(&gEnemy.name[0]))
        dialog_set(cstring(&pm[0]), "", "", "")
        add_battle_log(cstring(&pm[0]))
        gPhase = .BATTLE_PLAYER_TURN
        gBattleAnim = 0.0
        return
    }

    hpPct := f32(gEnemy.hp) / f32(gEnemy.maxHp)
    hasSkill := gEnemy.skill2.type != .SKILL_NONE && gEnemy.currentMp >= gEnemy.skill2.mpCost
    sk := &gEnemy.skill2

    useSkill := false
    if hasSkill {
        switch sk.type {
        case .SKILL_BUFF:
            useSkill = gBattleTurnCount <= 2 || f32(rand.uint32())/f32(0x7fffffff) < 0.4
        case .SKILL_HEAL, .SKILL_DRAIN:
            useSkill = hpPct < 0.45 || f32(rand.uint32())/f32(0x7fffffff) < 0.3
        case .SKILL_DEBUFF:
            useSkill = gBattleTurnCount <= 3 || f32(rand.uint32())/f32(0x7fffffff) < 0.35
        case .SKILL_ELEMENTAL_BLAST, .SKILL_BASIC_ATTACK:
            useSkill = hpPct < 0.3 || f32(rand.uint32())/f32(0x7fffffff) < 0.65
        case .SKILL_NONE:
            useSkill = false
        }
    }

    dmg: i32
    msg: [DIALOG_LEN]u8

    if useSkill {
        gEnemy.currentMp -= sk.mpCost
        switch sk.type {
        case .SKILL_ELEMENTAL_BLAST, .SKILL_BASIC_ATTACK:
            mult := stage_multiplier(gEnemy.atkStage)
            dmg = i32(f32(sk.power) * mult) + i32(rand.uint32() % 3) - 1
            if dmg < 1 { dmg = 1 }
            gPlayer.hp -= dmg
            if gPlayer.hp < 0 { gPlayer.hp = 0 }
            fmt.bprintf(msg[:], "%s: %s! -%d HP", cstring(&gEnemy.name[0]), cstring(&sk.name[0]), dmg)
            gBattleAnimHitPlayer = true
        case .SKILL_BUFF:
            stage := sk.buffTarget == 0 ? &gEnemy.atkStage : &gEnemy.defStage
            stage^ = min(i32(3), stage^ + sk.power)
            fmt.bprintf(msg[:], "%s: %s! %s rose!", cstring(&gEnemy.name[0]), cstring(&sk.name[0]), sk.buffTarget==0 ? "ATK" : "DEF")
        case .SKILL_DEBUFF:
            stage := sk.buffTarget == 0 ? &gEnemy.atkStage : &gEnemy.defStage
            stage^ = max(i32(-3), stage^ - sk.power)
            fmt.bprintf(msg[:], "%s: %s! Your %s fell!", cstring(&gEnemy.name[0]), cstring(&sk.name[0]), sk.buffTarget==0 ? "ATK" : "DEF")
        case .SKILL_DRAIN:
            mult := stage_multiplier(gEnemy.atkStage)
            dmg = i32(f32(sk.power) * mult)
            if dmg < 1 { dmg = 1 }
            gPlayer.hp -= dmg
            if gPlayer.hp < 0 { gPlayer.hp = 0 }
            gEnemy.hp = min(gEnemy.maxHp, gEnemy.hp + dmg / 2)
            fmt.bprintf(msg[:], "%s drained %d HP!", cstring(&gEnemy.name[0]), dmg)
            gBattleAnimHitPlayer = true
        case .SKILL_HEAL:
            heal := sk.power
            gEnemy.hp = min(gEnemy.maxHp, gEnemy.hp + heal)
            fmt.bprintf(msg[:], "%s: %s! +%d HP", cstring(&gEnemy.name[0]), cstring(&sk.name[0]), heal)
        case .SKILL_NONE:
        }
        if sk.statusChance > 0.0 && gPlayer.hp > 0 {
            if f32(rand.uint32())/f32(0x7fffffff) < sk.statusChance {
                // Apply status to player's lead spirit
                if gPlayer.partyCount > 0 {
                    gPlayer.party[0].status = sk.applyStatus
                    s2: [DIALOG_LEN]u8
                    sname := sk.applyStatus == .STATUS_BURN ? "burned" : "paralyzed"
                    fmt.bprintf(s2[:], "%s was %s!", cstring(&gPlayer.party[0].name[0]), sname)
                    add_battle_log(cstring(&s2[0]))
                }
            }
        }
    } else {
        mult := stage_multiplier(gEnemy.atkStage)
        dmg = i32(f32(gEnemy.atk - gPlayer.partyCount/2) * mult) + i32(rand.uint32() % 3) - 1
        if dmg < 1 { dmg = 1 }
        gPlayer.hp -= dmg
        if gPlayer.hp < 0 { gPlayer.hp = 0 }
        fmt.bprintf(msg[:], "%s attacks! -%d HP", cstring(&gEnemy.name[0]), dmg)
        gBattleAnimHitPlayer = true
    }

    dialog_set(cstring(&msg[0]), "", "", "")
    add_battle_log(cstring(&msg[0]))
    gPhase = .BATTLE_PLAYER_TURN
    gBattleAnim = 0.0
}

update_battle :: proc(dt: f32) {
    gBattleAnim += dt
    
    if gPlayer.hp <= 0 {
        gScene = .SCENE_GAMEOVER
        return
    }
    
    if gDialog.active {
        total := total_dialog_chars()
        if rl.IsKeyPressed(.Z) && !gDialog.finished {
            gDialog.displayedChars = total
            gDialog.finished = true
        }
        gDialog.typeTimer += dt
        if gDialog.typeTimer > 0.012 {
            gDialog.typeTimer = 0
            if gDialog.displayedChars < total {
                gDialog.displayedChars += 1
            } else {
                gDialog.finished = true
            }
        }
        if gDialog.finished && rl.IsKeyPressed(.Z) {
            gDialog.active = false
            if gPhase == .BATTLE_RESULT {
                if !gBossTriggered && gNegotiateResult == 1 {
                    gScene = .SCENE_OVERWORLD
                } else if gNegotiateResult == 2 {
                    gPhase = .BATTLE_PLAYER_TURN
                } else if gNegotiateResult == -1 {
                    if gBossTriggered {
                        gBossDefeated[gPlayer.currentArea] = true
                    }
                    gScene = .SCENE_OVERWORLD
                } else {
                    gScene = .SCENE_OVERWORLD
                }
            } else if gPhase == .BATTLE_SPIRIT_ACTION {
                gPhase = .BATTLE_ENEMY_TURN
            }
        }
        return
    }
    
    if gPhase == .BATTLE_PLAYER_TURN {
        numActions: i32 = 7
        for k in 0..<3 {
            if gPlayer.playerTechs[k] { numActions += 1 }
        }
        if rl.IsKeyPressed(.UP) {
            gBattleCursor = (gBattleCursor - 1 + numActions) % numActions
        }
        if rl.IsKeyPressed(.DOWN) {
            gBattleCursor = (gBattleCursor + 1) % numActions
        }

        if rl.IsKeyPressed(.Z) {
            switch gBattleCursor {
            case 0: // Strike
                dmg := 5 + gPlayer.partyCount * 2 + i32(rand.uint32() % 4)
                gEnemy.hp -= dmg
                if gEnemy.hp < 0 { gEnemy.hp = 0 }
                msg: [DIALOG_LEN]u8
                fmt.bprintf(msg[:], "You strike! -%d HP to %s", dmg, cstring(&gEnemy.name[0]))
                dialog_set(cstring(&msg[0]), "", "", "")
                add_battle_log(cstring(&msg[0]))
                gBattleAnimHitEnemy = true
                gBattleAnim = 0.0
                if gEnemy.hp <= 0 {
                    earned := 5 + i32(rand.uint32() % 10)
                    gPlayer.gold += earned
                    m2: [DIALOG_LEN]u8
                    fmt.bprintf(m2[:], "%s dissipated. +%d gold.", cstring(&gEnemy.name[0]), earned)
                    dialog_set(cstring(&msg[0]), cstring(&m2[0]), "Check log for XP!", "")
                    add_battle_log(cstring(&m2[0]))
                    try_enemy_drop()
                    gPhase = .BATTLE_RESULT
                    gNegotiateResult = -1
                    grant_battle_xp()
                } else {
                    gPhase = .BATTLE_ENEMY_TURN
                }
            case 1: // Spirit Attack
                if gPlayer.partyCount == 0 {
                    dialog_set("No spirits bound yet!", "Capture a spirit first!", "", "")
                    return
                }
                gPhase = .BATTLE_SPIRIT_SELECT
            case 2: // Item
                gPhase = .BATTLE_ITEM_SELECT
                gBattleItemCursor = 0
            case 3: // Bind
                do_negotiate(.ACTION_BIND)
            case 4: // Plead
                do_negotiate(.ACTION_PLEAD)
            case 5: // Bribe
                do_negotiate(.ACTION_BRIBE)
            case 6: // Flee
                dialog_set("You escaped!", "", "", "")
                add_battle_log("Player fled.")
                gPhase = .BATTLE_RESULT
                gNegotiateResult = -1
            case: // Invoke (7, 8, 9 mapped to playerTechs 0, 1, 2)
                invokeOffset: i32 = 7
                techsSeen: i32 = 0
                for k in i32(0)..<3 {
                    if gPlayer.playerTechs[k] {
                        if invokeOffset + techsSeen == gBattleCursor {
                            use_player_tech(k)
                            break
                        }
                        techsSeen += 1
                    }
                }
            }
        }
    } else if gPhase == .BATTLE_ITEM_SELECT {
        numItems: i32 = ITEM_TYPE_COUNT
        if rl.IsKeyPressed(.UP) {
            gBattleItemCursor = (gBattleItemCursor - 1 + numItems) % numItems
        }
        if rl.IsKeyPressed(.DOWN) {
            gBattleItemCursor = (gBattleItemCursor + 1) % numItems
        }
        if rl.IsKeyPressed(.Z) {
            t := ItemType(gBattleItemCursor)
            use_battle_item(t)
        }
        if rl.IsKeyPressed(.X) {
            gPhase = .BATTLE_PLAYER_TURN
        }
    } else if gPhase == .BATTLE_SPIRIT_SELECT {
        if rl.IsKeyPressed(.UP) {
            gSpiritCursor = (gSpiritCursor - 1 + gPlayer.partyCount) % gPlayer.partyCount
        }
        if rl.IsKeyPressed(.DOWN) {
            gSpiritCursor = (gSpiritCursor + 1) % gPlayer.partyCount
        }
        if rl.IsKeyPressed(.Z) {
            gPhase = .BATTLE_SPIRIT_ACTION
            gSpiritActionCursor = 0
        }
        if rl.IsKeyPressed(.X) {
            gPhase = .BATTLE_PLAYER_TURN
        }
    } else if gPhase == .BATTLE_SPIRIT_ACTION {
        cur := &gPlayer.party[gSpiritCursor]
        numAct: i32 = 1
        if cur.skill2.type != .SKILL_NONE {
            numAct = 2
        }
        
        if rl.IsKeyPressed(.UP) {
            gSpiritActionCursor = (gSpiritActionCursor - 1 + numAct) % numAct
        }
        if rl.IsKeyPressed(.DOWN) {
            gSpiritActionCursor = (gSpiritActionCursor + 1) % numAct
        }
        
        if rl.IsKeyPressed(.Z) {
            if cur.status == .STATUS_BURN {
                apply_burn_damage(cur)
            }
            paralyzed := cur.status == .STATUS_PARALYZE && f32(rand.uint32())/f32(0x7fffffff) < 0.35
            if paralyzed {
                pm: [DIALOG_LEN]u8
                fmt.bprintf(pm[:], "%s is paralyzed and can't move!", cstring(&cur.name[0]))
                dialog_set(cstring(&pm[0]), "", "", "")
                add_battle_log(cstring(&pm[0]))
                gPhase = .BATTLE_ENEMY_TURN
            } else if gSpiritActionCursor == 0 {
                damage := perform_spirit_attack(cur, &gEnemy, cur.atk)
                gain_tech_xp(&cur.skill1)
                msg: [DIALOG_LEN]u8
                fmt.bprintf(msg[:], "%s attacks! %d dmg!", cstring(&cur.name[0]), damage)
                dialog_set(cstring(&msg[0]), "", "", "")
                add_battle_log(cstring(&msg[0]))
                gBattleAnimHitEnemy = true
                gBattleAnim = 0.0
                if gEnemy.hp <= 0 {
                    earned := 5 + i32(rand.uint32() % 10)
                    gPlayer.gold += earned
                    m2: [DIALOG_LEN]u8
                    fmt.bprintf(m2[:], "%s dissipated. +%d gold.", cstring(&gEnemy.name[0]), earned)
                    dialog_set(cstring(&msg[0]), cstring(&m2[0]), "Check log for XP!", "")
                    add_battle_log(cstring(&m2[0]))
                    try_enemy_drop()
                    gPhase = .BATTLE_RESULT
                    gNegotiateResult = -1
                    grant_battle_xp()
                } else {
                    gPhase = .BATTLE_ENEMY_TURN
                }
            } else {
                ko := perform_spirit_skill(cur, &gEnemy, &cur.skill2)
                gBattleAnim = 0.0
                if ko {
                    earned := 5 + i32(rand.uint32() % 10)
                    gPlayer.gold += earned
                    m2: [DIALOG_LEN]u8
                    fmt.bprintf(m2[:], "%s dissipated. +%d gold.", cstring(&gEnemy.name[0]), earned)
                    add_battle_log(cstring(&m2[0]))
                    try_enemy_drop()
                    gPhase = .BATTLE_RESULT
                    gNegotiateResult = -1
                    grant_battle_xp()
                } else {
                    gPhase = .BATTLE_ENEMY_TURN
                }
            }
        }
        if rl.IsKeyPressed(.X) {
            gPhase = .BATTLE_SPIRIT_SELECT
        }
    } else if gPhase == .BATTLE_ENEMY_TURN {
        do_enemy_turn()
    }
}

update_overworld :: proc(dt: f32) {
    gEncounterCooldown -= dt
    gPlayer.animTimer += dt
    if gPlayer.animTimer > 0.18 {
        gPlayer.animTimer = 0
        gPlayer.animFrame ~= 1
    }
    
    if gDialog.active {
        total := total_dialog_chars()
        if rl.IsKeyPressed(.Z) && !gDialog.finished {
            gDialog.displayedChars = total
            gDialog.finished = true
        }
        gDialog.typeTimer += dt
        if gDialog.typeTimer > 0.012 {
            gDialog.typeTimer = 0
            if gDialog.displayedChars < total {
                gDialog.displayedChars += 1
            } else {
                gDialog.finished = true
            }
        }
        if gDialog.finished && rl.IsKeyPressed(.Z) {
            gDialog.active = false
        }
        return
    }
    
    if rl.IsKeyPressed(.X) {
        gScene = .SCENE_SPIRIT_LIST
        return
    }
    
    dx, dy: i32 = 0, 0
    if rl.IsKeyPressed(.LEFT) {
        dx = -1
        gPlayer.facing = 2
    }
    if rl.IsKeyPressed(.RIGHT) {
        dx = 1
        gPlayer.facing = 3
    }
    if rl.IsKeyPressed(.UP) {
        dy = -1
        gPlayer.facing = 1
    }
    if rl.IsKeyPressed(.DOWN) {
        dy = 1
        gPlayer.facing = 0
    }
    
    if dx != 0 || dy != 0 {
        nx := gPlayer.x + dx
        ny := gPlayer.y + dy
        if is_walkable(gPlayer.currentArea, nx, ny) {
            gPlayer.x = nx
            gPlayer.y = ny
            gStepCounter += 1
            
            if gStepCounter % 5 == 0 && gPlayer.mp < gPlayer.maxMp {
                gPlayer.mp += 1
            }
            
            tile := gMaps[gPlayer.currentArea][ny][nx]
            
            if ny >= MAP_H-2 && nx >= 11 && nx <= 14 {
                if gPlayer.currentArea == .AREA_VILLAGE && !gBossDefeated[Area.AREA_VILLAGE] {
                    dialog_set("The forest path is sealed.", "Defeat the Elder Specter first.", "", "")
                    gPlayer.y = ny - 1
                } else if gPlayer.currentArea == .AREA_VILLAGE {
                    gPlayer.currentArea = .AREA_FOREST
                    gPlayer.x = 12
                    gPlayer.y = 1
                    dialog_set("You enter Thornwood Forest.", "Spirits here are wilder.", "", "")
                } else if gPlayer.currentArea == .AREA_FOREST && !gBossDefeated[Area.AREA_FOREST] {
                    dialog_set("The ruin gate is sealed.", "Defeat the Great Thornlord first.", "", "")
                    gPlayer.y = ny - 1
                } else if gPlayer.currentArea == .AREA_FOREST {
                    gPlayer.currentArea = .AREA_RUINS
                    gPlayer.x = 7
                    gPlayer.y = 1
                    dialog_set("You enter the Ruins of Kethara.", "Ancient spirits dwell here.", "", "")
                }
            }
            if ny <= 0 && nx >= 6 && nx <= 8 {
                if gPlayer.currentArea == .AREA_FOREST {
                    gPlayer.currentArea = .AREA_VILLAGE
                    gPlayer.x = 12
                    gPlayer.y = MAP_H - 3
                    dialog_set("You return to Ashenveil Village.", "", "", "")
                } else if gPlayer.currentArea == .AREA_RUINS {
                    gPlayer.currentArea = .AREA_FOREST
                    gPlayer.x = 7
                    gPlayer.y = MAP_H - 3
                    dialog_set("You return to Thornwood Forest.", "", "", "")
                }
            }
            
            if tile == 4 {
                if !gBossDefeated[gPlayer.currentArea] {
                    gBoss = make_boss(gPlayer.currentArea)
                    msg: [DIALOG_LEN]u8
                    fmt.bprintf(msg[:], "A powerful spirit stirs!")
                    dialog_set(cstring(&msg[0]), cstring(&gBoss.name[0]), "approaches...", "")
                    start_battle(gBoss, true)
                    return
                } else {
                    needHeal := (gPlayer.hp < gPlayer.maxHp || gPlayer.mp < gPlayer.maxMp)
                    for i in 0..<gPlayer.partyCount {
                        if !needHeal && gPlayer.party[i].status != .STATUS_NONE {
                            needHeal = true
                        }
                    }
                    if needHeal {
                        gPlayer.hp = gPlayer.maxHp
                        gPlayer.mp = gPlayer.maxMp
                        for i in 0..<gPlayer.partyCount {
                            gPlayer.party[i].status = .STATUS_NONE
                            gPlayer.party[i].currentMp = gPlayer.party[i].maxMp
                        }
                        dialog_set("Sacred shrine!", "HP, MP and status fully restored.", "", "")
                    }
                }
            }
            
            if tile == 0 || tile == 2 {
                try_find_overworld_item()
            }

            if tile == 0 && gEncounterCooldown <= 0.0 {
                rate := 0
                if gPlayer.currentArea == .AREA_VILLAGE {
                    rate = 10
                } else if gPlayer.currentArea == .AREA_FOREST {
                    rate = 7
                } else {
                    rate = 5
                }
                if i32(rand.uint32() % u32(rate)) == 0 {
                    w := make_wild_spirit(gPlayer.currentArea)
                    gEncounterCooldown = 3.0
                    start_battle(w, false)
                    return
                }
            }
            
            if gBossDefeated[0] && gBossDefeated[1] && gBossDefeated[2] && gPlayer.currentArea == .AREA_RUINS {
                gScene = .SCENE_WIN
            }
        }
    }
    
    targetX := f32(gPlayer.x) * TILE_SIZE - SCREEN_W/2 + TILE_SIZE/2
    targetY := f32(gPlayer.y) * TILE_SIZE - SCREEN_H/2 + TILE_SIZE/2
    gCamX += (targetX - gCamX) * dt * 8.0
    gCamY += (targetY - gCamY) * dt * 8.0
    maxCX := f32(MAP_W * TILE_SIZE - SCREEN_W)
    maxCY := f32(MAP_H * TILE_SIZE - SCREEN_H)
    if gCamX < 0 { gCamX = 0 }
    if gCamY < 0 { gCamY = 0 }
    if gCamX > maxCX { gCamX = maxCX }
    if gCamY > maxCY { gCamY = maxCY }
}

draw_overworld :: proc() {
    a := gPlayer.currentArea
    for ty in 0..<MAP_H {
        for tx in 0..<MAP_W {
            t := gMaps[a][ty][tx]
            sx := i32(f32(tx * TILE_SIZE) - gCamX)
            sy := i32(f32(ty * TILE_SIZE) - gCamY)
            if sx > SCREEN_W || sy > SCREEN_H || sx + TILE_SIZE < 0 || sy + TILE_SIZE < 0 {
                continue
            }
            col: rl.Color
            switch t {
            case 0:
                if a == .AREA_RUINS {
                    col = COL_RUIN
                } else {
                    col = COL_GRASS
                }
            case 1:
                if a == .AREA_RUINS {
                    col = rl.Color{40, 30, 55, 255}
                } else {
                    col = COL_TREE
                }
            case 2: col = COL_PATH
            case 3: col = COL_WATER_TILE
            case 4: col = COL_SPECIAL
            case: col = COL_BG
            }
            rl.DrawRectangle(sx, sy, TILE_SIZE, TILE_SIZE, col)
            rl.DrawRectangleLinesEx(rl.Rectangle{f32(sx), f32(sy), TILE_SIZE, TILE_SIZE}, 1, rl.Color{0, 0, 0, 40})
            if t == 4 {
                glow := abs(math.sin_f32(f32(rl.GetTime()) * 2.0))
                rl.DrawRectangle(sx, sy, TILE_SIZE, TILE_SIZE, rl.Color{COL_SPECIAL.r, COL_SPECIAL.g, COL_SPECIAL.b, u8(glow * 80)})
                if gBossDefeated[a] {
                    rl.DrawText("+", sx + TILE_SIZE/2 - 4, sy + TILE_SIZE/2 - 6, 12, COL_HOLY)
                }
            }
            if t == 1 && a == .AREA_RUINS {
                rl.DrawLineEx(rl.Vector2{f32(sx + 4), f32(sy + 4)}, rl.Vector2{f32(sx + TILE_SIZE - 4), f32(sy + TILE_SIZE - 4)}, 1, rl.Color{80, 60, 110, 80})
            }
        }
    }
    
    px := i32(f32(gPlayer.x * TILE_SIZE) - gCamX + TILE_SIZE/2)
    py := i32(f32(gPlayer.y * TILE_SIZE) - gCamY + TILE_SIZE - 6)
    draw_player_sprite(px, py, gPlayer.animFrame)
    
    draw_panel(4, 4, 220, 54)
    areaNames := []cstring{"Ashenveil Village", "Thornwood Forest", "Ruins of Kethara"}
    rl.DrawText(areaNames[gPlayer.currentArea], 12, 8, 10, COL_TEXT_DIM)
    rl.DrawText("HP", 12, 22, 10, COL_TEXT)
    hpPct := f32(gPlayer.hp) / f32(gPlayer.maxHp)
    hpCol := COL_HP_BAR
    if hpPct < 0.3 {
        hpCol = COL_HP_LOW
    }
    draw_bar(32, 22, 130, 10, hpPct, hpCol)
    hpText := rl.TextFormat("%d/%d", gPlayer.hp, gPlayer.maxHp)
    rl.DrawText(hpText, 168, 22, 9, COL_TEXT_DIM)
    rl.DrawText("MP", 12, 36, 10, COL_ACCENT)
    draw_bar(32, 36, 130, 10, f32(gPlayer.mp) / f32(gPlayer.maxMp), COL_MP_BAR)
    mpText := rl.TextFormat("%d/%d", gPlayer.mp, gPlayer.maxMp)
    rl.DrawText(mpText, 168, 36, 9, COL_TEXT_DIM)
    
    panelHeight := 14 + gPlayer.partyCount * 18
    draw_panel(SCREEN_W - 130, 4, 126, panelHeight)
    spiritText := rl.TextFormat("SPIRITS %d/6", gPlayer.partyCount)
    rl.DrawText(spiritText, SCREEN_W - 124, 8, 9, COL_TEXT_DIM)
    for i in 0..<gPlayer.partyCount {
        s := &gPlayer.party[i]
        ec := elem_color(s.elem)
        rl.DrawRectangle(SCREEN_W - 124, 20 + i32(i) * 18, 6, 12, ec)
        rl.DrawText(cstring(&s.name[0]), SCREEN_W - 115, 20 + i32(i) * 18, 9, COL_TEXT)
        if s.status != .STATUS_NONE {
            rl.DrawText(status_name(s.status), SCREEN_W - 50, 20 + i32(i) * 18, 7, status_color(s.status))
        }
    }
    
    draw_panel(4, SCREEN_H - 26, 100, 22)
    goldText := rl.TextFormat("G: %d", gPlayer.gold)
    rl.DrawText(goldText, 10, SCREEN_H - 22, 11, COL_HOLY)
    rl.DrawText("[Arrows] Move  [Z] Interact  [X] Spirits", 4, SCREEN_H - 14, 9, COL_TEXT_DIM)

    {
        totalItems: i32 = 0
        for i in 0..<ITEM_TYPE_COUNT { totalItems += gPlayer.itemQty[i] }
        if totalItems > 0 {
            draw_panel(110, SCREEN_H - 26, 130, 22)
            itemsText := rl.TextFormat("Items: %d", totalItems)
            rl.DrawText(itemsText, 116, SCREEN_H - 22, 10, COL_WIND)
        }
        if gPlayer.playerTechs[0] || gPlayer.playerTechs[1] || gPlayer.playerTechs[2] {
            draw_panel(246, SCREEN_H - 26, 120, 22)
            techCount: i32 = 0
            for i in 0..<3 { if gPlayer.playerTechs[i] { techCount += 1 } }
            techText := rl.TextFormat("Techs: %d", techCount)
            rl.DrawText(techText, 252, SCREEN_H - 22, 10, COL_HOLY)
        }
    }
    
    for i in 0..<AREA_COUNT {
        if gBossDefeated[i] {
            bnames := []cstring{"Specter", "Thornlord", "Revenant"}
            sealedText := rl.TextFormat("[%s SEALED]", bnames[i])
            rl.DrawText(sealedText, SCREEN_W - 130, SCREEN_H - 18 - i32(i) * 13, 8, COL_ACCENT)
        }
    }
    
    if gDialog.active {
        bx: i32 = 60
        by: i32 = SCREEN_H - 130
        bw: i32 = SCREEN_W - 120
        bh: i32 = 110
        draw_panel(bx, by, bw, bh)
        rl.DrawRectangleLinesEx(rl.Rectangle{f32(bx + 3), f32(by + 3), f32(bw - 6), f32(bh - 6)}, 1, COL_BORDER2)
        chars := int(gDialog.displayedChars)
        y := by + 12
        for i in 0..<gDialog.lineCount {
            line := cstring(&gDialog.lines[i][0])
            ln := len(line)
            if chars <= 0 { break }
            show := ln
            if chars < ln {
                show = chars
            }
            chars -= ln
            tmp: [DIALOG_LEN + 1]u8
            mem.copy(&tmp[0], rawptr(line), show)
            tmp[show] = 0
            rl.DrawText(cstring(&tmp[0]), bx + 12, y, 13, COL_TEXT)
            y += 22
        }
        if gDialog.finished {
            blink := abs(math.sin_f32(f32(rl.GetTime()) * 4))
            rl.DrawText("[Z]", bx + bw - 32, by + bh - 18, 10, rl.Color{COL_ACCENT.r, COL_ACCENT.g, COL_ACCENT.b, u8(blink * 200 + 55)})
        }
    }
}

draw_battle :: proc() {
    for y in 0..<SCREEN_H {
        t := f32(y) / f32(SCREEN_H)
        rl.DrawRectangle(0, i32(y), SCREEN_W, 1, rl.Color{u8(12 + t * 8), u8(5 + t * 5), u8(20 + t * 20), 255})
    }
    
    pulse := f32(rl.GetTime())
    for i in 0..<8 {
        a := f32(i) * 45.0 * math.PI / 180.0 + pulse * 0.1
        rx := SCREEN_W / 2 + i32(math.cos_f32(a) * 260)
        ry := SCREEN_H / 2 + i32(math.sin_f32(a) * 180)
        rl.DrawCircleLines(rx, ry, 30 + math.sin_f32(pulse + f32(i)) * 8, rl.Color{60, 30, 100, 60})
    }
    rl.DrawCircleLines(SCREEN_W / 2, SCREEN_H / 2, 220, rl.Color{60, 30, 100, 40})
    rl.DrawCircleLines(SCREEN_W / 2, SCREEN_H / 2, 180, rl.Color{80, 40, 120, 30})
    
    {
        hitShake: f32 = 0
        if gBattleAnimHitEnemy && gBattleAnim < 0.3 {
            hitShake = math.sin_f32(gBattleAnim * 40) * 5
        }
        ex := SCREEN_W - 220 + i32(hitShake)
        draw_spirit_glyph(ex, 160, 80, &gEnemy, pulse)
        
        draw_panel(SCREEN_W - 290, 20, 260, 80)
        rl.DrawText(cstring(&gEnemy.name[0]), SCREEN_W - 284, 24, 14, elem_color(gEnemy.elem))
        levelText := rl.TextFormat("Lv.%d  [%s]", gEnemy.level, elem_name(gEnemy.elem))
        rl.DrawText(levelText, SCREEN_W - 284, 40, 10, COL_TEXT_DIM)
        rl.DrawText("HP", SCREEN_W - 284, 56, 10, COL_TEXT)
        hpPct := f32(gEnemy.hp) / f32(gEnemy.maxHp)
        hpCol := COL_HP_BAR
        if hpPct < 0.3 {
            hpCol = COL_HP_LOW
        }
        draw_bar(SCREEN_W - 264, 56, 200, 10, hpPct, hpCol)
        hpText := rl.TextFormat("%d/%d", gEnemy.hp, gEnemy.maxHp)
        rl.DrawText(hpText, SCREEN_W - 58, 56, 9, COL_TEXT_DIM)
        mpText := rl.TextFormat("MP:%d/%d  ATK%+d  DEF%+d", gEnemy.currentMp, gEnemy.maxMp, gEnemy.atkStage, gEnemy.defStage)
        rl.DrawText(mpText, SCREEN_W - 284, 70, 8, COL_TEXT_DIM)
        if gEnemy.status != .STATUS_NONE {
            rl.DrawText(status_name(gEnemy.status), SCREEN_W - 60, 24, 10, status_color(gEnemy.status))
        }
    }
    
    {
        lx: i32 = SCREEN_W - 290
        ly: i32 = 108
        lw: i32 = 260
        lh: i32 = BATTLE_LOG_SIZE * 14 + 14
        draw_panel(lx, ly, lw, lh)
        rl.DrawText("LOG", lx + 8, ly + 4, 8, COL_TEXT_DIM)
        for i in 0..<gBattleLogCount {
            idx := (gBattleLogHead - gBattleLogCount + i + BATTLE_LOG_SIZE) % BATTLE_LOG_SIZE
            c := COL_TEXT_DIM
            if i == gBattleLogCount - 1 {
                c = COL_TEXT
            }
            tmp: [38]u8
            mem.copy(&tmp[0], &gBattleLog[idx][0], 37)
            tmp[37] = 0
            rl.DrawText(cstring(&tmp[0]), lx + 8, ly + 14 + i * 14, 8, c)
        }
    }
    
    {
        hitShake: f32 = 0
        if gBattleAnimHitPlayer && gBattleAnim < 0.3 {
            hitShake = math.sin_f32(gBattleAnim * 40) * 5
        }
        px := 160 + i32(hitShake)
        py: i32 = 300
        rl.DrawCircle(px, py - 30, 20, rl.Color{COL_PLAYER.r, COL_PLAYER.g, COL_PLAYER.b, 255})
        rl.DrawRectangle(px - 15, py - 20, 30, 40, COL_PLAYER)
        rl.DrawLineEx(rl.Vector2{f32(px - 22), f32(py - 50)}, rl.Vector2{f32(px - 22), f32(py + 10)}, 3, rl.Color{180, 160, 80, 255})
        rl.DrawCircle(px - 22, py - 55, 10, COL_ACCENT)
        rl.DrawRectangle(px - 15, py + 20, 12, 20, COL_PLAYER)
        rl.DrawRectangle(px + 3, py + 20, 12, 20, COL_PLAYER)
    }
    
    draw_panel(10, 20, 220, 80)
    rl.DrawText("SHAMAN", 18, 24, 12, COL_TEXT)
    rl.DrawText("HP", 18, 40, 10, COL_TEXT)
    hpPct := f32(gPlayer.hp) / f32(gPlayer.maxHp)
    hpCol := COL_HP_BAR
    if hpPct < 0.3 {
        hpCol = COL_HP_LOW
    }
    draw_bar(38, 40, 150, 10, hpPct, hpCol)
    hpText := rl.TextFormat("%d/%d", gPlayer.hp, gPlayer.maxHp)
    rl.DrawText(hpText, 194, 40, 9, COL_TEXT_DIM)
    rl.DrawText("MP", 18, 56, 10, COL_ACCENT)
    draw_bar(38, 56, 150, 10, f32(gPlayer.mp) / f32(gPlayer.maxMp), COL_MP_BAR)
    mpText := rl.TextFormat("%d/%d", gPlayer.mp, gPlayer.maxMp)
    rl.DrawText(mpText, 194, 56, 9, COL_TEXT_DIM)
    spiritText := rl.TextFormat("Spirits: %d/6  G:%d", gPlayer.partyCount, gPlayer.gold)
    rl.DrawText(spiritText, 18, 70, 9, COL_TEXT_DIM)
    
    if gPlayer.partyCount > 0 && (gPhase == .BATTLE_SPIRIT_SELECT || gPhase == .BATTLE_SPIRIT_ACTION) {
        cur := &gPlayer.party[gSpiritCursor]
        draw_panel(10, 108, 220, 112)
        rl.DrawText("ACTIVE SPIRIT", 18, 112, 10, COL_ACCENT)
        rl.DrawText(cstring(&cur.name[0]), 18, 126, 12, elem_color(cur.elem))
        rl.DrawText("HP", 18, 142, 9, COL_TEXT)
        draw_bar(38, 142, 130, 8, f32(cur.hp) / f32(cur.maxHp), COL_HP_BAR)
        statusText := rl.TextFormat("MP:%d/%d  ATK%+d DEF%+d", cur.currentMp, cur.maxMp, cur.atkStage, cur.defStage)
        rl.DrawText(statusText, 18, 154, 8, COL_TEXT_DIM)
        if cur.status != .STATUS_NONE {
            rl.DrawText(status_name(cur.status), 18, 166, 9, status_color(cur.status))
        }
        sk1Lbl := rl.TextFormat("1:[LV%d]", cur.skill1.techLevel)
        rl.DrawText(sk1Lbl, 18, 180, 8, COL_TEXT_DIM)
        if cur.skill1.techLevel >= 5 {
            rl.DrawText("MAX", 70, 180, 8, COL_ACCENT)
        } else {
            draw_bar(70, 181, 110, 6, f32(cur.skill1.techXp) / f32((cur.skill1.techLevel + 1) * 25), COL_ACCENT)
        }
        if cur.skill2.type != .SKILL_NONE {
            sk2Lbl := rl.TextFormat("2:[LV%d]", cur.skill2.techLevel)
            rl.DrawText(sk2Lbl, 18, 192, 8, COL_TEXT_DIM)
            if cur.skill2.techLevel >= 5 {
                rl.DrawText("MAX", 70, 192, 8, COL_ACCENT)
            } else {
                draw_bar(70, 193, 110, 6, f32(cur.skill2.techXp) / f32((cur.skill2.techLevel + 1) * 25), COL_ACCENT)
            }
        }
    }
    
    if gPhase == .BATTLE_PLAYER_TURN && !gDialog.active {
        numActions: i32 = 7
        for k in 0..<3 { if gPlayer.playerTechs[k] { numActions += 1 } }
        panH: i32 = 14 + numActions * 24
        panY: i32 = SCREEN_H - 10 - panH
        draw_panel(30, panY, 340, panH)
        rl.DrawText("ACTIONS", 40, panY + 4, 10, COL_BORDER2)
        baseActions  := []cstring{"Strike", "Spirit Atk", "Item", "Bind(8MP)", "Plead(4MP)", "Bribe(10G)", "Flee"}
        baseDescs    := []cstring{"Staff attack", "Send a spirit", "Use inventory", "Spirit force", "Mercy appeal", "Gold offering", "Run away"}
        for i in i32(0)..<7 {
            ac := COL_TEXT
            yoff := panY + 18 + i * 24
            if i == gBattleCursor {
                ac = COL_ACCENT
                rl.DrawRectangle(34, yoff - 2, 330, 22, rl.Color{60, 30, 100, 120})
                rl.DrawRectangleLinesEx(rl.Rectangle{34, f32(yoff - 2), 330, 22}, 1, COL_ACCENT)
            }
            rl.DrawText(baseActions[i], 42, yoff, 11, ac)
            rl.DrawText(baseDescs[i], 170, yoff + 3, 8, COL_TEXT_DIM)
        }
        invokeNames := []cstring{"Focus Strike(5MP)", "Inspire(4MP)", "Spirit Bomb(12MP)"}
        invokeDescs := []cstring{"2x staff dmg", "Boost spirit ATK", "All-spirit blast"}
        techsSeen: i32 = 0
        for k in i32(0)..<3 {
            if gPlayer.playerTechs[k] {
                idx := i32(7) + techsSeen
                yoff := panY + 18 + idx * 24
                ac := COL_TEXT
                if idx == gBattleCursor {
                    ac = COL_HOLY
                    rl.DrawRectangle(34, yoff - 2, 330, 22, rl.Color{80, 60, 20, 120})
                }
                rl.DrawText(invokeNames[k], 42, yoff, 11, ac)
                rl.DrawText(invokeDescs[k], 200, yoff + 3, 8, COL_TEXT_DIM)
                techsSeen += 1
            }
        }
        rl.DrawText("[Z] Confirm  [Up/Dn] Select", 34, SCREEN_H - 14, 8, COL_TEXT_DIM)
    } else if gPhase == .BATTLE_ITEM_SELECT && !gDialog.active {
        draw_panel(SCREEN_W / 2 - 170, SCREEN_H / 2 - 110, 340, 220)
        rl.DrawText("USE ITEM", SCREEN_W / 2 - 50, SCREEN_H / 2 - 100, 14, COL_ACCENT)
        for i in i32(0)..<ITEM_TYPE_COUNT {
            t := ItemType(i)
            qty := gPlayer.itemQty[int(t)]
            yoff := SCREEN_H / 2 - 72 + i * 28
            ac := qty > 0 ? COL_TEXT : COL_TEXT_DIM
            if i == gBattleItemCursor {
                ac = qty > 0 ? COL_ACCENT : COL_TEXT_DIM
                rl.DrawRectangle(SCREEN_W / 2 - 160, yoff - 2, 320, 24, rl.Color{60, 30, 100, 80})
            }
            nameText := rl.TextFormat("%-16s x%d", item_name(t), qty)
            rl.DrawText(nameText, SCREEN_W / 2 - 150, yoff, 11, ac)
            rl.DrawText(item_desc(t), SCREEN_W / 2 - 10, yoff + 3, 8, COL_TEXT_DIM)
        }
        rl.DrawText("[Z] Use  [X] Back", SCREEN_W / 2 - 80, SCREEN_H / 2 + 80, 10, COL_TEXT_DIM)
    } else if gPhase == .BATTLE_SPIRIT_SELECT && !gDialog.active {
        draw_panel(SCREEN_W / 2 - 150, SCREEN_H / 2 - 160, 300, 320)
        rl.DrawText("CHOOSE SPIRIT", SCREEN_W / 2 - 70, SCREEN_H / 2 - 150, 14, COL_ACCENT)
        for i in 0..<gPlayer.partyCount {
            s := &gPlayer.party[i]
            c := COL_TEXT
            if i == gSpiritCursor {
                c = COL_ACCENT
                rl.DrawRectangle(SCREEN_W / 2 - 140, SCREEN_H / 2 - 128 + i32(i) * 52, 280, 46, rl.Color{60, 30, 100, 80})
            }
            rl.DrawText(cstring(&s.name[0]), SCREEN_W / 2 - 130, SCREEN_H / 2 - 120 + i32(i) * 52, 12, c)
            spiritInfo := rl.TextFormat("HP:%d/%d  MP:%d  Lv.%d  [%s]", s.hp, s.maxHp, s.currentMp, s.level, elem_name(s.elem))
            rl.DrawText(spiritInfo, SCREEN_W / 2 - 130, SCREEN_H / 2 - 104 + i32(i) * 52, 8, COL_TEXT_DIM)
            if s.status != .STATUS_NONE {
                rl.DrawText(status_name(s.status), SCREEN_W / 2 + 90, SCREEN_H / 2 - 120 + i32(i) * 52, 9, status_color(s.status))
            }
        }
        rl.DrawText("[Z] Select  [X] Back", SCREEN_W / 2 - 100, SCREEN_H / 2 + 130, 10, COL_TEXT_DIM)
    } else if gPhase == .BATTLE_SPIRIT_ACTION && !gDialog.active {
        cur := &gPlayer.party[gSpiritCursor]
        draw_panel(SCREEN_W / 2 - 160, SCREEN_H / 2 - 110, 320, 220)
        rl.DrawText(cstring(&cur.name[0]), SCREEN_W / 2 - 60, SCREEN_H / 2 - 100, 14, elem_color(cur.elem))
        rl.DrawText("Choose action:", SCREEN_W / 2 - 70, SCREEN_H / 2 - 70, 11, COL_TEXT)
        
        yp: i32 = SCREEN_H / 2 - 40
        if gSpiritActionCursor == 0 {
            rl.DrawRectangle(SCREEN_W / 2 - 150, yp, 300, 38, rl.Color{60, 30, 100, 80})
        }
        rl.DrawText(cstring(&cur.skill1.name[0]), SCREEN_W / 2 - 140, yp + 4, 12, COL_TEXT)
        rl.DrawText(cstring(&cur.skill1.description[0]), SCREEN_W / 2 - 140, yp + 20, 8, COL_TEXT_DIM)
        
        if cur.skill2.type != .SKILL_NONE {
            yp += 44
            if gSpiritActionCursor == 1 {
                rl.DrawRectangle(SCREEN_W / 2 - 150, yp, 300, 38, rl.Color{60, 30, 100, 80})
            }
            rl.DrawText(cstring(&cur.skill2.name[0]), SCREEN_W / 2 - 140, yp + 4, 12, COL_TEXT)
            if cur.skill2.statusChance > 0.0 {
                skillInfo := rl.TextFormat("%s  MP:%d  %.0f%% %s", cstring(&cur.skill2.description[0]), cur.skill2.mpCost, cur.skill2.statusChance * 100, status_name(cur.skill2.applyStatus))
                rl.DrawText(skillInfo, SCREEN_W / 2 - 140, yp + 20, 8, COL_TEXT_DIM)
            } else {
                skillInfo := rl.TextFormat("%s  MP:%d", cstring(&cur.skill2.description[0]), cur.skill2.mpCost)
                rl.DrawText(skillInfo, SCREEN_W / 2 - 140, yp + 20, 8, COL_TEXT_DIM)
            }
        }
        rl.DrawText("[Z] Use  [X] Back", SCREEN_W / 2 - 80, SCREEN_H / 2 + 80, 10, COL_TEXT_DIM)
    }
    
    if gNegotiateAnim > 0 && gNegotiateAnim < 1.5 {
        t := gNegotiateAnim / 1.5
        alpha := u8(t * 2 * 255) if t < 0.5 else u8((1 - t) * 2 * 255)
        col := COL_HOLY if gNegotiateResult == 1 else COL_HP_LOW
        text: cstring = "SPIRIT BOUND!" if gNegotiateResult == 1 else "FAILED!"
        rl.DrawText(text, SCREEN_W / 2 - 60, SCREEN_H / 2 - 20, 24, rl.Color{col.r, col.g, col.b, alpha})
        gNegotiateAnim += rl.GetFrameTime()
    }
    
    if gDialog.active {
        bx: i32 = 30
        by: i32 = SCREEN_H - 130
        bw: i32 = SCREEN_W - 60
        bh: i32 = 110
        draw_panel(bx, by, bw, bh)
        rl.DrawRectangleLinesEx(rl.Rectangle{f32(bx + 3), f32(by + 3), f32(bw - 6), f32(bh - 6)}, 1, COL_BORDER2)
        chars := int(gDialog.displayedChars)
        y := by + 12
        for i in 0..<gDialog.lineCount {
            line := cstring(&gDialog.lines[i][0])
            ln := len(line)
            if chars <= 0 { break }
            show := ln
            if chars < ln {
                show = chars
            }
            chars -= ln
            tmp: [DIALOG_LEN + 1]u8
            mem.copy(&tmp[0], rawptr(line), show)
            tmp[show] = 0
            rl.DrawText(cstring(&tmp[0]), bx + 12, y, 13, COL_TEXT)
            y += 22
        }
        if gDialog.finished {
            blink := abs(math.sin_f32(f32(rl.GetTime()) * 4))
            rl.DrawText("[Z]", bx + bw - 40, by + bh - 18, 10, rl.Color{COL_ACCENT.r, COL_ACCENT.g, COL_ACCENT.b, u8(blink * 200 + 55)})
        }
    }
}

draw_spirit_list :: proc() {
    rl.DrawRectangle(0, 0, SCREEN_W, SCREEN_H, COL_BG)
    draw_panel(SCREEN_W / 2 - 200, 10, 400, 36)
    rl.DrawText("SPIRIT CONTRACTS", SCREEN_W / 2 - 100, 18, 16, COL_ACCENT)
    
    if gPlayer.partyCount == 0 {
        rl.DrawText("No spirits bound yet.", SCREEN_W / 2 - 90, SCREEN_H / 2, 14, COL_TEXT_DIM)
    }
    
    for i in 0..<gPlayer.partyCount {
        s := &gPlayer.party[i]
        px := 30 + (i % 2) * 460
        py := 60 + (i / 2) * 166
        draw_panel(i32(px), i32(py), 440, 156)
        rl.DrawRectangle(px + 4, py + 4, 8, 130, elem_color(s.elem))
        draw_spirit_glyph(px + 45, py + 68, 36, s, f32(rl.GetTime()))
        
        rl.DrawText(cstring(&s.name[0]), px + 80, py + 10, 15, elem_color(s.elem))
        xpText := rl.TextFormat("Lv.%d  [%s]  XP:%d/%d", s.level, elem_name(s.elem), s.xp, s.level * 15)
        rl.DrawText(xpText, px + 80, py + 30, 10, COL_TEXT_DIM)
        
        rl.DrawText("HP", px + 80, py + 48, 10, COL_TEXT)
        draw_bar(px + 100, py + 48, 160, 9, f32(s.hp) / f32(s.maxHp), COL_HP_BAR)
        hpText := rl.TextFormat("%d/%d", s.hp, s.maxHp)
        rl.DrawText(hpText, px + 268, py + 48, 9, COL_TEXT_DIM)
        
        rl.DrawText("MP", px + 80, py + 62, 10, COL_ACCENT)
        draw_bar(px + 100, py + 62, 160, 9, f32(s.mp) / f32(s.maxMp), COL_MP_BAR)
        
        statsText := rl.TextFormat("ATK:%d(%+d) DEF:%d(%+d) SPD:%d", s.atk, s.atkStage, s.def, s.defStage, s.spd)
        rl.DrawText(statsText, px + 80, py + 78, 9, COL_TEXT)
        demeanorText := rl.TextFormat("Greed:%d Pride:%d Pity:%d", s.greed, s.pride, s.pity)
        rl.DrawText(demeanorText, px + 80, py + 92, 8, COL_TEXT_DIM)
        
        skill1Text := rl.TextFormat("1:[LV%d] %s", s.skill1.techLevel, cstring(&s.skill1.name[0]))
        rl.DrawText(skill1Text, px + 80, py + 106, 8, COL_TEXT_DIM)
        if s.skill1.techLevel >= 5 {
            rl.DrawText("MAX", px + 320, py + 106, 8, COL_ACCENT)
        } else {
            xp1Pct := f32(s.skill1.techXp) / f32((s.skill1.techLevel + 1) * 25)
            draw_bar(px + 80, py + 118, 200, 5, xp1Pct, COL_ACCENT)
            xpLabel1 := rl.TextFormat("%d/%d XP", s.skill1.techXp, (s.skill1.techLevel + 1) * 25)
            rl.DrawText(xpLabel1, px + 288, py + 116, 7, COL_TEXT_DIM)
        }
        if s.skill2.type != .SKILL_NONE {
            skill2Text: cstring
            if s.skill2.statusChance > 0.0 {
                skill2Text = rl.TextFormat("2:[LV%d] %s (MP:%d, %.0f%% %s)", s.skill2.techLevel, cstring(&s.skill2.name[0]), s.skill2.mpCost, s.skill2.statusChance * 100, status_name(s.skill2.applyStatus))
            } else {
                skill2Text = rl.TextFormat("2:[LV%d] %s (MP:%d)", s.skill2.techLevel, cstring(&s.skill2.name[0]), s.skill2.mpCost)
            }
            rl.DrawText(skill2Text, px + 80, py + 130, 8, COL_TEXT_DIM)
            if s.skill2.techLevel >= 5 {
                rl.DrawText("MAX", px + 320, py + 130, 8, COL_ACCENT)
            } else {
                xp2Pct := f32(s.skill2.techXp) / f32((s.skill2.techLevel + 1) * 25)
                draw_bar(px + 80, py + 142, 200, 5, xp2Pct, COL_ACCENT)
                xpLabel2 := rl.TextFormat("%d/%d XP", s.skill2.techXp, (s.skill2.techLevel + 1) * 25)
                rl.DrawText(xpLabel2, px + 288, py + 140, 7, COL_TEXT_DIM)
            }
        }
        if s.status != .STATUS_NONE {
            statusText := rl.TextFormat("[%s]", status_name(s.status))
            rl.DrawText(statusText, px + 380, py + 10, 9, status_color(s.status))
        }
    }
    
    rl.DrawText("[X] or [Z] to close", 30, SCREEN_H - 20, 11, COL_TEXT_DIM)
}

main :: proc() {
    rl.InitWindow(SCREEN_W, SCREEN_H, "SPIRITBOUND - Spirit Combat Edition")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)
    rl.InitAudioDevice()
    defer rl.CloseAudioDevice()
    
    init_game()
    
    for !rl.WindowShouldClose() {
        dt := rl.GetFrameTime()
        
        switch gScene {
        case .SCENE_OVERWORLD:
            update_overworld(dt)
        case .SCENE_BATTLE:
            update_battle(dt)
        case .SCENE_SPIRIT_LIST:
            if rl.IsKeyPressed(.X) || rl.IsKeyPressed(.Z) {
                gScene = .SCENE_OVERWORLD
            }
        case .SCENE_GAMEOVER:
            if rl.IsKeyPressed(.Z) {
                init_game()
            }
        case .SCENE_WIN:
            if rl.IsKeyPressed(.Z) {
                init_game()
            }
        case .SCENE_MENU:
            {}
        }
        
        rl.BeginDrawing()
        defer rl.EndDrawing()
        rl.ClearBackground(COL_BG)
        
        switch gScene {
            
        case .SCENE_OVERWORLD:
            draw_overworld()
        case .SCENE_BATTLE:
            draw_battle()
        case .SCENE_SPIRIT_LIST:
            draw_spirit_list()
        case .SCENE_GAMEOVER:
            rl.DrawRectangle(0, 0, SCREEN_W, SCREEN_H, rl.Color{5, 3, 12, 230})
            rl.DrawText("YOU HAVE FALLEN", SCREEN_W / 2 - 120, SCREEN_H / 2 - 40, 28, COL_HP_LOW)
            rl.DrawText("Your spirit returns to the aether.", SCREEN_W / 2 - 140, SCREEN_H / 2, 16, COL_TEXT_DIM)
            rl.DrawText("[Z] Try again", SCREEN_W / 2 - 60, SCREEN_H / 2 + 40, 14, COL_ACCENT)
        case .SCENE_WIN:
            rl.DrawRectangle(0, 0, SCREEN_W, SCREEN_H, rl.Color{5, 3, 20, 220})
            rl.DrawText("THE SPIRITS REST", SCREEN_W / 2 - 130, SCREEN_H / 2 - 60, 28, COL_HOLY)
            rl.DrawText("All three realms are at peace.", SCREEN_W / 2 - 130, SCREEN_H / 2 - 20, 14, COL_TEXT)
            winText := rl.TextFormat("Spirits bound: %d   Gold: %d", gPlayer.partyCount, gPlayer.gold)
            rl.DrawText(winText, SCREEN_W / 2 - 140, SCREEN_H / 2 + 10, 13, COL_TEXT_DIM)
            rl.DrawText("[Z] Play again", SCREEN_W / 2 - 70, SCREEN_H / 2 + 50, 14, COL_ACCENT)
        case .SCENE_MENU:
            {}
        }
    }
}