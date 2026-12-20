;
; ------------------------------------------------------------
;
;   PureBasic - WebView example file
;
;    (c) 2024 - Fantaisie Software
;
; ------------------------------------------------------------
;

Procedure IncrementCallback(JsonParameters$)
  Static Count
  
  Debug #PB_Compiler_Procedure +": " + JsonParameters$
  
  Count + 1
  ProcedureReturn UTF8(~"{ \"count\": "+Str(Count)+ "}")
EndProcedure

Procedure ComputeCallback(JsonParameters$)
  Protected Json, JsonRoot, Result
  
  Debug #PB_Compiler_Procedure +": " + JsonParameters$
  
  Dim Parameters(0)
  
  ; Extract the parameters from the JSON
  Json = ParseJSON(#PB_Any, JsonParameters$)
  If Json
    JsonRoot = JSONValue(Json)
    If JSONType(JsonRoot) = #PB_JSON_Array
      ExtractJSONArray(JsonRoot, Parameters())
      If ArraySize(Parameters()) >= 1
        Debug "Parameter 1: " + Parameters(0)
        Debug "Parameter 2: " + Parameters(1)
        Result = Parameters(0) + Parameters(1)
      EndIf
    EndIf
    FreeJSON(Json)
  EndIf
    
  ProcedureReturn UTF8(Str(Result))
EndProcedure

OpenWindow(0, 100, 100, 400, 400, "Hello", #PB_Window_SystemMenu | #PB_Window_Invisible)

WebViewGadget(0, 0, 0, 400, 400)
SetGadgetText(0, "file://" + #PB_Compiler_Home + "examples/sources/Data/WebView/webview.html")
  
BindWebViewCallback(0, "increment", @IncrementCallback())
BindWebViewCallback(0, "compute", @ComputeCallback())

; Show the window once the webview has been fully loaded
HideWindow(0, #False)

Repeat 
  Event = WaitWindowEvent()
Until Event = #PB_Event_CloseWindow
