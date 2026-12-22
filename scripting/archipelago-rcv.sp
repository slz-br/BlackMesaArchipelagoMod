/**
 * The functions in this file are meant to handle receiving S2C Packets from Archipelago
 */

#if defined ARCHIPELAGO_RCV
    #endinput
#endif
#define ARCHIPELAGO_RCV
#include <sourcemod>
#include <websocket>
#include "archipelago-send.sp"

#pragma semicolon 1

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
