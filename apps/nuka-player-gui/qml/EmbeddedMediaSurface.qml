import QtQuick
import QtMultimedia

Item {
    id: surface
    anchors.fill: parent
    property var controller: null

    MediaPlayer {
        id: mediaPlayer
        source: controller ? controller.mediaUrl : ""
        audioOutput: AudioOutput {
            id: audioOut
            volume: controller ? Math.min(1.0, controller.volume / 100.0) : 0.82
            muted: controller ? controller.muted : false
        }
        videoOutput: videoOut
        onPositionChanged: {
            if (controller) controller.onEmbeddedProgress(position, duration)
        }
        onDurationChanged: {
            if (controller) controller.onEmbeddedProgress(position, duration)
        }
        onPlaybackStateChanged: {
            if (controller) controller.onEmbeddedPlayingChanged(playbackState === MediaPlayer.PlayingState)
        }
    }

    VideoOutput {
        id: videoOut
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectFit
        visible: controller && controller.mediaKind !== "audio"
    }

    Connections {
        target: controller
        function onEmbeddedCommand(cmd, val) {
            if (cmd === "load") {
                mediaPlayer.source = val
                mediaPlayer.play()
            } else if (cmd === "play") {
                mediaPlayer.play()
            } else if (cmd === "pause") {
                mediaPlayer.pause()
            } else if (cmd === "seek") {
                mediaPlayer.position = Number(val)
            } else if (cmd === "volume") {
                audioOut.volume = Number(val)
            } else if (cmd === "mute") {
                audioOut.muted = Boolean(val)
            } else if (cmd === "speed") {
                mediaPlayer.playbackRate = Number(val)
            }
        }
    }
}
