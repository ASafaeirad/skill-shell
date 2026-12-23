import QtQuick

LevelRow {
    id: audioRow

    required property var audio

    enabled: !!audio
    canMute: true
    muted: audio?.muted ?? false
    value: audio?.volume ?? 0
    onMuteToggled: audio.muted = !audio.muted
    onMoved: value => {
        audio.volume = value;
        // Reaching for the level means wanting to hear it.
        if (audio.muted)
            audio.muted = false;
    }
}
