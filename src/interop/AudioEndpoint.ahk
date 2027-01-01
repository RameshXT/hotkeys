#Requires AutoHotkey v2.0.26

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
