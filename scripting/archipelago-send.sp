/**
 * The functions in this file are meant to send C2S Packets to the Archipelago Server
 */

#if defined ARCHIPELAGO_SEND
    #endinput
#endif
#define ARCHIPELAGO_SEND
#include <sourcemod>
#include <websocket>
#include "archipelago.sp"

#pragma semicolon 1

/**
 * Sends a Connect Packet to Archipelago
 */
void ap_c2s_connect(){
    JSONArray packet = new JSONArray();
    JSONObject command = new JSONObject();
    command.SetString("cmd", "Connect");
    char uuid[36];
    get_or_create_uuid(uuid);
    command.SetString("uuid",uuid);
    packet.Push(command);
    g_apws.WriteJSON();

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