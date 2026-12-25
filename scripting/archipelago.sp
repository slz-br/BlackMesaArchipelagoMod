#include <sourcemod>
#include <websocket>
#define ADDRESS_LENGTH 80 // Max supported length for the server address (i.e: archipelago.gg:12345, 127.0.0.1:12345 etc)
#define SLOT_LENGTH 16 // Maximum length for a Slot Name in archipelago
#define PWD_LENGTH 16 
#define CMD_LENGTH 20 // Max supported length for an Archipelago command (i.e: RoomInfo, RoomUpdated, Connect etc.) 
#define CMD_COUNT 12 // Amount of Commands that the Archipelago Server sends to the client <https://github.com/ArchipelagoMW/Archipelago/blob/main/docs/network%20protocol.md#server---client>
#define KEY_LENGTH 20
#define SAY_LENGTH 240 // Max supported length for an "ap_say" command
#define MAX_DIR_SIZE 16 // Max name length for one directory (used in get_or_create_uuid)
#define MAX_MAP_LENGTH 10

#pragma semicolon 1
#pragma dynamic 1048576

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
char prevmap[MAX_MAP_LENGTH];


public void OnPluginStart(){
    RegConsoleCmd("ap_connect", ap_connect);
    RegConsoleCmd("ap_say", ap_say);
    command_map = new StringMap();

    // Mapping the Command names to indices in ap_s2c_callback
    command_map.SetValue("RoomInfo"         , 0);
    command_map.SetValue("ConnectionRefused", 1);
    command_map.SetValue("Connected"        , 2);
    // command_map.SetValue("ReceivedItems"    , 3);
    // command_map.SetValue("LocationInfo"     , 4);
    // command_map.SetValue("RoomUpdates"      , 5);
    command_map.SetValue("PrintJSON"        , 6);
    // command_map.SetValue("DataPackage"      , 7);
    // command_map.SetValue("Bounced"          , 8);
    command_map.SetValue("InvalidPacket"    , 9);
    // command_map.SetValue("Retrieved"        , 10);
    // command_map.SetValue("SetReply"         , 11);

    // defining a function for each index
    ap_s2c_callback[0]  = ap_s2c_roominfo;
    ap_s2c_callback[1]  = ap_s2c_connrefused;
    ap_s2c_callback[2]  = ap_s2c_connsuccess;
    // ap_s2c_callback[3]  = ap_receiveditems;
    // ap_s2c_callback[4]  = ap_locationinfo;
    // ap_s2c_callback[5]  = ap_roomupdates;
    ap_s2c_callback[6]  = ap_s2c_printjson;
    // ap_s2c_callback[7]  = ap_datapackage;
    // ap_s2c_callback[8]  = ap_bounced;
    ap_s2c_callback[9]  = ap_s2c_invalidpacket;
    // ap_s2c_callback[10] = ap_retrieved;
    // ap_s2c_callback[11] = ap_setreply;

    char data_dir[PLATFORM_MAX_PATH];
    char ap_dir[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, data_dir, PLATFORM_MAX_PATH, "data");
    BuildPath(Path_SM, ap_dir, PLATFORM_MAX_PATH, "data/archipelago");
    CreateDirectory(data_dir, 511);
    CreateDirectory(ap_dir, 511);
    GetCurrentMap(prevmap, MAX_MAP_LENGTH);
}

public void OnMapStart(){
    char newmap[MAX_MAP_LENGTH];
    GetCurrentMap(newmap, MAX_MAP_LENGTH);
    if((strcmp(prevmap, "bm_c1a1e") == 0) && (strcmp(newmap, "bm_c1a2a") == 0)){
        PrintToServer("Finished chapter 2");
    }
    strcopy(prevmap, MAX_MAP_LENGTH, newmap);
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
    
    GetCmdArg(1, address, ADDRESS_LENGTH); // get the first argument as the server address
    Format(address, ADDRESS_LENGTH, "ws://%s", address); // prepend "ws://" to the server address
    GetCmdArg(2, slot, SLOT_LENGTH); // get the second argument as the slot name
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

    // Create UUID cache directory


    return Plugin_Handled;
}

/**
 * A console command to send a message to the Archipelago chat.
 * This enables the player to use Archipelago handled commands (i.e: !hint)
 */
public Action:ap_say(client, argc){
    if(argc < 1){
        ReplyToCommand(client, "[AP] Usage: ap_say <message>\nSends a message in the archipelago chat.");
        return Plugin_Handled;
    }
    char text[SAY_LENGTH];
    GetCmdArgString(text, sizeof(text));
    ap_c2s_say(text);
    return Plugin_Handled;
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
        obj.GetString("cmd", cmd, sizeof(cmd)); // get a value with the key "cmd" inside the json object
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
 * #########################################
 * #                                       #
 * #            SENDING PACKETS            #
 * #                                       #
 * #########################################
 */

/**
 * Sends a Connect Packet to Archipelago
 * Archipelago expects clients to send a "Connect" command packet after they receive RoomInfo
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
    command.SetString("game", "Black Mesa");
    command.SetInt("items_handling", 0b000);
    command.SetBool("slot_data", false);

    // building the tags JSON array
    JSONArray tags = new JSONArray();
    tags.PushString("AP");

    // building the version JSON object
    JSONObject version = new JSONObject();
    version.SetString("class", "Version");
    version.SetInt("major", 0);
    version.SetInt("minor", 6);
    version.SetInt("build", 7);

    // adding tags and version to command
    command.Set("tags", tags);
    command.Set("version", version);

    char uuid[36];
    get_or_create_uuid(uuid); // if no UUID is cached, create a new one
    command.SetString("uuid",uuid);
    packet.Push(command); // add all the information to the packet
    g_apws.WriteJSON(packet); // send it to the archipelago server
    delete command;
    delete packet;
}

/**
 * Sends a Sync packet to the Archipelago Server. This prompts the server to send back a ReceivedItems Packet.
 * No argument (other than the command itself) is necessary.
 */
void ap_c2s_sync(){
    JSONArray packet = new JSONArray();
    JSONObject command = new JSONObject(); 
    command.SetString("cmd", "Sync");
    packet.Push(command);
    g_apws.WriteJSON(packet);
    delete command;
    delete packet;
}

/**
 * Sends a LocationChecks packet to the Archipelago server.
 * The LocationChecks packet supports lists, but we'll just send checks one at a time for simplicity.
 */
void ap_c2s_locationchecks(int location_id){
    JSONArray packet = new JSONArray();
    JSONObject command = new JSONObject(); 
    command.SetString("cmd", "LocationChecks");
    JSONArray locations = new JSONArray();
    locations.PushInt(location_id);
    command.Set("locations", locations);
    packet.Push(command);
    g_apws.WriteJSON(packet);
    delete locations;
    delete command;
    delete packet;
}

/**
 * Sends a chat message.
 * @param text the text you want to send
 */
void ap_c2s_say(char[] text){
    JSONArray packet = new JSONArray();
    JSONObject command = new JSONObject();
    command.SetString("cmd", "Say");
    command.SetString("text", text);
    packet.Push(command);
    g_apws.WriteJSON(packet);
    delete command;
    delete packet;
}

/**
 * A function to create and cache an UUID, since sourcepawn doesn't
 * have a function for it.
 * 
 * This function will generate an UUID ONCE. After the first call, this function
 * will return a cached UUID value.
 */
void get_or_create_uuid(char[] buffer){
    char UUIDFilePath[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, UUIDFilePath, PLATFORM_MAX_PATH, "data/archipelago/uuid.txt");
    if (!FileExists(UUIDFilePath)){
        File fileHandle = OpenFile(UUIDFilePath, "w");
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
        WriteFileString(fileHandle, buffer, true);
        delete fileHandle;
        return;
    }

    File fileHandle = OpenFile(UUIDFilePath, "r");
    ReadFileString(fileHandle, buffer, 36);
    delete fileHandle;
}

/**
 * #########################################
 * #                                       #
 * #           RECEIVING PACKETS           #
 * #                                       #
 * #########################################
 * 
 * for the packets structure, check: https://github.com/ArchipelagoMW/Archipelago/blob/main/docs/network%20protocol.md#server---client
 */


/**
 * Function to handle the RoomInfo S2C Packet. Sent when the websocket connects to the Archipelago server.
 */
void ap_s2c_roominfo(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    JSONObject version = cmdObj.Get("version");
    int major_version = version.GetInt("major");
    int minor_version = version.GetInt("minor");
    int build = version.GetInt("build");
    PrintToServer("Connected to Archipelago server at %s [Version %d.%d.%d], authenticating...", address, major_version, minor_version, build);
    ap_c2s_connect();
    delete cmdObj;
    delete version;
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
    delete cmdObj;
    delete errorList;
    delete iter;
}

/**
 * Function to handle Connected S2C Packet. This packet is sent when the connection handshake is successful,
 * meaning that the client was able to authenticate.
 */
void ap_s2c_connsuccess(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    int slot_id = cmdObj.GetInt("slot");
    int team_id = cmdObj.GetInt("team");
    JSONArray players = cmdObj.Get("players");
    JSONArrIter iter = new JSONArrIter(players);
    JSONObject player;

    while((player = iter.Next)){
        // - Team IDs are unique
        // - slot IDs are unique for each team, 
        // this means that team 1 can have a player with slot ID 1 and team 2 can also have a player with slot ID 1.
        // e.g:
        // TEAM 1
        //    slot 1
        //    slot 2
        // TEAM 2
        //    slot 1
        //    slot 2
        int current_team_id = player.GetInt("team");
        int current_slot_id = player.GetInt("slot");
        
        // if the team id or the slot id don't match, respectively, "slot_id" and "team_id", this is not the right player, so continue iterating
        if (current_team_id != team_id || current_slot_id != slot_id) {
            continue;
        }

        char playerName[SLOT_LENGTH];
        player.GetString("name", playerName, sizeof(playerName));
        PrintToServer(
            "Successfully connected as %s in team %d.\nYou have %d hint points available to use",
            playerName,
            current_team_id,
            player.GetInt("hint_points")
        );
        break;
    }
    delete cmdObj;
    delete players;
    delete player;
    delete iter;
}

/**
 * Function to handle ReceivedItems S2C Packet. This packet is sent whenever a client receives an item.
 */
void ap_s2c_receiveditems(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    JSONArray itemList = cmdObj.Get("items");
    JSONArrIter iter = new JSONArrIter(itemList);
    JSONObject item;
    while((item = iter.Next) != null){
        int item_id = item.GetInt("item");
        int item_location = item.GetInt("location");
        int item_finder = item.GetInt("player");
        int item_flags = item.GetInt("flags");
         
        // ServerCommand("give %s", item_array[item_id]); // Create an item array
        delete item;
    }
    delete cmdObj;
    delete itemList;
    delete iter;
}

/**
 * Function to handle InvalidPacket S2C Packet. This packet is sent when the server notices a problem with a packet
 * that the client sent.
 */
void ap_s2c_invalidpacket(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    JSONObject problemType = cmdObj.Get("type");

    // this ensures the "message" buffer has the right size, so it doesn't overflow
    JSON messageJSON = cmdObj.Get("message");
    int message_length = messageJSON.GetSerializedSize();
    char[] message = new char[message_length];
    messageJSON.GetString(message, message_length);
    delete messageJSON;

    // this ensures the "arguments" buffer has the right size, so it doesn't overflow
    JSON argumentsJSON = problemType.Get("arguments");
    int arguments_length = argumentsJSON.GetSerializedSize();
    char[] arguments = new char[arguments_length];
    argumentsJSON.GetString(arguments, arguments_length);
    delete argumentsJSON;

    char originalCmd[CMD_LENGTH];
    cmdObj.GetString("original_cmd", originalCmd, sizeof(originalCmd));
    
    PrintToServer("Error: %s\n\tOriginal Cmd: %s\n\tInvalid Args: %s", message, originalCmd, arguments);
    delete cmdObj;
    delete problemType;
}

/**
 * Function to handle PrintJSON packet.
 * PrintJSON sends the client a bunch of things, but only the "data" argument needs to be read to create human-readable messages in the console.
 */
void ap_s2c_printjson(char[] command){
    JSONObject cmdJSON = JSON.Parse(command);
    JSONArray messageParts = cmdJSON.Get("data"); //messageParts is an array of JSONMessagePart objects, each having a "text" field that we want to put together and print.
    JSONArrIter iter = new JSONArrIter(messageParts);
    JSONObject messagePart; 

    int length = messageParts.GetSerializedSize();
    
    char[] message = new char[length]; // we make a buffer with the length of all of the message parts added together before sending
    while((messagePart = iter.Next) != null){
        // this ensures the "text" buffer has the right size, so it doesn't overflow
        JSON messagePartTextJSON = messagePart.Get("text");
        int messagePartLength = messagePartTextJSON.GetSerializedSize();
        char[] messagePartText = new char[messagePartLength];
        messagePartTextJSON.GetString(messagePartText, messagePartLength);
        
        StrCat(message, length, messagePartText); // we add the "text" field onto the message we are building
        delete messagePartTextJSON;
        delete messagePart;
    }
    split_chat_message(message);
    delete cmdJSON;
    delete iter;
    delete messageParts;
}

/**
 * Chat messages in Black Mesa cannot exceed 255 (SAY_LENGTH) bytes.
 */
void split_chat_message(char[] message){
    int messageParts = ReplaceString(message, strlen(message), "\n", "\n") + 1;
    PrintToServer("MessageParts: %i", messageParts);
    char[][] buffer = new char[messageParts][SAY_LENGTH];
    ExplodeString(message, "\n", buffer, messageParts, SAY_LENGTH, true);
    char[][] tmpMessage = new char[messageParts][SAY_LENGTH];
    int splits = 0;
    for (int i = 0; i < messageParts; i++) {
        PrintToServer("Split %i length: %i, Buffer %i length: %i", splits, strlen(tmpMessage[splits]), i, strlen(buffer[i]));
        if (strlen(tmpMessage[splits]) + strlen(buffer[i]) + 1 > SAY_LENGTH){
            splits += 1;
        }
        if (i > 0){
            StrCat(tmpMessage[splits], SAY_LENGTH, "\n");
        }
        StrCat(tmpMessage[splits], SAY_LENGTH, buffer[i]);
    }
    PrintToServer("Splits: %i", splits);
    for(int i = 0; i <= splits; i++){
        PrintToServer("Split %i length: %i", i, strlen(tmpMessage[i]));
        PrintToChatAll("%s", tmpMessage[i]);
        PrintToServer("%s", tmpMessage[i]);
    }
}