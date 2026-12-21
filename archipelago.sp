#include <sourcemod>
#include <websocket>
#include <json>
#define ADDRESS_LENGTH 80
#define SLOT_LENGTH 16
#define PWD_LENGTH 16
#define CMD_LENGTH 20
#define CMD_COUNT 10
#define KEY_LENGTH 20

public Plugin myinfo =
{
	name = "Black Mesa Archipelago",
	author = "Ianthina, Slz",
	description = "Adds archipelago to Black Mesa",
	version = SOURCEMOD_VERSION,
	url = "https://github.com/slz-br/BlackMesaArchipelagoMod/"
};

StringMap command_map;
Function command_f[CMD_COUNT];


public void OnPluginStart(){
    RegConsoleCmd("ap_connect", ap_connect);
    command_map = new StringMap();
    command_map.SetValue("RoomInfo", 0);
    command_f[0] = ap_roominfo;
}

WebSocket g_apws;
char address[ADDRESS_LENGTH];
char slot[SLOT_LENGTH];
char pwd[PWD_LENGTH];

public Action:ap_connect(client, argc){
    if(argc < 2){
        ReplyToCommand(client, "[AP] Usage: ap_connect <address> <slot> [password]\nConnect to the given Archipelago server with the given slot and password.");
        return Plugin_Handled;
    }
    char addr[ADDRESS_LENGTH];
    GetCmdArg(1, addr, ADDRESS_LENGTH);
    Format(address, ADDRESS_LENGTH, "ws://%s", addr);
    GetCmdArg(2, slot, SLOT_LENGTH);
    if(argc >= 3){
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

void ap_roominfo(char[] command){
    // JSONObject cmdObj = JSON.Parse(command);
    // JSONObject version = cmdObj.Get("version");
    // int major_version = version.GetInt("major");
    // int minor_version = version.GetInt("minor");
    // int build = version.GetInt("build");
    // PrintToServer("Connected to Archipelago server at %s [Version %i.%i.%i], authenticating...", address, major_version, minor_version, build);
    PrintToServer("Hello, world!")
}

void ap_printjson(char[] command){
    JSONObject cmdJSON = JSON.Parse(command);

}

void onMessage(WebSocket ws, const JSON message, int wireSize)
{
    char[] buffer = new char[wireSize];
    message.ToString(buffer,wireSize);
    PrintToServer("msg: %s, size: %d", buffer, wireSize);
    //Archipelago Protocol sends arrays with objects in them, if it is not an array, we are likely not talking to archipelago.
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
        obj.GetString("cmd", cmd, CMD_LENGTH);
        if(command_map.ContainsKey(cmd)){
            int cmd_idx;
            command_map.GetValue(cmd, cmd_idx);
            char[] cmd_str = new char[wireSize];
            obj.ToString(cmd_str, wireSize);
            Call_StartFunction(null, command_f[cmd_idx]);
            Call_PushString(cmd_str);
            Call_Finish();
        }
        delete value;
    }
    delete iter;
    return;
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

