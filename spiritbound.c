#include "raylib.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <time.h>
#include <stdbool.h>
#define SCREEN_W  1280
#define SCREEN_H  720
#define TILE_SIZE 32
#define MAP_W     25
#define MAP_H     18

#define MAX_SPIRITS     6
#define DIALOG_LINES    4
#define DIALOG_LEN      80
#define BATTLE_LOG_SIZE 8
#define ITEM_TYPE_COUNT 6

typedef enum {
    SCENE_OVERWORLD,
    SCENE_BATTLE,
    SCENE_MENU,
    SCENE_SPIRIT_LIST,
    SCENE_GAMEOVER,
    SCENE_WIN
} Scene;

typedef enum {
    BATTLE_PLAYER_TURN,
    BATTLE_SPIRIT_SELECT,
    BATTLE_SPIRIT_ACTION,
    BATTLE_ANIM,
    BATTLE_ENEMY_TURN,
    BATTLE_NEGOTIATE,
    BATTLE_RESULT,
    BATTLE_END,
    BATTLE_ITEM_SELECT
} BattlePhase;

typedef enum {
    ACTION_NONE,
    ACTION_STRIKE,
    ACTION_SPIRIT_ATTACK,
    ACTION_SPIRIT_SKILL,
    ACTION_BIND,
    ACTION_PLEAD,
    ACTION_BRIBE,
    ACTION_FLEE
} BattleAction;

typedef enum {
    ELEM_FIRE, ELEM_WATER, ELEM_EARTH, ELEM_WIND,
    ELEM_DARK, ELEM_HOLY, ELEM_BEAST, ELEM_GHOST,
    ELEM_COUNT
} Element;

typedef enum {
    AREA_VILLAGE,
    AREA_FOREST,
    AREA_RUINS,
    AREA_COUNT
} Area;

typedef enum {
    STATUS_NONE = 0,
    STATUS_BURN,
    STATUS_PARALYZE
} StatusEffect;

typedef enum {
    ITEM_HEAL_S,
    ITEM_HEAL_M,
    ITEM_MP_VIAL,
    ITEM_ANTIDOTE,
    ITEM_ESCAPE_DUST,
    ITEM_SPIRIT_CANDY
} ItemType;

typedef enum {
    SKILL_NONE,
    SKILL_BASIC_ATTACK,
    SKILL_ELEMENTAL_BLAST,
    SKILL_HEAL,
    SKILL_BUFF,
    SKILL_DEBUFF,
    SKILL_DRAIN
} SkillType;

//data

typedef struct {
    char  name[24];
    SkillType type;
    int   mpCost;
    int   power;        // damage, heal, or stage-change amount
    int   buffTarget;    // 0=atk  1=def  (BUFF/DEBUFF)
    float accuracy;
    float statusChance;  // 0=none
    StatusEffect applyStatus;
    char  description[48];
    int   techLevel;
    int   techXp;
} SpiritSkill;

typedef struct {
    char    name[32];
    int     hp, maxHp;
    int     mp, maxMp;
    int     atk, def, spd;
    int     level;
    int     xp;
    Element elem;
    bool    alive;
    int     greed, pride, pity;
    StatusEffect status;
    int     atkStage;   // -3 to +3
    int     defStage;
    SpiritSkill skill1;
    SpiritSkill skill2;
    int     currentMp;
} Spirit;

typedef struct {
    int     x, y;
    int     facing;
    float   animTimer;
    int     animFrame;
    Spirit  party[MAX_SPIRITS];
    int     partyCount;
    int     currentSpirit;
    int     hp, maxHp;
    int     mp, maxMp;
    int     gold;
    Area    currentArea;
    int     itemQty[ITEM_TYPE_COUNT];
    bool    playerTechs[3];
    int     stepsSinceItem;
} Player;

typedef struct {
    char  lines[DIALOG_LINES][DIALOG_LEN];
    int   lineCount;
    int   displayedChars;
    float typeTimer;
    bool  active;
    bool  finished;
} Dialog;

// =================================================================
//  Small math helpers (avoid macro double-evaluation pitfalls)
// =================================================================
static inline int   IMin(int a, int b)     { return a < b ? a : b; }
static inline int   IMax(int a, int b)     { return a > b ? a : b; }
static inline float FMin(float a, float b) { return a < b ? a : b; }
static inline float FMax(float a, float b) { return a > b ? a : b; }
static inline float RandUnit(void)         { return (float)rand() / (float)RAND_MAX; }

// =================================================================
//  Forward declarations
// =================================================================
static Color       ElemColor(Element e);
static const char* ElemName(Element e);
static float       StageMultiplier(int stage);
static const char* StatusName(StatusEffect s);
static Color        StatusColor(StatusEffect s);
static const char* ItemName(ItemType t);
static const char* ItemDesc(ItemType t);
static void         GiveItem(ItemType t);
static void         AddBattleLog(const char* msg);
static void         DialogSet(const char* l1, const char* l2, const char* l3, const char* l4);
static int          TotalDialogChars(void);
static void         InitSpiritSkills(Spirit* s);
static float        GetElementMultiplier(Element attacker, Element defender);
static int          PerformSpiritAttack(Spirit* attacker, Spirit* defender, int power);
static void          ApplyBurnDamage(Spirit* s);
static void          GainTechXp(SpiritSkill* skill);
static void          CheckPlayerTechUnlock(void);
static bool          PerformSpiritSkill(Spirit* spirit, Spirit* target, SpiritSkill* skill);
static void          TryEnemyDrop(void);
static void          TryFindOverworldItem(void);
static void          UseBattleItem(ItemType t);
static bool          IsWalkable(Area area, int tx, int ty);
static Spirit        MakeWildSpirit(Area area);
static Spirit        MakeBoss(Area area);
static void          GrantBattleXp(void);
static void          DrawPanel(int x, int y, int w, int h);
static void          DrawBar(int x, int y, int w, int h, float pct, Color col);
static void          DrawSpiritGlyph(int cx, int cy, int size, Spirit* s, float pulse);
static void          DrawPlayerSprite(int px, int py, int frame);
static void          InitGame(void);
static void          StartBattle(Spirit enemy, bool isBoss);
static void          DoNegotiate(BattleAction act);
static void          DoEnemyTurn(void);
static void          UsePlayerTech(int techIdx);
static void          UpdateBattle(float dt);
static void          UpdateOverworld(float dt);
static void          DrawOverworld(void);
static void          DrawBattle(void);
static void          DrawSpiritList(void);

// =================================================================
//  Element effectiveness table
// =================================================================
static const float ELEM_EFFECT[ELEM_COUNT][ELEM_COUNT] = {
    //FIRE   WATER  EARTH  WIND   DARK   HOLY   BEAST  GHOST
    {0.5f,  2.0f,  1.0f,  1.0f,  1.0f,  1.0f,  1.5f,  1.0f}, // FIRE
    {2.0f,  0.5f,  1.0f,  1.0f,  1.0f,  1.0f,  1.0f,  1.0f}, // WATER
    {1.0f,  1.0f,  0.5f,  2.0f,  1.0f,  1.0f,  1.0f,  1.0f}, // EARTH
    {1.0f,  1.0f,  2.0f,  0.5f,  1.0f,  1.0f,  1.0f,  1.5f}, // WIND
    {1.0f,  1.0f,  1.0f,  1.0f,  0.5f,  2.0f,  1.0f,  1.5f}, // DARK
    {1.0f,  1.0f,  1.0f,  1.0f,  2.0f,  0.5f,  1.0f,  1.0f}, // HOLY
    {1.5f,  1.0f,  1.0f,  1.0f,  1.0f,  1.0f,  0.5f,  1.0f}, // BEAST
    {1.0f,  1.0f,  1.0f,  1.5f,  1.5f,  1.0f,  1.0f,  0.5f}, // GHOST
};

// =================================================================
//  Tile maps (0=floor 1=wall/tree 2=path 3=water 4=special)
// =================================================================
static const int gMaps[AREA_COUNT][MAP_H][MAP_W] = {
    // AREA_VILLAGE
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
    // AREA_FOREST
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
    // AREA_RUINS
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
};

// =================================================================
//  Spirit templates (status/atkStage/defStage/skills/currentMp
//  zero-init via partial brace initializers)
// =================================================================
static const Spirit gVillageSpirits[] = {
    {"Emberkid",   18,18,8,8,  5,3,6,  3,0,ELEM_FIRE,  true,3,5,7},
    {"Mistwraith", 14,14,12,12,3,4,8,  2,0,ELEM_WATER, true,2,3,8},
    {"Stoneback",  20,20,6,6,  4,6,3,  3,0,ELEM_EARTH, true,4,7,4},
    {"Leafsoul",   12,12,14,14,4,3,9,  2,0,ELEM_WIND,  true,5,4,6},
    {"Gloomshade", 16,16,10,10,6,3,7,  4,0,ELEM_DARK,  true,6,6,5},
};
static const Spirit gForestSpirits[] = {
    {"Thornhound",  24,24,8,8,  7,5,6,  5,0,ELEM_BEAST, true,4,6,4},
    {"Willowisp",   18,18,14,14,5,3,10, 5,0,ELEM_GHOST, true,2,4,9},
    {"Bogreek",     28,28,6,6,  8,7,4,  6,0,ELEM_WATER, true,5,7,3},
    {"Cinderhawk",  22,22,10,10,9,4,8,  6,0,ELEM_FIRE,  true,3,8,5},
    {"Mosscreep",   20,20,12,12,6,6,6,  5,0,ELEM_EARTH, true,6,5,6},
    {"Shadowfang",  25,25,8,8,  8,5,7,  7,0,ELEM_DARK,  true,7,5,4},
};
static const Spirit gRuinsSpirits[] = {
    {"Ashrevenant", 32,32,12,12,10,6,7, 9,0,ELEM_GHOST, true,3,8,6},
    {"Ironbound",   38,38,8,8,  11,9,4, 9,0,ELEM_EARTH, true,5,9,3},
    {"Voidkite",    28,28,16,16,9,4,11, 8,0,ELEM_DARK,  true,2,5,9},
    {"Solarwing",   30,30,14,14,10,5,9, 10,0,ELEM_HOLY,  true,4,7,7},
    {"Dreadmaw",    40,40,10,10,12,8,5, 10,0,ELEM_BEAST, true,6,8,4},
    {"Oblivion",    35,35,18,18,11,6,8, 12,0,ELEM_DARK,  true,1,6,8},
};

// =================================================================
//  Colors
// =================================================================
#define COL_BG         (Color){ 12,  8, 20, 255}
#define COL_PANEL      (Color){ 22, 15, 38, 255}
#define COL_PANEL2     (Color){ 32, 22, 55, 255}
#define COL_BORDER     (Color){ 90, 60,140, 255}
#define COL_BORDER2    (Color){160,100,220, 255}
#define COL_TEXT       (Color){230,220,255, 255}
#define COL_TEXT_DIM   (Color){120,100,160, 255}
#define COL_ACCENT     (Color){200, 80,255, 255}
#define COL_FIRE       (Color){255,100, 40, 255}
#define COL_WATER      (Color){ 60,160,255, 255}
#define COL_EARTH      (Color){ 90,180, 60, 255}
#define COL_WIND       (Color){140,230,200, 255}
#define COL_DARK       (Color){100, 50,180, 255}
#define COL_HOLY       (Color){255,240,100, 255}
#define COL_BEAST      (Color){180,100, 60, 255}
#define COL_GHOST      (Color){160,200,220, 255}
#define COL_HP_BAR     (Color){ 80,220,120, 255}
#define COL_HP_LOW     (Color){220, 80, 60, 255}
#define COL_MP_BAR     (Color){ 80,140,255, 255}
#define COL_GRASS      (Color){ 20, 50, 25, 255}
#define COL_TREE       (Color){ 15, 35, 18, 255}
#define COL_PATH       (Color){ 70, 60, 45, 255}
#define COL_WATER_TILE (Color){ 20, 50,100, 255}
#define COL_RUIN       (Color){ 55, 45, 70, 255}
#define COL_PLAYER     (Color){255,220,100, 255}
#define COL_SPECIAL    (Color){200,150,255, 255}
#define COL_BURN       (Color){255,130, 30, 255}
#define COL_PARALYZE   (Color){200,240, 80, 255}

// =================================================================
//  Globals
// =================================================================
static Player      gPlayer;
static Scene       gScene        = SCENE_OVERWORLD;
static Dialog      gDialog       = {0};
static Spirit      gEnemy        = {0};
static BattlePhase gPhase        = BATTLE_PLAYER_TURN;
static int         gBattleCursor = 0;
static int         gSpiritCursor = 0;
static int         gSpiritActionCursor = 0;
static int         gBattleItemCursor = 0;
static float       gBattleAnim   = 0.0f;
static bool        gBattleAnimHitPlayer = false;
static bool        gBattleAnimHitEnemy  = false;
static float       gEncounterCooldown   = 0.0f;
static int         gNegotiateResult = 0;
static float       gNegotiateAnim   = 0.0f;
static int         gStepCounter  = 0;

static bool        gBossDefeated[AREA_COUNT] = {false};
static bool        gBossTriggered = false;
static Spirit       gBoss = {0};

static float        gCamX = 0, gCamY = 0;

static char         gBattleLog[BATTLE_LOG_SIZE][DIALOG_LEN];
static int          gBattleLogHead  = 0;
static int          gBattleLogCount = 0;
static int          gBattleTurnCount = 0;

// =================================================================
//  Small lookup helpers
// =================================================================
static Color ElemColor(Element e) {
    switch (e) {
        case ELEM_FIRE:  return COL_FIRE;
        case ELEM_WATER: return COL_WATER;
        case ELEM_EARTH: return COL_EARTH;
        case ELEM_WIND:  return COL_WIND;
        case ELEM_DARK:  return COL_DARK;
        case ELEM_HOLY:  return COL_HOLY;
        case ELEM_BEAST: return COL_BEAST;
        case ELEM_GHOST: return COL_GHOST;
        default:         return COL_TEXT;
    }
}

static const char* ElemName(Element e) {
    switch (e) {
        case ELEM_FIRE:  return "FIRE";
        case ELEM_WATER: return "WATER";
        case ELEM_EARTH: return "EARTH";
        case ELEM_WIND:  return "WIND";
        case ELEM_DARK:  return "DARK";
        case ELEM_HOLY:  return "HOLY";
        case ELEM_BEAST: return "BEAST";
        case ELEM_GHOST: return "GHOST";
        default:         return "???";
    }
}

static float StageMultiplier(int stage) {
    static const float mults[7] = {0.50f, 0.67f, 0.80f, 1.00f, 1.25f, 1.50f, 2.00f};
    stage = IMax(-3, IMin(3, stage));
    return mults[stage + 3];
}

static const char* StatusName(StatusEffect s) {
    switch (s) {
        case STATUS_BURN:     return "BRN";
        case STATUS_PARALYZE: return "PAR";
        default:              return "";
    }
}

static Color StatusColor(StatusEffect s) {
    switch (s) {
        case STATUS_BURN:     return COL_BURN;
        case STATUS_PARALYZE: return COL_PARALYZE;
        default:              return COL_TEXT;
    }
}

static const char* ItemName(ItemType t) {
    switch (t) {
        case ITEM_HEAL_S:       return "Herb";
        case ITEM_HEAL_M:       return "Spirit Draught";
        case ITEM_MP_VIAL:      return "Ether Vial";
        case ITEM_ANTIDOTE:     return "Purifier";
        case ITEM_ESCAPE_DUST:  return "Smoke Dust";
        case ITEM_SPIRIT_CANDY: return "Spirit Candy";
        default:                return "???";
    }
}

static const char* ItemDesc(ItemType t) {
    switch (t) {
        case ITEM_HEAL_S:       return "Restore 20 HP";
        case ITEM_HEAL_M:       return "Restore 50% max HP";
        case ITEM_MP_VIAL:      return "Restore 15 MP";
        case ITEM_ANTIDOTE:     return "Cure all status";
        case ITEM_ESCAPE_DUST:  return "Escape battle safely";
        case ITEM_SPIRIT_CANDY: return "Restore all spirits HP/4";
        default:                return "";
    }
}

static void GiveItem(ItemType t) {
    if (gPlayer.itemQty[t] < 9) gPlayer.itemQty[t]++;
}

static void AddBattleLog(const char* msg) {
    strncpy(gBattleLog[gBattleLogHead], msg, DIALOG_LEN - 1);
    gBattleLog[gBattleLogHead][DIALOG_LEN - 1] = '\0';
    gBattleLogHead = (gBattleLogHead + 1) % BATTLE_LOG_SIZE;
    if (gBattleLogCount < BATTLE_LOG_SIZE) gBattleLogCount++;
}

static void DialogSet(const char* line1, const char* line2, const char* line3, const char* line4) {
    gDialog.lineCount = 0;
    gDialog.displayedChars = 0;
    gDialog.typeTimer = 0.0f;
    gDialog.active = true;
    gDialog.finished = false;

    const char* lines[DIALOG_LINES] = {line1, line2, line3, line4};
    for (int i = 0; i < DIALOG_LINES; i++) {
        if (lines[i] && lines[i][0]) {
            strncpy(gDialog.lines[gDialog.lineCount], lines[i], DIALOG_LEN - 1);
            gDialog.lines[gDialog.lineCount][DIALOG_LEN - 1] = '\0';
            gDialog.lineCount++;
        }
    }
}

static int TotalDialogChars(void) {
    int total = 0;
    for (int i = 0; i < gDialog.lineCount; i++)
        total += (int)strlen(gDialog.lines[i]);
    return total;
}

// =================================================================
//  Spirit / skill logic
// =================================================================
static void InitSpiritSkills(Spirit* s) {
    s->currentMp = s->maxMp;
    s->status    = STATUS_NONE;
    s->atkStage  = 0;
    s->defStage  = 0;

    strcpy(s->skill1.name, "Spirit Strike");
    s->skill1.type         = SKILL_BASIC_ATTACK;
    s->skill1.mpCost        = 0;
    s->skill1.power         = s->atk;
    s->skill1.buffTarget    = 0;
    s->skill1.accuracy      = 0.95f;
    s->skill1.statusChance  = 0.0f;
    s->skill1.applyStatus   = STATUS_NONE;
    s->skill1.techLevel     = 1;
    s->skill1.techXp        = 0;
    strcpy(s->skill1.description, "Basic physical attack");

    memset(&s->skill2, 0, sizeof(s->skill2));
    s->skill2.type = SKILL_NONE;

    if (s->level < 2) return;

    switch (s->elem) {
        case ELEM_FIRE:
            strcpy(s->skill2.name, "Flame Burst");
            s->skill2.type         = SKILL_ELEMENTAL_BLAST;
            s->skill2.mpCost       = 6;
            s->skill2.power        = s->atk * 2;
            s->skill2.accuracy     = 0.85f;
            s->skill2.statusChance = 0.30f;
            s->skill2.applyStatus  = STATUS_BURN;
            strcpy(s->skill2.description, "Blazing hit, 30% Burn");
            break;
        case ELEM_WATER:
            strcpy(s->skill2.name, "Healing Rain");
            s->skill2.type     = SKILL_HEAL;
            s->skill2.mpCost   = 8;
            s->skill2.power    = s->maxHp / 3 + 2;
            s->skill2.accuracy = 1.0f;
            strcpy(s->skill2.description, "Restore HP");
            break;
        case ELEM_EARTH:
            strcpy(s->skill2.name, "Rock Shield");
            s->skill2.type       = SKILL_BUFF;
            s->skill2.mpCost     = 5;
            s->skill2.power      = 1;
            s->skill2.buffTarget = 1; // def
            s->skill2.accuracy   = 1.0f;
            strcpy(s->skill2.description, "Raise own DEF");
            break;
        case ELEM_WIND:
            strcpy(s->skill2.name, "Gust Strike");
            s->skill2.type         = SKILL_ELEMENTAL_BLAST;
            s->skill2.mpCost       = 5;
            s->skill2.power        = (int)(s->atk * 1.5f);
            s->skill2.accuracy     = 0.90f;
            s->skill2.statusChance = 0.35f;
            s->skill2.applyStatus  = STATUS_PARALYZE;
            strcpy(s->skill2.description, "Wind slash, 35% Paralyze");
            break;
        case ELEM_DARK:
            strcpy(s->skill2.name, "Life Drain");
            s->skill2.type     = SKILL_DRAIN;
            s->skill2.mpCost   = 7;
            s->skill2.power    = s->atk;
            s->skill2.accuracy = 0.80f;
            strcpy(s->skill2.description, "Steal HP from enemy");
            break;
        case ELEM_HOLY:
            strcpy(s->skill2.name, "Holy Mend");
            s->skill2.type     = SKILL_HEAL;
            s->skill2.mpCost   = 6;
            s->skill2.power    = s->maxHp / 2;
            s->skill2.accuracy = 1.0f;
            strcpy(s->skill2.description, "Major HP restore");
            break;
        case ELEM_BEAST:
            strcpy(s->skill2.name, "Feral Rage");
            s->skill2.type       = SKILL_BUFF;
            s->skill2.mpCost     = 4;
            s->skill2.power      = 1;
            s->skill2.buffTarget = 0; // atk
            s->skill2.accuracy   = 1.0f;
            strcpy(s->skill2.description, "Raise own ATK");
            break;
        case ELEM_GHOST:
            strcpy(s->skill2.name, "Soul Curse");
            s->skill2.type         = SKILL_DEBUFF;
            s->skill2.mpCost       = 6;
            s->skill2.power        = 1;
            s->skill2.buffTarget   = 1; // lower enemy def
            s->skill2.accuracy     = 0.80f;
            s->skill2.statusChance = 0.25f;
            s->skill2.applyStatus  = STATUS_PARALYZE;
            strcpy(s->skill2.description, "Lower enemy DEF, 25% Paralyze");
            break;
        default:
            return;
    }
    s->skill2.techLevel = 1;
    s->skill2.techXp    = 0;
}

static float GetElementMultiplier(Element attacker, Element defender) {
    return ELEM_EFFECT[attacker][defender];
}

static int PerformSpiritAttack(Spirit* attacker, Spirit* defender, int power) {
    float elemMult = GetElementMultiplier(attacker->elem, defender->elem);
    float atkMult  = StageMultiplier(attacker->atkStage);
    float defMult  = StageMultiplier(defender->defStage);
    int damage = (int)((float)power * elemMult * atkMult / defMult);
    damage += (rand() % (damage / 4 + 1)) - (damage / 8);
    if (damage < 1) damage = 1;
    defender->hp -= damage;
    if (defender->hp < 0) defender->hp = 0;
    return damage;
}

static void ApplyBurnDamage(Spirit* s) {
    int dmg = (s->maxHp * 5) / 100;
    if (dmg < 1) dmg = 1;
    s->hp -= dmg;
    if (s->hp < 1) s->hp = 1; // burn cannot KO
    char msg[DIALOG_LEN];
    snprintf(msg, DIALOG_LEN, "%s is hurt by burn! -%d HP", s->name, dmg);
    AddBattleLog(msg);
}

// Increases skill power/accuracy/status chance as it gains use; unlocks
// player techniques once enough party skills have leveled up.
static void GainTechXp(SpiritSkill* skill) {
    if (skill->techLevel >= 5) return;
    int xp = 10 + skill->techLevel * 5;
    skill->techXp += xp;
    int threshold = (skill->techLevel + 1) * 25;
    if (skill->techXp < threshold) return;

    skill->techXp -= threshold;
    skill->techLevel++;
    skill->power = (int)((float)skill->power * 1.18f);
    if (skill->accuracy < 1.0f)
        skill->accuracy = FMin(1.0f, skill->accuracy + 0.04f);
    if (skill->statusChance > 0.0f)
        skill->statusChance = FMin(0.8f, skill->statusChance + 0.05f);

    char nm[DIALOG_LEN];
    snprintf(nm, DIALOG_LEN, "TECH LV.%d: %s!", skill->techLevel, skill->name);
    AddBattleLog(nm);
    CheckPlayerTechUnlock();
}

static void CheckPlayerTechUnlock(void) {
    int totalLevels = 0;
    int maxLevel = 0;
    for (int i = 0; i < gPlayer.partyCount; i++) {
        Spirit* s = &gPlayer.party[i];
        int tl1 = s->skill1.techLevel;
        int tl2 = s->skill2.techLevel;
        totalLevels += tl1 + tl2;
        maxLevel = IMax(maxLevel, IMax(tl1, tl2));
    }
    if (maxLevel >= 2 && !gPlayer.playerTechs[0]) {
        gPlayer.playerTechs[0] = true;
        DialogSet("Technique absorbed!", "FOCUS STRIKE learned!", "(5 MP, 2x strike damage)", "");
    }
    if (totalLevels >= 6 && !gPlayer.playerTechs[1]) {
        gPlayer.playerTechs[1] = true;
        DialogSet("Resonance unlocked!", "INSPIRE learned!", "(4 MP, boost active spirit ATK)", "");
    }
    if (totalLevels >= 15 && !gPlayer.playerTechs[2]) {
        gPlayer.playerTechs[2] = true;
        DialogSet("Ultimate awakened!", "SPIRIT BOMB learned!", "(12 MP, all-spirit combined damage)", "");
    }
}

// Use skill2 (or skill1, basic attack) of `spirit` against `target`.
// Returns true if target was KO'd.
static bool PerformSpiritSkill(Spirit* spirit, Spirit* target, SpiritSkill* skill) {
    if (spirit->currentMp < skill->mpCost) {
        char msg[DIALOG_LEN];
        snprintf(msg, DIALOG_LEN, "%s has no MP for %s!", spirit->name, skill->name);
        DialogSet(msg, "", "", "");
        AddBattleLog(msg);
        return false;
    }

    spirit->currentMp -= skill->mpCost;
    char msg[DIALOG_LEN];

    if (RandUnit() > skill->accuracy) {
        snprintf(msg, DIALOG_LEN, "%s used %s... but missed!", spirit->name, skill->name);
        DialogSet(msg, "", "", "");
        AddBattleLog(msg);
        return false;
    }

    bool targetKO = false;

    switch (skill->type) {
        case SKILL_BASIC_ATTACK:
        case SKILL_ELEMENTAL_BLAST: {
            int damage = PerformSpiritAttack(spirit, target, skill->power);
            snprintf(msg, DIALOG_LEN, "%s: %s - %d dmg!", spirit->name, skill->name, damage);
            gBattleAnimHitEnemy = true;
            targetKO = (target->hp <= 0);
            break;
        }
        case SKILL_HEAL: {
            int heal = skill->power;
            spirit->hp = IMin(spirit->maxHp, spirit->hp + heal);
            snprintf(msg, DIALOG_LEN, "%s: %s - +%d HP!", spirit->name, skill->name, heal);
            break;
        }
        case SKILL_BUFF: {
            int* stage = (skill->buffTarget == 0) ? &spirit->atkStage : &spirit->defStage;
            *stage = IMin(3, *stage + skill->power);
            snprintf(msg, DIALOG_LEN, "%s: %s - %s rose!",
                     spirit->name, skill->name, skill->buffTarget == 0 ? "ATK" : "DEF");
            break;
        }
        case SKILL_DEBUFF: {
            int* stage = (skill->buffTarget == 0) ? &target->atkStage : &target->defStage;
            *stage = IMax(-3, *stage - skill->power);
            snprintf(msg, DIALOG_LEN, "%s: %s - enemy %s fell!",
                     spirit->name, skill->name, skill->buffTarget == 0 ? "ATK" : "DEF");
            break;
        }
        case SKILL_DRAIN: {
            int damage = PerformSpiritAttack(spirit, target, skill->power);
            int heal = damage / 2;
            spirit->hp = IMin(spirit->maxHp, spirit->hp + heal);
            snprintf(msg, DIALOG_LEN, "%s drained %d HP!", spirit->name, damage);
            gBattleAnimHitEnemy = true;
            targetKO = (target->hp <= 0);
            break;
        }
        case SKILL_NONE:
        default:
            return false;
    }

    DialogSet(msg, "", "", "");
    AddBattleLog(msg);

    if (skill->statusChance > 0.0f && target->status == STATUS_NONE && !targetKO) {
        if (RandUnit() < skill->statusChance) {
            target->status = skill->applyStatus;
            char s2[DIALOG_LEN];
            if (skill->applyStatus == STATUS_BURN)
                snprintf(s2, DIALOG_LEN, "%s was burned!", target->name);
            else
                snprintf(s2, DIALOG_LEN, "%s was paralyzed!", target->name);
            AddBattleLog(s2);
            DialogSet(msg, s2, "", "");
        }
    }

    GainTechXp(skill);
    return targetKO;
}

// =================================================================
//  Items
// =================================================================
static void TryEnemyDrop(void) {
    unsigned dropRate = gBossTriggered ? 100 : 30;
    if ((unsigned)rand() % 100 >= dropRate) return;

    ItemType t;
    switch (rand() % 6) {
        case 0: t = ITEM_HEAL_S;      break;
        case 1: t = ITEM_HEAL_M;      break;
        case 2: t = ITEM_MP_VIAL;     break;
        case 3: t = ITEM_ANTIDOTE;    break;
        case 4: t = ITEM_ESCAPE_DUST; break;
        default: t = ITEM_SPIRIT_CANDY; break;
    }
    if (gPlayer.itemQty[t] < 9) {
        gPlayer.itemQty[t]++;
        char msg[DIALOG_LEN];
        snprintf(msg, DIALOG_LEN, "Dropped: %s!", ItemName(t));
        AddBattleLog(msg);
    }
}

static void TryFindOverworldItem(void) {
    gPlayer.stepsSinceItem++;
    if (gPlayer.stepsSinceItem < 15) return;
    if (rand() % 10 != 0) return;
    gPlayer.stepsSinceItem = 0;

    ItemType t;
    switch (rand() % 4) {
        case 0: t = ITEM_HEAL_S;   break;
        case 1: t = ITEM_MP_VIAL;  break;
        case 2: t = ITEM_ANTIDOTE; break;
        default: t = ITEM_SPIRIT_CANDY; break;
    }
    GiveItem(t);
    char msg[DIALOG_LEN];
    snprintf(msg, DIALOG_LEN, "You found a %s!", ItemName(t));
    DialogSet(msg, "", "", "");
}

static void UseBattleItem(ItemType t) {
    if (gPlayer.itemQty[t] <= 0) {
        DialogSet("None left!", "", "", "");
        gPhase = BATTLE_PLAYER_TURN;
        return;
    }
    gPlayer.itemQty[t]--;
    char msg[DIALOG_LEN];
    switch (t) {
        case ITEM_HEAL_S:
            gPlayer.hp = IMin(gPlayer.maxHp, gPlayer.hp + 20);
            snprintf(msg, DIALOG_LEN, "Herb used! Player +20 HP.");
            break;
        case ITEM_HEAL_M: {
            int heal = gPlayer.maxHp / 2;
            gPlayer.hp = IMin(gPlayer.maxHp, gPlayer.hp + heal);
            snprintf(msg, DIALOG_LEN, "Spirit Draught! Player +%d HP.", heal);
            break;
        }
        case ITEM_MP_VIAL:
            gPlayer.mp = IMin(gPlayer.maxMp, gPlayer.mp + 15);
            snprintf(msg, DIALOG_LEN, "Ether Vial! +15 MP.");
            break;
        case ITEM_ANTIDOTE:
            for (int i = 0; i < gPlayer.partyCount; i++)
                gPlayer.party[i].status = STATUS_NONE;
            snprintf(msg, DIALOG_LEN, "Purifier! Status cleared.");
            break;
        case ITEM_ESCAPE_DUST:
            snprintf(msg, DIALOG_LEN, "Smoke Dust! Escaped!");
            DialogSet(msg, "", "", "");
            AddBattleLog(msg);
            gPhase = BATTLE_RESULT;
            gNegotiateResult = -1;
            return;
        case ITEM_SPIRIT_CANDY:
            for (int i = 0; i < gPlayer.partyCount; i++) {
                Spirit* s = &gPlayer.party[i];
                s->hp = IMin(s->maxHp, s->hp + IMax(1, s->maxHp / 4));
            }
            snprintf(msg, DIALOG_LEN, "Spirit Candy! Spirits restored.");
            break;
    }
    DialogSet(msg, "", "", "");
    AddBattleLog(msg);
    gPhase = BATTLE_ENEMY_TURN;
}

// =================================================================
//  World / encounter logic
// =================================================================
static bool IsWalkable(Area area, int tx, int ty) {
    if (tx < 0 || ty < 0 || tx >= MAP_W || ty >= MAP_H) return false;
    int t = gMaps[area][ty][tx];
    return (t == 0 || t == 2 || t == 4);
}

static Spirit MakeWildSpirit(Area area) {
    Spirit s;
    switch (area) {
        case AREA_VILLAGE: s = gVillageSpirits[rand() % 5]; break;
        case AREA_FOREST:  s = gForestSpirits[rand() % 6];  break;
        default:           s = gRuinsSpirits[rand() % 6];   break;
    }
    int var = (rand() % 5) - 2;
    s.hp = s.maxHp + var;
    s.maxHp = s.hp;
    InitSpiritSkills(&s);
    return s;
}

static Spirit MakeBoss(Area area) {
    Spirit b = {0};
    switch (area) {
        case AREA_VILLAGE:
            strcpy(b.name, "ELDER SPECTER");
            b.hp = b.maxHp = 60; b.mp = b.maxMp = 20;
            b.atk = 10; b.def = 5; b.spd = 7; b.level = 8;
            b.elem = ELEM_GHOST; b.greed = 2; b.pride = 9; b.pity = 3;
            break;
        case AREA_FOREST:
            strcpy(b.name, "GREAT THORNLORD");
            b.hp = b.maxHp = 90; b.mp = b.maxMp = 16;
            b.atk = 14; b.def = 8; b.spd = 6; b.level = 14;
            b.elem = ELEM_BEAST; b.greed = 5; b.pride = 7; b.pity = 2;
            break;
        default:
            strcpy(b.name, "KETHARA REVENANT");
            b.hp = b.maxHp = 130; b.mp = b.maxMp = 24;
            b.atk = 18; b.def = 10; b.spd = 9; b.level = 20;
            b.elem = ELEM_DARK; b.greed = 1; b.pride = 8; b.pity = 5;
            break;
    }
    b.xp = 0;
    b.alive = true;
    InitSpiritSkills(&b);
    return b;
}

static void GrantBattleXp(void) {
    int xpGain = gEnemy.level * 8;
    for (int i = 0; i < gPlayer.partyCount; i++) {
        Spirit* s = &gPlayer.party[i];
        s->xp += xpGain;
        char lm[DIALOG_LEN];
        snprintf(lm, DIALOG_LEN, "%s +%d XP", s->name, xpGain);
        AddBattleLog(lm);

        while (s->xp >= s->level * 15) {
            s->xp -= s->level * 15;
            s->level++;
            s->atk   += 1 + rand() % 2;
            s->def   += rand() % 2;
            s->maxHp += 2 + rand() % 3;
            s->maxMp += 1;
            s->hp = s->maxHp;
            s->mp = s->maxMp;
            InitSpiritSkills(s);
            snprintf(lm, DIALOG_LEN, ">>> %s Lv.%d! LEVEL UP! <<<", s->name, s->level);
            AddBattleLog(lm);
        }
    }

    int mpBack = 3 + gPlayer.partyCount;
    gPlayer.mp = IMin(gPlayer.maxMp, gPlayer.mp + mpBack);

    for (int i = 0; i < gPlayer.partyCount; i++) {
        gPlayer.party[i].atkStage = 0;
        gPlayer.party[i].defStage = 0;
    }
}

// =================================================================
//  Drawing helpers
// =================================================================
static void DrawPanel(int x, int y, int w, int h) {
    DrawRectangle(x, y, w, h, COL_PANEL);
    DrawRectangleLinesEx((Rectangle){(float)x, (float)y, (float)w, (float)h}, 2, COL_BORDER);
    DrawRectangleLinesEx((Rectangle){(float)(x + 2), (float)(y + 2), (float)(w - 4), (float)(h - 4)}, 1, (Color){60, 40, 100, 120});
}

static void DrawBar(int x, int y, int w, int h, float pct, Color col) {
    DrawRectangle(x, y, w, h, (Color){30, 20, 50, 200});
    int filled = (int)((float)w * pct);
    if (filled > 0) DrawRectangle(x, y, filled, h, col);
    DrawRectangleLinesEx((Rectangle){(float)x, (float)y, (float)w, (float)h}, 1, COL_BORDER);
}

static void DrawSpiritGlyph(int cx, int cy, int size, Spirit* s, float pulse) {
    Color ec = ElemColor(s->elem);
    float p = sinf(pulse) * 0.5f + 0.5f;
    int r = size / 2;

    DrawCircleLines(cx, cy, (float)r + 2 + p * 4, (Color){ec.r, ec.g, ec.b, 100});
    DrawCircleLines(cx, cy, (float)r, ec);

    switch (s->elem) {
        case ELEM_FIRE:
            for (int i = 0; i < 6; i++) {
                float a = (float)i * 60.0f * DEG2RAD + pulse * 0.5f;
                DrawLineEx(
                    (Vector2){cx + cosf(a) * r * 0.3f, cy + sinf(a) * r * 0.3f},
                    (Vector2){cx + cosf(a) * r * 0.9f, cy + sinf(a) * r * 0.9f},
                    2, ec);
            }
            DrawCircle(cx, cy, r * 0.2f, ec);
            break;
        case ELEM_WATER:
            DrawCircleLines(cx, cy, r * 0.5f, ec);
            DrawCircleLines(cx, cy, r * 0.3f, ec);
            break;
        case ELEM_EARTH:
            DrawRectangleLinesEx((Rectangle){(float)(cx - r / 2), (float)(cy - r / 2), (float)r, (float)r}, 2, ec);
            break;
        case ELEM_WIND:
            for (int i = 0; i < 8; i++) {
                float a = (float)i * 45.0f * DEG2RAD + pulse;
                float a2 = a + 0.5f;
                DrawLineEx(
                    (Vector2){cx + cosf(a) * r * 0.2f, cy + sinf(a) * r * 0.2f},
                    (Vector2){cx + cosf(a2) * r * 0.8f, cy + sinf(a2) * r * 0.8f},
                    1.5f, ec);
            }
            break;
        case ELEM_DARK:
            for (int i = 0; i < 5; i++) {
                float a  = (float)i * 72.0f * DEG2RAD - 90.0f * DEG2RAD + pulse * 0.3f;
                float a2 = (float)(i + 2) * 72.0f * DEG2RAD - 90.0f * DEG2RAD + pulse * 0.3f;
                DrawLineEx(
                    (Vector2){cx + cosf(a) * r * 0.8f, cy + sinf(a) * r * 0.8f},
                    (Vector2){cx + cosf(a2) * r * 0.8f, cy + sinf(a2) * r * 0.8f},
                    2, ec);
            }
            break;
        case ELEM_HOLY:
            DrawLineEx((Vector2){(float)cx, cy - r * 0.8f}, (Vector2){(float)cx, cy + r * 0.8f}, 2, ec);
            DrawLineEx((Vector2){cx - r * 0.8f, (float)cy}, (Vector2){cx + r * 0.8f, (float)cy}, 2, ec);
            DrawCircleLines(cx, cy, r * 0.4f, ec);
            break;
        case ELEM_BEAST:
            for (int i = -1; i <= 1; i++)
                DrawLineEx(
                    (Vector2){(float)(cx + i * 10) - r * 0.4f, (float)cy - r * 0.7f},
                    (Vector2){(float)(cx + i * 10) + r * 0.4f, (float)cy + r * 0.7f},
                    2, ec);
            break;
        case ELEM_GHOST:
            for (int i = 0; i < 12; i++) {
                float a = (float)i * 30.0f * DEG2RAD + pulse;
                float dist = r * (0.4f + 0.4f * sinf((float)i * 0.8f));
                DrawPixel(cx + (int)(cosf(a) * dist), cy + (int)(sinf(a) * dist), ec);
                DrawPixel(cx + (int)(cosf(a) * dist) + 1, cy + (int)(sinf(a) * dist), ec);
            }
            break;
        default:
            return;
    }

    int nameLen = MeasureText(s->name, 9);
    DrawText(s->name, cx - nameLen / 2, cy + r + 6, 9, ec);

    if (s->status != STATUS_NONE) {
        const char* status = StatusName(s->status);
        int statusLen = MeasureText(status, 9);
        DrawText(status, cx - statusLen / 2, cy + r + 18, 9, StatusColor(s->status));
    }
}

static void DrawPlayerSprite(int px, int py, int frame) {
    DrawRectangle(px - 5, py - 14, 10, 14, COL_PLAYER);
    DrawCircle(px, py - 18, 6, COL_PLAYER);
    DrawLineEx((Vector2){(float)(px - 8), (float)(py - 24)}, (Vector2){(float)(px - 8), (float)(py + 2)}, 2, (Color){180, 160, 80, 255});
    DrawCircle(px - 8, py - 26, 4, COL_ACCENT);
    if (frame == 0) {
        DrawRectangle(px - 5, py, 4, 8, COL_PLAYER);
        DrawRectangle(px + 1, py, 4, 8, COL_PLAYER);
    } else {
        DrawRectangle(px - 5, py, 4, 10, COL_PLAYER);
        DrawRectangle(px + 1, py - 2, 4, 10, COL_PLAYER);
    }
}

// =================================================================
//  Game flow
// =================================================================
static void InitGame(void) {
    srand((unsigned)time(NULL));

    gPlayer.x = 6; gPlayer.y = 8;
    gPlayer.hp = gPlayer.maxHp = 40;
    gPlayer.mp = gPlayer.maxMp = 30;
    gPlayer.gold = 0;
    gPlayer.partyCount = 0;
    gPlayer.currentArea = AREA_VILLAGE;
    gPlayer.facing = 0;
    gPlayer.currentSpirit = 0;
    gPlayer.stepsSinceItem = 0;
    memset(gPlayer.itemQty, 0, sizeof(gPlayer.itemQty));
    memset(gPlayer.playerTechs, 0, sizeof(gPlayer.playerTechs));

    gScene = SCENE_OVERWORLD;
    gEncounterCooldown = 2.0f;
    gStepCounter = 0;
    gBattleLogCount = 0;
    gBattleLogHead  = 0;
    memset(gBossDefeated, 0, sizeof(gBossDefeated));

    DialogSet(
        "Welcome, young Summoner.",
        "Bind spirits to fight alongside you!",
        "Shrines restore HP/MP after clearing each area.",
        "[Z] interact  [Arrows] move  [X] spirit list");
}

static void StartBattle(Spirit enemy, bool isBoss) {
    gEnemy        = enemy;
    gPhase        = BATTLE_PLAYER_TURN;
    gBattleCursor = 0;
    gSpiritCursor = 0;
    gSpiritActionCursor = 0;
    gBattleItemCursor   = 0;
    gScene        = SCENE_BATTLE;
    gNegotiateResult = 0;
    gBattleAnim   = 0.0f;
    gBossTriggered = isBoss;
    gBattleLogCount  = 0;
    gBattleLogHead   = 0;
    gBattleTurnCount = 0;

    for (int i = 0; i < gPlayer.partyCount; i++) {
        gPlayer.party[i].currentMp = gPlayer.party[i].maxMp;
        gPlayer.party[i].atkStage  = 0;
        gPlayer.party[i].defStage  = 0;
    }

    char msg1[DIALOG_LEN], msg2[DIALOG_LEN];
    snprintf(msg1, DIALOG_LEN, "A wild %s appeared!", enemy.name);
    snprintf(msg2, DIALOG_LEN, "[%s] HP:%d  Elem:%s", enemy.name, enemy.hp, ElemName(enemy.elem));
    DialogSet(msg1, msg2, "What will you do?", "");
    AddBattleLog(msg1);
}

static void DoNegotiate(BattleAction act) {
    int mpCost = 0;
    char msg[DIALOG_LEN];
    float chance = 0.0f;

    switch (act) {
        case ACTION_BIND:
            mpCost = 8;
            if (gPlayer.mp < mpCost) { DialogSet("Not enough MP!", "", "", ""); gPhase = BATTLE_PLAYER_TURN; return; }
            gPlayer.mp -= mpCost;
            chance = 0.2f + (float)gEnemy.pride * 0.06f;
            if ((float)gEnemy.hp / (float)gEnemy.maxHp > 0.5f) chance *= 0.4f;
            if (RandUnit() < chance) {
                gNegotiateResult = 1;
                snprintf(msg, DIALOG_LEN, "%s feels your spiritual dominance!", gEnemy.name);
            } else {
                gNegotiateResult = 2;
                snprintf(msg, DIALOG_LEN, "%s resists your binding!", gEnemy.name);
            }
            break;
        case ACTION_PLEAD:
            mpCost = 4;
            if (gPlayer.mp < mpCost) { DialogSet("Not enough MP!", "", "", ""); gPhase = BATTLE_PLAYER_TURN; return; }
            gPlayer.mp -= mpCost;
            chance = 0.15f + (float)gEnemy.pity * 0.07f;
            if ((float)gEnemy.hp / (float)gEnemy.maxHp > 0.7f) chance *= 0.3f;
            if (RandUnit() < chance) {
                gNegotiateResult = 1;
                snprintf(msg, DIALOG_LEN, "%s takes pity on you...", gEnemy.name);
            } else {
                gNegotiateResult = 2;
                snprintf(msg, DIALOG_LEN, "%s ignores your pleas!", gEnemy.name);
            }
            break;
        case ACTION_BRIBE:
            if (gPlayer.gold < 10) { DialogSet("No gold to offer!", "", "", ""); gPhase = BATTLE_PLAYER_TURN; return; }
            mpCost = 2;
            gPlayer.mp -= mpCost;
            gPlayer.gold -= 10;
            chance = 0.2f + (float)gEnemy.greed * 0.08f;
            if (RandUnit() < chance) {
                gNegotiateResult = 1;
                snprintf(msg, DIALOG_LEN, "%s accepts your offering!", gEnemy.name);
            } else {
                gNegotiateResult = 2;
                snprintf(msg, DIALOG_LEN, "%s takes the gold... and attacks!", gEnemy.name);
                int dmg = IMax(1, gEnemy.atk - gPlayer.partyCount);
                gPlayer.hp = IMax(0, gPlayer.hp - dmg);
            }
            break;
        default:
            return;
    }

    AddBattleLog(msg);
    if (gNegotiateResult == 1) {
        if (gPlayer.partyCount < MAX_SPIRITS) {
            InitSpiritSkills(&gEnemy);
            gPlayer.party[gPlayer.partyCount++] = gEnemy;
            char msg2[DIALOG_LEN];
            snprintf(msg2, DIALOG_LEN, "%s joined your party! (%d/6)", gEnemy.name, gPlayer.partyCount);
            DialogSet(msg, msg2, "Spirit bound!", "");
            AddBattleLog(msg2);
        } else {
            DialogSet(msg, "Party full! Spirit could not join.", "", "");
        }
        gPhase = BATTLE_RESULT;
    } else {
        DialogSet(msg, "", "", "");
        gPhase = BATTLE_ENEMY_TURN;
    }
    gNegotiateAnim = 0.0f;
}

// Enemy AI: burn/paralyze checks, then a per-skill-type heuristic decides
// whether to use skill2 or fall back to a scaled basic attack.
static void DoEnemyTurn(void) {
    gBattleTurnCount++;

    if (gEnemy.status == STATUS_BURN) {
        ApplyBurnDamage(&gEnemy);
        if (gEnemy.hp <= 0) {
            int earned = 5 + rand() % 10;
            gPlayer.gold += earned;
            char km[DIALOG_LEN];
            snprintf(km, DIALOG_LEN, "%s burned out. +%d gold.", gEnemy.name, earned);
            DialogSet(km, "", "", "");
            AddBattleLog(km);
            TryEnemyDrop();
            gPhase = BATTLE_RESULT;
            gNegotiateResult = -1;
            GrantBattleXp();
            return;
        }
    }

    if (gEnemy.status == STATUS_PARALYZE && RandUnit() < 0.35f) {
        char pm[DIALOG_LEN];
        snprintf(pm, DIALOG_LEN, "%s is paralyzed!", gEnemy.name);
        DialogSet(pm, "", "", "");
        AddBattleLog(pm);
        gPhase = BATTLE_PLAYER_TURN;
        gBattleAnim = 0.0f;
        return;
    }

    float hpPct = (float)gEnemy.hp / (float)gEnemy.maxHp;
    bool hasSkill = gEnemy.skill2.type != SKILL_NONE && gEnemy.currentMp >= gEnemy.skill2.mpCost;
    SpiritSkill* sk = &gEnemy.skill2;

    bool useSkill = false;
    if (hasSkill) {
        switch (sk->type) {
            case SKILL_BUFF:
                useSkill = gBattleTurnCount <= 2 || RandUnit() < 0.4f;
                break;
            case SKILL_HEAL:
            case SKILL_DRAIN:
                useSkill = hpPct < 0.45f || RandUnit() < 0.3f;
                break;
            case SKILL_DEBUFF:
                useSkill = gBattleTurnCount <= 3 || RandUnit() < 0.35f;
                break;
            case SKILL_ELEMENTAL_BLAST:
            case SKILL_BASIC_ATTACK:
                useSkill = hpPct < 0.3f || RandUnit() < 0.65f;
                break;
            case SKILL_NONE:
            default:
                useSkill = false;
                break;
        }
    }

    int dmg;
    char msg[DIALOG_LEN];

    if (useSkill) {
        gEnemy.currentMp -= sk->mpCost;
        switch (sk->type) {
            case SKILL_ELEMENTAL_BLAST:
            case SKILL_BASIC_ATTACK: {
                float mult = StageMultiplier(gEnemy.atkStage);
                dmg = IMax(1, (int)((float)sk->power * mult) + (rand() % 3) - 1);
                gPlayer.hp = IMax(0, gPlayer.hp - dmg);
                snprintf(msg, DIALOG_LEN, "%s: %s! -%d HP", gEnemy.name, sk->name, dmg);
                gBattleAnimHitPlayer = true;
                break;
            }
            case SKILL_BUFF: {
                int* stage = (sk->buffTarget == 0) ? &gEnemy.atkStage : &gEnemy.defStage;
                *stage = IMin(3, *stage + sk->power);
                snprintf(msg, DIALOG_LEN, "%s: %s! %s rose!", gEnemy.name, sk->name, sk->buffTarget == 0 ? "ATK" : "DEF");
                break;
            }
            case SKILL_DEBUFF: {
                // NOTE: matches main.odin exactly -- this lowers the enemy's
                // own stage even though the message implies the player fell.
                int* stage = (sk->buffTarget == 0) ? &gEnemy.atkStage : &gEnemy.defStage;
                *stage = IMax(-3, *stage - sk->power);
                snprintf(msg, DIALOG_LEN, "%s: %s! Your %s fell!", gEnemy.name, sk->name, sk->buffTarget == 0 ? "ATK" : "DEF");
                break;
            }
            case SKILL_DRAIN: {
                float mult = StageMultiplier(gEnemy.atkStage);
                dmg = IMax(1, (int)((float)sk->power * mult));
                gPlayer.hp = IMax(0, gPlayer.hp - dmg);
                gEnemy.hp = IMin(gEnemy.maxHp, gEnemy.hp + dmg / 2);
                snprintf(msg, DIALOG_LEN, "%s drained %d HP!", gEnemy.name, dmg);
                gBattleAnimHitPlayer = true;
                break;
            }
            case SKILL_HEAL: {
                int heal = sk->power;
                gEnemy.hp = IMin(gEnemy.maxHp, gEnemy.hp + heal);
                snprintf(msg, DIALOG_LEN, "%s: %s! +%d HP", gEnemy.name, sk->name, heal);
                break;
            }
            case SKILL_NONE:
            default:
                msg[0] = '\0';
                break;
        }

        if (sk->statusChance > 0.0f && gPlayer.hp > 0) {
            if (RandUnit() < sk->statusChance && gPlayer.partyCount > 0) {
                gPlayer.party[0].status = sk->applyStatus;
                char s2[DIALOG_LEN];
                const char* sname = (sk->applyStatus == STATUS_BURN) ? "burned" : "paralyzed";
                snprintf(s2, DIALOG_LEN, "%s was %s!", gPlayer.party[0].name, sname);
                AddBattleLog(s2);
            }
        }
    } else {
        float mult = StageMultiplier(gEnemy.atkStage);
        dmg = IMax(1, (int)((float)(gEnemy.atk - gPlayer.partyCount / 2) * mult) + (rand() % 3) - 1);
        gPlayer.hp = IMax(0, gPlayer.hp - dmg);
        snprintf(msg, DIALOG_LEN, "%s attacks! -%d HP", gEnemy.name, dmg);
        gBattleAnimHitPlayer = true;
    }

    DialogSet(msg, "", "", "");
    AddBattleLog(msg);
    gPhase = BATTLE_PLAYER_TURN;
    gBattleAnim = 0.0f;
}

static void UsePlayerTech(int techIdx) {
    char msg[DIALOG_LEN];
    bool ko = false;
    switch (techIdx) {
        case 0: { // Focus Strike
            if (gPlayer.mp < 5) { DialogSet("Not enough MP! (need 5)", "", "", ""); gPhase = BATTLE_PLAYER_TURN; return; }
            gPlayer.mp -= 5;
            int dmg = (10 + gPlayer.partyCount * 4 + (rand() % 6)) * 2;
            gEnemy.hp = IMax(0, gEnemy.hp - dmg);
            snprintf(msg, DIALOG_LEN, "FOCUS STRIKE! -%d HP!", dmg);
            gBattleAnimHitEnemy = true;
            gBattleAnim = 0.0f;
            ko = gEnemy.hp <= 0;
            break;
        }
        case 1: { // Inspire
            if (gPlayer.mp < 4) { DialogSet("Not enough MP! (need 4)", "", "", ""); gPhase = BATTLE_PLAYER_TURN; return; }
            if (gPlayer.partyCount == 0) { DialogSet("No spirits to inspire!", "", "", ""); gPhase = BATTLE_PLAYER_TURN; return; }
            gPlayer.mp -= 4;
            int best = gPlayer.currentSpirit;
            gPlayer.party[best].atkStage = IMin(3, gPlayer.party[best].atkStage + 1);
            snprintf(msg, DIALOG_LEN, "INSPIRE! %s ATK rose!", gPlayer.party[best].name);
            break;
        }
        case 2: { // Spirit Bomb
            if (gPlayer.mp < 12) { DialogSet("Not enough MP! (need 12)", "", "", ""); gPhase = BATTLE_PLAYER_TURN; return; }
            gPlayer.mp -= 12;
            int totalAtk = 0;
            for (int i = 0; i < gPlayer.partyCount; i++) totalAtk += gPlayer.party[i].atk;
            int dmg = totalAtk * 2 + (rand() % IMax(1, totalAtk));
            if (dmg < 5) dmg = 5;
            gEnemy.hp = IMax(0, gEnemy.hp - dmg);
            snprintf(msg, DIALOG_LEN, "SPIRIT BOMB! -%d HP!", dmg);
            gBattleAnimHitEnemy = true;
            gBattleAnim = 0.0f;
            ko = gEnemy.hp <= 0;
            break;
        }
        default:
            return;
    }

    DialogSet(msg, "", "", "");
    AddBattleLog(msg);
    if (ko) {
        int earned = 5 + rand() % 10;
        gPlayer.gold += earned;
        char m2[DIALOG_LEN];
        snprintf(m2, DIALOG_LEN, "%s dissipated. +%d gold.", gEnemy.name, earned);
        DialogSet(msg, m2, "Check log for XP!", "");
        AddBattleLog(m2);
        TryEnemyDrop();
        gPhase = BATTLE_RESULT;
        gNegotiateResult = -1;
        GrantBattleXp();
    } else {
        gPhase = BATTLE_ENEMY_TURN;
    }
}

// =================================================================
//  Update: battle
// =================================================================
static void UpdateBattle(float dt) {
    gBattleAnim += dt;

    if (gPlayer.hp <= 0) { gScene = SCENE_GAMEOVER; return; }

    if (gDialog.active) {
        int total = TotalDialogChars();
        if (IsKeyPressed(KEY_Z) && !gDialog.finished) {
            gDialog.displayedChars = total;
            gDialog.finished = true;
        }
        gDialog.typeTimer += dt;
        if (gDialog.typeTimer > 0.012f) {
            gDialog.typeTimer = 0;
            if (gDialog.displayedChars < total) gDialog.displayedChars++;
            else gDialog.finished = true;
        }
        if (gDialog.finished && IsKeyPressed(KEY_Z)) {
            gDialog.active = false;
            if (gPhase == BATTLE_RESULT) {
                if (!gBossTriggered && gNegotiateResult == 1) {
                    gScene = SCENE_OVERWORLD;
                } else if (gNegotiateResult == 2) {
                    gPhase = BATTLE_PLAYER_TURN;
                } else if (gNegotiateResult == -1) {
                    if (gBossTriggered) gBossDefeated[gPlayer.currentArea] = true;
                    gScene = SCENE_OVERWORLD;
                } else {
                    gScene = SCENE_OVERWORLD;
                }
            } else if (gPhase == BATTLE_SPIRIT_ACTION) {
                gPhase = BATTLE_ENEMY_TURN;
            }
        }
        return;
    }

    if (gPhase == BATTLE_PLAYER_TURN) {
        int numActions = 7;
        for (int k = 0; k < 3; k++) if (gPlayer.playerTechs[k]) numActions++;

        if (IsKeyPressed(KEY_UP))   gBattleCursor = (gBattleCursor - 1 + numActions) % numActions;
        if (IsKeyPressed(KEY_DOWN)) gBattleCursor = (gBattleCursor + 1) % numActions;

        if (IsKeyPressed(KEY_Z)) {
            switch (gBattleCursor) {
                case 0: { // Strike
                    int dmg = 5 + gPlayer.partyCount * 2 + (rand() % 4);
                    gEnemy.hp = IMax(0, gEnemy.hp - dmg);
                    char msg[DIALOG_LEN];
                    snprintf(msg, DIALOG_LEN, "You strike! -%d HP to %s", dmg, gEnemy.name);
                    DialogSet(msg, "", "", "");
                    AddBattleLog(msg);
                    gBattleAnimHitEnemy = true;
                    gBattleAnim = 0.0f;
                    if (gEnemy.hp <= 0) {
                        int earned = 5 + rand() % 10;
                        gPlayer.gold += earned;
                        char m2[DIALOG_LEN];
                        snprintf(m2, DIALOG_LEN, "%s dissipated. +%d gold.", gEnemy.name, earned);
                        DialogSet(msg, m2, "Check log for XP!", "");
                        AddBattleLog(m2);
                        TryEnemyDrop();
                        gPhase = BATTLE_RESULT;
                        gNegotiateResult = -1;
                        GrantBattleXp();
                    } else {
                        gPhase = BATTLE_ENEMY_TURN;
                    }
                    break;
                }
                case 1: // Spirit Attack
                    if (gPlayer.partyCount == 0) {
                        DialogSet("No spirits bound yet!", "Capture a spirit first!", "", "");
                        break;
                    }
                    gPhase = BATTLE_SPIRIT_SELECT;
                    break;
                case 2: // Item
                    gPhase = BATTLE_ITEM_SELECT;
                    gBattleItemCursor = 0;
                    break;
                case 3: DoNegotiate(ACTION_BIND);  break;
                case 4: DoNegotiate(ACTION_PLEAD); break;
                case 5: DoNegotiate(ACTION_BRIBE); break;
                case 6: // Flee
                    DialogSet("You escaped!", "", "", "");
                    AddBattleLog("Player fled.");
                    gPhase = BATTLE_RESULT;
                    gNegotiateResult = -1;
                    break;
                default: { // Invoke (7, 8, 9 map to playerTechs 0, 1, 2)
                    int techsSeen = 0;
                    for (int k = 0; k < 3; k++) {
                        if (gPlayer.playerTechs[k]) {
                            if (7 + techsSeen == gBattleCursor) {
                                UsePlayerTech(k);
                                break;
                            }
                            techsSeen++;
                        }
                    }
                    break;
                }
            }
        }
    } else if (gPhase == BATTLE_ITEM_SELECT) {
        int numItems = ITEM_TYPE_COUNT;
        if (IsKeyPressed(KEY_UP))   gBattleItemCursor = (gBattleItemCursor - 1 + numItems) % numItems;
        if (IsKeyPressed(KEY_DOWN)) gBattleItemCursor = (gBattleItemCursor + 1) % numItems;
        if (IsKeyPressed(KEY_Z))    UseBattleItem((ItemType)gBattleItemCursor);
        if (IsKeyPressed(KEY_X))    gPhase = BATTLE_PLAYER_TURN;
    } else if (gPhase == BATTLE_SPIRIT_SELECT) {
        if (IsKeyPressed(KEY_UP))
            gSpiritCursor = (gSpiritCursor - 1 + gPlayer.partyCount) % gPlayer.partyCount;
        if (IsKeyPressed(KEY_DOWN))
            gSpiritCursor = (gSpiritCursor + 1) % gPlayer.partyCount;
        if (IsKeyPressed(KEY_Z)) { gPhase = BATTLE_SPIRIT_ACTION; gSpiritActionCursor = 0; }
        if (IsKeyPressed(KEY_X)) gPhase = BATTLE_PLAYER_TURN;
    } else if (gPhase == BATTLE_SPIRIT_ACTION) {
        Spirit* cur = &gPlayer.party[gSpiritCursor];
        int numAct = (cur->skill2.type != SKILL_NONE) ? 2 : 1;

        if (IsKeyPressed(KEY_UP))   gSpiritActionCursor = (gSpiritActionCursor - 1 + numAct) % numAct;
        if (IsKeyPressed(KEY_DOWN)) gSpiritActionCursor = (gSpiritActionCursor + 1) % numAct;

        if (IsKeyPressed(KEY_Z)) {
            if (cur->status == STATUS_BURN) ApplyBurnDamage(cur);
            bool paralyzed = (cur->status == STATUS_PARALYZE && RandUnit() < 0.35f);
            if (paralyzed) {
                char pm[DIALOG_LEN];
                snprintf(pm, DIALOG_LEN, "%s is paralyzed and can't move!", cur->name);
                DialogSet(pm, "", "", "");
                AddBattleLog(pm);
                gPhase = BATTLE_ENEMY_TURN;
            } else if (gSpiritActionCursor == 0) {
                int damage = PerformSpiritAttack(cur, &gEnemy, cur->atk);
                GainTechXp(&cur->skill1);
                char msg[DIALOG_LEN];
                snprintf(msg, DIALOG_LEN, "%s attacks! %d dmg!", cur->name, damage);
                DialogSet(msg, "", "", "");
                AddBattleLog(msg);
                gBattleAnimHitEnemy = true;
                gBattleAnim = 0.0f;
                if (gEnemy.hp <= 0) {
                    int earned = 5 + rand() % 10;
                    gPlayer.gold += earned;
                    char m2[DIALOG_LEN];
                    snprintf(m2, DIALOG_LEN, "%s dissipated. +%d gold.", gEnemy.name, earned);
                    DialogSet(msg, m2, "Check log for XP!", "");
                    AddBattleLog(m2);
                    TryEnemyDrop();
                    gPhase = BATTLE_RESULT;
                    gNegotiateResult = -1;
                    GrantBattleXp();
                } else {
                    gPhase = BATTLE_ENEMY_TURN;
                }
            } else {
                bool ko = PerformSpiritSkill(cur, &gEnemy, &cur->skill2);
                gBattleAnim = 0.0f;
                if (ko) {
                    int earned = 5 + rand() % 10;
                    gPlayer.gold += earned;
                    char m2[DIALOG_LEN];
                    snprintf(m2, DIALOG_LEN, "%s dissipated. +%d gold.", gEnemy.name, earned);
                    AddBattleLog(m2);
                    TryEnemyDrop();
                    gPhase = BATTLE_RESULT;
                    gNegotiateResult = -1;
                    GrantBattleXp();
                } else {
                    gPhase = BATTLE_ENEMY_TURN;
                }
            }
        }
        if (IsKeyPressed(KEY_X)) gPhase = BATTLE_SPIRIT_SELECT;
    } else if (gPhase == BATTLE_ENEMY_TURN) {
        DoEnemyTurn();
    }
}

// =================================================================
//  Update: overworld
// =================================================================
static void UpdateOverworld(float dt) {
    gEncounterCooldown -= dt;
    gPlayer.animTimer += dt;
    if (gPlayer.animTimer > 0.18f) {
        gPlayer.animTimer = 0;
        gPlayer.animFrame ^= 1;
    }

    if (gDialog.active) {
        int total = TotalDialogChars();
        if (IsKeyPressed(KEY_Z) && !gDialog.finished) {
            gDialog.displayedChars = total;
            gDialog.finished = true;
        }
        gDialog.typeTimer += dt;
        if (gDialog.typeTimer > 0.012f) {
            gDialog.typeTimer = 0;
            if (gDialog.displayedChars < total) gDialog.displayedChars++;
            else gDialog.finished = true;
        }
        if (gDialog.finished && IsKeyPressed(KEY_Z))
            gDialog.active = false;
        return;
    }

    if (IsKeyPressed(KEY_X)) { gScene = SCENE_SPIRIT_LIST; return; }

    int dx = 0, dy = 0;
    if (IsKeyPressed(KEY_LEFT))  { dx = -1; gPlayer.facing = 2; }
    if (IsKeyPressed(KEY_RIGHT)) { dx =  1; gPlayer.facing = 3; }
    if (IsKeyPressed(KEY_UP))    { dy = -1; gPlayer.facing = 1; }
    if (IsKeyPressed(KEY_DOWN))  { dy =  1; gPlayer.facing = 0; }

    if (dx != 0 || dy != 0) {
        int nx = gPlayer.x + dx;
        int ny = gPlayer.y + dy;
        if (IsWalkable(gPlayer.currentArea, nx, ny)) {
            gPlayer.x = nx;
            gPlayer.y = ny;
            gStepCounter++;

            if (gStepCounter % 5 == 0 && gPlayer.mp < gPlayer.maxMp)
                gPlayer.mp++;

            int tile = gMaps[gPlayer.currentArea][ny][nx];

            if (ny >= MAP_H - 2 && nx >= 11 && nx <= 14) {
                if (gPlayer.currentArea == AREA_VILLAGE && !gBossDefeated[AREA_VILLAGE]) {
                    DialogSet("The forest path is sealed.", "Defeat the Elder Specter first.", "", "");
                    gPlayer.y = ny - 1;
                } else if (gPlayer.currentArea == AREA_VILLAGE) {
                    gPlayer.currentArea = AREA_FOREST;
                    gPlayer.x = 12; gPlayer.y = 1;
                    DialogSet("You enter Thornwood Forest.", "Spirits here are wilder.", "", "");
                } else if (gPlayer.currentArea == AREA_FOREST && !gBossDefeated[AREA_FOREST]) {
                    DialogSet("The ruin gate is sealed.", "Defeat the Great Thornlord first.", "", "");
                    gPlayer.y = ny - 1;
                } else if (gPlayer.currentArea == AREA_FOREST) {
                    gPlayer.currentArea = AREA_RUINS;
                    gPlayer.x = 7; gPlayer.y = 1;
                    DialogSet("You enter the Ruins of Kethara.", "Ancient spirits dwell here.", "", "");
                }
            }
            if (ny <= 0 && nx >= 6 && nx <= 8) {
                if (gPlayer.currentArea == AREA_FOREST) {
                    gPlayer.currentArea = AREA_VILLAGE;
                    gPlayer.x = 12; gPlayer.y = MAP_H - 3;
                    DialogSet("You return to Ashenveil Village.", "", "", "");
                } else if (gPlayer.currentArea == AREA_RUINS) {
                    gPlayer.currentArea = AREA_FOREST;
                    gPlayer.x = 7; gPlayer.y = MAP_H - 3;
                    DialogSet("You return to Thornwood Forest.", "", "", "");
                }
            }

            if (tile == 4) {
                if (!gBossDefeated[gPlayer.currentArea]) {
                    gBoss = MakeBoss(gPlayer.currentArea);
                    DialogSet("A powerful spirit stirs!", gBoss.name, "approaches...", "");
                    StartBattle(gBoss, true);
                    return;
                } else {
                    bool needHeal = (gPlayer.hp < gPlayer.maxHp || gPlayer.mp < gPlayer.maxMp);
                    for (int i = 0; i < gPlayer.partyCount; i++) {
                        if (!needHeal && gPlayer.party[i].status != STATUS_NONE) needHeal = true;
                    }
                    if (needHeal) {
                        gPlayer.hp = gPlayer.maxHp;
                        gPlayer.mp = gPlayer.maxMp;
                        for (int i = 0; i < gPlayer.partyCount; i++) {
                            gPlayer.party[i].status = STATUS_NONE;
                            gPlayer.party[i].currentMp = gPlayer.party[i].maxMp;
                        }
                        DialogSet("Sacred shrine!", "HP, MP and status fully restored.", "", "");
                    }
                }
            }

            if (tile == 0 || tile == 2) {
                TryFindOverworldItem();
            }

            if (tile == 0 && gEncounterCooldown <= 0.0f) {
                int rate;
                if (gPlayer.currentArea == AREA_VILLAGE) rate = 10;
                else if (gPlayer.currentArea == AREA_FOREST) rate = 7;
                else rate = 5;
                if (rand() % rate == 0) {
                    Spirit w = MakeWildSpirit(gPlayer.currentArea);
                    gEncounterCooldown = 3.0f;
                    StartBattle(w, false);
                    return;
                }
            }

            if (gBossDefeated[0] && gBossDefeated[1] && gBossDefeated[2] && gPlayer.currentArea == AREA_RUINS) {
                gScene = SCENE_WIN;
            }
        }
    }

    float targetX = (float)(gPlayer.x * TILE_SIZE) - SCREEN_W / 2 + TILE_SIZE / 2;
    float targetY = (float)(gPlayer.y * TILE_SIZE) - SCREEN_H / 2 + TILE_SIZE / 2;
    gCamX += (targetX - gCamX) * dt * 8.0f;
    gCamY += (targetY - gCamY) * dt * 8.0f;
    float maxCX = (float)(MAP_W * TILE_SIZE - SCREEN_W);
    float maxCY = (float)(MAP_H * TILE_SIZE - SCREEN_H);
    gCamX = FMax(0, FMin(maxCX, gCamX));
    gCamY = FMax(0, FMin(maxCY, gCamY));
}

// =================================================================
//  Draw: overworld
// =================================================================
static void DrawOverworld(void) {
    Area a = gPlayer.currentArea;
    for (int ty = 0; ty < MAP_H; ty++) {
        for (int tx = 0; tx < MAP_W; tx++) {
            int t = gMaps[a][ty][tx];
            int sx = (int)((float)(tx * TILE_SIZE) - gCamX);
            int sy = (int)((float)(ty * TILE_SIZE) - gCamY);
            if (sx > SCREEN_W || sy > SCREEN_H || sx + TILE_SIZE < 0 || sy + TILE_SIZE < 0)
                continue;

            Color col;
            switch (t) {
                case 0: col = (a == AREA_RUINS) ? COL_RUIN : COL_GRASS; break;
                case 1: col = (a == AREA_RUINS) ? (Color){40, 30, 55, 255} : COL_TREE; break;
                case 2: col = COL_PATH; break;
                case 3: col = COL_WATER_TILE; break;
                case 4: col = COL_SPECIAL; break;
                default: col = COL_BG; break;
            }
            DrawRectangle(sx, sy, TILE_SIZE, TILE_SIZE, col);
            DrawRectangleLinesEx((Rectangle){(float)sx, (float)sy, TILE_SIZE, TILE_SIZE}, 1, (Color){0, 0, 0, 40});

            if (t == 4) {
                float glow = fabsf(sinf((float)GetTime() * 2.0f));
                DrawRectangle(sx, sy, TILE_SIZE, TILE_SIZE, (Color){COL_SPECIAL.r, COL_SPECIAL.g, COL_SPECIAL.b, (unsigned char)(glow * 80)});
                if (gBossDefeated[a]) DrawText("+", sx + TILE_SIZE / 2 - 4, sy + TILE_SIZE / 2 - 6, 12, COL_HOLY);
            }
            if (t == 1 && a == AREA_RUINS) {
                DrawLineEx((Vector2){(float)(sx + 4), (float)(sy + 4)}, (Vector2){(float)(sx + TILE_SIZE - 4), (float)(sy + TILE_SIZE - 4)}, 1, (Color){80, 60, 110, 80});
            }
        }
    }

    int px = (int)((float)(gPlayer.x * TILE_SIZE) - gCamX) + TILE_SIZE / 2;
    int py = (int)((float)(gPlayer.y * TILE_SIZE) - gCamY) + TILE_SIZE - 6;
    DrawPlayerSprite(px, py, gPlayer.animFrame);

    DrawPanel(4, 4, 220, 54);
    static const char* areaNames[AREA_COUNT] = {"Ashenveil Village", "Thornwood Forest", "Ruins of Kethara"};
    DrawText(areaNames[gPlayer.currentArea], 12, 8, 10, COL_TEXT_DIM);
    DrawText("HP", 12, 22, 10, COL_TEXT);
    float hpPct = (float)gPlayer.hp / (float)gPlayer.maxHp;
    Color hpCol = (hpPct < 0.3f) ? COL_HP_LOW : COL_HP_BAR;
    DrawBar(32, 22, 130, 10, hpPct, hpCol);
    DrawText(TextFormat("%d/%d", gPlayer.hp, gPlayer.maxHp), 168, 22, 9, COL_TEXT_DIM);
    DrawText("MP", 12, 36, 10, COL_ACCENT);
    DrawBar(32, 36, 130, 10, (float)gPlayer.mp / (float)gPlayer.maxMp, COL_MP_BAR);
    DrawText(TextFormat("%d/%d", gPlayer.mp, gPlayer.maxMp), 168, 36, 9, COL_TEXT_DIM);

    int panelHeight = 14 + gPlayer.partyCount * 18;
    DrawPanel(SCREEN_W - 130, 4, 126, panelHeight);
    DrawText(TextFormat("SPIRITS %d/6", gPlayer.partyCount), SCREEN_W - 124, 8, 9, COL_TEXT_DIM);
    for (int i = 0; i < gPlayer.partyCount; i++) {
        Spirit* s = &gPlayer.party[i];
        Color ec = ElemColor(s->elem);
        DrawRectangle(SCREEN_W - 124, 20 + i * 18, 6, 12, ec);
        DrawText(s->name, SCREEN_W - 115, 20 + i * 18, 9, COL_TEXT);
        if (s->status != STATUS_NONE)
            DrawText(StatusName(s->status), SCREEN_W - 50, 20 + i * 18, 7, StatusColor(s->status));
    }

    DrawPanel(4, SCREEN_H - 26, 100, 22);
    DrawText(TextFormat("G: %d", gPlayer.gold), 10, SCREEN_H - 22, 11, COL_HOLY);
    DrawText("[Arrows] Move  [Z] Interact  [X] Spirits", 4, SCREEN_H - 14, 9, COL_TEXT_DIM);

    {
        int totalItems = 0;
        for (int i = 0; i < ITEM_TYPE_COUNT; i++) totalItems += gPlayer.itemQty[i];
        if (totalItems > 0) {
            DrawPanel(110, SCREEN_H - 26, 130, 22);
            DrawText(TextFormat("Items: %d", totalItems), 116, SCREEN_H - 22, 10, COL_WIND);
        }
        if (gPlayer.playerTechs[0] || gPlayer.playerTechs[1] || gPlayer.playerTechs[2]) {
            DrawPanel(246, SCREEN_H - 26, 120, 22);
            int techCount = 0;
            for (int i = 0; i < 3; i++) if (gPlayer.playerTechs[i]) techCount++;
            DrawText(TextFormat("Techs: %d", techCount), 252, SCREEN_H - 22, 10, COL_HOLY);
        }
    }

    for (int i = 0; i < AREA_COUNT; i++) {
        if (gBossDefeated[i]) {
            static const char* bnames[AREA_COUNT] = {"Specter", "Thornlord", "Revenant"};
            DrawText(TextFormat("[%s SEALED]", bnames[i]), SCREEN_W - 130, SCREEN_H - 18 - i * 13, 8, COL_ACCENT);
        }
    }

    if (gDialog.active) {
        int bx = 60, by = SCREEN_H - 130, bw = SCREEN_W - 120, bh = 110;
        DrawPanel(bx, by, bw, bh);
        DrawRectangleLinesEx((Rectangle){(float)(bx + 3), (float)(by + 3), (float)(bw - 6), (float)(bh - 6)}, 1, COL_BORDER2);
        int chars = gDialog.displayedChars;
        int y = by + 12;
        for (int i = 0; i < gDialog.lineCount; i++) {
            const char* line = gDialog.lines[i];
            int ln = (int)strlen(line);
            if (chars <= 0) break;
            int show = IMin(chars, ln);
            chars -= ln;
            char tmp[DIALOG_LEN + 1];
            memcpy(tmp, line, show);
            tmp[show] = 0;
            DrawText(tmp, bx + 12, y, 13, COL_TEXT);
            y += 22;
        }
        if (gDialog.finished) {
            float blink = fabsf(sinf((float)GetTime() * 4));
            DrawText("[Z]", bx + bw - 32, by + bh - 18, 10, (Color){COL_ACCENT.r, COL_ACCENT.g, COL_ACCENT.b, (unsigned char)(blink * 200 + 55)});
        }
    }
}

// =================================================================
//  Draw: battle
// =================================================================
static void DrawBattle(void) {
    for (int y = 0; y < SCREEN_H; y++) {
        float t = (float)y / (float)SCREEN_H;
        DrawRectangle(0, y, SCREEN_W, 1, (Color){(unsigned char)(12 + t * 8), (unsigned char)(5 + t * 5), (unsigned char)(20 + t * 20), 255});
    }

    float pulse = (float)GetTime();
    for (int i = 0; i < 8; i++) {
        float a = (float)i * 45.0f * DEG2RAD + pulse * 0.1f;
        int rx = SCREEN_W / 2 + (int)(cosf(a) * 260);
        int ry = SCREEN_H / 2 + (int)(sinf(a) * 180);
        DrawCircleLines(rx, ry, 30 + sinf(pulse + (float)i) * 8, (Color){60, 30, 100, 60});
    }
    DrawCircleLines(SCREEN_W / 2, SCREEN_H / 2, 220, (Color){60, 30, 100, 40});
    DrawCircleLines(SCREEN_W / 2, SCREEN_H / 2, 180, (Color){80, 40, 120, 30});

    {
        float hitShake = 0;
        if (gBattleAnimHitEnemy && gBattleAnim < 0.3f) hitShake = sinf(gBattleAnim * 40) * 5;
        int ex = SCREEN_W - 220 + (int)hitShake;
        DrawSpiritGlyph(ex, 160, 80, &gEnemy, pulse);

        DrawPanel(SCREEN_W - 290, 20, 260, 80);
        DrawText(gEnemy.name, SCREEN_W - 284, 24, 14, ElemColor(gEnemy.elem));
        DrawText(TextFormat("Lv.%d  [%s]", gEnemy.level, ElemName(gEnemy.elem)), SCREEN_W - 284, 40, 10, COL_TEXT_DIM);
        DrawText("HP", SCREEN_W - 284, 56, 10, COL_TEXT);
        float hpPct = (float)gEnemy.hp / (float)gEnemy.maxHp;
        Color hpCol = (hpPct < 0.3f) ? COL_HP_LOW : COL_HP_BAR;
        DrawBar(SCREEN_W - 264, 56, 200, 10, hpPct, hpCol);
        DrawText(TextFormat("%d/%d", gEnemy.hp, gEnemy.maxHp), SCREEN_W - 58, 56, 9, COL_TEXT_DIM);
        DrawText(TextFormat("MP:%d/%d  ATK%+d  DEF%+d", gEnemy.currentMp, gEnemy.maxMp, gEnemy.atkStage, gEnemy.defStage), SCREEN_W - 284, 70, 8, COL_TEXT_DIM);
        if (gEnemy.status != STATUS_NONE)
            DrawText(StatusName(gEnemy.status), SCREEN_W - 60, 24, 10, StatusColor(gEnemy.status));
    }

    {
        int lx = SCREEN_W - 290, ly = 108, lw = 260, lh = BATTLE_LOG_SIZE * 14 + 14;
        DrawPanel(lx, ly, lw, lh);
        DrawText("LOG", lx + 8, ly + 4, 8, COL_TEXT_DIM);
        for (int i = 0; i < gBattleLogCount; i++) {
            int idx = (gBattleLogHead - gBattleLogCount + i + BATTLE_LOG_SIZE) % BATTLE_LOG_SIZE;
            Color c = (i == gBattleLogCount - 1) ? COL_TEXT : COL_TEXT_DIM;
            char tmp[38];
            memcpy(tmp, gBattleLog[idx], 37);
            tmp[37] = 0;
            DrawText(tmp, lx + 8, ly + 14 + i * 14, 8, c);
        }
    }

    {
        float hitShake = 0;
        if (gBattleAnimHitPlayer && gBattleAnim < 0.3f) hitShake = sinf(gBattleAnim * 40) * 5;
        int px = 160 + (int)hitShake;
        int py = 300;
        DrawCircle(px, py - 30, 20, COL_PLAYER);
        DrawRectangle(px - 15, py - 20, 30, 40, COL_PLAYER);
        DrawLineEx((Vector2){(float)(px - 22), (float)(py - 50)}, (Vector2){(float)(px - 22), (float)(py + 10)}, 3, (Color){180, 160, 80, 255});
        DrawCircle(px - 22, py - 55, 10, COL_ACCENT);
        DrawRectangle(px - 15, py + 20, 12, 20, COL_PLAYER);
        DrawRectangle(px + 3, py + 20, 12, 20, COL_PLAYER);
    }

    DrawPanel(10, 20, 220, 80);
    DrawText("SHAMAN", 18, 24, 12, COL_TEXT);
    DrawText("HP", 18, 40, 10, COL_TEXT);
    {
        float hpPct = (float)gPlayer.hp / (float)gPlayer.maxHp;
        Color hpCol = (hpPct < 0.3f) ? COL_HP_LOW : COL_HP_BAR;
        DrawBar(38, 40, 150, 10, hpPct, hpCol);
    }
    DrawText(TextFormat("%d/%d", gPlayer.hp, gPlayer.maxHp), 194, 40, 9, COL_TEXT_DIM);
    DrawText("MP", 18, 56, 10, COL_ACCENT);
    DrawBar(38, 56, 150, 10, (float)gPlayer.mp / (float)gPlayer.maxMp, COL_MP_BAR);
    DrawText(TextFormat("%d/%d", gPlayer.mp, gPlayer.maxMp), 194, 56, 9, COL_TEXT_DIM);
    DrawText(TextFormat("Spirits: %d/6  G:%d", gPlayer.partyCount, gPlayer.gold), 18, 70, 9, COL_TEXT_DIM);

    if (gPlayer.partyCount > 0 && (gPhase == BATTLE_SPIRIT_SELECT || gPhase == BATTLE_SPIRIT_ACTION)) {
        Spirit* cur = &gPlayer.party[gSpiritCursor];
        DrawPanel(10, 108, 220, 112);
        DrawText("ACTIVE SPIRIT", 18, 112, 10, COL_ACCENT);
        DrawText(cur->name, 18, 126, 12, ElemColor(cur->elem));
        DrawText("HP", 18, 142, 9, COL_TEXT);
        DrawBar(38, 142, 130, 8, (float)cur->hp / (float)cur->maxHp, COL_HP_BAR);
        DrawText(TextFormat("MP:%d/%d  ATK%+d DEF%+d", cur->currentMp, cur->maxMp, cur->atkStage, cur->defStage), 18, 154, 8, COL_TEXT_DIM);
        if (cur->status != STATUS_NONE)
            DrawText(StatusName(cur->status), 18, 166, 9, StatusColor(cur->status));
        DrawText(TextFormat("1:[LV%d]", cur->skill1.techLevel), 18, 180, 8, COL_TEXT_DIM);
        if (cur->skill1.techLevel >= 5) {
            DrawText("MAX", 70, 180, 8, COL_ACCENT);
        } else {
            DrawBar(70, 181, 110, 6, (float)cur->skill1.techXp / (float)((cur->skill1.techLevel + 1) * 25), COL_ACCENT);
        }
        if (cur->skill2.type != SKILL_NONE) {
            DrawText(TextFormat("2:[LV%d]", cur->skill2.techLevel), 18, 192, 8, COL_TEXT_DIM);
            if (cur->skill2.techLevel >= 5) {
                DrawText("MAX", 70, 192, 8, COL_ACCENT);
            } else {
                DrawBar(70, 193, 110, 6, (float)cur->skill2.techXp / (float)((cur->skill2.techLevel + 1) * 25), COL_ACCENT);
            }
        }
    }

    if (gPhase == BATTLE_PLAYER_TURN && !gDialog.active) {
        int numActions = 7;
        for (int k = 0; k < 3; k++) if (gPlayer.playerTechs[k]) numActions++;
        int panH = 14 + numActions * 24;
        int panY = SCREEN_H - 10 - panH;
        DrawPanel(30, panY, 340, panH);
        DrawText("ACTIONS", 40, panY + 4, 10, COL_BORDER2);
        static const char* baseActions[7] = {"Strike", "Spirit Atk", "Item", "Bind(8MP)", "Plead(4MP)", "Bribe(10G)", "Flee"};
        static const char* baseDescs[7]   = {"Staff attack", "Send a spirit", "Use inventory", "Spirit force", "Mercy appeal", "Gold offering", "Run away"};
        for (int i = 0; i < 7; i++) {
            Color ac = COL_TEXT;
            int yoff = panY + 18 + i * 24;
            if (i == gBattleCursor) {
                ac = COL_ACCENT;
                DrawRectangle(34, yoff - 2, 330, 22, (Color){60, 30, 100, 120});
                DrawRectangleLinesEx((Rectangle){34, (float)(yoff - 2), 330, 22}, 1, COL_ACCENT);
            }
            DrawText(baseActions[i], 42, yoff, 11, ac);
            DrawText(baseDescs[i], 170, yoff + 3, 8, COL_TEXT_DIM);
        }
        static const char* invokeNames[3] = {"Focus Strike(5MP)", "Inspire(4MP)", "Spirit Bomb(12MP)"};
        static const char* invokeDescs[3] = {"2x staff dmg", "Boost spirit ATK", "All-spirit blast"};
        int techsSeen = 0;
        for (int k = 0; k < 3; k++) {
            if (gPlayer.playerTechs[k]) {
                int idx = 7 + techsSeen;
                int yoff = panY + 18 + idx * 24;
                Color ac = COL_TEXT;
                if (idx == gBattleCursor) {
                    ac = COL_HOLY;
                    DrawRectangle(34, yoff - 2, 330, 22, (Color){80, 60, 20, 120});
                }
                DrawText(invokeNames[k], 42, yoff, 11, ac);
                DrawText(invokeDescs[k], 200, yoff + 3, 8, COL_TEXT_DIM);
                techsSeen++;
            }
        }
        DrawText("[Z] Confirm  [Up/Dn] Select", 34, SCREEN_H - 14, 8, COL_TEXT_DIM);
    } else if (gPhase == BATTLE_ITEM_SELECT && !gDialog.active) {
        DrawPanel(SCREEN_W / 2 - 170, SCREEN_H / 2 - 110, 340, 220);
        DrawText("USE ITEM", SCREEN_W / 2 - 50, SCREEN_H / 2 - 100, 14, COL_ACCENT);
        for (int i = 0; i < ITEM_TYPE_COUNT; i++) {
            ItemType t = (ItemType)i;
            int qty = gPlayer.itemQty[t];
            int yoff = SCREEN_H / 2 - 72 + i * 28;
            Color ac = qty > 0 ? COL_TEXT : COL_TEXT_DIM;
            if (i == gBattleItemCursor) {
                ac = qty > 0 ? COL_ACCENT : COL_TEXT_DIM;
                DrawRectangle(SCREEN_W / 2 - 160, yoff - 2, 320, 24, (Color){60, 30, 100, 80});
            }
            DrawText(TextFormat("%-16s x%d", ItemName(t), qty), SCREEN_W / 2 - 150, yoff, 11, ac);
            DrawText(ItemDesc(t), SCREEN_W / 2 - 10, yoff + 3, 8, COL_TEXT_DIM);
        }
        DrawText("[Z] Use  [X] Back", SCREEN_W / 2 - 80, SCREEN_H / 2 + 80, 10, COL_TEXT_DIM);
    } else if (gPhase == BATTLE_SPIRIT_SELECT && !gDialog.active) {
        DrawPanel(SCREEN_W / 2 - 150, SCREEN_H / 2 - 160, 300, 320);
        DrawText("CHOOSE SPIRIT", SCREEN_W / 2 - 70, SCREEN_H / 2 - 150, 14, COL_ACCENT);
        for (int i = 0; i < gPlayer.partyCount; i++) {
            Spirit* s = &gPlayer.party[i];
            Color c = COL_TEXT;
            if (i == gSpiritCursor) {
                c = COL_ACCENT;
                DrawRectangle(SCREEN_W / 2 - 140, SCREEN_H / 2 - 128 + i * 52, 280, 46, (Color){60, 30, 100, 80});
            }
            DrawText(s->name, SCREEN_W / 2 - 130, SCREEN_H / 2 - 120 + i * 52, 12, c);
            DrawText(TextFormat("HP:%d/%d  MP:%d  Lv.%d  [%s]", s->hp, s->maxHp, s->currentMp, s->level, ElemName(s->elem)),
                     SCREEN_W / 2 - 130, SCREEN_H / 2 - 104 + i * 52, 8, COL_TEXT_DIM);
            if (s->status != STATUS_NONE)
                DrawText(StatusName(s->status), SCREEN_W / 2 + 90, SCREEN_H / 2 - 120 + i * 52, 9, StatusColor(s->status));
        }
        DrawText("[Z] Select  [X] Back", SCREEN_W / 2 - 100, SCREEN_H / 2 + 130, 10, COL_TEXT_DIM);
    } else if (gPhase == BATTLE_SPIRIT_ACTION && !gDialog.active) {
        Spirit* cur = &gPlayer.party[gSpiritCursor];
        DrawPanel(SCREEN_W / 2 - 160, SCREEN_H / 2 - 110, 320, 220);
        DrawText(cur->name, SCREEN_W / 2 - 60, SCREEN_H / 2 - 100, 14, ElemColor(cur->elem));
        DrawText("Choose action:", SCREEN_W / 2 - 70, SCREEN_H / 2 - 70, 11, COL_TEXT);

        int yp = SCREEN_H / 2 - 40;
        if (gSpiritActionCursor == 0)
            DrawRectangle(SCREEN_W / 2 - 150, yp, 300, 38, (Color){60, 30, 100, 80});
        DrawText(cur->skill1.name, SCREEN_W / 2 - 140, yp + 4, 12, COL_TEXT);
        DrawText(cur->skill1.description, SCREEN_W / 2 - 140, yp + 20, 8, COL_TEXT_DIM);

        if (cur->skill2.type != SKILL_NONE) {
            yp += 44;
            if (gSpiritActionCursor == 1)
                DrawRectangle(SCREEN_W / 2 - 150, yp, 300, 38, (Color){60, 30, 100, 80});
            DrawText(cur->skill2.name, SCREEN_W / 2 - 140, yp + 4, 12, COL_TEXT);
            if (cur->skill2.statusChance > 0.0f) {
                DrawText(TextFormat("%s  MP:%d  %.0f%% %s", cur->skill2.description, cur->skill2.mpCost, cur->skill2.statusChance * 100, StatusName(cur->skill2.applyStatus)),
                         SCREEN_W / 2 - 140, yp + 20, 8, COL_TEXT_DIM);
            } else {
                DrawText(TextFormat("%s  MP:%d", cur->skill2.description, cur->skill2.mpCost), SCREEN_W / 2 - 140, yp + 20, 8, COL_TEXT_DIM);
            }
        }
        DrawText("[Z] Use  [X] Back", SCREEN_W / 2 - 80, SCREEN_H / 2 + 80, 10, COL_TEXT_DIM);
    }

    if (gNegotiateAnim > 0 && gNegotiateAnim < 1.5f) {
        float t = gNegotiateAnim / 1.5f;
        unsigned char alpha = (t < 0.5f) ? (unsigned char)(t * 2 * 255) : (unsigned char)((1 - t) * 2 * 255);
        Color col = (gNegotiateResult == 1) ? COL_HOLY : COL_HP_LOW;
        const char* text = (gNegotiateResult == 1) ? "SPIRIT BOUND!" : "FAILED!";
        DrawText(text, SCREEN_W / 2 - 60, SCREEN_H / 2 - 20, 24, (Color){col.r, col.g, col.b, alpha});
        gNegotiateAnim += GetFrameTime();
    }

    if (gDialog.active) {
        int bx = 30, by = SCREEN_H - 130, bw = SCREEN_W - 60, bh = 110;
        DrawPanel(bx, by, bw, bh);
        DrawRectangleLinesEx((Rectangle){(float)(bx + 3), (float)(by + 3), (float)(bw - 6), (float)(bh - 6)}, 1, COL_BORDER2);
        int chars = gDialog.displayedChars;
        int y = by + 12;
        for (int i = 0; i < gDialog.lineCount; i++) {
            const char* line = gDialog.lines[i];
            int ln = (int)strlen(line);
            if (chars <= 0) break;
            int show = IMin(chars, ln);
            chars -= ln;
            char tmp[DIALOG_LEN + 1];
            memcpy(tmp, line, show);
            tmp[show] = 0;
            DrawText(tmp, bx + 12, y, 13, COL_TEXT);
            y += 22;
        }
        if (gDialog.finished) {
            float blink = fabsf(sinf((float)GetTime() * 4));
            DrawText("[Z]", bx + bw - 40, by + bh - 18, 10, (Color){COL_ACCENT.r, COL_ACCENT.g, COL_ACCENT.b, (unsigned char)(blink * 200 + 55)});
        }
    }
}

// =================================================================
//  Draw: spirit list
// =================================================================
static void DrawSpiritList(void) {
    DrawRectangle(0, 0, SCREEN_W, SCREEN_H, COL_BG);
    DrawPanel(SCREEN_W / 2 - 200, 10, 400, 36);
    DrawText("SPIRIT CONTRACTS", SCREEN_W / 2 - 100, 18, 16, COL_ACCENT);

    if (gPlayer.partyCount == 0) {
        DrawText("No spirits bound yet.", SCREEN_W / 2 - 90, SCREEN_H / 2, 14, COL_TEXT_DIM);
    }

    for (int i = 0; i < gPlayer.partyCount; i++) {
        Spirit* s = &gPlayer.party[i];
        int px = 30 + (i % 2) * 460;
        int py = 60 + (i / 2) * 166;
        DrawPanel(px, py, 440, 156);
        DrawRectangle(px + 4, py + 4, 8, 130, ElemColor(s->elem));
        DrawSpiritGlyph(px + 45, py + 68, 36, s, (float)GetTime());

        DrawText(s->name, px + 80, py + 10, 15, ElemColor(s->elem));
        DrawText(TextFormat("Lv.%d  [%s]  XP:%d/%d", s->level, ElemName(s->elem), s->xp, s->level * 15), px + 80, py + 30, 10, COL_TEXT_DIM);

        DrawText("HP", px + 80, py + 48, 10, COL_TEXT);
        DrawBar(px + 100, py + 48, 160, 9, (float)s->hp / (float)s->maxHp, COL_HP_BAR);
        DrawText(TextFormat("%d/%d", s->hp, s->maxHp), px + 268, py + 48, 9, COL_TEXT_DIM);

        DrawText("MP", px + 80, py + 62, 10, COL_ACCENT);
        DrawBar(px + 100, py + 62, 160, 9, (float)s->mp / (float)s->maxMp, COL_MP_BAR);

        DrawText(TextFormat("ATK:%d(%+d) DEF:%d(%+d) SPD:%d", s->atk, s->atkStage, s->def, s->defStage, s->spd), px + 80, py + 78, 9, COL_TEXT);
        DrawText(TextFormat("Greed:%d Pride:%d Pity:%d", s->greed, s->pride, s->pity), px + 80, py + 92, 8, COL_TEXT_DIM);

        DrawText(TextFormat("1:[LV%d] %s", s->skill1.techLevel, s->skill1.name), px + 80, py + 106, 8, COL_TEXT_DIM);
        if (s->skill1.techLevel >= 5) {
            DrawText("MAX", px + 320, py + 106, 8, COL_ACCENT);
        } else {
            float xp1Pct = (float)s->skill1.techXp / (float)((s->skill1.techLevel + 1) * 25);
            DrawBar(px + 80, py + 118, 200, 5, xp1Pct, COL_ACCENT);
            DrawText(TextFormat("%d/%d XP", s->skill1.techXp, (s->skill1.techLevel + 1) * 25), px + 288, py + 116, 7, COL_TEXT_DIM);
        }
        if (s->skill2.type != SKILL_NONE) {
            const char* skill2Text;
            if (s->skill2.statusChance > 0.0f) {
                skill2Text = TextFormat("2:[LV%d] %s (MP:%d, %.0f%% %s)", s->skill2.techLevel, s->skill2.name, s->skill2.mpCost, s->skill2.statusChance * 100, StatusName(s->skill2.applyStatus));
            } else {
                skill2Text = TextFormat("2:[LV%d] %s (MP:%d)", s->skill2.techLevel, s->skill2.name, s->skill2.mpCost);
            }
            DrawText(skill2Text, px + 80, py + 130, 8, COL_TEXT_DIM);
            if (s->skill2.techLevel >= 5) {
                DrawText("MAX", px + 320, py + 130, 8, COL_ACCENT);
            } else {
                float xp2Pct = (float)s->skill2.techXp / (float)((s->skill2.techLevel + 1) * 25);
                DrawBar(px + 80, py + 142, 200, 5, xp2Pct, COL_ACCENT);
                DrawText(TextFormat("%d/%d XP", s->skill2.techXp, (s->skill2.techLevel + 1) * 25), px + 288, py + 140, 7, COL_TEXT_DIM);
            }
        }
        if (s->status != STATUS_NONE) {
            DrawText(TextFormat("[%s]", StatusName(s->status)), px + 380, py + 10, 9, StatusColor(s->status));
        }
    }

    DrawText("[X] or [Z] to close", 30, SCREEN_H - 20, 11, COL_TEXT_DIM);
}

// =================================================================
//  Entry point
// =================================================================
int main(void) {
    InitWindow(SCREEN_W, SCREEN_H, "SPIRITBOUND - Spirit Combat Edition");
    SetTargetFPS(60);
    InitAudioDevice();

    InitGame();

    while (!WindowShouldClose()) {
        float dt = GetFrameTime();

        switch (gScene) {
            case SCENE_OVERWORLD:
                UpdateOverworld(dt);
                break;
            case SCENE_BATTLE:
                UpdateBattle(dt);
                break;
            case SCENE_SPIRIT_LIST:
                if (IsKeyPressed(KEY_X) || IsKeyPressed(KEY_Z)) gScene = SCENE_OVERWORLD;
                break;
            case SCENE_GAMEOVER:
                if (IsKeyPressed(KEY_Z)) InitGame();
                break;
            case SCENE_WIN:
                if (IsKeyPressed(KEY_Z)) InitGame();
                break;
            case SCENE_MENU:
                break;
        }

        BeginDrawing();
        ClearBackground(COL_BG);

        switch (gScene) {
            case SCENE_OVERWORLD:
                DrawOverworld();
                break;
            case SCENE_BATTLE:
                DrawBattle();
                break;
            case SCENE_SPIRIT_LIST:
                DrawSpiritList();
                break;
            case SCENE_GAMEOVER:
                DrawRectangle(0, 0, SCREEN_W, SCREEN_H, (Color){5, 3, 12, 230});
                DrawText("YOU HAVE FALLEN", SCREEN_W / 2 - 120, SCREEN_H / 2 - 40, 28, COL_HP_LOW);
                DrawText("Your spirit returns to the aether.", SCREEN_W / 2 - 140, SCREEN_H / 2, 16, COL_TEXT_DIM);
                DrawText("[Z] Try again", SCREEN_W / 2 - 60, SCREEN_H / 2 + 40, 14, COL_ACCENT);
                break;
            case SCENE_WIN:
                DrawRectangle(0, 0, SCREEN_W, SCREEN_H, (Color){5, 3, 20, 220});
                DrawText("THE SPIRITS REST", SCREEN_W / 2 - 130, SCREEN_H / 2 - 60, 28, COL_HOLY);
                DrawText("All three realms are at peace.", SCREEN_W / 2 - 130, SCREEN_H / 2 - 20, 14, COL_TEXT);
                DrawText(TextFormat("Spirits bound: %d   Gold: %d", gPlayer.partyCount, gPlayer.gold), SCREEN_W / 2 - 140, SCREEN_H / 2 + 10, 13, COL_TEXT_DIM);
                DrawText("[Z] Play again", SCREEN_W / 2 - 70, SCREEN_H / 2 + 50, 14, COL_ACCENT);
                break;
            case SCENE_MENU:
                break;
        }

        EndDrawing();
    }

    CloseAudioDevice();
    CloseWindow();
    return 0;
}
