#Requires AutoHotkey v2.0.26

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
