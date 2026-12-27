#if defined ARCHIPELAGO
    #endinput
#endif
#define ARCHIPELAGO
#include <sourcemod>
#include <websocket>
#include <ap_utils>
#include <ap_s2c_packets.sp>
#include <ap_c2s_packets.sp>

#pragma semicolon 1
#pragma dynamic 1048576

public Plugin blackMesaApPlugin = // Plugin Metadata
{
	name = "Black Mesa Archipelago",
	author = "Ianthina, Slz",
	description = "Adds archipelago support to Black Mesa",
	version = SOURCEMOD_VERSION,
	url = "https://github.com/slz-br/BlackMesaArchipelagoMod/"
};

public void OnPluginStart(){
    RegConsoleCmd("ap_connect", Ap_Connect);
    RegConsoleCmd("ap_say", APSay);
    commandMap = new StringMap();

    // // Mapping the Command names to indices in ap_s2c_callback
    // commandMap.SetValue("RoomInfo"         , 0);
    // commandMap.SetValue("ConnectionRefused", 1);
    // commandMap.SetValue("Connected"        , 2);
    // // command_map.SetValue("ReceivedItems"    , 3);
    // // command_map.SetValue("LocationInfo"     , 4);
    // // command_map.SetValue("RoomUpdates"      , 5);
    // commandMap.SetValue("PrintJSON"        , 6);
    // // command_map.SetValue("DataPackage"      , 7);
    // // command_map.SetValue("Bounced"          , 8);
    // commandMap.SetValue("InvalidPacket"    , 9);
    // // command_map.SetValue("Retrieved"        , 10);
    // // command_map.SetValue("SetReply"         , 11);

    // // defining a function for each index
    // apS2CCallback[0]  = Ap_S2C_RoomInfo;
    // apS2CCallback[1]  = Ap_S2C_ConnRefused;
    // apS2CCallback[2]  = Ap_S2C_ConnSuccess;
    // // ap_s2c_callback[3]  = ap_receiveditems;
    // // ap_s2c_callback[4]  = ap_locationinfo;
    // // ap_s2c_callback[5]  = ap_roomupdates;
    // apS2CCallback[6]  = Ap_S2C_PrintJSON;
    // // ap_s2c_callback[7]  = ap_datapackage;
    // // ap_s2c_callback[8]  = ap_bounced;
    // apS2CCallback[9]  = Ap_S2C_InvalidPacket;
    // // ap_s2c_callback[10] = ap_retrieved;
    // // ap_s2c_callback[11] = ap_setreply;
    RegisterAPCommand("RoomInfo", Ap_S2C_RoomInfo);
    RegisterAPCommand("ConnectionRefused", Ap_S2C_ConnRefused);
    RegisterAPCommand("Connected", Ap_S2C_ConnSuccess);
    RegisterAPCommand("PrintJSON", Ap_S2C_PrintJSON);
    RegisterAPCommand("InvalidPacket", Ap_S2C_InvalidPacket);

    // The "data/archipelago" path should already exist if the plugin was correctly installed, so this
    // is more of a safety
    char data_dir[PLATFORM_MAX_PATH];
    char ap_dir[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, data_dir, PLATFORM_MAX_PATH, "data");
    BuildPath(Path_SM, ap_dir, PLATFORM_MAX_PATH, "data/archipelago");
    CreateDirectory(data_dir, 511);
    CreateDirectory(ap_dir, 511);

    GetCurrentMap(prevMap, MAX_MAP_LENGTH);
}

/**
 * Called whenever a player loads a new map.
 * This function is used to determine the maps and chapters the player has finished.
 */
public void OnMapStart(){
    char chapterConnectionsPath[PLATFORM_MAX_PATH];
    // chapter_connections.json is a file that associates the ending map of each chapter to the starting map of the next chapter.
    // For instance: "bm_c1a1e" is the final map in "Unforeseen Consequences" and "bm_c1a2a" is the starting map of the 
    // next chapter (Office Complex)
    BuildPath(Path_SM, chapterConnectionsPath, PLATFORM_MAX_PATH, "data/archipelago/chapter_connections.json");
    JSONObject chapterConnections = JSON.Parse(chapterConnectionsPath, true);
    char newMap[MAX_MAP_LENGTH];
    GetCurrentMap(newMap, MAX_MAP_LENGTH);
    JSONObject chapterConnection;
    if(chapterConnections.HasKey(prevMap)){ // Checks if the map is the last map of a chapter
        chapterConnection = chapterConnections.Get(prevMap);
        char requiredMap[MAX_MAP_LENGTH];
        chapterConnection.GetString("nextmap", requiredMap, MAX_MAP_LENGTH);
        if(strcmp(newMap, requiredMap) != 0){ // if the previous map was the last map of a chapter, we can conclude that the player finished that chapter
            int completedChapter = chapterConnection.GetInt("chapter"); // Get the chapter ID
            PrintToServer("Completed chapter %i!", completedChapter);
        }
    }
    strcopy(prevMap, MAX_MAP_LENGTH, newMap);
    delete chapterConnection;
    delete chapterConnections;
}

/**
 * A console command that open a websocket to the client to an Archipelago server.
 * the 1st argument is the server address (mandatory)
 * the 2nd argument is the slot name (mandatory)
 * the 3rd argument is the server password. It may be left empty if the server has no password (optional)
 */
public Action:Ap_Connect(client, argc){
    // If the client provides less than 2 arguments, fail.
    // If the client provides more than 3 arguments, ignore the rest.
    if(argc < 2){
        ReplyToCommand(client, "[AP] Usage: ap_connect <address> <slot> [password]\nConnect to the given Archipelago server with the given slot and password.");
        return Plugin_Handled;
    }
    
    GetCmdArg(1, address, ADDRESS_LENGTH); // get the first argument as the server address
    Format(address, ADDRESS_LENGTH, "ws://%s", address); // prepend "ws://" to the server address
    GetCmdArg(2, slot, SLOT_LENGTH); // get the second argument as the slot name
    if(argc >= 3){ // if there are 3 arguments, get the third one as the room password
        GetCmdArg(3, pwd, PWD_LENGTH);
    }
    PrintToServer("address: %s", address, ADDRESS_LENGTH);

    // Configuring the websocket
    g_apws = new WebSocket(address, WebSocket_JSON);
    g_apws.AutoReconnect = true;
    g_apws.MinReconnectWait = WS_MIN_ATTEMPT_RECONNECT_TIME_MS;
    g_apws.MaxReconnectWait = WS_MAX_ATTEMPT_RECONNECT_TIME_MS;
    g_apws.SetMessageCallback(OnMessage);
    g_apws.SetOpenCallback(OnOpen);
    g_apws.SetCloseCallback(OnClose);
    g_apws.SetErrorCallback(OnError);
    g_apws.Connect();

    return Plugin_Handled;
}

/**
 * A console command to send a message to the Archipelago chat.
 * This enables the player to use Archipelago handled commands (i.e: !hint, !help etc.)
 */
public Action:APSay(client, argc){
    if(argc < 1){ // The ap_say command needs at least 1 argument
        ReplyToCommand(client, "[AP] Usage: ap_say <message>\nSends a message in the archipelago chat.");
        return Plugin_Handled;
    }
    char text[SAY_LENGTH];
    GetCmdArgString(text, sizeof(text));
    Ap_C2S_Say(text);
    return Plugin_Handled;
}

/**
 * Called whenever the Archipelago Server sends a message
 * @param ws: the websocket connection
 * @param message: The JSON message that the archipelago server sent
 * @param wiresize: The length of the JSON message when serialized
 */
void OnMessage(WebSocket ws, const JSON message, int wireSize)
{
    char[] buffer = new char[wireSize];
    message.ToString(buffer,wireSize);
    PrintToServer("msg: %s, size: %i", buffer, wireSize);
    // Archipelago Protocol sends arrays with objects in them, if it is not an array, we are likely not talking to archipelago.
    if(!message.IsArray){
        return;
    }
    JSONArrIter iter = new JSONArrIter(message);
    JSON value;
    while((value = iter.Next) != null){
        if(!value.IsObject){
            continue;
        }
        JSONObject obj = value;
        char cmd[CMD_LENGTH];
        obj.GetString("cmd", cmd, sizeof(cmd)); // get a value with the key "cmd" inside the json object
        HandleCmd(cmd, obj);
        delete value;
    }
    delete iter;
    return;
}

/**
 * Calls the appropriate function to handle the Archipelago command.
 * @param cmd: The Archipelago command name (i.e: RoomInfo, Connected etc.)
 * @param obj: The JSON object containing the command information
 */
void HandleCmd(char[] cmd, JSONObject obj){
    int cmdIndex;
    if(commandMap.GetValue(cmd, cmdIndex)){ // check if there's a function to handle the archipelago command in command_map
        int message_length = obj.GetSerializedSize();
        char[] cmd_str = new char[message_length];
        obj.ToString(cmd_str, message_length);
        commandMap.GetValue(cmd, cmdIndex); // find the index for the function
        Call_StartFunction(null, apS2CCallback[cmdIndex]);
        Call_PushString(cmd_str);
        Call_Finish();
    }
}

void OnOpen(WebSocket ws)
{
//   PrintToServer("onOpen: %x", ws);
}

void OnClose(WebSocket ws, int code, const char[] reason)
{
//   PrintToServer("onClose: %i, %s", code, reason);
}

void OnError(WebSocket ws, const char[] errMsg)
{
    PrintToServer("Unable to establish websocket connection\nError: %s", errMsg);
}
