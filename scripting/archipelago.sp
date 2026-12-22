#include <sourcemod>
#include <websocket>
#define ADDRESS_LENGTH 80
#define SLOT_LENGTH 16 // Maximum length for a Slot Name in archipelago
#define PWD_LENGTH 16
#define CMD_LENGTH 20 
#define CMD_COUNT 12 // Amount of Commands that the Archipelago Server sends to the client <https://github.com/ArchipelagoMW/Archipelago/blob/main/docs/network%20protocol.md#server---client>
#define KEY_LENGTH 20

#pragma semicolon 1

public Plugin myinfo = // Plugin Metadata
{
	name = "Black Mesa Archipelago",
	author = "Ianthina, Slz",
	description = "Adds archipelago support to Black Mesa",
	version = SOURCEMOD_VERSION,
	url = "https://github.com/slz-br/BlackMesaArchipelagoMod/"
};

StringMap command_map; // A map that correlates an archipelago S2C packet name to an index in the ap_s2c_callback array.
Function ap_s2c_callback[CMD_COUNT]; // An array that defines a function for each S2C packet that the Archipelago server sends


public void OnPluginStart(){
    RegConsoleCmd("ap_connect", ap_connect);
    command_map = new StringMap();

    // Mapping the Command names to indexes in ap_s2c_callback
    command_map.SetValue("RoomInfo"         , 0);
    command_map.SetValue("ConnectionRefused", 1);
    command_map.SetValue("Connected"        , 2);
    command_map.SetValue("ReceivedItems"    , 3);
    command_map.SetValue("LocationInfo"     , 4);
    command_map.SetValue("RoomUpdates"      , 5);
    command_map.SetValue("PrintJSON"        , 6);
    command_map.SetValue("DataPackage"      , 7);
    command_map.SetValue("Bounced"          , 8);
    command_map.SetValue("InvalidPacket"    , 9);
    command_map.SetValue("Retrieved"        , 10);
    command_map.SetValue("SetReply"         , 11);

    // defining a function for each index
    ap_s2c_callback[0]  = ap_s2c_roominfo;
    ap_s2c_callback[1]  = ap_s2c_connrefused;
    // ap_s2c_callback[2]  = ap_connsuccess;
    // ap_s2c_callback[3]  = ap_receiveditems;
    // ap_s2c_callback[4]  = ap_locationinfo;
    // ap_s2c_callback[5]  = ap_roomupdates;
    // ap_s2c_callback[6]  = ap_printjson;
    // ap_s2c_callback[7]  = ap_datapackage;
    // ap_s2c_callback[8]  = ap_bounced;
    // ap_s2c_callback[9]  = ap_invalidpacket;
    // ap_s2c_callback[10] = ap_retrieved;
    // ap_s2c_callback[11] = ap_setreply;
}

WebSocket g_apws; // Websocket to connect to the Archipelago Server
char address[ADDRESS_LENGTH] = ""; // Server address for the websocket
char slot[SLOT_LENGTH] = ""; // The Archipelago slot name
char pwd[PWD_LENGTH] = ""; // Archipelago room password

/**
 * A console command that open a websocket to the client to an Archipelago server.
 * the 1st argument is the server address (mandatory)
 * the 2nd argument is the slot name (mandatory)
 * the 3rd argument is the server password. It may be left empty if the server has no password (optional)
 */
public Action:ap_connect(client, argc){
    // If the client provides less than 2 arguments, fail.
    // If the client provides more than 3 arguments, ignore the rest.
    if(argc < 2){
        ReplyToCommand(client, "[AP] Usage: ap_connect <address> <slot> [password]\nConnect to the given Archipelago server with the given slot and password.");
        return Plugin_Handled;
    }
    char addr[ADDRESS_LENGTH];
    GetCmdArg(1, addr, ADDRESS_LENGTH); // get the first argument as the server address
    Format(address, ADDRESS_LENGTH, "ws://%s", addr);
    GetCmdArg(2, slot, SLOT_LENGTH); 
    if(argc >= 3){ // if there are 3 arguments, get the third one as the room password
        GetCmdArg(3, pwd, PWD_LENGTH);
    }
    PrintToServer("address: %s", address, ADDRESS_LENGTH);
    g_apws = new WebSocket(address, WebSocket_JSON);
    g_apws.SetMessageCallback(onMessage);
    g_apws.SetOpenCallback(onOpen);
    g_apws.SetCloseCallback(onClose);
    g_apws.SetErrorCallback(onError);
    g_apws.Connect();
    return Plugin_Handled;
}

/**
 * Function to handle Connected S2C Packet. This packet is sent when the connection handshake is successful.
 */
void ap_connsuccess(char[] command){
    JSONObject cmdObj = JSON.Parse(command);

    PrintToServer("You are win :D");
}

void ap_printjson(char[] command){
    JSONObject cmdJSON = JSON.Parse(command);

}

/**
 * Called whenever the Archipelago Server sends a message
 * @param ws: the websocket connection
 * @param message: The JSON message that the archipelago server sent
 * @param wiresize: The length of the JSON message when serialized
 */
void onMessage(WebSocket ws, const JSON message, int wireSize)
{
    char[] buffer = new char[wireSize];
    message.ToString(buffer,wireSize);
    PrintToServer("msg: %s, size: %d", buffer, wireSize);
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
        obj.GetString("cmd", cmd, CMD_LENGTH); // get a value with the key "cmd" inside the json object
        handle_cmd(cmd, obj);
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
void handle_cmd(char[] cmd, JSONObject obj){
    int cmd_idx;
    if(command_map.GetValue(cmd, cmd_idx)){ // check if there's a function to handle the archipelago command in command_map
        int message_length = obj.GetSerializedSize();
        char[] cmd_str = new char[message_length];
        obj.ToString(cmd_str, message_length);
        command_map.GetValue(cmd, cmd_idx); // find the index for the function
        Call_StartFunction(null, ap_s2c_callback[cmd_idx]);
        Call_PushString(cmd_str);
        Call_Finish();
    }
}

void onOpen(WebSocket ws)
{
//   PrintToServer("onOpen: %x", ws);
}

void onClose(WebSocket ws, int code, const char[] reason)
{
//   PrintToServer("onClose: %d, %s", code, reason);
}

void onError(WebSocket ws, const char[] errMsg)
{
//   PrintToServer("onError: %s", errMsg);
}

/**
 * Sends a Connect Packet to Archipelago
 * Archipelago expects clients to send a "Connect" command packet after they receive 
 * +----------------+------------------------------------------------------------------+
 * | Key            | Value                                                            |
 * +----------------+------------------------------------------------------------------+
 * | cmd            | "Connect"                                                        |
 * | name           | The name of the slot                                             |
 * | password       | The password                                                     |
 * | game           | "Black Mesa"                                                     |
 * | uuid           | A unique identifier for the client                               |
 * | version        | An object containing the version numbers                         |
 * | items_handling | The way we tell archipelago we are handling ReceivedItem packets |
 * | tags           | A list of features we are supporting                             |
 * | slot_data      | Whether we want to receive slot_data in the response             |
 * +----------------+------------------------------------------------------------------+
 */
void ap_c2s_connect(){
    JSONArray packet = new JSONArray();
    JSONObject command = new JSONObject();

    command.SetString("cmd", "Connect");
    command.SetString("name", slot);
    command.SetString("password", pwd);
    command.SetString("game", "Touhou Eiyashou ~ Imperishable Night");
    command.SetInt("items_handling", 0b000);
    command.SetBool("slot_data", false);
    JSONArray tags = new JSONArray();
    tags.PushString("AP");
    command.Set("tags", tags);
    JSONObject version = new JSONObject();
    version.SetString("class", "Version");
    version.SetInt("major", 0);
    version.SetInt("minor", 6);
    version.SetInt("build", 7);
    command.Set("version", version);
    char uuid[36];
    get_or_create_uuid(uuid);
    command.SetString("uuid",uuid);
    packet.Push(command);
    g_apws.WriteJSON(packet);
}

/**
 * A function to create and cache an UUID, since sourcepawn doesn't
 * have a function for it.
 * 
 * This function will generate an UUID ONCE. After the first call, this function
 * will return a cached UUID value.
 */
void get_or_create_uuid(char[] buffer){
    Format(
        buffer,
        36, // Length of the UUID string
        "%08x-%04x-%04x-%04x-%04x%08x",
        GetURandomInt(),
        GetURandomInt(),
        GetURandomInt(),
        GetURandomInt(),
        GetURandomInt(),
        GetURandomInt()
    );
}

/**
 * Function to handle the RoomInfo S2C Packet.
 * Check: https://github.com/ArchipelagoMW/Archipelago/blob/main/docs/network%20protocol.md#server---client
 */
void ap_s2c_roominfo(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    JSONObject version = cmdObj.Get("version");
    int major_version = version.GetInt("major");
    int minor_version = version.GetInt("minor");
    int build = version.GetInt("build");
    PrintToServer("Connected to Archipelago server at %s [Version %i.%i.%i], authenticating...", address, major_version, minor_version, build);
    ap_c2s_connect();
}

/**
 * Function to handle ConnectionRefused S2C Packet. This happens during the initial connection handshake.
 * A connection may get refused for the following reasons:
 * - InvalidSlot: no match for the slot name was found on the server;
 * - InvalidGame: a correctly named slot was found on the server, but the game for it mismatched;
 * - IncompatibleVersion: version mismatch;
 * - InvalidPassword: wrong or absent password when one is required;
 * - InvalidItemHandling: an invalid value type or flag was sent 
 */
void ap_s2c_connrefused(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    JSONArray errorList = cmdObj.Get("errors"); // "errors" is a string array, it needs to be stored in a JSONArray.
    if(!errorList.IsArray) {
        return;
    }
    JSONArrIter iter = new JSONArrIter(errorList);
    JSON value;
    while((value = iter.Next) != null){
        PrintToServer("Connection error: %s", value);
        delete value;
    }
    delete iter;
}

/**
 * Function to handle Connected S2C Packet. This packet is sent when the connection handshake is successful.
 */
void ap_s2c_connsuccess(char[] command){
    JSONObject cmdObj = JSON.Parse(command);

    PrintToServer("You are win :D");
}

void ap_s2c_printjson(char[] command){
    JSONObject cmdJSON = JSON.Parse(command);

}
