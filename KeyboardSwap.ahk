; Magic Keyboard for Windows. Needs AutoHotkey v1.1.
; Swaps Command and Option, adds key bindings, and shows the battery level.
; Everything is set from the tray icon: click it, then choose Settings.
#NoEnv
#SingleInstance Force
#UseHook
#MaxHotkeysPerInterval 200
SendMode Input
SetBatchLines, -1

global ini := A_ScriptDir . "\KeyboardSwap.ini"
global shortcut := A_Startup . "\KeyboardSwap.lnk"
global swap, autostart, devId, devName, onlyThis, warnHigh, warnLow, waited := 0
global battery := "", connected := false, kbActive := false
global devices := {}, warnedAt := 0, batteryItem := "Battery"
global detecting := false, detectedPath := ""
global actions := [], actionById := {}, rows := [], bound := {}, boundUp := {}, held := {}
global panel := {}, hPanel := 0, clickX := 0, clickY := 0, ui := {open: false}

DefineActions()
LoadSettings()
DarkMode()
RefreshDevice()
kbActive := connected                ; assume the chosen keyboard until another one types

Menu, Tray, NoStandard
Menu, Tray, Add, %batteryItem%, ShowBattery
Menu, Tray, Add
Menu, Tray, Add, Swap Command/Option, ToggleSwap
Menu, Tray, Add, Start with Windows, ToggleAutostart
Menu, Tray, Add, Settings, OpenSettings
Menu, Tray, Add
Menu, Tray, Add, Exit, Quit
OnMessage(0x404, "TrayClick")        ; left-click opens the panel, right-click the plain menu

ApplyKeys()
PanelInit()
UpdateTray()

; Ask Windows to say which keyboard each key press came from
VarSetCapacity(rid, 8 + A_PtrSize, 0)
NumPut(1, rid, 0, "UShort"), NumPut(6, rid, 2, "UShort")
NumPut(0x100, rid, 4, "UInt"), NumPut(A_ScriptHwnd, rid, 8, "Ptr")
if !DllCall("RegisterRawInputDevices", "Ptr", &rid, "UInt", 1, "UInt", 8 + A_PtrSize)
    MsgBox, 48, Magic Keyboard, Could not detect which keyboard is in use.
OnMessage(0xFF, "OnRawInput")
SetTimer, CheckBattery, 600000
if (!connected)
    SetTimer, WaitForKeyboard, 2000
LowBatteryNotice()
ApplyAutostart()
return

; ---------- Commands ----------
ToggleSwap:
    ; Let go of all modifiers first so none gets stuck when the mapping changes
    KeyWait, LWin
    KeyWait, RWin
    KeyWait, LAlt
    KeyWait, RAlt
    swap := !swap
    IniWrite, % swap ? 1 : 0, %ini%, Settings, Swap
    UpdateTray()
    PanelAnimate()
    Tip("Command/Option swap: " . (swap ? "ON" : "OFF"))
return

ToggleAutostart:
    autostart := !autostart
    IniWrite, % autostart ? 1 : 0, %ini%, Settings, Autostart
    ApplyAutostart()
    PanelAnimate()
return

ShowBattery:
    RefreshDevice()
    UpdateTray()
    Tip("Keyboard battery: " . BatteryText())
return

CheckBattery:
    RefreshDevice()
    UpdateTray()
    LowBatteryNotice()
return

; At sign-in the script can be ready before a Bluetooth keyboard is, so look again for five minutes
WaitForKeyboard:
    waited += 1
    typed := devices.Count() > 0     ; if something was typed, that already decided which keyboard is active
    before := devices
    RefreshDevice()
    if (!connected)
        devices := before
    if (connected || waited >= 150)
        SetTimer, WaitForKeyboard, Off
    if (connected) {
        if (!typed)
            kbActive := true
        UpdateTray()
        LowBatteryNotice()
    }
return

; Runs just after the panel opens, so reading the battery never delays it
PanelRefresh:
    RefreshDevice()
    UpdateTray()
    PanelDraw()
return

OpenPanel:
    PanelShow()
return

OpenSettings:
    SettingsOpen()
return

HideTip:
    ToolTip
return

Quit:
ExitApp

; ---------- Settings file ----------
DefineActions() {
    ; id, name in the list, kind, output
    ; "key" is held like a real key, "send" is sent once, "do" runs a command above
    list := [["None", "Leave as is", "", ""]
        , ["PrintScreen", "Print Screen", "key", "PrintScreen"]
        , ["ScrollLock", "Scroll Lock", "key", "ScrollLock"]
        , ["PauseBreak", "Pause / Break", "key", "vk13sc045"]
        , ["Insert", "Insert", "key", "Insert"]
        , ["Delete", "Delete", "key", "Delete"]
        , ["PlayPause", "Media play / pause", "key", "Media_Play_Pause"]
        , ["NextTrack", "Next track", "key", "Media_Next"]
        , ["PreviousTrack", "Previous track", "key", "Media_Prev"]
        , ["VolumeDown", "Volume down", "key", "Volume_Down"]
        , ["VolumeUp", "Volume up", "key", "Volume_Up"]
        , ["Mute", "Mute", "key", "Volume_Mute"]
        , ["Snip", "Screenshot tool", "send", "#+s"]
        , ["TaskView", "Task View", "send", "#{Tab}"]
        , ["Calculator", "Calculator", "key", "Launch_App2"]
        , ["ToggleSwap", "Command/Option swap on/off", "do", "ToggleSwap"]
        , ["ShowBattery", "Show battery", "do", "ShowBattery"]
        , ["Custom", "Custom shortcut...", "custom", ""]]
    for i, a in list {
        actions.Push({id: a[1], name: a[2], kind: a[3], out: a[4]})
        actionById[a[1]] := i
    }
}

DefaultRows() {
    list := [["F13", "F13", "F13", "PrintScreen"]
        , ["F14", "F14", "F14", "ScrollLock"]
        , ["F15", "F15", "F15", "PauseBreak"]
        , ["F16", "F16", "F16", "ToggleSwap"]
        , ["ShiftF16", "Shift + F16", "+F16", "ShowBattery"]
        , ["F17", "F17", "F17", "PlayPause"]
        , ["F18", "F18", "F18", "VolumeDown"]
        , ["F19", "F19", "F19", "VolumeUp"]
        , ["NumpadEqual", "Numpad =", "SC059", "Insert"]
        , ["Extra1", "", "", "None"], ["Extra2", "", "", "None"], ["Extra3", "", "", "None"]]
    out := []
    for i, r in list
        out.Push({id: r[1], label: r[2], trigger: r[3], action: r[4], custom: "", extra: r[2] = ""})
    return out
}

LoadSettings() {
    swap := Setting("Settings", "Swap", 1) != 0
    autostart := Setting("Settings", "Autostart", 1) != 0
    devId := Setting("Settings", "Device", "auto")
    devName := Setting("Settings", "DeviceName", "")
    onlyThis := Setting("Settings", "KeysOnlyOnThisKeyboard", 0) != 0
    warnHigh := Setting("Settings", "WarnAt", 10) + 0
    warnLow := Setting("Settings", "WarnAgainAt", 5) + 0
    rows := DefaultRows()
    for i, r in rows {
        r.action := Setting("Keys", r.id, r.action)
        if !actionById.HasKey(r.action)
            r.action := "None"
        r.custom := Setting("Custom", r.id, "")
        if (r.extra)
            r.trigger := Setting("Triggers", r.id, "")
    }
}

Setting(section, name, default) {
    IniRead, v, %ini%, %section%, %name%, %A_Space%
    return v = "" ? default : v
}

SaveSettings() {
    IniWrite, %devId%, %ini%, Settings, Device
    IniWrite, %devName%, %ini%, Settings, DeviceName
    IniWrite, % onlyThis ? 1 : 0, %ini%, Settings, KeysOnlyOnThisKeyboard
    IniWrite, %warnHigh%, %ini%, Settings, WarnAt
    IniWrite, %warnLow%, %ini%, Settings, WarnAgainAt
    for i, r in rows {
        IniWrite, % r.action, %ini%, Keys, % r.id
        IniWrite, % r.custom, %ini%, Custom, % r.id
        if (r.extra)
            IniWrite, % r.trigger, %ini%, Triggers, % r.id
    }
}

; ---------- Key bindings ----------
; Keys are stored as modifiers (^ + ! #) followed by a key name, for example ^+F5
SplitKey(k, ByRef mods, ByRef name) {
    RegExMatch(k, "O)^([\^+!#]*)(.+)$", m)
    mods := m.Value(1), name := m.Value(2)
}

KeyLabel(k) {
    if (k = "")
        return ""
    SplitKey(k, mods, name)
    out := (InStr(mods, "^") ? "Ctrl + " : "") . (InStr(mods, "#") ? "Win + " : "")
    out .= (InStr(mods, "!") ? "Alt + " : "") . (InStr(mods, "+") ? "Shift + " : "")
    if (StrLen(name) = 1)
        StringUpper, name, name
    return out . name
}

UnbindKeys() {
    Hotkey, If, BindingActive()
    for name in bound
        Hotkey, %name%, Off, UseErrorLevel
    for name in boundUp
        Hotkey, %name%, Off, UseErrorLevel
    Hotkey, If
    bound := {}, boundUp := {}, held := {}
}

ApplyKeys() {
    UnbindKeys()
    Hotkey, If, BindingActive()
    for i, r in rows {
        if (r.trigger = "" || r.action = "None" || (r.action = "Custom" && r.custom = ""))
            continue
        SplitKey(r.trigger, mods, name)
        down := mods = "" ? "$*" . name : "$" . mods . name
        Hotkey, %down%, OnKeyDown, On UseErrorLevel
        if (ErrorLevel)
            continue
        bound[down] := {key: name, mods: mods, action: actions[actionById[r.action]], custom: r.custom}
        if (mods = "") {
            up := "$*" . name . " up"
            Hotkey, %up%, OnKeyUp, On UseErrorLevel
            boundUp[up] := name
        }
    }
    Hotkey, If
}

OnKeyDown() {
    b := bound[A_ThisHotkey]
    if !IsObject(b)
        return
    a := b.action, name := b.key
    if (a.kind = "key" && b.mods = "") {
        k := a.out, held[name] := k
        Send, % "{Blind}{" . k . " down}"
        return
    }
    if (b.mods = "") {
        if (held[name] != "")        ; the key is just repeating
            return
        held[name] := "-"
    }
    if (a.kind = "key")
        Send, % "{" . a.out . "}"
    else if (a.kind = "send")
        Send, % a.out
    else if (a.kind = "custom") {
        SplitKey(b.custom, mods, key)
        Send, % mods . "{" . key . "}"
    } else if (a.kind = "do") {
        command := a.out
        Gosub, %command%
    }
    if (b.mods != "")                ; ignore repeats until the key is let go
        KeyWait, %name%
}

OnKeyUp() {
    name := boundUp[A_ThisHotkey]
    k := held[name]
    held.Delete(name)
    if (k != "" && k != "-")
        Send, % "{Blind}{" . k . " up}"
}

; Wait for one key press, with its modifiers. Returns "" if cancelled with Esc or left for 8 seconds.
RecordKey() {
    UnbindKeys()
    skip := {16: 1, 17: 1, 18: 1, 91: 1, 92: 1, 160: 1, 161: 1, 162: 1, 163: 1, 164: 1, 165: 1, 231: 1, 232: 1}
    ends := ""
    Loop, 247 {
        vk := A_Index + 7
        if !skip.HasKey(vk)
            ends .= "{vk" . Format("{:02X}", vk) . "}"
    }
    Input, typed, T8, %ends%
    result := ErrorLevel
    mods := (GetKeyState("Ctrl") ? "^" : "") . (GetKeyState("Shift") ? "+" : "") . (GetKeyState("Alt") ? "!" : "")
    mods .= GetKeyState("LWin") || GetKeyState("RWin") ? "#" : ""
    if (InStr(mods, "#") || InStr(mods, "!"))
        Send, {Blind}{vkE8}          ; keeps the Start menu or menu bar from opening
    ApplyKeys()
    if (SubStr(result, 1, 7) != "EndKey:")
        return ""
    name := GetKeyName(SubStr(result, 8))
    if (name = "" || (name = "Escape" && mods = ""))
        return ""
    return mods . name
}

; ---------- Tray ----------
Tip(text) {
    if (panel.open)                  ; the panel already shows the change
        return
    ToolTip, %text%
    SetTimer, HideTip, -1500
}

BatteryText() {
    return !connected ? "not connected" : battery = "" ? "not available" : battery . "%"
}

TrayClick(wParam, lParam) {
    if (lParam = 0x202) {            ; left button released
        VarSetCapacity(pt, 8, 0)
        DllCall("GetCursorPos", "Ptr", &pt)
        clickX := NumGet(pt, 0, "Int"), clickY := NumGet(pt, 4, "Int")
        SetTimer, OpenPanel, -1
        return 0
    }
}

UpdateTray() {
    newItem := "Battery: " . BatteryText()
    if (newItem != batteryItem) {
        Menu, Tray, Rename, %batteryItem%, %newItem%
        batteryItem := newItem
    }
    Menu, Tray, % swap ? "Check" : "Uncheck", Swap Command/Option
    icon := A_ScriptDir . (swap ? "\on.ico" : "\off.ico")
    if FileExist(icon)
        Menu, Tray, Icon, %icon%
    Menu, Tray, Tip, % "Keyboard battery: " . BatteryText() . "`nCommand/Option swap: " . (swap ? "ON" : "OFF")
}

; A sign-in task starts right away, while Windows opens the Startup folder only after every other startup app.
; The Startup folder is still used if the task can't be made.
ApplyAutostart() {
    done := StartupTask(autostart)
    if (autostart && !done)
        FileCreateShortcut, %A_ScriptFullPath%, %shortcut%, %A_ScriptDir%,, Magic Keyboard for Windows, %A_ScriptDir%\on.ico
    else if FileExist(shortcut)
        FileDelete, %shortcut%
    Menu, Tray, % autostart ? "Check" : "Uncheck", Start with Windows
}

; Adds or removes the sign-in task. Returns true if it worked.
StartupTask(on) {
    name := "Magic Keyboard for Windows", args := """" . A_ScriptFullPath . """"
    try {
        service := ComObjCreate("Schedule.Service")
        service.Connect()
        folder := service.GetFolder("\")
        task := ""
        try task := folder.GetTask(name)
        if (!on) {
            if IsObject(task)
                folder.DeleteTask(name, 0)
            return true
        }
        if IsObject(task) {
            action := task.Definition.Actions.Item(1)
            if (task.Enabled && action.Path = A_AhkPath && action.Arguments = args)
                return true
        }
        EnvGet, domain, USERDOMAIN
        user := domain . "\" . A_UserName
        def := service.NewTask(0)
        def.RegistrationInfo.Description := "Starts Magic Keyboard for Windows when you sign in."
        def.Principal.UserId := user, def.Principal.LogonType := 3
        trigger := def.Triggers.Create(9)            ; at sign-in
        trigger.UserId := user
        action := def.Actions.Create(0)
        action.Path := A_AhkPath, action.Arguments := args, action.WorkingDirectory := A_ScriptDir
        opt := def.Settings
        opt.Priority := 4                            ; normal; tasks are otherwise slowed down
        opt.ExecutionTimeLimit := "PT0S"             ; never stop it
        opt.DisallowStartIfOnBatteries := false, opt.StopIfGoingOnBatteries := false
        folder.RegisterTaskDefinition(name, def, 6, , , 3)
        return true
    } catch
        return false
}

; Windows notification once at each battery level; starts over after charging
LowBatteryNotice() {
    if (battery = "")
        return
    if (battery > warnHigh + 2)
        warnedAt := 0
    level := battery <= warnLow ? 2 : battery <= warnHigh ? 1 : 0
    if (level > warnedAt) {
        warnedAt := level
        Notify(level = 2 ? "Battery almost empty" : "Battery low", battery . "% left. Plug it in to charge.")
    }
}

; Windows notification with our own name and icon instead of AutoHotkey's

Notify(title, text) {
    id := "KeyboardSwap.MagicKeyboard"
    key := "HKCU\Software\Classes\AppUserModelId\" . id
    RegWrite, REG_SZ, %key%, DisplayName, Magic Keyboard
    RegWrite, REG_SZ, %key%, IconUri, %A_ScriptDir%\on.png
    q := Chr(34)
    Run, % "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " . q . A_ScriptDir . "\Notify.ps1" . q . " -Title " . q . title . q . " -Text " . q . text . q . " -AppId " . id, , Hide UseErrorLevel
    if (ErrorLevel = "ERROR")
        TrayTip, %title%, %text%, , 2
}

; ---------- Keyboards ----------
; All connected raw input devices of one type (1 keyboards, 2 other HID), as [{handle, path}]
DeviceList(type) {
    list := [], count := 0, size := 2 * A_PtrSize
    DllCall("GetRawInputDeviceList", "Ptr", 0, "UInt*", count, "UInt", size)
    if (!count)
        return list
    VarSetCapacity(buf, count * size, 0)
    found := DllCall("GetRawInputDeviceList", "Ptr", &buf, "UInt*", count, "UInt", size, "Int")
    Loop, % Max(found, 0) {
        off := (A_Index - 1) * size
        if (NumGet(buf, off + A_PtrSize, "UInt") = type) {
            handle := NumGet(buf, off, "Ptr")
            list.Push({handle: handle, path: DevicePath(handle)})
        }
    }
    return list
}

DevicePath(handle) {
    n := 0
    DllCall("GetRawInputDeviceInfoW", "Ptr", handle, "UInt", 0x20000007, "Ptr", 0, "UInt*", n)
    if (!n)
        return ""
    VarSetCapacity(buf, n * 2 + 2, 0)
    DllCall("GetRawInputDeviceInfoW", "Ptr", handle, "UInt", 0x20000007, "Ptr", &buf, "UInt*", n)
    return StrGet(&buf, "UTF-16")
}

; The part of the path that names the model and stays the same between ports
DeviceIdOf(path) {
    if RegExMatch(path, "i)VID[&_][0-9A-F]+[&_]PID[&_][0-9A-F]+", m)
        return m
    if RegExMatch(path, "^\\\\\?\\([^#]+#[^#]+)", m)
        return m1
    return ""
}

IsApple(path) {
    return path ~= "i)VID[&_](000[12]|0[12])?(05AC|004C)[&_]PID"
}

; Drivers that pretend to be a keyboard (Dell and Logitech software)
IsVirtual(path) {
    return path = "" || path ~= "i)VID_FFFF|VID_046D&PID_C232|ROOT#"
}

IsChosen(path) {
    return devId = "auto" ? IsApple(path) : InStr(path, devId) > 0
}

OpenDevice(path) {
    return DllCall("CreateFileW", "WStr", path, "UInt", 0, "UInt", 3, "Ptr", 0, "UInt", 3, "UInt", 0, "Ptr", 0, "Ptr")
}

DeviceLabel(path) {
    name := "", dev := OpenDevice(path)
    if (dev != -1) {
        VarSetCapacity(buf, 256, 0)
        if DllCall("hid\HidD_GetProductString", "Ptr", dev, "Ptr", &buf, "UInt", 254, "UChar")
            name := Trim(StrReplace(StrGet(&buf, "UTF-16"), "|", " "))
        DllCall("CloseHandle", "Ptr", dev)
    }
    if (name = "")
        name := InStr(path, "ACPI") ? "Built-in keyboard" : IsApple(path) ? "Apple keyboard" : "Keyboard"
    return name
}

RefreshDevice() {
    devices := {}
    found := false
    for i, d in DeviceList(1)
        if IsChosen(d.path)
            found := true
    connected := found
    battery := found ? ReadBattery() : ""
}

; Apple keyboards report their charge in input report 0x90
ReadBattery() {
    result := ""
    for i, d in DeviceList(2) {
        if (!IsApple(d.path) || !IsChosen(d.path))
            continue
        dev := OpenDevice(d.path)
        if (dev = -1)
            continue
        VarSetCapacity(rep, 3, 0)
        NumPut(0x90, rep, 0, "UChar")
        if DllCall("hid\HidD_GetInputReport", "Ptr", dev, "Ptr", &rep, "UInt", 3, "UChar") {
            v := NumGet(rep, 2, "UChar")
            if (v <= 100)
                result := v
        }
        DllCall("CloseHandle", "Ptr", dev)
    }
    return result
}

OnRawInput(wParam, lParam) {
    head := 8 + 2 * A_PtrSize, size := 0
    DllCall("GetRawInputData", "Ptr", lParam, "UInt", 0x10000003, "Ptr", 0, "UInt*", size, "UInt", head)
    if (size < head + 8)
        return
    VarSetCapacity(raw, size, 0)
    DllCall("GetRawInputData", "Ptr", lParam, "UInt", 0x10000003, "Ptr", &raw, "UInt*", size, "UInt", head)
    if (NumGet(raw, 0, "UInt") = 1)
        KeyFrom(NumGet(raw, 8, "Ptr"), NumGet(raw, head + 6, "UShort"), NumGet(raw, head + 2, "UShort") & 1)
}

KeyFrom(handle, vk, isUp) {
    if (!handle || isUp)             ; no handle: a simulated key, not from a real keyboard
        return
    if !devices.HasKey(handle) {
        path := DevicePath(handle)
        devices[handle] := IsVirtual(path) ? "ignore" : IsChosen(path) ? "chosen" : "other"
    }
    kind := devices[handle]
    if (detecting && kind != "ignore") {
        detecting := false, detectedPath := DevicePath(handle)
        SetTimer, DetectDone, -1
    }
    if (kind = "chosen")
        kbActive := true
    else if (kind = "other" && vk >= 0x30 && vk <= 0x5A)
        kbActive := false            ; only letters and digits count, as many mice send other keys
}

SwapActive() {
    return swap && kbActive
}

BindingActive() {
    return !onlyThis || kbActive
}

; ---------- Settings window ----------
DarkMode() {
    DllCall("LoadLibrary", "Str", "hid.dll", "Ptr")
    ux := DllCall("LoadLibrary", "Str", "uxtheme.dll", "Ptr")
    parts := StrSplit(A_OSVersion, ".")
    ui.dark := parts[3] >= 18362
    fn := ui.dark ? DllCall("GetProcAddress", "Ptr", ux, "Ptr", 135, "Ptr") : 0
    if (fn)
        DllCall(fn, "Int", 2)
}

DarkControl(hwnd, theme) {
    if (ui.dark)
        DllCall("uxtheme\SetWindowTheme", "Ptr", hwnd, "WStr", theme, "Ptr", 0)
}

SettingsOpen() {
    if (ui.open) {
        Gui, Settings:Show
        return
    }
    ui.open := true
    ui.rows := []
    ui.devId := devId, ui.devName := devName
    names := ""
    for i, a in actions
        names .= (i > 1 ? "|" : "") . a.name

    Gui, Settings:New, -MaximizeBox -MinimizeBox +HwndhWin, Magic Keyboard settings
    ui.win := hWin
    if (ui.dark)
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", hWin, "UInt", 20, "Int*", 1, "UInt", 4)
    Gui, Color, 202226, 2D3036

    Gui, Font, s11 cFFFFFF w600, Segoe UI
    Gui, Add, Text, x20 y14 w440, Keyboard
    Gui, Font, s9 cE6E8EB w400
    Gui, Add, DropDownList, x20 y42 w320 AltSubmit gSettingsDevice HwndhDev
    Gui, Add, Button, x350 y41 w130 h25 gSettingsDetect HwndhDetect, Detect...
    Gui, Add, Checkbox, x20 y77 w16 h16 HwndhOnly
    Gui, Add, Text, x42 y76 w430 gSettingsOnlyText, Only use the key bindings while typing on this keyboard
    ui.dev := hDev, ui.detect := hDetect, ui.only := hOnly
    DarkControl(hDev, "DarkMode_CFD"), DarkControl(hDetect, "DarkMode_Explorer"), DarkControl(hOnly, "DarkMode_Explorer")

    Gui, Font, s11 cFFFFFF w600
    Gui, Add, Text, x20 y108 w440, Keys
    Gui, Font, s9 cE6E8EB w400
    y := 136
    for i, r in rows {
        u := {trigger: r.trigger, custom: r.custom, trig: 0}
        if (r.extra) {
            Gui, Add, Button, x20 y%y% w110 h25 gSettingsTrigger HwndhTrig
            DarkControl(hTrig, "DarkMode_Explorer")
            u.trig := hTrig
        } else {
            ty := y + 4
            Gui, Add, Text, x20 y%ty% w110, % r.label
        }
        dy := y + 1
        Gui, Add, DropDownList, x140 y%dy% w200 r18 AltSubmit gSettingsAction HwndhAct, %names%
        Gui, Add, Button, x350 y%y% w130 h25 gSettingsCustom HwndhCus
        DarkControl(hAct, "DarkMode_CFD"), DarkControl(hCus, "DarkMode_Explorer")
        u.act := hAct, u.cus := hCus
        ui.rows.Push(u)
        y += 31
    }
    y += 2
    Gui, Font, s8 c9BA1AB
    Gui, Add, Text, x20 y%y% w460, To add your own key, click "Add a key" and press it. Press Esc instead to remove it.
    y += 30

    Gui, Font, s11 cFFFFFF w600
    Gui, Add, Text, x20 y%y% w440, Low battery notifications
    Gui, Font, s9 cE6E8EB w400
    y += 29, ty := y + 3
    Gui, Add, Text, x20 y%ty%, Notify me at
    Gui, Add, Edit, x100 y%y% w42 h23 Number Limit2 Center HwndhHigh
    Gui, Add, Text, x148 y%ty%, `% and again at
    Gui, Add, Edit, x238 y%y% w42 h23 Number Limit2 Center HwndhLow
    Gui, Add, Text, x286 y%ty%, `%
    ui.high := hHigh, ui.low := hLow
    DarkControl(hHigh, "DarkMode_CFD"), DarkControl(hLow, "DarkMode_CFD")

    y += 42
    Gui, Add, Button, x20 y%y% w130 h28 gSettingsDefaults HwndhDef, Restore defaults
    Gui, Add, Button, x290 y%y% w90 h28 gSettingsCancel HwndhCan, Cancel
    Gui, Add, Button, x390 y%y% w90 h28 Default gSettingsSave HwndhSave, Save
    ui.save := hSave
    DarkControl(hDef, "DarkMode_Explorer"), DarkControl(hCan, "DarkMode_Explorer"), DarkControl(hSave, "DarkMode_Explorer")

    GuiControl, Settings:, %hOnly%, % onlyThis ? 1 : 0
    GuiControl, Settings:, %hHigh%, %warnHigh%
    GuiControl, Settings:, %hLow%, %warnLow%
    SettingsFillDevices()
    SettingsFillRows(rows)
    y += 44
    GuiControl, Settings:Focus, %hSave%
    Gui, Settings:Show, w500 h%y%
}

SettingsFillDevices() {
    ui.devs := [{id: "auto", name: "Any Apple keyboard (automatic)"}]
    seen := {}, pick := 1
    for i, d in DeviceList(1) {
        id := DeviceIdOf(d.path)
        if (id = "" || IsVirtual(d.path) || seen.HasKey(id))
            continue
        seen[id] := 1
        ui.devs.Push({id: id, name: DeviceLabel(d.path)})
    }
    if (ui.devId != "auto" && !seen.HasKey(ui.devId))
        ui.devs.Push({id: ui.devId, name: (ui.devName = "" ? "Saved keyboard" : ui.devName) . " (not connected)"})
    list := ""
    for i, d in ui.devs {
        list .= "|" . d.name
        if (d.id = ui.devId)
            pick := i
    }
    GuiControl, Settings:, % ui.dev, %list%
    GuiControl, Settings:Choose, % ui.dev, %pick%
}

SettingsFillRows(source) {
    for i, r in source {
        u := ui.rows[i]
        u.trigger := r.trigger, u.custom := r.custom
        GuiControl, Settings:Choose, % u.act, % actionById[r.action]
        SettingsShowRow(i)
    }
}

SettingsShowRow(i) {
    u := ui.rows[i]
    GuiControlGet, n, Settings:, % u.act
    if (u.trig)
        GuiControl, Settings:, % u.trig, % u.trigger = "" ? "Add a key" : KeyLabel(u.trigger)
    GuiControl, Settings:, % u.cus, % u.custom = "" ? "Set shortcut" : KeyLabel(u.custom)
    GuiControl, % "Settings:" . (actions[n].id = "Custom" ? "Show" : "Hide"), % u.cus
}

SettingsRowOf(hwnd) {
    for i, u in ui.rows
        if (u.act = hwnd || u.cus = hwnd || u.trig = hwnd)
            return i
    return 0
}

SettingsAction(hwnd) {
    i := SettingsRowOf(hwnd)
    if (i)
        SettingsShowRow(i)
}

SettingsRecord(hwnd, field) {
    i := SettingsRowOf(hwnd)
    if (!i || ui.recording)
        return
    ui.recording := true
    GuiControl, Settings:, %hwnd%, Press keys...
    k := RecordKey()
    ui.recording := false
    if (!ui.open)
        return
    ui.rows[i][field] := k
    SettingsShowRow(i)
}

SettingsTrigger(hwnd) {
    SettingsRecord(hwnd, "trigger")
}

SettingsCustom(hwnd) {
    SettingsRecord(hwnd, "custom")
}

SettingsOnlyText() {
    GuiControlGet, v, Settings:, % ui.only
    GuiControl, Settings:, % ui.only, % v ? 0 : 1
}

SettingsDevice() {
    GuiControlGet, n, Settings:, % ui.dev
    ui.devId := ui.devs[n].id
    ui.devName := StrReplace(ui.devs[n].name, " (not connected)")
}

SettingsDetect() {
    GuiControl, Settings:, % ui.detect, Press a letter...
    detecting := true
    SetTimer, DetectStop, -8000
}

DetectDone() {
    SetTimer, DetectStop, Off
    if (!ui.open)
        return
    ui.devId := DeviceIdOf(detectedPath), ui.devName := DeviceLabel(detectedPath)
    SettingsFillDevices()
    GuiControl, Settings:, % ui.detect, Detect...
}

DetectStop() {
    detecting := false
    if (ui.open)
        GuiControl, Settings:, % ui.detect, Detect...
}

SettingsDefaults() {
    ui.devId := "auto", ui.devName := ""
    SettingsFillDevices()
    SettingsFillRows(DefaultRows())
    GuiControl, Settings:, % ui.only, 0
    GuiControl, Settings:, % ui.high, 10
    GuiControl, Settings:, % ui.low, 5
}

SettingsSave() {
    if (ui.recording)
        return
    for i, u in ui.rows {
        GuiControlGet, n, Settings:, % u.act
        rows[i].action := actions[n].id
        rows[i].custom := u.custom, rows[i].trigger := u.trigger
    }
    GuiControlGet, v, Settings:, % ui.only
    onlyThis := v ? true : false
    GuiControlGet, hi, Settings:, % ui.high
    GuiControlGet, lo, Settings:, % ui.low
    hi := hi = "" ? 0 : hi + 0, lo := lo = "" ? 0 : lo + 0
    warnHigh := Max(hi, lo), warnLow := Min(hi, lo)
    devId := ui.devId, devName := devId = "auto" ? "" : ui.devName
    SaveSettings()
    SettingsClose()
    warnedAt := 0
    RefreshDevice()
    kbActive := connected
    ApplyKeys()
    UpdateTray()
}

SettingsClose() {
    detecting := false
    ui.open := false
    if (ui.recording)
        Input                        ; stops waiting for a key
    Gui, Settings:Destroy
}

SettingsCancel() {
    SettingsClose()
}

SettingsGuiClose() {
    SettingsClose()
}

SettingsGuiEscape() {
    if (!ui.recording)
        SettingsClose()
}

; ---------- Drawn panel ----------
PanelInit() {
    panel := {open: false, closedAt: 0, hover: 0, busy: false}
    panel.swapPos := swap ? 1.0 : 0.0, panel.autoPos := autostart ? 1.0 : 0.0
    panel.s := A_ScreenDPI / 96
    panel.m := 16, panel.w := 300, panel.h := 252       ; shadow margin and content size
    DllCall("LoadLibrary", "Str", "gdiplus.dll", "Ptr")
    VarSetCapacity(si, 24, 0), NumPut(1, si, 0, "UInt")
    DllCall("gdiplus\GdiplusStartup", "Ptr*", token, "Ptr", &si, "Ptr", 0)
    Gui, Panel:New, -Caption +E0x80000 +ToolWindow +AlwaysOnTop -DPIScale +HwndhWin
    hPanel := hWin
    OnMessage(0x201, "PanelClick")
    PanelDraw(true)                                     ; loads the fonts now, so the first click is quick
}

; Next to the taskbar, lined up with the tray icon, wherever the mouse has gone since the click
PanelPlace(ByRef x, ByRef y) {
    s := panel.s, w := panel.w * s, h := panel.h * s, gap := 12 * s
    SysGet, n, MonitorCount
    SysGet, p, MonitorPrimary
    Loop, % n + 1 {
        i := A_Index > n ? p : A_Index
        SysGet, mon, Monitor, %i%
        if (clickX >= monLeft && clickX < monRight && clickY >= monTop && clickY < monBottom)
            break
    }
    SysGet, wa, MonitorWorkArea, %i%
    ; An auto-hiding taskbar takes no space from the work area, so leave room for it
    if (waLeft = monLeft && waTop = monTop && waRight = monRight && waBottom = monBottom)
        waBottom -= 48 * s
    cx := clickX - w / 2, cy := waBottom - gap - h      ; taskbar at the bottom
    if (waTop > monTop)
        cy := waTop + gap
    else if (waLeft > monLeft)
        cx := waLeft + gap, cy := clickY - h / 2
    else if (waRight < monRight)
        cx := waRight - gap - w, cy := clickY - h / 2
    cx := Min(Max(cx, waLeft + gap), waRight - gap - w)
    cy := Min(Max(cy, waTop + gap), waBottom - gap - h)
    x := Round(cx - panel.m * s), y := Round(cy - panel.m * s)
}

PanelShow() {
    ; Clicking the icon while the panel is open closes it instead of reopening it
    if (panel.open || A_TickCount - panel.closedAt < 300) {
        PanelClose()
        return
    }
    PanelPlace(x, y)
    fw := Round((panel.w + 2 * panel.m) * panel.s), fh := Round((panel.h + 2 * panel.m) * panel.s)
    panel.swapPos := swap ? 1.0 : 0.0, panel.autoPos := autostart ? 1.0 : 0.0
    panel.hover := 0, panel.wasActive := false, panel.open := true
    PanelDraw()
    Gui, Panel:Show, NA x%x% y%y% w%fw% h%fh%
    DllCall("SetForegroundWindow", "Ptr", hPanel)
    SetTimer, PanelHover, 40
    SetTimer, PanelRefresh, -50
}

PanelClose() {
    if (!panel.open)
        return
    panel.open := false
    panel.closedAt := A_TickCount
    SetTimer, PanelHover, Off
    Gui, Panel:Hide
}

PanelGuiEscape() {
    PanelClose()
}

; Which part is at this point (window pixels)? 1 swap, 2 autostart, 3 exit, 4 settings
PanelRow(px, py) {
    x := px / panel.s - panel.m, y := py / panel.s - panel.m
    if (x < 8 || x > panel.w - 8)
        return 0
    if (y >= 208 && y < 244)
        return x < panel.w / 2 ? 4 : 3
    return (y >= 98 && y < 148) ? 1 : (y >= 148 && y < 198) ? 2 : 0
}

PanelHover() {
    if (!panel.open)
        return
    CoordMode, Mouse, Screen
    MouseGetPos, mx, my, over
    ; Close when another window takes focus, or on a click outside
    if WinActive("ahk_id " . hPanel)
        panel.wasActive := true
    else if (panel.wasActive || (GetKeyState("LButton", "P") && over != hPanel)) {
        PanelClose()
        return
    }
    WinGetPos, wx, wy,,, ahk_id %hPanel%
    row := (over = hPanel) ? PanelRow(mx - wx, my - wy) : 0
    if (row != panel.hover) {
        panel.hover := row
        PanelDraw()
    }
}

PanelClick(wParam, lParam, msg, hwnd) {
    if (hwnd != hPanel)
        return
    row := PanelRow(lParam & 0xFFFF, lParam >> 16 & 0xFFFF)
    if (row = 1)
        SetTimer, ToggleSwap, -1
    else if (row = 2)
        SetTimer, ToggleAutostart, -1
    else if (row = 3)
        SetTimer, Quit, -1
    else if (row = 4) {
        PanelClose()
        SetTimer, OpenSettings, -1
    }
    return 0
}

; Slide the toggles to their current state
PanelAnimate() {
    if (!panel.open || panel.busy)
        return
    panel.busy := true
    Loop, 40 {
        a := (swap ? 1 : 0) - panel.swapPos, b := (autostart ? 1 : 0) - panel.autoPos
        if (Abs(a) < 0.02 && Abs(b) < 0.02)
            break
        panel.swapPos += a * 0.35, panel.autoPos += b * 0.35
        PanelDraw()
        Sleep, 10
    }
    panel.swapPos := swap ? 1.0 : 0.0, panel.autoPos := autostart ? 1.0 : 0.0
    panel.busy := false
    PanelDraw()
}

PanelDraw(force := false) {
    if (!panel.open && !force)
        return
    s := panel.s, m := panel.m, w := panel.w, h := panel.h
    fw := Round((w + 2 * m) * s), fh := Round((h + 2 * m) * s)
    if (!panel.back) {                                  ; the shadow and border never change, so draw them once
        panel.back := PanelCanvas(fw, fh, bmp, old, bits)
        DllCall("gdiplus\GdipCreateFromHDC", "Ptr", panel.back, "Ptr*", g)
        PanelSetup(g)
        Loop, 12
            PanelBox(g, 0x07000000, A_Index - 13, A_Index - 10, w + 2 * (13 - A_Index), h + 2 * (13 - A_Index), 14 + 13 - A_Index)
        PanelBox(g, 0xFF45474D, 0, 0, w, h, 14)
        DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)
    }
    dc := PanelCanvas(fw, fh, bmp, old, bits)
    DllCall("BitBlt", "Ptr", dc, "Int", 0, "Int", 0, "Int", fw, "Int", fh, "Ptr", panel.back, "Int", 0, "Int", 0, "UInt", 0xCC0020)
    DllCall("gdiplus\GdipCreateFromHDC", "Ptr", dc, "Ptr*", frame)
    PanelSetup(frame)

    ; Windows can only sharpen text (ClearType) on a solid picture, so the contents are drawn on one first
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", fw, "Int", fh, "Int", 0, "Int", 0x22009, "Ptr", 0, "Ptr*", solid)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", solid, "Ptr*", g)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", g, "UInt", 0xFF202226)
    PanelSetup(g)

    known := (battery != "")
    col := !known ? 0xFF6B7078 : battery > 50 ? 0xFF3DDC84 : battery > 20 ? 0xFFFFB84D : 0xFFFF5C5C
    PanelText(g, devId = "auto" || IsApple(devId) ? "Magic Keyboard" : devName, 20, 17, 180, 22, 15, 1, 0xFFFFFFFF, 0)
    PanelText(g, !connected ? "Not connected" : known ? "Connected" : "Battery not available", 20, 38, 180, 18, 12, 0, 0xFF9BA1AB, 0)
    PanelText(g, known ? battery . "%" : "--", 180, 18, 100, 36, 26, 1, col, 2)
    PanelBox(g, 0xFF34373D, 20, 68, w - 40, 10, 5)
    if (known && battery > 0)
        PanelBox(g, col, 20, 68, Max(10, (w - 40) * Min(battery, 100) / 100), 10, 5)

    PanelBox(g, 0xFF34373D, 20, 91, w - 40, 1, 0)
    PanelToggleRow(g, 98, "Swap Command / Option", "Matches Windows and Alt positions", panel.swapPos, panel.hover = 1)
    PanelToggleRow(g, 148, "Start with Windows", "Opens when you sign in", panel.autoPos, panel.hover = 2)
    PanelBox(g, 0xFF34373D, 20, 203, w - 40, 1, 0)
    if (panel.hover = 4)
        PanelBox(g, 0xFF2D3036, 8, 208, w / 2 - 12, 36, 8)
    if (panel.hover = 3)
        PanelBox(g, 0xFF2D3036, w / 2 + 4, 208, w / 2 - 12, 36, 8)
    PanelText(g, "Settings", 8, 217, w / 2 - 12, 18, 13, 0, panel.hover = 4 ? 0xFFFFFFFF : 0xFFC8CCD2, 1)
    PanelText(g, "Exit", w / 2 + 4, 217, w / 2 - 12, 18, 13, 0, panel.hover = 3 ? 0xFFFF7A7A : 0xFFC8CCD2, 1)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)

    ; Then place them inside the border, pixel for pixel
    DllCall("gdiplus\GdipCreateTexture", "Ptr", solid, "Int", 0, "Ptr*", fill)
    DllCall("gdiplus\GdipScaleTextureTransform", "Ptr", fill, "Float", 1 / s, "Float", 1 / s, "Int", 0)
    DllCall("gdiplus\GdipTranslateTextureTransform", "Ptr", fill, "Float", -m, "Float", -m, "Int", 1)
    PanelShape(frame, fill, 1, 1, w - 2, h - 2, 13)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", fill)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", solid)

    VarSetCapacity(sz, 8, 0), NumPut(fw, sz, 0, "Int"), NumPut(fh, sz, 4, "Int")
    VarSetCapacity(pt, 8, 0)
    DllCall("UpdateLayeredWindow", "Ptr", hPanel, "Ptr", 0, "Ptr", 0, "Ptr", &sz, "Ptr", dc, "Ptr", &pt, "UInt", 0, "UInt*", 0x01FF0000, "UInt", 2)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", frame)
    DllCall("SelectObject", "Ptr", dc, "Ptr", old)
    DllCall("DeleteObject", "Ptr", bmp)
    DllCall("DeleteDC", "Ptr", dc)
}

; An empty see-through picture to draw on
PanelCanvas(fw, fh, ByRef bmp, ByRef old, ByRef bits) {
    VarSetCapacity(bi, 40, 0)
    NumPut(40, bi, 0, "UInt"), NumPut(fw, bi, 4, "Int"), NumPut(-fh, bi, 8, "Int")
    NumPut(1, bi, 12, "UShort"), NumPut(32, bi, 14, "UShort")
    dc := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
    bmp := DllCall("CreateDIBSection", "Ptr", dc, "Ptr", &bi, "UInt", 0, "Ptr*", bits, "Ptr", 0, "UInt", 0, "Ptr")
    old := DllCall("SelectObject", "Ptr", dc, "Ptr", bmp, "Ptr")
    return dc
}

; Smooth shapes, sharp text, and panel units instead of pixels
PanelSetup(g) {
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g, "Int", 4)
    DllCall("gdiplus\GdipSetPixelOffsetMode", "Ptr", g, "Int", 4)
    DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", g, "Int", 5)
    DllCall("gdiplus\GdipScaleWorldTransform", "Ptr", g, "Float", panel.s, "Float", panel.s, "Int", 0)
    DllCall("gdiplus\GdipTranslateWorldTransform", "Ptr", g, "Float", panel.m, "Float", panel.m, "Int", 0)
}

PanelToggleRow(g, y, title, note, pos, hover) {
    if (hover)
        PanelBox(g, 0xFF2D3036, 8, y, panel.w - 16, 50, 8)
    PanelText(g, title, 20, y + 7, 215, 20, 14, 0, 0xFFFFFFFF, 0)
    PanelText(g, note, 20, y + 26, 215, 17, 12, 0, 0xFF9BA1AB, 0)
    x := panel.w - 62, y += 14
    PanelBox(g, 0xFF555A63, x, y, 42, 22, 11)
    PanelBox(g, Round(255 * pos) << 24 | 0x2F7CF6, x, y, 42, 22, 11)
    PanelBox(g, 0xFFFFFFFF, x + 3 + 20 * pos, y + 3, 16, 16, 8)
}

; Filled rectangle with rounded corners
PanelBox(g, color, x, y, w, h, r) {
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", color, "Ptr*", b)
    PanelShape(g, b, x, y, w, h, r)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", b)
}

PanelShape(g, b, x, y, w, h, r) {
    if (r <= 0) {
        DllCall("gdiplus\GdipFillRectangle", "Ptr", g, "Ptr", b, "Float", x, "Float", y, "Float", w, "Float", h)
    } else {
        d := 2 * r
        DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", p)
        DllCall("gdiplus\GdipAddPathArc", "Ptr", p, "Float", x, "Float", y, "Float", d, "Float", d, "Float", 180, "Float", 90)
        DllCall("gdiplus\GdipAddPathArc", "Ptr", p, "Float", x + w - d, "Float", y, "Float", d, "Float", d, "Float", 270, "Float", 90)
        DllCall("gdiplus\GdipAddPathArc", "Ptr", p, "Float", x + w - d, "Float", y + h - d, "Float", d, "Float", d, "Float", 0, "Float", 90)
        DllCall("gdiplus\GdipAddPathArc", "Ptr", p, "Float", x, "Float", y + h - d, "Float", d, "Float", d, "Float", 90, "Float", 90)
        DllCall("gdiplus\GdipClosePathFigure", "Ptr", p)
        DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", b, "Ptr", p)
        DllCall("gdiplus\GdipDeletePath", "Ptr", p)
    }
}

; align: 0 left, 1 centre, 2 right
PanelText(g, text, x, y, w, h, size, bold, color, align) {
    size := Round(size * panel.s) / panel.s             ; whole pixels look sharpest
    DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", "Segoe UI", "Ptr", 0, "Ptr*", fam)
    DllCall("gdiplus\GdipCreateFont", "Ptr", fam, "Float", size, "Int", bold, "Int", 2, "Ptr*", font)
    DllCall("gdiplus\GdipStringFormatGetGenericTypographic", "Ptr*", generic)
    DllCall("gdiplus\GdipCloneStringFormat", "Ptr", generic, "Ptr*", fmt)
    DllCall("gdiplus\GdipSetStringFormatAlign", "Ptr", fmt, "Int", align)
    DllCall("gdiplus\GdipSetStringFormatFlags", "Ptr", fmt, "Int", 0x1000)       ; one line, cut with dots
    DllCall("gdiplus\GdipSetStringFormatTrimming", "Ptr", fmt, "Int", 3)
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", color, "Ptr*", b)
    VarSetCapacity(rc, 16, 0)
    NumPut(x, rc, 0, "Float"), NumPut(y, rc, 4, "Float"), NumPut(w, rc, 8, "Float"), NumPut(h, rc, 12, "Float")
    DllCall("gdiplus\GdipDrawString", "Ptr", g, "WStr", text, "Int", -1, "Ptr", font, "Ptr", &rc, "Ptr", fmt, "Ptr", b)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", b)
    DllCall("gdiplus\GdipDeleteStringFormat", "Ptr", fmt)
    DllCall("gdiplus\GdipDeleteFont", "Ptr", font)
    DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", fam)
}

; The bindings from the settings window are created under this condition
#If BindingActive()

#If SwapActive()
LWin::LAlt
LAlt::LWin
RWin::RAlt
RAlt::RWin
#If
