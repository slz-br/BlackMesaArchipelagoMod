#if defined AP_C2S_PACKETS
    #endinput
#endif
#define AP_C2S_PACKETS
#include <ap_utils>

#pragma semicolon 1
#pragma newdecls required

/**
 * Sends a Connect Packet to Archipelago
 * Archipelago expects clients to send a "Connect" command packet after they receive RoomInfo.
 * 
 * PACKET FORMAT:
 *  {
 *      "cmd": "Connect",
 *      "name": "$slot",
 *      "password": "$pwd",
 *      "game": "Black Mesa"
 *      "item_handling": "0b000",
 *      "slot_data": false
 *  }
 */
void Ap_C2S_Connect(){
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
    GetOrCreateUUID(uuid); // if no UUID is cached, create a new one
    command.SetString("uuid",uuid);
    packet.Push(command); // add all the information to the packet
    g_apws.WriteJSON(packet); // send it to the archipelago server
    delete command;
    delete packet;
}

/**
 * Sends a Sync packet to the Archipelago Server. This prompts the server to send back a ReceivedItems Packet.
 * No argument (other than the command itself) is necessary.
 * 
 * PACKET FORMAT:
 * {
 *   "cmd": "Sync"
 * }
 */
void Ap_C2S_Sync(){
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
 * 
 * PACKET FORMAT:
 * {
 *  "cmd": "LocationChecks",
 *  "locations": [
 *      $locationId
 *  ]
 * }
 */
void Ap_C2S_LocationChecks(int locationId){
    JSONArray packet = new JSONArray();
    JSONObject command = new JSONObject(); 
    command.SetString("cmd", "LocationChecks");
    JSONArray locations = new JSONArray();
    locations.PushInt(locationId);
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
 * 
 * PACKET FORMAT:
 * {
 *  "cmd": "Say",
 *  "text": "$text"
 * }
 */
void Ap_C2S_Say(char[] text){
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
void GetOrCreateUUID(char[] buffer){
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
 * Function to get the datapackage of a game.
 * Used to find our own ID-name pairings so we don't have to keep those in both the AP world and the plugin.
 */

void Ap_C2S_GetDataPackage(char[] name){
    JSONArray packet = new JSONArray();
    JSONObject command = new JSONObject();
    command.SetString("cmd", "Say");
    JSONArray games = new JSONArray();
    games.PushString(name);
    command.Set("games", games);
    packet.Push(command);
    g_apws.WriteJSON(packet);
    delete games;
    delete command;
    delete packet;
}
