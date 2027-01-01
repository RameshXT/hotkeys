#Requires AutoHotkey v2.0.26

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
