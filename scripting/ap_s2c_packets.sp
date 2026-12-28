#if defined AP_S2C_PACKETS
    #endinput
#endif
#define AP_S2C_PACKETS
#include <json>
#include <ap_utils>

#pragma semicolon 1
#pragma newdecls required 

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
 * Function to add Commands to the AP Command StringMap
 * @param command The name of the command as Archipelago sends it in the "cmd" field
 * @param callback Function callback to associate with the Archipelago command
 */
void RegisterAPCommand(char[] command, Function callback){
    static int idx = 0;
    apS2CCallback[idx] = callback;
    commandMap.SetValue(command, idx);
    idx++;
}


/**
 * Function to handle the RoomInfo S2C Packet. Sent when the websocket connects to the Archipelago server.
 */
void Ap_S2C_RoomInfo(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    JSONObject version = cmdObj.Get("version");
    int majorVersion = version.GetInt("major");
    int minorVersion = version.GetInt("minor");
    int build = version.GetInt("build");
    PrintToServer("Connected to Archipelago server at %s [Version %i.%i.%i], authenticating...", address, majorVersion, minorVersion, build);
    Ap_C2S_Connect();
    delete cmdObj;
    delete version;
}

/**
 * Function to handle ConnectionRefused S2C Packet. This happens during the initial connection handshake.
 * A connection may get refused for the following reasons:
 * - InvalidSlot: no match for the slot name was found on the server
 * - InvalidGame: a correctly named slot was found on the server, but the game for it mismatched
 * - IncompatibleVersion: version mismatch
 * - InvalidPassword: wrong or absent password when one is required
 * - InvalidItemHandling: an invalid value type or flag was sent
 */
void Ap_S2C_ConnRefused(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    JSONArray errorList = cmdObj.Get("errors"); // "errors" is a string array, it needs to be stored in a JSONArray.
    if(!errorList.IsArray) {
        return;
    }
    JSONArrIter iter = new JSONArrIter(errorList);
    JSON value;
    while((value = iter.Next) != null){
        char error[ERROR_LENGTH];
        value.GetString(error, ERROR_LENGTH);
        PrintToServer("Connection error: %s", error);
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
void Ap_S2C_ConnSuccess(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    int slotId = cmdObj.GetInt("slot");
    int teamId = cmdObj.GetInt("team");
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
        int currentTeamId = player.GetInt("team");
        int currentSlotId = player.GetInt("slot");
        
        // if the team id or the slot id don't match, respectively, "slot_id" and "team_id", this is not the right player, so continue iterating
        if (currentTeamId != teamId || currentSlotId != slotId) {
            continue;
        }

        char playerName[SLOT_LENGTH];
        player.GetString("name", playerName, sizeof(playerName));
        PrintToServer(
            "Successfully connected as %s in team %i.\nYou have %i hint points available to use",
            playerName,
            currentTeamId,
            player.GetInt("hint_points")
        );
        break;
    }
    Ap_C2S_GetDataPackage("Black Mesa");
    delete cmdObj;
    delete players;
    delete player;
    delete iter;
}

/**
 * Function to handle ReceivedItems S2C Packet. This packet is sent whenever a client receives an item.
 */
void Ap_S2C_ReceivedItems(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    JSONArray itemList = cmdObj.Get("items");
    JSONArrIter iter = new JSONArrIter(itemList);
    JSONObject item;
    while((item = iter.Next) != null){
        int itemId = item.GetInt("item");
        int itemLocation = item.GetInt("location");
        int itemFinder = item.GetInt("player");
        int itemFlags = item.GetInt("flags");
         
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
void Ap_S2C_InvalidPacket(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    JSONObject problemType = cmdObj.Get("type");

    // this ensures the "message" buffer has the right size, so it doesn't overflow
    JSON messageJSON = cmdObj.Get("message");
    int messageLength = messageJSON.GetSerializedSize();
    char[] message = new char[messageLength];
    messageJSON.GetString(message, messageLength);
    delete messageJSON;

    // this ensures the "arguments" buffer has the right size, so it doesn't overflow
    JSON argsJSON = problemType.Get("arguments");
    int argsLength = argsJSON.GetSerializedSize();
    char[] args = new char[argsLength];
    argsJSON.GetString(args, argsLength);
    delete argsJSON;

    char originalCmd[CMD_LENGTH];
    cmdObj.GetString("original_cmd", originalCmd, sizeof(originalCmd));
    
    PrintToServer("Error: %s\n\tOriginal Cmd: %s\n\tInvalid Args: %s", message, originalCmd, args);
    delete cmdObj;
    delete problemType;
}

/**
 * Function to handle PrintJSON packet.
 * PrintJSON sends the client a bunch of things, but only the "data" argument needs to be read to create human-readable messages in the console.
 */
void Ap_S2C_PrintJSON(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    JSONArray messageParts = cmdObj.Get("data"); // messageParts is an array of JSONMessagePart objects, each having a "text" field that we want to put together and print.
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
    SplitChatMessage(message);
    delete cmdObj;
    delete iter;
    delete messageParts;
}

/**
 * Chat messages in Black Mesa cannot exceed 255 (SAY_LENGTH) bytes. Therefore, if this functions receives a message 
 * longer than 255 bytes, it'll split it into multiple chunks and print each chunk separately.
 */
void SplitChatMessage(char[] message){
    int messageParts = ReplaceString(message, strlen(message), "\n", "\n") + 1; // this is really dumb, but this was the most efficient way we found to get the amount of line breaks
    PrintToServer("MessageParts: %i", messageParts);
    char[][] buffer = new char[messageParts][SAY_LENGTH];
    ExplodeString(message, "\n", buffer, messageParts, SAY_LENGTH, true); // Create a substring for each "\n"
    char[][] tmpMessage = new char[messageParts][SAY_LENGTH];
    int splits = 0;
    for (int i = 0; i < messageParts; i++) {
        PrintToServer("Split %i length: %i, Buffer %i length: %i", splits, strlen(tmpMessage[splits]), i, strlen(buffer[i])); // For debugging purposes only. Remove later.

        // if adding the next substring in the buffer to tmpMessage exceeds "SAY_LENGTH", create a new split
        // The "+ 1" is there because a linebreak ("\n") is also added at the end of each substring.
        if ((strlen(tmpMessage[splits]) + strlen(buffer[i]) + 1) > SAY_LENGTH){ 
            splits += 1;
        }
        if (i > 0){
            StrCat(tmpMessage[splits], SAY_LENGTH, "\n"); // add a line break
        }
        StrCat(tmpMessage[splits], SAY_LENGTH, buffer[i]); // concatenate the substring into tmpMessage
    }
    PrintToServer("Splits: %i", splits);
    for(int i = 0; i <= splits; i++){
        PrintToServer("Split %i length: %i", i, strlen(tmpMessage[i])); // For debugging purposes only. Remove later.
        PrintToChatAll("%s", tmpMessage[i]);
        PrintToServer("%s", tmpMessage[i]); // since Black Mesa doesn't really have a chat history and chat messages are ephemeral, messages are also printed to the console. 
    }
}

/**
 * Function to handle the received datapackage from GetDataPackage
 */

void Ap_S2C_DataPackage(char[] command){
    JSONObject cmdObj = JSON.Parse(command);
    JSONObject data = cmdObj.Get("data");
    JSONObject gameData = data.Get("games");
    if(gameData.HasKey("Black Mesa")){
        JSONObject blackMesaData = gameData.Get("Black Mesa");
        itemNameToId = blackMesaData.Get("item_name_to_id");
        locationNameToId = blackMesaData.Get("location_name_to_id");
    }
    delete data;
    delete cmdObj;
}