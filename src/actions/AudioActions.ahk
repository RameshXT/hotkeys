#Requires AutoHotkey v2.0.26

class AudioActions {
    static SwitchToProfile(key, fallbackLabel) {
        if (Config.AUDIO_PROFILES.Has(key)) {
            p := Config.AUDIO_PROFILES[key]
            AudioEndpoint.SwitchOutput(p["playback"], p["volume"], p["label"], p["mic"])
            return
        }
        NotificationManager.ShowTransient("Audio profile not configured: " . fallbackLabel)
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
