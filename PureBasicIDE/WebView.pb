; --------------------------------------------------------------------------------------------
;  Copyright (c) Fantaisie Software. All rights reserved.
;  Dual licensed under the GPL and Fantaisie Software licenses.
;  See LICENSE and LICENSE-FANTAISIE in the project root for license information.
; --------------------------------------------------------------------------------------------

Structure WebViewBaseParameter
  command.i
EndStructure

Structure WebViewInitParameter Extends WebViewBaseParameter
  filename.s
  sourcePath.s
  List includes.s()
EndStructure

Structure WebViewErrorParameter Extends WebViewBaseParameter
  lineId.i
  text.s
EndStructure

Structure WebViewWarningParameter Extends WebViewBaseParameter
  lineId.i
  text.s
EndStructure

Structure WebViewDebugParameter Extends WebViewBaseParameter
  text.s
EndStructure


Structure WebViewControlDebugOutputParameter Extends WebViewBaseParameter
  value.i
  filename.s
EndStructure

Structure WebViewMessage
  JsonParameters$
  TimeStamp.i
EndStructure



; Settings here are also in Global variables because they are needed elsewhere

Procedure WebView_ProcessMessage(JsonParameters$, TimeStamp)
  Protected Json, JsonRoot, ParameterJSON, BaseParameter.WebViewBaseParameter, InitParameter.WebViewInitParameter
  Protected IncludeLength, *NewBuffer, *Output, ErrorParameter.WebViewErrorParameter
  Protected WarningParameter.WebViewWarningParameter, DebugParameter.WebViewDebugParameter
  Protected ControlDebugOutputParameter.WebViewControlDebugOutputParameter
  
  Debug JsonParameters$
  
  If *WebViewDebugger = 0
    ProcedureReturn
  EndIf
  
  ; The callback always returns an array of parameters. In our case, we always have only one parameter, with a specific object
  ;
  Json = ParseJSON(#PB_Any, JsonParameters$)
  If Json = 0
    ProcedureReturn
  EndIf
  
  JsonRoot = JSONValue(Json)
  If JSONType(JsonRoot) <> #PB_JSON_Array Or JSONArraySize(JsonRoot) = 0
    FreeJSON(Json)
    ProcedureReturn
  EndIf
  
  ; Get the first element of the parameter array
  ParameterJSON = GetJSONElement(JsonRoot, 0)
  If JSONType(ParameterJSON) <> #PB_JSON_Object
    FreeJSON(Json)
    ProcedureReturn
  EndIf
  
  ; Get the base parameter, common to all commands
  ExtractJSONStructure(ParameterJSON, @BaseParameter.WebViewBaseParameter, WebViewBaseParameter)
  
  Debug BaseParameter\command
  
  ; Update the debugger structure
  *WebViewDebugger\Command\Command = BaseParameter\command
  *WebViewDebugger\Command\TimeStamp = TimeStamp
    
  Select BaseParameter\command
      
    Case #COMMAND_Init ; Init
      
      ; Map the JSON to a PB structure
      ;
      ExtractJSONStructure(ParameterJSON, @InitParameter.WebViewInitParameter, WebViewInitParameter)
      Debug "****** Init"
      
      Debug "filename: "+ InitParameter\filename
      Debug "sourcePath: "+ InitParameter\sourcePath
      Debug "ListSize " + ListSize(InitParameter\Includes())
      ForEach InitParameter\Includes()
        Debug InitParameter\Includes()
      Next
      
      ; Map to the internal IDE debugger structure format, so we can reuse most of the code for the debugger
      ; It's a bit complex as it was though for native PureBasic executable 
      ;
      *WebViewDebugger\FileName$ = InitParameter\filename
      *WebViewDebugger\NbIncludedFiles = ListSize(InitParameter\includes())
      
      ; Calc the exact needed UTF-8 byte size. The buffer contains the source path, the main filename and all included files as UTF-8
      IncludeLength = StringByteLength(InitParameter\sourcePath, #PB_UTF8) + 1
      IncludeLength + StringByteLength(InitParameter\filename, #PB_UTF8) + 1
      
      ForEach InitParameter\Includes()
        IncludeLength + StringByteLength(InitParameter\Includes(), #PB_UTF8) + 1 ; Include the null terminated char
      Next
      
      *NewBuffer = ReAllocateMemory(*WebViewDebugger\IncludedFiles, IncludeLength)
      If *NewBuffer
        *WebViewDebugger\IncludedFiles = *NewBuffer
        *Output = *NewBuffer
        
        ; Write the source path as UTF-8 in the buffer
        *Output + PokeS(*Output, InitParameter\sourcePath, -1, #PB_UTF8) + 1
        
        ; Write the main filename as UTF-8 in the buffer
        *Output + PokeS(*Output, InitParameter\filename, -1, #PB_UTF8) + 1
        
        ; Write the includes as UTF-8 in the buffer
        ForEach InitParameter\Includes()
          *Output + PokeS(*Output, InitParameter\Includes(), -1, #PB_UTF8) + 1
        Next
      Else
        *WebViewDebugger\NbIncludedFiles = 0
      EndIf
      
      ; Close any previous window before launching a new one
      ;
      If IsWindow(*WebViewDebugger\Windows[#DEBUGGER_WINDOW_Debug])
        CloseWindow(*WebViewDebugger\Windows[#DEBUGGER_WINDOW_Debug])
      EndIf
      
      ; The output window is always created
      CreateDebugWindow(*WebViewDebugger)
      
    Case #COMMAND_Error
      
      ; Map the JSON To a PB Structure
      ;
      ExtractJSONStructure(ParameterJSON, @ErrorParameter.WebViewErrorParameter, WebViewErrorParameter)
      Debug "****** Error"
      
      ; Map to the internal IDE debugger structure format, so we can reuse most of the code for the debugger
      ;
      *WebViewDebugger\Command\Value1 = ErrorParameter\lineId
      *WebViewDebugger\CommandData = UTF8(ErrorParameter\text)
      If *WebViewDebugger\CommandData
        DebuggerCallback(*WebViewDebugger)
      EndIf
      
    Case #COMMAND_Warning
      
      ; Map the JSON To a PB Structure
      ;
      ExtractJSONStructure(ParameterJSON, @WarningParameter.WebViewWarningParameter, WebViewWarningParameter)
      Debug "****** Warning"
      
      ; Map to the internal IDE debugger structure format, so we can reuse most of the code for the debugger
      ;
      *WebViewDebugger\Command\Value1 = WarningParameter\lineId
      *WebViewDebugger\CommandData = UTF8(WarningParameter\text)
      If *WebViewDebugger\CommandData
        DebuggerCallback(*WebViewDebugger)
      EndIf
      
            
    Case #COMMAND_Debug
      
      ; Map the JSON To a PB Structure
      ;
      ExtractJSONStructure(ParameterJSON, @DebugParameter.WebViewDebugParameter, WebViewDebugParameter)
      Debug "****** Debug"
      Debug DebugParameter\text
      
      *WebViewDebugger\IsDebugMessage = #True
      *WebViewDebugger\DebugMessage$ = DebugParameter\text
      UpdateDebugOutputWindow(*WebViewDebugger)
      
      ; show the debug window if needed.
      ; Activating a window processes some events, so the WebView callback can be called again here. The queue in
      ; WebView_Callback() keeps the messages in order: https://forums.spiderbasic.com/viewtopic.php?t=2675
      ;
      If *WebViewDebugger\OutputFirstVisible
        OpenDebugWindow(*WebViewDebugger, #True)
      EndIf
      
    Case #COMMAND_ControlDebugOutput
      
      ; Map the JSON To a PB Structure
      ;
      ExtractJSONStructure(ParameterJSON, @ControlDebugOutputParameter.WebViewControlDebugOutputParameter, WebViewControlDebugOutputParameter)
      Debug "****** ControlDebugOutput"
      Debug ControlDebugOutputParameter\value
      
      *WebViewDebugger\Command\Value1 = ControlDebugOutputParameter\value
      
      ; Use a dynamic allocated memory for 'CommandData' as it is freed below
      If ControlDebugOutputParameter\filename <> ""
        *WebViewDebugger\CommandData = AllocateMemory((Len(ControlDebugOutputParameter\filename)+1)*SizeOf(Character))
        If *WebViewDebugger\CommandData
          PokeS(*WebViewDebugger\CommandData, ControlDebugOutputParameter\filename)
          *WebViewDebugger\Command\DataSize = Len(ControlDebugOutputParameter\filename)
        Else
          *WebViewDebugger\Command\DataSize = 0
        EndIf
      Else
        *WebViewDebugger\Command\DataSize = 0
      EndIf
      
      DebugOutput_DebuggerEvent(*WebViewDebugger)
     
  EndSelect
  
  FreeJSON(Json)
  
  ; There is no 'Communication' object, so Debugger_ProcessIncomingCommands() doesn't free it
  ;
  If *WebViewDebugger\CommandData
    FreeMemory(*WebViewDebugger\CommandData)
    *WebViewDebugger\CommandData = 0
  EndIf
  
EndProcedure


; Processing a message can process events (CloseWindow(), activating a window, a requester...), which
; calls this callback again before the previous message is done. On Linux, a 'Debug' received while
; #COMMAND_Init was closing the previous debug window was added to its destroyed gadget and crashed the IDE.
; So the messages are queued, and processed one after the other, in order.
;
Procedure WebView_Callback(JsonParameters$)
  Static NewList Messages.WebViewMessage()
  Static IsProcessing
  Protected Message.WebViewMessage
  
  LastElement(Messages())
  AddElement(Messages())
  Messages()\JsonParameters$ = JsonParameters$
  Messages()\TimeStamp       = Date() ; when the message arrived, as it can wait in the queue
  
  If IsProcessing = #False
    IsProcessing = #True
    
    While FirstElement(Messages())
      Message = Messages()
      DeleteElement(Messages())
      WebView_ProcessMessage(Message\JsonParameters$, Message\TimeStamp)
    Wend
    
    IsProcessing = #False
  EndIf
  
  ProcedureReturn UTF8("")
EndProcedure



Procedure WebView_CreateFunction(*Entry.ToolsPanelEntry)
  
  StringGadget(#GADGET_WebView_Url, 4, 4, 0, 25, "", #PB_String_ReadOnly)
  ButtonImageGadget(#GADGET_WebView_OpenBrowser, 0, 4, 25, 25, ImageID(#IMAGE_WebView_OpenBrowser))
  
  If WebViewGadget(#GADGET_WebView_WebView, 0, 33, 0, 0, #PB_WebView_Debug)
    BindWebViewCallback(#GADGET_WebView_WebView, "spiderDebug", @WebView_Callback())
    WebViewOpen = #True
  EndIf
EndProcedure

Procedure WebView_DestroyFunction(*Entry.ToolsPanelEntry)
  
  If IsGadget(#GADGET_WebView_WebView)
    UnbindWebViewCallback(#GADGET_WebView_WebView, "spiderDebug")
  EndIf
  WebViewOpen = #False
EndProcedure


Procedure WebView_ResizeHandler(*Entry.ToolsPanelEntry, PanelWidth, PanelHeight)
  Protected UrlWidth, WebViewHeight
  
  If IsGadget(#GADGET_WebView_Url)
    UrlWidth = PanelWidth - 35
    If UrlWidth < 0 : UrlWidth = 0 : EndIf
    ResizeGadget(#GADGET_WebView_Url, #PB_Ignore, #PB_Ignore, UrlWidth, #PB_Ignore)
  EndIf
  
  If IsGadget(#GADGET_WebView_OpenBrowser)
    ResizeGadget(#GADGET_WebView_OpenBrowser, PanelWidth - 27, #PB_Ignore, #PB_Ignore, #PB_Ignore)
  EndIf
  
  If IsGadget(#GADGET_WebView_WebView)
    If PanelWidth < 0 : PanelWidth = 0 : EndIf
    WebViewHeight = PanelHeight - GadgetY(#GADGET_WebView_WebView)
    If WebViewHeight < 0 : WebViewHeight = 0 : EndIf
    ResizeGadget(#GADGET_WebView_WebView, #PB_Ignore, #PB_Ignore, PanelWidth, WebViewHeight)
  EndIf
  
EndProcedure

Procedure WebView_EventHandler(*Entry.ToolsPanelEntry, EventGadgetID)
  
  Select EventGadgetID
    Case #GADGET_WebView_OpenBrowser
      If IsGadget(#GADGET_WebView_Url)
        OpenSpiderWebBrowser(GetGadgetText(#GADGET_WebView_Url))
      EndIf
  EndSelect

EndProcedure


Procedure WebView_PreferenceStart(*Entry.ToolsPanelEntry)
EndProcedure


Procedure WebView_PreferenceApply(*Entry.ToolsPanelEntry)
EndProcedure


Procedure WebView_PreferenceCreate(*Entry.ToolsPanelEntry)
EndProcedure


Procedure WebView_PreferenceDestroy(*Entry.ToolsPanelEntry)
EndProcedure


Procedure WebView_PreferenceEvents(*Entry.ToolsPanelEntry, EventGadgetID)
EndProcedure


Procedure WebView_PreferenceChanged(*Entry.ToolsPanelEntry, IsConfigOpen)
EndProcedure

Procedure SetWebViewUrl(Url$)
  If Url$ <> ""
    ActivateTool("WebView")
  ElseIf WebViewOpen = #False
    ProcedureReturn
  EndIf
  
  If IsGadget(#GADGET_WebView_Url)
    SetGadgetText(#GADGET_WebView_Url, Url$)
  EndIf
  
  If IsGadget(#GADGET_WebView_WebView)
    SetGadgetText(#GADGET_WebView_WebView, Url$)
    If Url$ <> ""
      SetActiveGadget(#GADGET_WebView_WebView)
    EndIf
  EndIf
EndProcedure


Procedure OpenSpiderWebBrowser(Url$)
  
  If Url$ = ""
    ProcedureReturn
  EndIf
  
  CompilerIf #CompileWindows
    If OptionWebBrowser$
      RunProgram(OptionWebBrowser$, Url$, "")
    Else
      RunProgram(Url$) ; Will launch the default browser
    EndIf
    
  CompilerElseIf #CompileLinux
    If OptionWebBrowser$
      RunProgram(OptionWebBrowser$, Url$, "")
    Else
      RunProgram("xdg-open", Url$, "") ; Will launch the default browser
    EndIf
    
  CompilerElseIf #CompileMac
    If OptionWebBrowser$
      RunProgram("open", "-a " + #DQUOTE$ + OptionWebBrowser$ + #DQUOTE$ + " " + #DQUOTE$ + Url$ + #DQUOTE$, "")
    Else
      RunProgram("open", #DQUOTE$ + Url$ + #DQUOTE$, "") ; Will launch the default browser
    EndIf
  CompilerEndIf
  
EndProcedure



;- Initialisation code
; This will make this Tool available to the editor
;
Define WebView_VT.ToolsPanelFunctions

WebView_VT\CreateFunction      = @WebView_CreateFunction()
WebView_VT\DestroyFunction     = @WebView_DestroyFunction()
WebView_VT\ResizeHandler       = @WebView_ResizeHandler()
WebView_VT\EventHandler        = @WebView_EventHandler()
WebView_VT\PreferenceStart     = @WebView_PreferenceStart()
WebView_VT\PreferenceApply     = @WebView_PreferenceApply()
WebView_VT\PreferenceCreate    = @WebView_PreferenceCreate()
WebView_VT\PreferenceDestroy   = @WebView_PreferenceDestroy()
WebView_VT\PreferenceEvents    = @WebView_PreferenceEvents()
WebView_VT\PreferenceChanged   = @WebView_PreferenceChanged()


AddElement(AvailablePanelTools())

AvailablePanelTools()\FunctionsVT          = @WebView_VT
AvailablePanelTools()\NeedPreferences      = 0 ; the one setting is stored in the global section
AvailablePanelTools()\NeedConfiguration    = 0
AvailablePanelTools()\PreferencesWidth     = 320
AvailablePanelTools()\PreferencesHeight    = 80
AvailablePanelTools()\NeedDestroyFunction  = 1
AvailablePanelTools()\ToolID$              = "WebView"
AvailablePanelTools()\PanelTitle$          = "WebViewShort"
AvailablePanelTools()\ToolName$            = "WebViewLong"
AvailablePanelTools()\PanelTabOrder        = 5

