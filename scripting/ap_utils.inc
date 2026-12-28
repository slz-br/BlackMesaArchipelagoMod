/**
 * A bunch of definitions and global variables that are used in different files
 */
#if defined AP_UTILS
    #endinput
#endif
#define AP_UTILS

#define ADDRESS_LENGTH 80 // Max supported length for the server address (i.e: archipelago.gg:12345, 127.0.0.1:12345 etc)
#define SLOT_LENGTH 16 // Max length for a Slot Name in Archipelago
#define PWD_LENGTH 16 
#define WS_MIN_ATTEMPT_RECONNECT_TIME_MS 5000 // Minimum amount of time the websocket will wait before attempting to reconnect (in milliseconds)
#define WS_MAX_ATTEMPT_RECONNECT_TIME_MS 30000 // Maximum amount of time the websocket will wait before attempting to reconnect (in milliseconds)
#define CMD_LENGTH 20 // Max supported length for an Archipelago command (i.e: RoomInfo, RoomUpdated, Connect etc.) 
#define CMD_COUNT 12 // Amount of Commands that the Archipelago Server sends to the client <https://github.com/ArchipelagoMW/Archipelago/blob/main/docs/network%20protocol.md#server---client>
#define SAY_LENGTH 240 // Max supported length for an "ap_say" command
#define ERROR_LENGTH 20
#define MAX_MAP_LENGTH 9 // Black Mesa maps have names ranging from 8 characters (i.e: bm_c1a1a) to 9 characters (i.e: bm_c4a3d1)

StringMap commandMap; // A map that correlates an archipelago S2C packet name to an index in the ap_s2c_callback array.
Function apS2CCallback[CMD_COUNT]; // An array that defines a function for each S2C packet that the Archipelago server sends
char prevMap[MAX_MAP_LENGTH]; // Keeps track of the last map a player loaded

WebSocket g_apws; // Websocket to connect to the Archipelago Server
char address[ADDRESS_LENGTH] = ""; // Server address for the websocket
char slot[SLOT_LENGTH] = ""; // The Archipelago slot name
char pwd[PWD_LENGTH] = ""; // Archipelago room password

JSONObject locationNameToId;
JSONObject itemNameToId;
