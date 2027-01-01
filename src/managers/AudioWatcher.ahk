#Requires AutoHotkey v2.0.26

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
            match := AudioEndpoint.FindEndpoint(
                this.deviceEnumerator,
                0,
                Config.AUDIO_AUTOSWITCH["headphoneEndpoint"],
                "",
                AudioEndpoint.DEVICE_STATE_PRESENT_MASK
            )
            this.hpId := match["id"]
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
