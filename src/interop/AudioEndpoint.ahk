#Requires AutoHotkey v2.0.26

class AudioEndpoint {
    static CLSID_MMDeviceEnumerator := "{BCDE0395-E52F-467C-8E3D-C4579291692E}"
    static IID_IMMDeviceEnumerator := "{A95664D2-9614-4F35-A746-DE8DB63617E6}"
    static CLSID_PolicyConfigClient := "{870AF99C-171D-4F9E-AF0D-E63DF40C2BC9}"
    static IID_IPolicyConfig := "{F8679F50-850A-41CF-9C72-430F290290C8}"
    static PKEY_FriendlyName_FMTID := "{A45C254E-DF1C-4EFD-8020-67D146A850E0}"
    static PKEY_FriendlyName_PID := 14
    static DEVICE_STATE_ACTIVE := 1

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
                    ; Surround is shared by Sony and Black Shark V2, so leave lastDevice empty until switched.
                    if (profile["playback"] != Config.AUDIO_DEVICE_1) {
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

    static GetDefaultEndpointId(deviceEnumerator, dataFlow) {
        defaultDevice := 0
        idPtr := 0
        defaultId := ""
        try {
            ComCall(4, deviceEnumerator, "int", dataFlow, "int", 0, "ptr*", &defaultDevice := 0)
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

    static FindEndpoint(deviceEnumerator, dataFlow, nameSubstr, defaultId := "") {
        collection := 0
        targetId := ""
        targetName := ""
        defaultName := ""
        exactMatched := false
        propKey := this.BuildFriendlyNamePropKey()

        try {
            ComCall(3, deviceEnumerator, "int", dataFlow, "uint", this.DEVICE_STATE_ACTIVE, "ptr*", &collection := 0)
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

    static SetDefaultEndpointAllRoles(policyConfig, endpointId) {
        ComCall(13, policyConfig, "str", endpointId, "uint", 0)
        ComCall(13, policyConfig, "str", endpointId, "uint", 1)
        ComCall(13, policyConfig, "str", endpointId, "uint", 2)
    }

    static SwitchOutput(deviceNameSubstr, targetVolume := "", friendlyNameOverride := "", micNameSubstr := "") {
        if (deviceNameSubstr = "") {
            NotificationManager.ShowTransient("Audio device name is empty")
            return
        }

        deviceEnumerator := 0
        policyConfig := 0
        try {
            deviceEnumerator := ComObject(this.CLSID_MMDeviceEnumerator, this.IID_IMMDeviceEnumerator)
            defaultId := this.GetDefaultEndpointId(deviceEnumerator, 0)
            renderMatch := this.FindEndpoint(deviceEnumerator, 0, deviceNameSubstr, defaultId)
            targetId := renderMatch["id"]
            targetName := renderMatch["name"]
            defaultFriendlyName := renderMatch["defaultName"]

            if (targetId = "") {
                NotificationManager.ShowTransient("Audio device not found: " . deviceNameSubstr)
                return
            }

            if (this.lastDevice != "" && defaultFriendlyName != "") {
                try this.volumeHistory[this.lastDevice] := SoundGetVolume("", defaultFriendlyName)
            }

            policyConfig := ComObject(this.CLSID_PolicyConfigClient, this.IID_IPolicyConfig)
            if (targetId != defaultId) {
                try {
                    this.SetDefaultEndpointAllRoles(policyConfig, targetId)
                } catch as e {
                    NotificationManager.ShowTransient("Could not switch default audio device")
                    ErrorHandler.HandleLaunchError("Audio device switch failed", e)
                    return
                }
            }

            dispName := (friendlyNameOverride != "") ? friendlyNameOverride : targetName
            statusMsg := "Active: " . dispName

            try {
                if (targetVolume != "") {
                    SoundSetVolume(targetVolume, , targetName)
                } else if (this.volumeHistory.Has(dispName)) {
                    SoundSetVolume(this.volumeHistory[dispName], , targetName)
                }
            } catch as e {
                statusMsg .= " (vol error)"
                try Logger.Log(Logger.FormatError("Audio volume set failed for " . targetName, e))
            }
            this.lastDevice := dispName

            if (micNameSubstr != "") {
                defaultMicId := this.GetDefaultEndpointId(deviceEnumerator, 1)
                micMatch := this.FindEndpoint(deviceEnumerator, 1, micNameSubstr, defaultMicId)
                micId := micMatch["id"]
                if (micId = "") {
                    statusMsg .= " | mic not found: " . micNameSubstr
                } else if (micId != defaultMicId) {
                    try {
                        this.SetDefaultEndpointAllRoles(policyConfig, micId)
                    } catch as e {
                        statusMsg .= " (mic switch failed)"
                        ErrorHandler.HandleLaunchError("Microphone switch failed", e)
                    }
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

SetAudioOutput(deviceNameSubstr, targetVolume := "", friendlyNameOverride := "", micNameSubstr := "") {
    AudioEndpoint.SwitchOutput(deviceNameSubstr, targetVolume, friendlyNameOverride, micNameSubstr)
}
