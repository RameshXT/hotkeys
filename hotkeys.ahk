#Requires AutoHotkey v2.0.26
#SingleInstance Force
#Warn
Persistent()
SendMode "Input"
SetWorkingDir A_ScriptDir

; --- Module Inclusions ---

class Config {
    static DOUBLE_PRESS_DELAY := 400
    static LONG_PRESS_THRESHOLD := 600
    static TOOLTIP_DURATION_MS := 2000
    static WINDOW_WAIT_TIMEOUT := 5
    static WATCHDOG_INTERVAL_MS := 30000
    static WATCHDOG_ENABLED := true
    static LOGS_DIR := A_ScriptDir . "\logs"

    static AUDIO_DEVICE_1 := "Surround"
    static AUDIO_DEVICE_2 := "Headphones (Resound)"
    static AUDIO_DEVICE_3 := "Speakers (Realtek"
    static AUDIO_MIC_1 := "Microphone Array (Realtek(R) Audio)"
    static AUDIO_MIC_2 := "Microphone (Realtek(R) Audio)"
    static AUDIO_MIC_3 := "Array"
    static AUDIO_PROFILES := Map()
    static AUDIO_AUTOSWITCH := Map()

    static Init() {
        jsonCfg := this.LoadJsonConfig()
        general := (jsonCfg is Map && jsonCfg.Has("general") && jsonCfg["general"] is Map) ? jsonCfg["general"] : Map()
        audio := (jsonCfg is Map && jsonCfg.Has("audio") && jsonCfg["audio"] is Map) ? jsonCfg["audio"] : Map()
        devices := (audio.Has("devices") && audio["devices"] is Map) ? audio["devices"] : Map()

        this.DOUBLE_PRESS_DELAY := this.GetEnvInt("AHK_DOUBLE_PRESS_DELAY", this.GetMapInt(general, "doublePressDelayMs", 400))
        this.LONG_PRESS_THRESHOLD := this.GetEnvInt("AHK_LONG_PRESS_THRESHOLD", this.GetMapInt(general, "longPressThresholdMs", 600))
        this.TOOLTIP_DURATION_MS := this.GetEnvInt("AHK_TOOLTIP_DURATION_MS", this.GetMapInt(general, "tooltipDurationMs", 2000))
        this.WINDOW_WAIT_TIMEOUT := this.GetEnvInt("AHK_WINDOW_WAIT_TIMEOUT", this.GetMapInt(general, "windowWaitTimeoutSec", 5))
        this.WATCHDOG_INTERVAL_MS := this.GetEnvInt("AHK_WATCHDOG_INTERVAL_MS", this.GetMapInt(general, "watchdogIntervalMs", 30000))
        defaultWatchdog := this.GetMapBool(general, "watchdogEnabled", true) ? 1 : 0
        this.WATCHDOG_ENABLED := this.GetEnvInt("AHK_WATCHDOG_ENABLED", defaultWatchdog) ? true : false
        this.LOGS_DIR := this.GetEnvString("AHK_LOGS_DIR", A_ScriptDir . "\logs")

        sonyCfg := this.GetSubMap(devices, "sony")
        bsCfg := this.GetSubMap(devices, "blackShark")
        resoundCfg := this.GetSubMap(devices, "resound")
        heatCfg := this.GetSubMap(devices, "heat")

        this.AUDIO_DEVICE_1 := this.GetEnvString("AHK_AUDIO_DEVICE_1", this.GetMapString(sonyCfg, "playback", "Surround"))
        this.AUDIO_DEVICE_2 := this.GetEnvString("AHK_AUDIO_DEVICE_2", this.GetMapString(resoundCfg, "playback", "Headphones (Resound)"))
        this.AUDIO_DEVICE_3 := this.GetEnvString("AHK_AUDIO_DEVICE_3", this.GetMapString(heatCfg, "playback", "Speakers (Realtek"))
        this.AUDIO_MIC_1 := this.GetEnvString("AHK_AUDIO_MIC_1", this.GetMapString(sonyCfg, "mic", "Microphone Array (Realtek(R) Audio)"))
        this.AUDIO_MIC_2 := this.GetEnvString("AHK_AUDIO_MIC_2", this.GetMapString(bsCfg, "mic", "Microphone (Realtek(R) Audio)"))
        this.AUDIO_MIC_3 := this.GetEnvString("AHK_AUDIO_MIC_3", "Array")

        this.AUDIO_PROFILES := Map(
            "sony", Map(
                "playback", this.AUDIO_DEVICE_1,
                "playbackFallback", this.GetMapString(sonyCfg, "playbackFallback", "Headphones (Realtek(R) Audio)"),
                "mic", this.AUDIO_MIC_1,
                "micFallback", this.GetMapString(sonyCfg, "micFallback", ""),
                "volume", this.GetMapVolume(sonyCfg, "volume", 30),
                "label", this.GetMapString(sonyCfg, "label", "Sony MDRX-50")
            ),
            "blackShark", Map(
                "playback", this.GetEnvString("AHK_AUDIO_DEVICE_1", this.GetMapString(bsCfg, "playback", "Surround")),
                "playbackFallback", this.GetMapString(bsCfg, "playbackFallback", "Headphones (Realtek(R) Audio)"),
                "mic", this.AUDIO_MIC_2,
                "micFallback", this.GetMapString(bsCfg, "micFallback", ""),
                "volume", this.GetMapVolume(bsCfg, "volume", ""),
                "initialVolume", this.GetMapVolume(bsCfg, "initialVolume", 100),
                "label", this.GetMapString(bsCfg, "label", "Black Shark V2")
            ),
            "resound", Map(
                "playback", this.AUDIO_DEVICE_2,
                "playbackFallback", this.GetMapString(resoundCfg, "playbackFallback", ""),
                "mic", this.GetEnvString("AHK_AUDIO_MIC_1", this.GetMapString(resoundCfg, "mic", "Microphone Array (Realtek(R) Audio)")),
                "micFallback", this.GetMapString(resoundCfg, "micFallback", ""),
                "volume", this.GetMapVolume(resoundCfg, "volume", 100),
                "label", this.GetMapString(resoundCfg, "label", "Resound")
            ),
            "heat", Map(
                "playback", this.AUDIO_DEVICE_3,
                "playbackFallback", this.GetMapString(heatCfg, "playbackFallback", ""),
                "mic", this.GetEnvString("AHK_AUDIO_MIC_1", this.GetMapString(heatCfg, "mic", "Microphone Array (Realtek(R) Audio)")),
                "micFallback", this.GetMapString(heatCfg, "micFallback", ""),
                "volume", this.GetMapVolume(heatCfg, "volume", 100),
                "label", this.GetMapString(heatCfg, "label", "Heat")
            )
        )

        autoCfg := this.GetSubMap(audio, "autoSwitch")
        defaultAuto := this.GetMapBool(autoCfg, "enabled", true) ? 1 : 0
        this.AUDIO_AUTOSWITCH := Map(
            "enabled", this.GetEnvInt("AHK_AUDIO_AUTOSWITCH_ENABLED", defaultAuto) ? true : false,
            "pollIntervalMs", Max(250, this.GetMapInt(autoCfg, "pollIntervalMs", 1000)),
            "debounceMs", Max(0, this.GetMapInt(autoCfg, "debounceMs", 700)),
            "headphoneEndpoint", this.GetMapString(autoCfg, "headphoneEndpoint", "Headphones (Realtek(R) Audio)"),
            "pluggedInProfile", this.GetMapString(autoCfg, "pluggedInProfile", "sony"),
            "unpluggedProfile", this.GetMapString(autoCfg, "unpluggedProfile", "heat"),
            "pluggedInHint", this.GetMapString(autoCfg, "pluggedInHint", "Headset plugged in - Ctrl+Shift+X for BlackShark")
        )
    }

    static LoadJsonConfig() {
        candidates := [
            A_ScriptDir . "\config.json",
            A_ScriptDir . "\config\default.config.json",
            A_ScriptDir . "\..\config\default.config.json"
        ]
        for path in candidates {
            if FileExist(path) {
                try {
                    raw := FileRead(path, "UTF-8")
                    pos := 1
                    parsed := this.ParseJsonValue(raw, &pos)
                    if (parsed is Map)
                        return parsed
                } catch {
                    return Map()
                }
            }
        }
        return Map()
    }

    static SkipJsonWhitespace(str, &pos) {
        len := StrLen(str)
        while (pos <= len) {
            ch := SubStr(str, pos, 1)
            if (ch = " " || ch = "`t" || ch = "`n" || ch = "`r")
                pos += 1
            else
                break
        }
    }

    static ParseJsonValue(str, &pos) {
        this.SkipJsonWhitespace(str, &pos)
        if (pos > StrLen(str))
            return ""
        ch := SubStr(str, pos, 1)
        if (ch = "{")
            return this.ParseJsonObject(str, &pos)
        if (ch = "[")
            return this.ParseJsonArray(str, &pos)
        if (ch = '"')
            return this.ParseJsonString(str, &pos)
        if (SubStr(str, pos, 4) = "true") {
            pos += 4
            return true
        }
        if (SubStr(str, pos, 5) = "false") {
            pos += 5
            return false
        }
        if (SubStr(str, pos, 4) = "null") {
            pos += 4
            return ""
        }
        if (RegExMatch(str, "A)-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?", &m, pos)) {
            pos += StrLen(m[0])
            return InStr(m[0], ".") || InStr(m[0], "e") || InStr(m[0], "E") ? Float(m[0]) : Integer(m[0])
        }
        throw ValueError("Unexpected JSON token at position " . pos)
    }

    static ParseJsonObject(str, &pos) {
        obj := Map()
        pos += 1
        this.SkipJsonWhitespace(str, &pos)
        if (SubStr(str, pos, 1) = "}") {
            pos += 1
            return obj
        }
        len := StrLen(str)
        while (pos <= len) {
            this.SkipJsonWhitespace(str, &pos)
            key := this.ParseJsonString(str, &pos)
            this.SkipJsonWhitespace(str, &pos)
            if (SubStr(str, pos, 1) != ":")
                throw ValueError("Expected ':' in JSON object at " . pos)
            pos += 1
            obj[key] := this.ParseJsonValue(str, &pos)
            this.SkipJsonWhitespace(str, &pos)
            ch := SubStr(str, pos, 1)
            if (ch = "}") {
                pos += 1
                return obj
            }
            if (ch != ",")
                throw ValueError("Expected ',' or '}' in JSON object at " . pos)
            pos += 1
        }
        return obj
    }

    static ParseJsonArray(str, &pos) {
        arr := []
        pos += 1
        this.SkipJsonWhitespace(str, &pos)
        if (SubStr(str, pos, 1) = "]") {
            pos += 1
            return arr
        }
        len := StrLen(str)
        while (pos <= len) {
            arr.Push(this.ParseJsonValue(str, &pos))
            this.SkipJsonWhitespace(str, &pos)
            ch := SubStr(str, pos, 1)
            if (ch = "]") {
                pos += 1
                return arr
            }
            if (ch != ",")
                throw ValueError("Expected ',' or ']' in JSON array at " . pos)
            pos += 1
        }
        return arr
    }

    static ParseJsonString(str, &pos) {
        if (SubStr(str, pos, 1) != '"')
            throw ValueError("Expected quote at position " . pos)
        pos += 1
        out := ""
        len := StrLen(str)
        while (pos <= len) {
            ch := SubStr(str, pos, 1)
            if (ch = '"') {
                pos += 1
                return out
            }
            if (ch = "\") {
                pos += 1
                esc := SubStr(str, pos, 1)
                if (esc = '"' || esc = "\" || esc = "/")
                    out .= esc
                else if (esc = "b")
                    out .= "`b"
                else if (esc = "f")
                    out .= "`f"
                else if (esc = "n")
                    out .= "`n"
                else if (esc = "r")
                    out .= "`r"
                else if (esc = "t")
                    out .= "`t"
                else if (esc = "u") {
                    hex := SubStr(str, pos + 1, 4)
                    out .= Chr(Integer("0x" . hex))
                    pos += 4
                } else
                    out .= esc
            } else {
                out .= ch
            }
            pos += 1
        }
        throw ValueError("Unterminated JSON string")
    }

    static GetSubMap(m, key) {
        if (m is Map && m.Has(key) && m[key] is Map)
            return m[key]
        return Map()
    }

    static GetMapString(m, key, defaultValue) {
        if (m is Map && m.Has(key) && m[key] != "")
            return String(m[key])
        return defaultValue
    }

    static GetMapVolume(m, key, defaultValue) {
        if (m is Map && m.Has(key)) {
            val := m[key]
            if (val = "")
                return ""
            if (IsNumber(val) && val >= 0 && val <= 100)
                return val
        }
        return defaultValue
    }

    static GetMapInt(m, key, defaultValue) {
        if (m is Map && m.Has(key) && IsInteger(m[key]))
            return Integer(m[key])
        return defaultValue
    }

    static GetMapBool(m, key, defaultValue) {
        if (m is Map && m.Has(key))
            return m[key] ? true : false
        return defaultValue
    }

    static GetEnvInt(varName, defaultValue) {
        val := EnvGet(varName)
        return (val != "" && IsInteger(val)) ? Integer(val) : defaultValue
    }

    static GetEnvString(varName, defaultValue) {
        val := EnvGet(varName)
        return (val != "") ? val : defaultValue
    }
}

class Logger {
    static MAX_LOG_SIZE := 5242880 ; 5 MB

    static Log(entry) {
        OutputDebug(entry)
        try {
            logsDir := Config.LOGS_DIR
            if !DirExist(logsDir)
                DirCreate(logsDir)

            logFile := logsDir . "\hotkey_errors.log"
            if FileExist(logFile) && FileGetSize(logFile) >= this.MAX_LOG_SIZE {
                oldLog := logsDir . "\hotkey_errors.log.old"
                if FileExist(oldLog)
                    FileDelete(oldLog)
                FileMove(logFile, oldLog, 1)
            }

            FileAppend(entry, logFile, "UTF-8")
        } catch as primaryErr {
            try {
                tempLog := A_Temp . "\xtkeys_hotkey_errors.log"
                FileAppend(entry, tempLog, "UTF-8")
            } catch as fallbackErr {
                TrayTip("Log write failed: " . primaryErr.Message, "xtkeys Logging Error", "Icon!")
            }
        }
    }

    static FormatError(prefix, err) {
        timestamp := FormatTime(, "yyyy-MM-dd HH:mm:ss")
        msg := (err is Error) ? err.Message : String(err)
        
        entry := "--------------------------------------------------------------------------------`n`n"
        entry .= "  [" . timestamp . "] " . prefix . "`n"
        entry .= "  Message: " . msg . "`n"
        if (err is Error) {
            entry .= "  File:    " . err.File . "`n"
            entry .= "  Line:    " . err.Line . "`n"
            entry .= "  What:    " . err.What . "`n"
            if (err.Extra != "")
                entry .= "  Extra:   " . err.Extra . "`n"
            if (err.Stack != "") {
                entry .= "  Stack:`n"
                for line in StrSplit(err.Stack, "`n", "`r") {
                    if (line != "")
                        entry .= "    " . line . "`n"
                }
            }
        }
        entry .= "`n--------------------------------------------------------------------------------`n`n"
        return entry
    }
}

class NotificationManager {
    static ShowTransient(message, durationMs := "") {
        if (durationMs = "")
            durationMs := Config.TOOLTIP_DURATION_MS

        ToolTip(message)
        SetTimer(() => ToolTip(), -durationMs)
    }

    static Clear() {
        ToolTip()
    }

    static Toast(title, message, icon := 1) {
        TrayTip(message, title, icon)
    }
}

class ErrorHandler {
    static Init() {
        OnError((thrown, mode) => this.OnGlobalError(thrown, mode))
    }

    static OnGlobalError(thrown, mode) {
        try {
            entry := Logger.FormatError("UNHANDLED ERROR (" . mode . ")", thrown)
            Logger.Log(entry)
            TrayTip(thrown.Message, "Hotkey Error Logged", 2)
        }
        return -1
    }

    static HandleLaunchError(prefix, err) {
        msg := (err is Error) ? err.Message : String(err)

        friendlyMsg := msg
        if InStr(msg, "Failed attempt to launch program") {
            friendlyMsg := "App not installed or shortcut is broken."
        } else if InStr(msg, "elevation") || InStr(msg, "Requires elevation") || InStr(msg, "740") {
            friendlyMsg := "Requires Administrator rights to open."
        } else if InStr(msg, "access is denied") || InStr(msg, "5") {
            friendlyMsg := "Access denied. Missing permission."
        } else if InStr(msg, "cannot find the file specified") || InStr(msg, "2") {
            friendlyMsg := "Application file not found."
        }

        TrayTip(friendlyMsg, prefix, 2)

        try {
            entry := Logger.FormatError(prefix, err)
            Logger.Log(entry)
        }
    }
}

class ProcessWatchdog {
    static targets := Map()
    static restartHistory := Map()
    static maxRestarts := 3
    static windowMs := 300000

    static Register(exeName, friendlyName, launchFn) {
        this.targets[exeName] := { name: friendlyName, launcher: launchFn, wasRunning: false, hProcess: 0, pid: 0 }
        this.restartHistory[exeName] := []
    }

    static Poll() {
        now := A_TickCount
        for exeName, info in this.targets {
            isRunning := false

            if (info.hProcess != 0) {
                waitRes := DllCall("WaitForSingleObject", "ptr", info.hProcess, "uint", 0, "uint")
                if (waitRes = 258) {
                    isRunning := true
                } else {
                    DllCall("CloseHandle", "ptr", info.hProcess)
                    info.hProcess := 0
                    info.pid := 0
                }
            }

            if (!isRunning) {
                newPid := ProcessExist(exeName)
                if (newPid != 0) {
                    isRunning := true
                    info.pid := newPid
                    static PROCESS_QUERY_LIMITED_INFORMATION := 0x1000
                    static SYNCHRONIZE := 0x00100000
                    hProc := DllCall("OpenProcess", "uint", PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE, "int", false, "uint", newPid, "ptr")
                    if (hProc != 0)
                        info.hProcess := hProc
                }
            }

            if (isRunning) {
                info.wasRunning := true
            } else if (info.wasRunning) {
                history := this.restartHistory[exeName]
                recentRestarts := []
                for timestamp in history {
                    if (now - timestamp < this.windowMs)
                        recentRestarts.Push(timestamp)
                }
                this.restartHistory[exeName] := recentRestarts

                if (recentRestarts.Length >= this.maxRestarts) {
                    NotificationManager.Toast("Process Watchdog", info.name . " crashed repeatedly. Auto-restart suspended for safety.", 2)
                    info.wasRunning := false
                    continue
                }

                recentRestarts.Push(now)
                this.restartHistory[exeName] := recentRestarts

                try {
                    info.launcher()
                    NotificationManager.ShowTransient(info.name . " recovered")
                } catch as e {
                    ErrorHandler.HandleLaunchError("Watchdog Recovery: " . info.name, e)
                }

                info.wasRunning := false
            }
        }
    }
}


class Wow64RedirectionGuard {
    oldRedir := 0
    disabled := false

    __New() {
        if (A_Is64bitOS && A_PtrSize = 4) {
            oldVal := 0
            if DllCall("Wow64DisableWow64FsRedirection", "Ptr*", &oldVal) {
                this.oldRedir := oldVal
                this.disabled := true
            }
        }
    }

    __Delete() {
        if (this.disabled) {
            DllCall("Wow64RevertWow64FsRedirection", "Ptr", this.oldRedir)
            this.disabled := false
        }
    }
}

class Win32 {
    static ResolveNativePath(cmd) {
        if (A_Is64bitOS && A_PtrSize = 4) {
            if (SubStr(cmd, 1, 7) = "*RunAs ") {
                prefix := "*RunAs "
                actualCmd := SubStr(cmd, 8)
            } else {
                prefix := ""
                actualCmd := cmd
            }

            if (actualCmd = "cmd.exe" || SubStr(actualCmd, 1, 8) = "cmd.exe ") {
                return prefix . "C:\Windows\Sysnative\" . actualCmd
            }
            if (actualCmd = "powershell.exe" || SubStr(actualCmd, 1, 15) = "powershell.exe ") {
                return prefix . "C:\Windows\Sysnative\WindowsPowerShell\v1.0\" . actualCmd
            }
        }
        return cmd
    }

    static SearchSystemPath(exeName) {
        if (exeName = "")
            return false
        if FileExist(A_WorkingDir . "\" . exeName)
            return true
        pathEnv := EnvGet("PATH")
        for dir in StrSplit(pathEnv, ";") {
            if (dir != "" && FileExist(dir . "\" . exeName))
                return true
        }
        return false
    }

    static IsProtectedWindowClass(windowClass) {
        return (windowClass = "Shell_TrayWnd" || windowClass = "Progman" || windowClass = "WorkerW"
            || windowClass = "ApplicationFrameHost"
            || windowClass = "Windows.UI.Core.CoreWindow"
            || windowClass = "SearchHost"
            || windowClass = "StartMenuExperienceHostWindow"
            || windowClass = "ImmersiveLauncher")
    }

    static SmartRun(targetPath, args := "", workingDir := "") {
        targetPath := this.ResolveNativePath(targetPath)
        guard := Wow64RedirectionGuard()
        try {
            if (args != "")
                Run('"' . targetPath . '" ' . args, workingDir)
            else
                Run('"' . targetPath . '"', workingDir)
            return true
        } catch as e {
            if (A_LastError = 740 || A_LastError = 5 || InStr(e.Message, "elevation")) {
                try {
                    if (args != "")
                        Run('*RunAs "' . targetPath . '" ' . args, workingDir)
                    else
                        Run('*RunAs "' . targetPath . '"', workingDir)
                    return true
                } catch as uacErr {
                    if (A_LastError = 1223)
                        return false
                    throw uacErr
                }
            }
            throw e
        }
    }
}

class ShellExplorer {
    static GetActiveExplorerPath() {
        hwnd := WinActive("A")
        if (!hwnd)
            return ""

        winClass := WinGetClass(hwnd)
        if (winClass = "Progman" || winClass = "WorkerW")
            return A_Desktop

        if (winClass != "CabinetWClass" && winClass != "ExploreWClass")
            return ""

        try {
            candidatePaths := []
            activeTabHwnd := 0
            try {
                focusedHwnd := DllCall("user32\GetFocus", "ptr")
                if (focusedHwnd && DllCall("user32\IsChild", "ptr", hwnd, "ptr", focusedHwnd))
                    activeTabHwnd := focusedHwnd
            }

            for window in ComObject("Shell.Application").Windows {
                try {
                    if (window.hwnd != hwnd)
                        continue

                    path := ""
                    try path := window.Document.Folder.Self.Path

                    if (path = "" || InStr(path, "::{")) {
                        try {
                            locUrl := window.LocationURL
                            if (locUrl != "" && RegExMatch(locUrl, "i)^file:///(.+)$", &m)) {
                                decoded := StrReplace(m[1], "/", "\")
                                decoded := StrReplace(decoded, "%20", " ")
                                if (DirExist(decoded))
                                    path := decoded
                            }
                        }
                    }

                    if (path != "" && !InStr(path, "::{") && DirExist(path)) {
                        if (activeTabHwnd) {
                            try {
                                static IID_IShellBrowser := "{000214E2-0000-0000-C000-000000000046}"
                                shellBrowser := ComObjQuery(window, IID_IShellBrowser, IID_IShellBrowser)
                                if (shellBrowser) {
                                    thisTab := 0
                                    ComCall(3, shellBrowser, "ptr*", &thisTab)
                                    ObjRelease(shellBrowser)
                                    if (thisTab && (thisTab == activeTabHwnd || DllCall("user32\IsChild", "ptr", thisTab, "ptr", activeTabHwnd)))
                                        return path
                                }
                            }
                        }
                        candidatePaths.Push(path)
                    }
                } catch {
                    continue
                }
            }

            if (candidatePaths.Length > 0)
                return candidatePaths[1]
        } catch {
        }

        try {
            loop 5 {
                ctrlName := "ToolbarWindow32" . A_Index
                try {
                    text := ControlGetText(ctrlName, hwnd)
                    if (text != "" && RegExMatch(text, "i)Address:\s*(.+)$", &m)) {
                        candidate := Trim(m[1])
                        if (DirExist(candidate))
                            return candidate
                    }
                }
            }
        } catch {
        }

        try {
            editPath := ControlGetText("Edit1", hwnd)
            if (editPath != "" && DirExist(editPath))
                return editPath
        } catch {
        }

        return ""
    }

    static GetSelectedFilePath() {
        hwnd := WinActive("A")
        if (!hwnd)
            return ""

        winClass := WinGetClass(hwnd)
        if (winClass != "CabinetWClass" && winClass != "ExploreWClass" && winClass != "Progman" && winClass != "WorkerW")
            return ""

        try {
            for window in ComObject("Shell.Application").Windows {
                try {
                    if (window.hwnd != hwnd)
                        continue

                    for item in window.Document.SelectedItems {
                        if (item.Path != "")
                            return item.Path
                    }
                } catch {
                    continue
                }
            }
        } catch as e {
            ErrorHandler.HandleLaunchError("Error getting selected file", e)
        }
        return ""
    }

    static GetValidExplorerPath() {
        hwnd := WinActive("A")
        if (!hwnd) {
            NotificationManager.ShowTransient("Please focus on a File Explorer window")
            return ""
        }

        winClass := WinGetClass(hwnd)
        if (winClass = "Progman" || winClass = "WorkerW")
            return A_Desktop

        if (winClass != "CabinetWClass" && winClass != "ExploreWClass") {
            NotificationManager.ShowTransient("Please focus on a File Explorer window")
            return ""
        }

        path := this.GetActiveExplorerPath()
        if (path = "") {
            sel := this.GetSelectedFilePath()
            if (sel != "") {
                if (DirExist(sel))
                    return sel
                SplitPath sel, , &parentDir
                if (parentDir != "" && DirExist(parentDir))
                    return parentDir
            }
            NotificationManager.ShowTransient("Could not get folder path")
            return ""
        }

        return path
    }
}

class AudioEndpoint {
    static CLSID_MMDeviceEnumerator := "{BCDE0395-E52F-467C-8E3D-C4579291692E}"
    static IID_IMMDeviceEnumerator := "{A95664D2-9614-4F35-A746-DE8DB63617E6}"
    static CLSID_PolicyConfigClient := "{870AF99C-171D-4F9E-AF0D-E63DF40C2BC9}"
    static IID_IPolicyConfig := "{F8679F50-850A-41CF-9C72-430F290290C8}"
    static PKEY_FriendlyName_FMTID := "{A45C254E-DF1C-4EFD-8020-67D146A850E0}"
    static PKEY_FriendlyName_PID := 14
    static DEVICE_STATE_ACTIVE := 1
    static DEVICE_STATE_UNPLUGGED := 8
    static DEVICE_STATE_PRESENT_MASK := 9 ; ACTIVE (1) | UNPLUGGED (8) — excludes stale NOTPRESENT/DISABLED entries

    static volumeHistory := Map()
    static lastDevice := ""

    static Init() {
        deviceEnumerator := 0
        try {
            deviceEnumerator := ComObject(this.CLSID_MMDeviceEnumerator, this.IID_IMMDeviceEnumerator)
            defaultId := this.GetDefaultEndpointId(deviceEnumerator, 0)
            if (defaultId = "")
                return

            result := this.FindEndpoint(deviceEnumerator, 0, "", defaultId)
            defaultName := result["defaultName"]
            if (defaultName = "")
                return

            for _, profile in Config.AUDIO_PROFILES {
                if (InStr(defaultName, profile["playback"])) {
                    ; Surround and its fallback are shared across profiles, so leave lastDevice empty until switched.
                    fb := profile.Has("playbackFallback") ? profile["playbackFallback"] : ""
                    if (profile["playback"] != Config.AUDIO_DEVICE_1 && (fb = "" || !InStr(defaultName, fb))) {
                        this.lastDevice := profile["label"]
                        try this.volumeHistory[this.lastDevice] := SoundGetVolume("", defaultName)
                    }
                    break
                }
            }
        } catch {
        } finally {
            deviceEnumerator := 0
        }
    }

    static BuildFriendlyNamePropKey() {
        keyGUID := Buffer(16, 0)
        DllCall("Ole32\CLSIDFromString", "str", this.PKEY_FriendlyName_FMTID, "ptr", keyGUID)
        propKey := Buffer(20, 0)
        DllCall("RtlMoveMemory", "ptr", propKey, "ptr", keyGUID, "ptr", 16)
        NumPut("uint", this.PKEY_FriendlyName_PID, propKey, 16)
        return propKey
    }

    static GetDefaultEndpointId(deviceEnumerator, dataFlow, role := 0) {
        defaultDevice := 0
        idPtr := 0
        defaultId := ""
        try {
            ComCall(4, deviceEnumerator, "int", dataFlow, "int", role, "ptr*", &defaultDevice := 0)
            if (defaultDevice) {
                ComCall(5, defaultDevice, "ptr*", &idPtr)
                if (idPtr) {
                    defaultId := StrGet(idPtr, "UTF-16")
                    DllCall("Ole32\CoTaskMemFree", "ptr", idPtr)
                    idPtr := 0
                }
            }
        } catch {
        } finally {
            if (idPtr)
                DllCall("Ole32\CoTaskMemFree", "ptr", idPtr)
            if (defaultDevice)
                ObjRelease(defaultDevice)
        }
        return defaultId
    }

    static IsDeviceHealthy(nameSubstr) {
        if (InStr(nameSubstr, "Surround") && !ProcessExist("rzappengine.exe") && !ProcessExist("RZSurroundHelper.exe"))
            return false
        return true
    }

    static NeedsRoleSwitch(deviceEnumerator, dataFlow, targetId) {
        for role in [0, 1, 2] {
            if (this.GetDefaultEndpointId(deviceEnumerator, dataFlow, role) != targetId)
                return true
        }
        return false
    }

    static FindEndpoint(deviceEnumerator, dataFlow, nameSubstr, defaultId := "", stateMask := 1) {
        collection := 0
        targetId := ""
        targetName := ""
        defaultName := ""
        exactMatched := false
        propKey := this.BuildFriendlyNamePropKey()

        try {
            ComCall(3, deviceEnumerator, "int", dataFlow, "uint", stateMask, "ptr*", &collection := 0)
            count := 0
            ComCall(3, collection, "uint*", &count)

            loop count {
                device := 0
                propertyStore := 0
                idPtr := 0
                propVariant := Buffer(24, 0)
                try {
                    ComCall(4, collection, "uint", A_Index - 1, "ptr*", &device := 0)
                    if (!device)
                        continue

                    ComCall(5, device, "ptr*", &idPtr)
                    id := (idPtr) ? StrGet(idPtr, "UTF-16") : ""
                    if (idPtr) {
                        DllCall("Ole32\CoTaskMemFree", "ptr", idPtr)
                        idPtr := 0
                    }

                    ComCall(4, device, "uint", 0, "ptr*", &propertyStore := 0)
                    if (!propertyStore)
                        continue

                    ComCall(5, propertyStore, "ptr", propKey, "ptr", propVariant)
                    friendlyName := ""
                    if (NumGet(propVariant, 0, "ushort") = 31) {
                        namePtr := NumGet(propVariant, 8, "ptr")
                        if (namePtr)
                            friendlyName := StrGet(namePtr, "UTF-16")
                    }
                    DllCall("Ole32\PropVariantClear", "ptr", propVariant)

                    if (id = defaultId)
                        defaultName := friendlyName

                    if (nameSubstr != "" && !exactMatched) {
                        if (StrCompare(friendlyName, nameSubstr, false) = 0) {
                            targetId := id
                            targetName := friendlyName
                            exactMatched := true
                        } else if (targetId = "" && InStr(friendlyName, nameSubstr)) {
                            targetId := id
                            targetName := friendlyName
                        }
                    }
                } finally {
                    DllCall("Ole32\PropVariantClear", "ptr", propVariant)
                    if (idPtr)
                        DllCall("Ole32\CoTaskMemFree", "ptr", idPtr)
                    if (propertyStore)
                        ObjRelease(propertyStore)
                    if (device)
                        ObjRelease(device)
                }
            }
        } finally {
            if (collection)
                ObjRelease(collection)
        }

        return Map("id", targetId, "name", targetName, "defaultName", defaultName)
    }

    static FindEndpointIdByName(deviceEnumerator, dataFlow, nameSubstr, stateMask := 9) {
        collection := 0
        bestId := ""
        bestExact := false
        bestActive := false
        propKey := this.BuildFriendlyNamePropKey()

        try {
            ComCall(3, deviceEnumerator, "int", dataFlow, "uint", stateMask, "ptr*", &collection := 0)
            count := 0
            ComCall(3, collection, "uint*", &count)

            loop count {
                device := 0
                propertyStore := 0
                idPtr := 0
                propVariant := Buffer(24, 0)
                try {
                    ComCall(4, collection, "uint", A_Index - 1, "ptr*", &device := 0)
                    if (!device)
                        continue

                    ComCall(5, device, "ptr*", &idPtr)
                    id := (idPtr) ? StrGet(idPtr, "UTF-16") : ""
                    if (idPtr) {
                        DllCall("Ole32\CoTaskMemFree", "ptr", idPtr)
                        idPtr := 0
                    }

                    state := 0
                    ComCall(6, device, "uint*", &state)
                    isActive := (state = this.DEVICE_STATE_ACTIVE)

                    ComCall(4, device, "uint", 0, "ptr*", &propertyStore := 0)
                    if (!propertyStore)
                        continue

                    ComCall(5, propertyStore, "ptr", propKey, "ptr", propVariant)
                    friendlyName := ""
                    if (NumGet(propVariant, 0, "ushort") = 31) {
                        namePtr := NumGet(propVariant, 8, "ptr")
                        if (namePtr)
                            friendlyName := StrGet(namePtr, "UTF-16")
                    }
                    DllCall("Ole32\PropVariantClear", "ptr", propVariant)

                    isExact := (StrCompare(friendlyName, nameSubstr, false) = 0)
                    if (!isExact && !InStr(friendlyName, nameSubstr))
                        continue

                    ; Prefer exact name match, then ACTIVE over UNPLUGGED.
                    if (bestId = ""
                        || (isExact && !bestExact)
                        || (isExact = bestExact && isActive && !bestActive)) {
                        bestId := id
                        bestExact := isExact
                        bestActive := isActive
                        if (bestExact && bestActive)
                            break
                    }
                } finally {
                    DllCall("Ole32\PropVariantClear", "ptr", propVariant)
                    if (idPtr)
                        DllCall("Ole32\CoTaskMemFree", "ptr", idPtr)
                    if (propertyStore)
                        ObjRelease(propertyStore)
                    if (device)
                        ObjRelease(device)
                }
            }
        } finally {
            if (collection)
                ObjRelease(collection)
        }
        return bestId
    }

    static GetEndpointState(deviceEnumerator, endpointId) {
        if (endpointId = "")
            return 0
        device := 0
        state := 0
        try {
            ComCall(5, deviceEnumerator, "str", endpointId, "ptr*", &device := 0)
            if (device)
                ComCall(6, device, "uint*", &state)
        } catch {
            return 0
        } finally {
            if (device)
                ObjRelease(device)
        }
        return state
    }

    static SetDefaultEndpointAllRoles(policyConfig, endpointId) {
        ComCall(13, policyConfig, "str", endpointId, "uint", 0)
        ComCall(13, policyConfig, "str", endpointId, "uint", 1)
        ComCall(13, policyConfig, "str", endpointId, "uint", 2)
    }

    static TrySwitchEndpoint(deviceEnumerator, policyConfig, dataFlow, nameSubstr, defaultId, checkHealth := false) {
        if (checkHealth && !this.IsDeviceHealthy(nameSubstr)) {
            return Map("ok", false, "reason", "service not running", "id", "", "name", "", "defaultName", "")
        }

        match := this.FindEndpoint(deviceEnumerator, dataFlow, nameSubstr, defaultId)
        targetId := match["id"]
        targetName := match["name"]
        defaultName := match["defaultName"]

        if (targetId = "") {
            return Map("ok", false, "reason", "not found", "id", "", "name", "", "defaultName", defaultName)
        }

        if (this.NeedsRoleSwitch(deviceEnumerator, dataFlow, targetId)) {
            try {
                this.SetDefaultEndpointAllRoles(policyConfig, targetId)
            } catch as e {
                try Logger.Log(Logger.FormatError("Endpoint switch failed for " . targetName, e))
                return Map("ok", false, "reason", "switch failed", "id", targetId, "name", targetName, "defaultName", defaultName, "error", e)
            }
        }

        return Map("ok", true, "id", targetId, "name", targetName, "defaultName", defaultName, "usedFallback", false, "fallbackReason", "")
    }

    static SwitchWithFallback(deviceEnumerator, policyConfig, dataFlow, primary, fallback, defaultId, checkHealth := false) {
        res := this.TrySwitchEndpoint(deviceEnumerator, policyConfig, dataFlow, primary, defaultId, checkHealth)
        if (res["ok"] || fallback = "" || fallback = primary)
            return res

        fbRes := this.TrySwitchEndpoint(deviceEnumerator, policyConfig, dataFlow, fallback, defaultId, false)
        if (fbRes["defaultName"] = "" && res["defaultName"] != "")
            fbRes["defaultName"] := res["defaultName"]

        if (fbRes["ok"]) {
            fbRes["usedFallback"] := true
            fbRes["fallbackReason"] := res["reason"]
            return fbRes
        }

        fbRes["reason"] := res["reason"] . "; fallback " . fallback . " " . fbRes["reason"]
        return fbRes
    }

    static SwitchOutput(deviceNameSubstr, targetVolume := "", friendlyNameOverride := "", micNameSubstr := "", fallbackDeviceSubstr := "", fallbackMicSubstr := "", initialVolume := "") {
        if (deviceNameSubstr = "") {
            NotificationManager.ShowTransient("Audio device name is empty")
            return
        }

        deviceEnumerator := 0
        policyConfig := 0
        try {
            deviceEnumerator := ComObject(this.CLSID_MMDeviceEnumerator, this.IID_IMMDeviceEnumerator)
            defaultId := this.GetDefaultEndpointId(deviceEnumerator, 0, 0)

            ; Read current default name before switching so history stays accurate even on health-check fallback.
            prevDefaultName := ""
            if (this.lastDevice != "" && defaultId != "") {
                prevMatch := this.FindEndpoint(deviceEnumerator, 0, "", defaultId)
                prevDefaultName := prevMatch["defaultName"]
                if (prevDefaultName != "") {
                    try this.volumeHistory[this.lastDevice] := SoundGetVolume("", prevDefaultName)
                }
            }

            policyConfig := ComObject(this.CLSID_PolicyConfigClient, this.IID_IPolicyConfig)
            renderRes := this.SwitchWithFallback(deviceEnumerator, policyConfig, 0, deviceNameSubstr, fallbackDeviceSubstr, defaultId, true)

            if (!renderRes["ok"]) {
                NotificationManager.ShowTransient("Audio device unavailable: " . deviceNameSubstr . " (" . renderRes["reason"] . ")")
                if (renderRes.Has("error"))
                    ErrorHandler.HandleLaunchError("Audio device switch failed", renderRes["error"])
                return
            }

            targetName := renderRes["name"]
            dispName := (friendlyNameOverride != "") ? friendlyNameOverride : targetName
            statusMsg := "Active: " . dispName
            if (renderRes["usedFallback"])
                statusMsg .= " [fallback: " . targetName . "]"

            try {
                if (targetVolume != "") {
                    SoundSetVolume(targetVolume, , targetName)
                } else if (this.volumeHistory.Has(dispName)) {
                    SoundSetVolume(this.volumeHistory[dispName], , targetName)
                } else if (initialVolume != "") {
                    SoundSetVolume(initialVolume, , targetName)
                    this.volumeHistory[dispName] := initialVolume
                }
            } catch as e {
                statusMsg .= " (vol error)"
                try Logger.Log(Logger.FormatError("Audio volume set failed for " . targetName, e))
            }
            this.lastDevice := dispName

            if (micNameSubstr != "") {
                defaultMicId := this.GetDefaultEndpointId(deviceEnumerator, 1, 0)
                micRes := this.SwitchWithFallback(deviceEnumerator, policyConfig, 1, micNameSubstr, fallbackMicSubstr, defaultMicId, false)
                if (!micRes["ok"]) {
                    statusMsg .= " | mic error: " . micNameSubstr . " (" . micRes["reason"] . ")"
                    if (micRes.Has("error"))
                        ErrorHandler.HandleLaunchError("Microphone switch failed", micRes["error"])
                } else if (micRes["usedFallback"]) {
                    statusMsg .= " [mic fallback: " . micRes["name"] . "]"
                }
            }

            NotificationManager.ShowTransient(statusMsg)
        } catch as e {
            ErrorHandler.HandleLaunchError("Audio Switch Error", e)
        } finally {
            policyConfig := 0
            deviceEnumerator := 0
        }
    }
}

SetAudioOutput(deviceNameSubstr, targetVolume := "", friendlyNameOverride := "", micNameSubstr := "", fallbackDeviceSubstr := "", fallbackMicSubstr := "", initialVolume := "") {
    AudioEndpoint.SwitchOutput(deviceNameSubstr, targetVolume, friendlyNameOverride, micNameSubstr, fallbackDeviceSubstr, fallbackMicSubstr, initialVolume)
}


class AppResolver {
    static cache := Map()

    static Get(appKey, exeName := "", searchPatterns := [], regPaths := []) {
        if this.cache.Has(appKey)
            return this.cache[appKey]

        resolvedPath := ""

        if (exeName != "") {
            for root in ["HKEY_LOCAL_MACHINE", "HKEY_CURRENT_USER"] {
                try {
                    val := RegRead(root . "\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\" . exeName, "")
                    if (val != "" && FileExist(val)) {
                        resolvedPath := val
                        break
                    }
                }
            }
        }

        if (resolvedPath = "" && regPaths.Length > 0) {
            for regSpec in regPaths {
                parts := StrSplit(regSpec, "|")
                keyPath := parts[1]
                valueName := parts.Length > 1 ? parts[2] : ""
                try {
                    val := RegRead(keyPath, valueName)
                    if (val != "") {
                        if (InStr(FileExist(val), "D")) {
                            if (exeName != "" && FileExist(val . "\" . exeName))
                                resolvedPath := val . "\" . exeName
                        } else if (FileExist(val)) {
                            resolvedPath := val
                        }
                    }
                }
                if (resolvedPath != "")
                    break
            }
        }

        if (resolvedPath = "") {
            for pattern in searchPatterns {
                expanded := this.ExpandEnvVars(pattern)
                if (expanded != "" && FileExist(expanded)) {
                    resolvedPath := expanded
                    break
                }
            }
        }

        if (resolvedPath = "") {
            resolvedPath := exeName != "" ? exeName : ""
        }

        if (resolvedPath != "" && (FileExist(resolvedPath) || InStr(resolvedPath, "://"))) {
            this.cache[appKey] := resolvedPath
        }
        return resolvedPath
    }

    static ExpandEnvVars(str) {
        if (!InStr(str, "%"))
            return str

        str := StrReplace(str, "%ProgramFilesCommon%", A_ProgramFiles . "\Common Files")
        str := StrReplace(str, "%ProgramFiles(x86)%", EnvGet("ProgramFiles(x86)") || A_ProgramFiles)
        str := StrReplace(str, "%StartMenuCommon%", A_StartMenuCommon)
        str := StrReplace(str, "%StartMenu%", A_StartMenu)
        str := StrReplace(str, "%AppData%", A_AppData)
        str := StrReplace(str, "%LocalAppData%", EnvGet("LocalAppData"))
        str := StrReplace(str, "%ProgramFiles%", A_ProgramFiles)

        pos := 1
        while (pos <= StrLen(str)) {
            if (RegExMatch(str, "%([^%]+)%", &match, pos)) {
                envVal := EnvGet(match[1])
                str := StrReplace(str, match[0], envVal)
                pos := match.Pos + StrLen(envVal)
            } else {
                break
            }
        }
        return str
    }
}

class GestureManager {
    static lastPresses := Map()
    static timers := Map()

    static HandleDoublePress(key, singlePressCallback := "", doublePressCallback := "") {
        now := A_TickCount
        last := this.lastPresses.Has(key) ? this.lastPresses[key] : 0

        if (now - last < Config.DOUBLE_PRESS_DELAY) {
            this.lastPresses[key] := 0
            if this.timers.Has(key) {
                SetTimer this.timers[key], 0
                this.timers.Delete(key)
            }
            if (doublePressCallback != "")
                doublePressCallback()
        } else {
            this.lastPresses[key] := now
            if (singlePressCallback != "") {
                timerFn := () => this.ExecuteAndClear(key, singlePressCallback)
                this.timers[key] := timerFn
                SetTimer timerFn, -Config.DOUBLE_PRESS_DELAY
            }
        }
    }

    static ExecuteAndClear(key, callback) {
        if this.timers.Has(key)
            this.timers.Delete(key)
        callback()
    }

    static HandleContextHotkey(key, name, path, sArgs := "", dPre := "") {
        now := A_TickCount
        last := this.lastPresses.Has(key) ? this.lastPresses[key] : 0

        if (now - last < Config.DOUBLE_PRESS_DELAY) {
            this.lastPresses[key] := 0
            if this.timers.Has(key) {
                SetTimer this.timers[key], 0
                this.timers.Delete(key)
            }

            dir := ShellExplorer.GetValidExplorerPath()
            if (dir != "") {
                NotificationManager.ShowTransient(name)
                cleanDir := (SubStr(dir, -1) == "\") ? (dir . "\") : dir
                AppActions.Run(path, dPre . '"' . cleanDir . '"')
            }
        } else {
            this.lastPresses[key] := now
            timerFn := () => (this.timers.Delete(key), AppActions.RunAndNotify(path, sArgs, name))
            this.timers[key] := timerFn
            SetTimer timerFn, -Config.DOUBLE_PRESS_DELAY
        }
    }
}

class WindowManager {
    static SafeCloseActiveWindow() {
        isFirst := true
        while GetKeyState("q", "P") && GetKeyState("Alt", "P") {
            if !WinExist("A")
                break
            try {
                activeClass := WinGetClass("A")
                if Win32.IsProtectedWindowClass(activeClass) {
                    NotificationManager.ShowTransient("Nothing to close")
                    break
                }
                WinClose "A"
            } catch {
                break
            }
            if (isFirst) {
                Sleep 400
                isFirst := false
            } else {
                Sleep 250
            }
        }
    }

    static LaunchAndMaximize(appPath, windowIdentifier := "", timeout := "", friendlyName := "") {
        if (timeout = "")
            timeout := Config.WINDOW_WAIT_TIMEOUT

        displayName := (friendlyName != "") ? friendlyName : (windowIdentifier != "" ? windowIdentifier : appPath)

        if (InStr(appPath, "\") && !FileExist(appPath)) {
            TrayTip(appPath, "Application not found", 2)
            return false
        }
        if (!InStr(appPath, "\") && !FileExist(appPath) && !Win32.SearchSystemPath(appPath)) {
            TrayTip(displayName, "Application not found", 2)
            return false
        }

        try {
            if InStr(appPath, "://") {
                Run(appPath)
            } else {
                if (!Win32.SmartRun(appPath))
                    return false
            }
        } catch as e {
            TrayTip("Failed to launch: " . e.Message, displayName, 2)
            return false
        }

        if (windowIdentifier != "") {
            oldMatchMode := A_TitleMatchMode
            SetTitleMatchMode 2
            if WinWait(windowIdentifier, , timeout) {
                WinActivate(windowIdentifier)
                WinMaximize(windowIdentifier)
                loop 10 {
                    if (WinGetMinMax(windowIdentifier) = 1)
                        break
                    WinMaximize(windowIdentifier)
                    Sleep 50
                }
            } else {
                ToolTip("Window not detected: " . windowIdentifier)
                SetTimer(() => ToolTip(), -Config.TOOLTIP_DURATION_MS)
            }
            SetTitleMatchMode oldMatchMode
        }

        return true
    }

    static LaunchAndPosition(cmd, workingDir := "") {
        cmd := Win32.ResolveNativePath(cmd)
        if (SubStr(cmd, 1, 7) = "*RunAs " && workingDir != "") {
            actualCmd := SubStr(cmd, 8)
            if InStr(actualCmd, "cmd.exe") {
                if !InStr(actualCmd, " /") {
                    cmd := '*RunAs ' . actualCmd . ' /k cd /d "' . StrReplace(workingDir, '"', '\"') . '"'
                    workingDir := ""
                }
            } else if InStr(actualCmd, "powershell.exe") {
                if !InStr(actualCmd, " -") {
                    cmd := '*RunAs ' . actualCmd . " -NoExit -Command Set-Location -LiteralPath '" . StrReplace(workingDir, "'", "''") . "'"
                    workingDir := ""
                }
            }
        }
        prevDetect := A_DetectHiddenWindows
        DetectHiddenWindows True

        existingWindows := WinGetList("ahk_class ConsoleWindowClass")
        existingWT := WinGetList("ahk_class CASCADIA_HOSTING_WINDOW_CLASS")

        pid := 0
        guard := Wow64RedirectionGuard()
        try {
            Run(cmd, workingDir, , &pid)
        } catch as e {
            DetectHiddenWindows prevDetect
            throw e
        }

        targetHwnd := 0
        loop 8 {
            if (pid != 0 && WinExist("ahk_pid " . pid)) {
                targetHwnd := WinExist("ahk_pid " . pid)
                break
            }

            currentWindows := WinGetList("ahk_class ConsoleWindowClass")
            for hwnd in currentWindows {
                found := false
                for oldHwnd in existingWindows {
                    if (hwnd == oldHwnd) {
                        found := true
                        break
                    }
                }
                if (!found) {
                    targetHwnd := hwnd
                    break
                }
            }
            if (targetHwnd != 0)
                break

            currentWT := WinGetList("ahk_class CASCADIA_HOSTING_WINDOW_CLASS")
            for hwnd in currentWT {
                found := false
                for oldHwnd in existingWT {
                    if (hwnd == oldHwnd) {
                        found := true
                        break
                    }
                }
                if (!found) {
                    targetHwnd := hwnd
                    break
                }
            }
            if (targetHwnd != 0)
                break

            Sleep 50
        }

        if (targetHwnd != 0) {
            try {
                MouseGetPos(&mX, &mY)
                matched := false
                loop MonitorGetCount() {
                    MonitorGetWorkArea(A_Index, &wLeft, &wTop, &wRight, &wBottom)
                    if (mX >= wLeft && mX <= wRight && mY >= wTop && mY <= wBottom) {
                        targetLeft := wLeft - 3
                        targetTop := wTop + 5
                        matched := true
                        break
                    }
                }
                if (!matched) {
                    MonitorGetWorkArea(1, &wLeft, &wTop, &wRight, &wBottom)
                    targetLeft := wLeft - 3
                    targetTop := wTop + 5
                }
                WinMove(targetLeft, targetTop, , , "ahk_id " . targetHwnd)
            } catch {
            }
        }

        DetectHiddenWindows prevDetect
        return targetHwnd != 0
    }
}

class AudioWatcher {
    static deviceEnumerator := 0
    static hpId := ""
    static lastStablePlugged := ""
    static pendingPlugged := ""
    static pendingSince := 0
    static lastResolveTick := 0
    static timerFn := 0
    static RESOLVE_BACKOFF_MS := 10000

    static Start() {
        cfg := Config.AUDIO_AUTOSWITCH
        if (!(cfg is Map) || !cfg.Has("enabled") || !cfg["enabled"])
            return
        if (cfg["headphoneEndpoint"] = "")
            return

        this.Stop()
        try {
            this.deviceEnumerator := ComObject(AudioEndpoint.CLSID_MMDeviceEnumerator, AudioEndpoint.IID_IMMDeviceEnumerator)
            this.ResolveHeadphoneId(true)
            if (this.hpId != "") {
                state := AudioEndpoint.GetEndpointState(this.deviceEnumerator, this.hpId)
                if (state != 0)
                    this.lastStablePlugged := (state = AudioEndpoint.DEVICE_STATE_ACTIVE)
            }
            this.timerFn := () => this.Poll()
            SetTimer(this.timerFn, cfg["pollIntervalMs"])
        } catch as e {
            try Logger.Log(Logger.FormatError("AudioWatcher start failed", e))
            this.Stop()
        }
    }

    static Stop() {
        if (this.timerFn) {
            try SetTimer(this.timerFn, 0)
            this.timerFn := 0
        }
        this.deviceEnumerator := 0
        this.hpId := ""
        this.lastStablePlugged := ""
        this.pendingPlugged := ""
        this.pendingSince := 0
        this.lastResolveTick := 0
    }

    static ResolveHeadphoneId(force := false) {
        if (!force && (A_TickCount - this.lastResolveTick) < this.RESOLVE_BACKOFF_MS)
            return
        this.lastResolveTick := A_TickCount
        try {
            if (!this.deviceEnumerator)
                this.deviceEnumerator := ComObject(AudioEndpoint.CLSID_MMDeviceEnumerator, AudioEndpoint.IID_IMMDeviceEnumerator)
            this.hpId := AudioEndpoint.FindEndpointIdByName(
                this.deviceEnumerator,
                0,
                Config.AUDIO_AUTOSWITCH["headphoneEndpoint"],
                AudioEndpoint.DEVICE_STATE_PRESENT_MASK
            )
        } catch {
            this.hpId := ""
        }
    }

    static IsResoundActive() {
        try {
            defaultId := AudioEndpoint.GetDefaultEndpointId(this.deviceEnumerator, 0, 0)
            if (defaultId = "")
                return false
            res := AudioEndpoint.FindEndpoint(this.deviceEnumerator, 0, "", defaultId)
            return InStr(res["defaultName"], "Resound") ? true : false
        } catch {
            return false
        }
    }

    static Poll() {
        try {
            if (!this.deviceEnumerator)
                this.deviceEnumerator := ComObject(AudioEndpoint.CLSID_MMDeviceEnumerator, AudioEndpoint.IID_IMMDeviceEnumerator)

            if (this.hpId = "") {
                this.ResolveHeadphoneId()
                if (this.hpId = "")
                    return
            }

            state := AudioEndpoint.GetEndpointState(this.deviceEnumerator, this.hpId)
            if (state = 0) {
                this.hpId := ""
                this.ResolveHeadphoneId()
                return
            }

            isPlugged := (state = AudioEndpoint.DEVICE_STATE_ACTIVE)
            if (this.lastStablePlugged = "") {
                this.lastStablePlugged := isPlugged
                return
            }

            if (isPlugged = this.lastStablePlugged) {
                this.pendingPlugged := ""
                this.pendingSince := 0
                return
            }

            debounceMs := Config.AUDIO_AUTOSWITCH["debounceMs"]
            if (this.pendingPlugged != isPlugged) {
                this.pendingPlugged := isPlugged
                this.pendingSince := A_TickCount
                if (debounceMs > 0)
                    return
            } else if ((A_TickCount - this.pendingSince) < debounceMs) {
                return
            }

            this.lastStablePlugged := isPlugged
            this.pendingPlugged := ""
            this.pendingSince := 0

            ; Do not hijack audio while Bluetooth speaker (Resound) is active.
            if (this.IsResoundActive())
                return

            if (isPlugged) {
                profileKey := Config.AUDIO_AUTOSWITCH["pluggedInProfile"]
                if (AudioActions.SwitchToProfile(profileKey, profileKey)) {
                    hint := Config.AUDIO_AUTOSWITCH["pluggedInHint"]
                    if (hint != "")
                        NotificationManager.ShowTransient(hint, 3500)
                }
            } else {
                profileKey := Config.AUDIO_AUTOSWITCH["unpluggedProfile"]
                AudioActions.SwitchToProfile(profileKey, profileKey)
            }
        } catch as e {
            try Logger.Log(Logger.FormatError("AudioWatcher poll error", e))
        }
    }
}


class AppActions {
    static Run(path, args := "", name := "", workingDir := "") {
        if (name != "")
            NotificationManager.ShowTransient(name)
        try {
            if InStr(path, "://") || (RegExMatch(path, "^[a-zA-Z][a-zA-Z0-9+.-]+:") && !RegExMatch(path, "^[a-zA-Z]:[\\/]")) {
                Run(path)
            } else {
                if (InStr(path, "\") && !FileExist(path)) {
                    TrayTip(name != "" ? name : path, "Application not found", 2)
                    return
                }
                if (!InStr(path, "\") && !FileExist(path) && !Win32.SearchSystemPath(path)) {
                    TrayTip(name != "" ? name : path, "Application not found", 2)
                    return
                }
                Win32.SmartRun(path, args, workingDir)
            }
        } catch as e {
            ErrorHandler.HandleLaunchError("Launch Error", e)
        }
    }

    static RunAndNotify(path, args, name) {
        NotificationManager.ShowTransient(name)
        this.Run(path, args, name)
    }

    static LaunchChrome(pressDuration) {
        chromePath := AppResolver.Get("Chrome", "chrome.exe")
        if (chromePath = "chrome.exe" && !FileExist(chromePath) && !Win32.SearchSystemPath(chromePath)) {
            NotificationManager.ShowTransient("Opening Default Browser")
            try {
                if (pressDuration >= Config.LONG_PRESS_THRESHOLD)
                    Run(Win32.ResolveNativePath("cmd.exe") . " /c start microsoft-edge:-private")
                else
                    Run(Win32.ResolveNativePath("cmd.exe") . " /c start https://www.google.com")
            } catch as e {
                ErrorHandler.HandleLaunchError("Failed to launch Browser", e)
            }
            KeyWait "c", "T2"
            return
        }

        if (pressDuration >= Config.LONG_PRESS_THRESHOLD) {
            guard := Wow64RedirectionGuard()
            try {
                Run('"' . chromePath . '" --incognito')
            } catch as e {
                ErrorHandler.HandleLaunchError("Failed to launch Chrome", e)
                KeyWait "c"
                return
            }
            KeyWait "c"
        } else {
            KeyWait "c"
            guard := Wow64RedirectionGuard()
            try {
                Run('"' . chromePath . '"')
            } catch as e {
                ErrorHandler.HandleLaunchError("Failed to launch Chrome", e)
                return
            }
        }

        if WinWait("ahk_exe chrome.exe", , Config.WINDOW_WAIT_TIMEOUT) {
            try WinMaximize("ahk_exe chrome.exe")
        } else {
            NotificationManager.ShowTransient("Chrome window not detected")
        }
    }

    static LaunchMicrosoftStore() {
        NotificationManager.ShowTransient("Microsoft Store")
        try {
            Run("ms-windows-store:")
        } catch {
            try {
                Run("explorer.exe shell:AppsFolder\Microsoft.WindowsStore_8wekyb3d8bbwe!App")
            } catch as e {
                ErrorHandler.HandleLaunchError("Microsoft Store", e)
            }
        }
    }

    static LaunchRazer71() {
        razer71Path := AppResolver.Get("Razer71", "rzappengine.exe", [
            "%ProgramFiles%\Razer\RzAppEngine\rzappengine.exe",
            "%StartMenuCommon%\Programs\Razer\7.1 Surround Sound.lnk"
        ])
        SplitPath razer71Path, , &razer71Dir
        this.Run(razer71Path, "--url-params=apps=7.1-surround-sound --disable-background-timer-throttling",
            "7.1 Surround Sound", razer71Dir)
    }
}

class AudioActions {
    static SwitchToProfile(key, fallbackLabel) {
        if (Config.AUDIO_PROFILES.Has(key)) {
            p := Config.AUDIO_PROFILES[key]
            playbackFallback := p.Has("playbackFallback") ? p["playbackFallback"] : ""
            micFallback := p.Has("micFallback") ? p["micFallback"] : ""
            initialVolume := p.Has("initialVolume") ? p["initialVolume"] : ""
            AudioEndpoint.SwitchOutput(p["playback"], p["volume"], p["label"], p["mic"], playbackFallback, micFallback, initialVolume)
            return true
        }
        NotificationManager.ShowTransient("Audio profile not configured: " . fallbackLabel)
        return false
    }

    static SwitchToSony() {
        this.SwitchToProfile("sony", "Sony MDRX-50")
    }

    static SwitchToBlackShark() {
        this.SwitchToProfile("blackShark", "Black Shark V2")
    }

    static SwitchToResound() {
        this.SwitchToProfile("resound", "Resound")
    }

    static SwitchToHeat() {
        this.SwitchToProfile("heat", "Heat")
    }
}

class UtilityActions {
    static ConvertToWSLPath(winPath) {
        if (winPath = "")
            return ""
        unixPath := StrReplace(winPath, "\", "/")
        if (RegExMatch(unixPath, "i)^//wsl(?:\.localhost)?/[^/]+(/.*)?$", &m)) {
            return m[1] != "" ? m[1] : "/"
        } else if (SubStr(unixPath, 2, 1) = ":") {
            drive := Format("{:L}", SubStr(unixPath, 1, 1))
            unixPath := "/mnt/" . drive . SubStr(unixPath, 3)
        }
        return unixPath
    }

    static ZipHasRootFolder(zipPath) {
        try {
            shell := ComObject("Shell.Application")
            zipObj := shell.Namespace(zipPath)
            if (zipObj) {
                items := zipObj.Items()
                if (items.Count = 1) {
                    return items.Item(0).IsFolder ? true : false
                }
            }
        }
        return false
    }

    static ExtractSelectedZip() {
        winClass := WinGetClass("A")
        if (winClass != "CabinetWClass" && winClass != "ExploreWClass")
            return
        selectedPath := ShellExplorer.GetSelectedFilePath()
        if (selectedPath = "")
            return
        SplitPath selectedPath, , &fileDir, &fileExtension, &nameNoExt
        if (fileExtension != "zip" && fileExtension != "ZIP")
            return

        hasRootFolder := this.ZipHasRootFolder(selectedPath)
        targetDir := hasRootFolder ? fileDir : (fileDir . "\" . nameNoExt)

        winrarPath := AppResolver.Get("WinRAR", "WinRAR.exe", [
            "%ProgramFiles%\WinRAR\WinRAR.exe",
            "%ProgramFiles(x86)%\WinRAR\WinRAR.exe"
        ])
        if FileExist(winrarPath) {
            guard := Wow64RedirectionGuard()
            Run('"' . winrarPath . '" x -o+ "' . selectedPath . '" "' . targetDir . '"')
            return
        }

        tarExe := Win32.ResolveNativePath("tar.exe")
        if FileExist(tarExe) {
            try DirCreate(targetDir)
            guard := Wow64RedirectionGuard()
            Run('"' . tarExe . '" -xf "' . selectedPath . '" -C "' . targetDir . '"', , "Hide")
            return
        }

        try {
            DirCreate(targetDir)
            shell := ComObject("Shell.Application")
            zipFolder := shell.Namespace(selectedPath)
            destFolder := shell.Namespace(targetDir)
            if (zipFolder && destFolder) {
                destFolder.CopyHere(zipFolder.Items(), 4 | 16 | 512 | 1024)
            }
        }
    }

    static PasteClipboardAsWSL() {
        static isPasting := false
        if (isPasting)
            return

        clipText := Trim(A_Clipboard, '`t`n`r "')
        if (clipText != "" && (RegExMatch(clipText, "i)^[A-Z]:") || InStr(clipText, "\"))) {
            isPasting := true
            wslPath := this.ConvertToWSLPath(clipText)
            oldClip := ClipboardAll()
            A_Clipboard := wslPath
            Send("^v")
            Sleep 50
            A_Clipboard := oldClip
            isPasting := false
        } else {
            Send("^v")
        }
    }

    static EmptyRecycleBin() {
        result := MsgBox("Are you sure you want to permanently delete all items in the Recycle Bin?", "Empty Recycle Bin", 4)
        if (result = "Yes") {
            try {
                DllCall("shell32\SHEmptyRecycleBin", "Ptr", 0, "Ptr", 0, "UInt", 0x1)
                NotificationManager.ShowTransient("Recycle Bin emptied")
            } catch as e {
                ErrorHandler.HandleLaunchError("Failed to empty Recycle Bin", e)
            }
        }
    }
}

; --- Initialization ---
Config.Init()
ErrorHandler.Init()
AudioEndpoint.Init()
AudioWatcher.Start()
OnExit((*) => AudioWatcher.Stop())

; --- Process PID Registration ---
try {
    pidDir := EnvGet("LOCALAPPDATA") ? (EnvGet("LOCALAPPDATA") . "\Programs\xtkeys") : A_ScriptDir
    if !DirExist(pidDir)
        DirCreate(pidDir)
    f := FileOpen(pidDir . "\hotkeys.pid", "w")
    f.Write(DllCall("GetCurrentProcessId"))
    f.Close()
} catch {
}

; --- Auto-Reload Watcher ---
global ScriptModTime := ""
SetTimer WatchScript, 3000

WatchScript() {
    global ScriptModTime
    try {
        curModTime := FileGetTime(A_ScriptFullPath)
    } catch {
        return
    }
    if (ScriptModTime = "") {
        ScriptModTime := curModTime
        return
    }
    if (curModTime != ScriptModTime) {
        ToolTip("Reloading Script...")
        SetTimer(() => ToolTip(), -1000)
        Reload()
    }
}

; --- Watchdog Registration ---
ProcessWatchdog.Register("rzappengine.exe", "7.1 Surround Sound", () => AppActions.LaunchRazer71())

if (Config.WATCHDOG_ENABLED) {
    SetTimer(() => ProcessWatchdog.Poll(), Config.WATCHDOG_INTERVAL_MS)
}

; --- Bindings ---

; ====================[ Application & Utility Hotkeys ]====================
!0:: AppActions.Run("calc.exe", "", "Calculator")

!1:: {
    doublePress() {
        photoshopPath := AppResolver.Get("Photoshop", "Photoshop.exe", [
            "%ProgramFiles%\Adobe\Adobe Photoshop 2024\Photoshop.exe",
            "%ProgramFiles%\Adobe\Adobe Photoshop 2023\Photoshop.exe",
            "%ProgramFiles%\Adobe\Adobe Photoshop 2022\Photoshop.exe",
            "%ProgramFiles%\Adobe\Adobe Photoshop 2021\Photoshop.exe",
            "%ProgramFiles%\Adobe\Adobe Photoshop 2020\Photoshop.exe",
            "%ProgramFiles%\Adobe\Adobe Photoshop CC 2019\Photoshop.exe",
            "%ProgramFilesCommon%\Adobe Photoshop.lnk",
            "%StartMenuCommon%\Programs\Adobe Photoshop.lnk",
            "%StartMenu%\Programs\Adobe Photoshop.lnk"
        ])
        SplitPath photoshopPath, , &photoshopDir
        AppActions.Run(photoshopPath, "", "Photoshop", photoshopDir)
    }
    GestureManager.HandleDoublePress("Photoshop", "", doublePress)
}

!7:: AppActions.LaunchRazer71()

!a:: {
    antigravityPath := AppResolver.Get("Antigravity", "Antigravity IDE.exe", [
        "%LocalAppData%\Programs\Antigravity IDE\Antigravity IDE.exe",
        "%LocalAppData%\Programs\Antigravity IDE\bin\antigravity-ide.cmd",
        "%ProgramFiles%\Antigravity IDE\Antigravity IDE.exe",
        "%ProgramFiles(x86)%\Antigravity IDE\Antigravity IDE.exe",
        "%StartMenu%\Programs\Antigravity\Antigravity.lnk",
        "%StartMenu%\Programs\Antigravity IDE\Antigravity IDE.lnk"
    ])
    GestureManager.HandleContextHotkey("a", "Antigravity", antigravityPath)
}

#MaxThreadsPerHotkey 1
!c:: {
    pressStart := A_TickCount
    KeyWait "c", "T" . (Config.LONG_PRESS_THRESHOLD / 1000)
    pressDuration := A_TickCount - pressStart
    AppActions.LaunchChrome(pressDuration)
}
#MaxThreadsPerHotkey 1

!e:: {
    outlookPath := AppResolver.Get("Outlook", "", [
        "%AppData%\Microsoft\Windows\Start Menu\Programs\Chrome Apps\Outlook (PWA).lnk",
        "%StartMenuCommon%\Programs\Chrome Apps\Outlook (PWA).lnk"
    ])
    if (outlookPath != "" && FileExist(outlookPath)) {
        WindowManager.LaunchAndMaximize(outlookPath, "Outlook", Config.WINDOW_WAIT_TIMEOUT, "Outlook")
    } else {
        try {
            AppActions.Run("ms-outlook://", "", "Outlook")
        } catch {
            AppActions.Run("https://outlook.live.com", "", "Outlook")
        }
    }
}

!g:: {
    gitBashPath := AppResolver.Get("GitBash", "git-bash.exe", [
        "%ProgramFiles%\Git\git-bash.exe",
        "%ProgramFiles(x86)%\Git\git-bash.exe"
    ], [
        "HKEY_LOCAL_MACHINE\SOFTWARE\GitForWindows|InstallPath"
    ])
    wtPath := EnvGet("LOCALAPPDATA") "\Microsoft\WindowsApps\wt.exe"

    now := A_TickCount
    last := GestureManager.lastPresses.Has("g") ? GestureManager.lastPresses["g"] : 0

    if (now - last < Config.DOUBLE_PRESS_DELAY) {
        GestureManager.lastPresses["g"] := 0
        if GestureManager.timers.Has("g") {
            SetTimer GestureManager.timers["g"], 0
            GestureManager.timers.Delete("g")
        }
        dir := ShellExplorer.GetValidExplorerPath()
        if (dir != "") {
            NotificationManager.ShowTransient("Git Bash")
            wtDir := StrReplace(dir, ";", "\;")
            if (SubStr(wtDir, -1) == "\")
                wtDir .= "."
            if FileExist(wtPath) {
                try {
                    Run('"' . wtPath . '" -w new -p "Git Bash" -d "' . wtDir . '"')
                } catch as e {
                    NotificationManager.ShowTransient("WT failed, using Git Bash")
                    AppActions.Run(gitBashPath, '--cd="' . dir . '"')
                }
            } else {
                NotificationManager.ShowTransient("wt.exe not found, using Git Bash")
                AppActions.Run(gitBashPath, '--cd="' . dir . '"')
            }
        }
    } else {
        GestureManager.lastPresses["g"] := now
        _wtPath := wtPath
        _gitBashPath := gitBashPath
        timerFn := () => (
            GestureManager.timers.Delete("g"),
            NotificationManager.ShowTransient("Git Bash"),
            FileExist(_wtPath)
                ? (Run('"' . _wtPath . '" -w new -p "Git Bash"'), 0)
                : (NotificationManager.ShowTransient("wt.exe not found, using Git Bash"),
                   AppActions.Run(_gitBashPath, "--cd-to-home"), 0)
        )
        GestureManager.timers["g"] := timerFn
        SetTimer timerFn, -Config.DOUBLE_PRESS_DELAY
    }
}

!h:: {
    headlampPath := AppResolver.Get("Headlamp", "Headlamp.exe", [
        "%LocalAppData%\Programs\Headlamp\Headlamp.exe",
        "%ProgramFiles%\Headlamp\Headlamp.exe",
        "%StartMenu%\Programs\Headlamp.lnk",
        "%StartMenuCommon%\Programs\Headlamp.lnk"
    ])
    NotificationManager.ShowTransient("Headlamp")
    WindowManager.LaunchAndMaximize(headlampPath, "ahk_exe Headlamp.exe", Config.WINDOW_WAIT_TIMEOUT, "Headlamp")
}

!i:: {
    instagramPath := AppResolver.Get("Instagram", "", [
        "%AppData%\Microsoft\Windows\Start Menu\Programs\Chrome Apps\Instagram.lnk",
        "%StartMenuCommon%\Programs\Chrome Apps\Instagram.lnk",
        "%ProgramFiles%\Instagram.lnk",
        "%StartMenuCommon%\Programs\Instagram.lnk",
        "%StartMenu%\Programs\Instagram.lnk"
    ])
    if (instagramPath != "" && FileExist(instagramPath)) {
        NotificationManager.ShowTransient("Instagram")
        WindowManager.LaunchAndMaximize(instagramPath, "Instagram", Config.WINDOW_WAIT_TIMEOUT, "Instagram")
    } else {
        try {
            AppActions.Run("instagram://", "", "Instagram")
        } catch {
            AppActions.Run("https://www.instagram.com", "", "Instagram")
        }
    }
}

!m:: AppActions.LaunchMicrosoftStore()
!n:: AppActions.Run("notepad.exe", "", "Notepad")

#MaxThreadsPerHotkey 1
!o:: {
    userHome := EnvGet("USERPROFILE")
    pressStart := A_TickCount
    KeyWait "o", "T" . (Config.LONG_PRESS_THRESHOLD / 1000)
    pressDuration := A_TickCount - pressStart

    if (pressDuration >= Config.LONG_PRESS_THRESHOLD) {
        dir := ShellExplorer.GetValidExplorerPath()
        if (dir != "") {
            NotificationManager.ShowTransient("Admin CMD in Folder")
            try {
                WindowManager.LaunchAndPosition("*RunAs cmd.exe", dir)
            } catch as e {
                if (A_LastError != 1223)
                    ErrorHandler.HandleLaunchError("Failed to launch Admin CMD in Folder", e)
            }
        }
        KeyWait "o"
    } else {
        singlePress() {
            NotificationManager.ShowTransient("CMD")
            try
                WindowManager.LaunchAndPosition("cmd.exe", userHome)
            catch as e
                ErrorHandler.HandleLaunchError("Failed to launch CMD", e)
        }
        doublePress() {
            winClass := ""
            try winClass := WinGetClass("A")
            dir := ""
            if (winClass = "CabinetWClass" || winClass = "ExploreWClass")
                dir := ShellExplorer.GetActiveExplorerPath()

            if (dir != "") {
                NotificationManager.ShowTransient("CMD in Folder")
                try
                    WindowManager.LaunchAndPosition("cmd.exe", dir)
                catch as e
                    ErrorHandler.HandleLaunchError("Failed to launch CMD", e)
            } else {
                NotificationManager.ShowTransient("Admin CMD")
                try
                    WindowManager.LaunchAndPosition("*RunAs cmd.exe", userHome)
                catch as e {
                    if (A_LastError != 1223)
                        ErrorHandler.HandleLaunchError("Failed to launch Admin CMD", e)
                }
            }
        }
        GestureManager.HandleDoublePress("CMD", singlePress, doublePress)
    }
}
#MaxThreadsPerHotkey 1

#MaxThreadsPerHotkey 1
!p:: {
    userHome := EnvGet("USERPROFILE")
    pressStart := A_TickCount
    KeyWait "p", "T" . (Config.LONG_PRESS_THRESHOLD / 1000)
    pressDuration := A_TickCount - pressStart

    if (pressDuration >= Config.LONG_PRESS_THRESHOLD) {
        dir := ShellExplorer.GetValidExplorerPath()
        if (dir != "") {
            NotificationManager.ShowTransient("Admin PowerShell in Folder")
            try {
                WindowManager.LaunchAndPosition("*RunAs powershell.exe", dir)
            } catch as e {
                if (A_LastError != 1223)
                    ErrorHandler.HandleLaunchError("Failed to launch Admin PowerShell in Folder", e)
            }
        }
        KeyWait "p"
    } else {
        singlePress() {
            NotificationManager.ShowTransient("PowerShell")
            try
                WindowManager.LaunchAndPosition("powershell.exe", userHome)
            catch as e
                ErrorHandler.HandleLaunchError("Failed to launch PowerShell", e)
        }
        doublePress() {
            winClass := ""
            try winClass := WinGetClass("A")
            dir := ""
            if (winClass = "CabinetWClass" || winClass = "ExploreWClass")
                dir := ShellExplorer.GetActiveExplorerPath()

            if (dir != "") {
                NotificationManager.ShowTransient("PowerShell in Folder")
                try
                    WindowManager.LaunchAndPosition("powershell.exe", dir)
                catch as e
                    ErrorHandler.HandleLaunchError("Failed to launch PowerShell", e)
            } else {
                NotificationManager.ShowTransient("Admin PowerShell")
                try
                    WindowManager.LaunchAndPosition("*RunAs powershell.exe", userHome)
                catch as e {
                    if (A_LastError != 1223)
                        ErrorHandler.HandleLaunchError("Failed to launch Admin PowerShell", e)
                }
            }
        }
        GestureManager.HandleDoublePress("PowerShell", singlePress, doublePress)
    }
}
#MaxThreadsPerHotkey 1

!q:: WindowManager.SafeCloseActiveWindow()

!s:: {
    slackPath := AppResolver.Get("Slack", "slack.exe", [
        "%LocalAppData%\slack\slack.exe",
        "%ProgramFiles%\Slack\slack.exe",
        "%StartMenuCommon%\Programs\Slack.lnk"
    ])
    if (slackPath != "" && (FileExist(slackPath) || Win32.SearchSystemPath(slackPath))) {
        WindowManager.LaunchAndMaximize(slackPath, "ahk_exe slack.exe", Config.WINDOW_WAIT_TIMEOUT, "Slack")
    } else {
        AppActions.Run("slack://", "", "Slack")
    }
}

!t:: {
    telegramPath := AppResolver.Get("Telegram", "", [
        "%AppData%\Microsoft\Windows\Start Menu\Programs\Chrome Apps\Telegram Web.lnk",
        "%StartMenuCommon%\Programs\Chrome Apps\Telegram Web.lnk"
    ])
    if (telegramPath != "" && FileExist(telegramPath)) {
        NotificationManager.ShowTransient("Telegram")
        WindowManager.LaunchAndMaximize(telegramPath, "Telegram", Config.WINDOW_WAIT_TIMEOUT)
    } else {
        AppActions.Run("tg://", "", "Telegram")
    }
}

!u:: {
    singlePress() {
        NotificationManager.ShowTransient("WSL")
        try
            WindowManager.LaunchAndPosition('wsl.exe --cd ~')
        catch as e
            NotificationManager.ShowTransient("Failed to launch WSL`nIs WSL installed? " . e.Message)
    }
    doublePress() {
        dir := ShellExplorer.GetValidExplorerPath()
        if (dir != "") {
            NotificationManager.ShowTransient("WSL")
            try
                WindowManager.LaunchAndPosition('wsl.exe --cd "' . dir . '"')
            catch as e
                NotificationManager.ShowTransient("Failed to launch WSL`nIs WSL installed? " . e.Message)
        }
    }
    GestureManager.HandleDoublePress("WSL", singlePress, doublePress)
}

!v:: {
    vscodePath := AppResolver.Get("VSCode", "Code.exe", [
        "%LocalAppData%\Programs\Microsoft VS Code\Code.exe",
        "%ProgramFiles%\Microsoft VS Code\Code.exe"
    ])
    if (vscodePath != "" && (FileExist(vscodePath) || Win32.SearchSystemPath(vscodePath))) {
        GestureManager.HandleContextHotkey("v", "VS Code", vscodePath)
    } else {
        AppActions.Run("https://vscode.dev", "", "VS Code Web")
    }
}

!+v:: UtilityActions.PasteClipboardAsWSL()

!w:: {
    whatsappPath := AppResolver.Get("WhatsApp", "", [
        "%AppData%\Microsoft\Windows\Start Menu\Programs\Chrome Apps\WhatsApp Web.lnk",
        "%StartMenuCommon%\Programs\Chrome Apps\WhatsApp Web.lnk",
        "%ProgramFiles%\WhatsApp.lnk",
        "%StartMenuCommon%\Programs\WhatsApp.lnk",
        "%StartMenu%\Programs\WhatsApp.lnk"
    ])
    if (whatsappPath != "" && (FileExist(whatsappPath) || InStr(whatsappPath, "\") = 0)) {
        NotificationManager.ShowTransient("WhatsApp")
        WindowManager.LaunchAndMaximize(whatsappPath, "WhatsApp", Config.WINDOW_WAIT_TIMEOUT, "WhatsApp")
    } else {
        AppActions.Run("whatsapp://", "", "WhatsApp")
    }
}

!y:: {
    youtubePath := AppResolver.Get("YouTube", "", [
        "%AppData%\Microsoft\Windows\Start Menu\Programs\Chrome Apps\YouTube.lnk",
        "%StartMenuCommon%\Programs\Chrome Apps\YouTube.lnk"
    ])
    if (youtubePath != "" && FileExist(youtubePath)) {
        WindowManager.LaunchAndMaximize(youtubePath, "YouTube", Config.WINDOW_WAIT_TIMEOUT, "YouTube")
    } else {
        AppActions.Run("https://www.youtube.com", "", "YouTube")
    }
}

!z:: UtilityActions.ExtractSelectedZip()

^+!Delete:: UtilityActions.EmptyRecycleBin()

; ====================[ Audio Switcher Hotkeys ]====================
^+q:: AudioActions.SwitchToSony()
^+x:: AudioActions.SwitchToBlackShark()
^+y:: AudioActions.SwitchToResound()
^+z:: AudioActions.SwitchToHeat()