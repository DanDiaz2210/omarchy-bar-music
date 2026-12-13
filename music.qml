import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property var bar
  property string moduleName
  property var settings

  readonly property color fg: bar ? bar.foreground : Commons.Color.foreground
  readonly property color barFg: bar && bar.barForeground ? bar.barForeground : fg
  readonly property color fgMuted: Qt.rgba(fg.r, fg.g, fg.b, 0.72)
  readonly property color fgSubtle: Qt.rgba(fg.r, fg.g, fg.b, 0.54)
  readonly property string fontName: bar ? bar.fontFamily : Style.font.family
  readonly property int maxLabelWidth: 116
  readonly property int marqueeGap: 32

  // Live playerctl follower state (works seamlessly with Zen Browser / Firefox and all MPRIS players)
  property string ctlStatus: ""
  property string ctlTitle: ""
  property string ctlArtist: ""
  property string ctlPlayer: ""

  // Popup state & playback position (polled only while popup is open)
  property bool popupOpen: false
  property real positionSec: 0
  property real lengthSec: 0

  // System audio sink (live-synced with keyboard volume keys via PipeWire)
  readonly property var audioSink: Pipewire.defaultAudioSink
  readonly property real sinkVolume: audioSink && audioSink.audio ? Math.max(0, Math.min(1, audioSink.audio.volume)) : 0
  readonly property bool sinkMuted: !!(audioSink && audioSink.audio && audioSink.audio.muted)
  readonly property string volumeIcon: {
    if (sinkMuted || sinkVolume <= 0) return ""
    if (sinkVolume >= 0.67) return ""
    if (sinkVolume >= 0.34) return ""
    return ""
  }

  readonly property var players: Mpris.players ? Mpris.players.values : []
  readonly property var activePlayer: selectActivePlayer(players)

  readonly property bool mprisPlaying: !!(activePlayer && activePlayer.isPlaying)
  readonly property string mprisTitle: activePlayer ? String(activePlayer.trackTitle || "").trim() : ""
  readonly property string mprisArtist: activePlayer ? String(activePlayer.trackArtist || "").trim() : ""
  readonly property string mprisIdentity: activePlayer ? String(activePlayer.identity || activePlayer.desktopEntry || "").trim() : ""

  readonly property bool isPlaying: mprisPlaying || ctlStatus === "Playing"
  readonly property string trackTitle: mprisTitle !== "" ? mprisTitle : ctlTitle
  readonly property string trackArtist: mprisArtist !== "" ? mprisArtist : ctlArtist
  readonly property string playerIdentity: mprisIdentity !== "" ? mprisIdentity : ctlPlayer
  readonly property bool hasMedia: isPlaying || trackTitle !== "" || trackArtist !== "" || (activePlayer !== null && ctlStatus === "Paused")

  readonly property string displayLabel: {
    if (trackTitle !== "" && trackArtist !== "") return trackTitle + " — " + trackArtist
    if (trackTitle !== "") return trackTitle
    if (trackArtist !== "") return trackArtist
    if (playerIdentity !== "") return playerIdentity
    return ""
  }

  readonly property string tooltipText: {
    if (!hasMedia) return ""
    var label = displayLabel !== "" ? displayLabel : "Música"
    return (isPlaying ? label : (label + " (En pausa)")) + "\nClic en el título para abrir reproductor"
  }

  property bool showControls: false
  readonly property bool tooltipHovered: visible && opacity > 0 && !popupOpen && rootHover.hovered
  property var barLevels20: [
    0.16, 0.22, 0.30, 0.38, 0.48, 0.56, 0.65, 0.74, 0.80, 0.78,
    0.76, 0.72, 0.64, 0.56, 0.48, 0.40, 0.34, 0.28, 0.22, 0.16
  ]
  readonly property var barLevels5: [
    ((barLevels20[0] || 0.16) + (barLevels20[1] || 0.16) + (barLevels20[2] || 0.16) + (barLevels20[3] || 0.16)) * 0.25,
    ((barLevels20[4] || 0.24) + (barLevels20[5] || 0.24) + (barLevels20[6] || 0.24) + (barLevels20[7] || 0.24)) * 0.25,
    ((barLevels20[8] || 0.34) + (barLevels20[9] || 0.34) + (barLevels20[10] || 0.34) + (barLevels20[11] || 0.34)) * 0.25,
    ((barLevels20[12] || 0.24) + (barLevels20[13] || 0.24) + (barLevels20[14] || 0.24) + (barLevels20[15] || 0.24)) * 0.25,
    ((barLevels20[16] || 0.16) + (barLevels20[17] || 0.16) + (barLevels20[18] || 0.16) + (barLevels20[19] || 0.16)) * 0.25
  ]
  property double lastCavaActiveMs: 0
  property bool cavaDisabled: false
  property real fallbackPhase: 0

  visible: hasMedia
  clip: true
  implicitHeight: bar ? bar.barSize : 26
  implicitWidth: !hasMedia ? 0 : (mainRow.implicitWidth + 10)

  Behavior on implicitWidth {
    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
  }

  function close() {
    popupOpen = false
  }

  function formatDuration(sec) {
    var total = Math.max(0, Math.floor(Number(sec) || 0))
    var hrs = Math.floor(total / 3600)
    var mins = Math.floor((total % 3600) / 60)
    var secs = total % 60
    var ss = (secs < 10 ? "0" : "") + secs
    if (hrs > 0) {
      var mm = (mins < 10 ? "0" : "") + mins
      return hrs + ":" + mm + ":" + ss
    }
    return mins + ":" + ss
  }

  function playerctlPrefix() {
    var p = String(ctlPlayer || "").trim()
    if (/^[a-zA-Z0-9._-]+$/.test(p)) return "playerctl -p " + p + " "
    return "playerctl "
  }

  function isProxyPlayer(player) {
    if (!player) return false
    var dbus = String(player.dbusName || "").toLowerCase()
    var entry = String(player.desktopEntry || "").toLowerCase()
    return dbus.indexOf("playerctld") !== -1 || entry === "playerctld"
  }

  function selectActivePlayer(list) {
    if (!list || list.length === 0) return null
    var playingReal = null
    var playingProxy = null
    var pausedReal = null
    var pausedProxy = null

    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p) continue
      var proxy = isProxyPlayer(p)
      var hasTrack = Boolean(p.trackTitle) || Boolean(p.trackArtist)

      if (p.isPlaying) {
        if (!proxy && !playingReal) playingReal = p
        else if (proxy && !playingProxy) playingProxy = p
      } else if (hasTrack) {
        if (!proxy && !pausedReal) pausedReal = p
        else if (proxy && !pausedProxy) pausedProxy = p
      }
    }

    return playingReal || playingProxy || pausedReal || pausedProxy
  }

  function triggerPrevious() {
    if (activePlayer && activePlayer.canGoPrevious) {
      activePlayer.previous()
    } else if (bar) {
      bar.run(playerctlPrefix() + "previous")
    }
    if (popupOpen) refreshPositionSoon.restart()
  }

  function triggerPlayPause() {
    if (activePlayer && (activePlayer.canTogglePlaying || activePlayer.canPlay || activePlayer.canPause)) {
      if (activePlayer.canTogglePlaying) activePlayer.togglePlaying()
      else if (activePlayer.isPlaying && activePlayer.canPause) activePlayer.pause()
      else if (activePlayer.canPlay) activePlayer.play()
    } else if (bar) {
      bar.run(playerctlPrefix() + "play-pause")
    }
    if (popupOpen) refreshPositionSoon.restart()
  }

  function triggerNext() {
    if (activePlayer && activePlayer.canGoNext) {
      activePlayer.next()
    } else if (bar) {
      bar.run(playerctlPrefix() + "next")
    }
    if (popupOpen) refreshPositionSoon.restart()
  }

  function seekBy(deltaSec) {
    if (!bar) return
    var absVal = Math.abs(deltaSec)
    var suffix = deltaSec >= 0 ? "+" : "-"
    bar.run(playerctlPrefix() + "position " + absVal + suffix)
    if (lengthSec > 0) {
      positionSec = Math.max(0, Math.min(lengthSec, positionSec + deltaSec))
    } else {
      positionSec = Math.max(0, positionSec + deltaSec)
    }
    refreshPositionSoon.restart()
  }

  function seekTo(targetSec) {
    if (!bar) return
    var clamped = Math.max(0, lengthSec > 0 ? Math.min(lengthSec, targetSec) : targetSec)
    bar.run(playerctlPrefix() + "position " + clamped.toFixed(1))
    positionSec = clamped
    refreshPositionSoon.restart()
  }

  function toggleMute() {
    if (audioSink && audioSink.audio) {
      audioSink.audio.muted = !audioSink.audio.muted
    } else if (bar) {
      bar.run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
    }
  }

  function adjustVolume(delta) {
    if (audioSink && audioSink.audio) {
      if (delta > 0 && audioSink.audio.muted) audioSink.audio.muted = false
      audioSink.audio.volume = Math.max(0, Math.min(1.0, audioSink.audio.volume + delta))
    } else if (bar) {
      bar.run("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ " + Math.round(Math.abs(delta) * 100) + "%" + (delta >= 0 ? "+" : "-"))
    }
  }

  function setVolume(ratio) {
    var clamped = Math.max(0, Math.min(1.0, ratio))
    if (audioSink && audioSink.audio) {
      if (clamped > 0 && audioSink.audio.muted) audioSink.audio.muted = false
      audioSink.audio.volume = clamped
    } else if (bar) {
      bar.run("wpctl set-volume @DEFAULT_AUDIO_SINK@ " + clamped.toFixed(2))
    }
  }

  function pollPosition() {
    if (!popupOpen || !hasMedia) return
    if (!positionProcess.running) positionProcess.running = true
  }

  function updateTooltip() {
    if (!bar) return
    if (tooltipHovered && hasMedia && tooltipText !== "") {
      bar.showTooltip(root, tooltipText)
    } else {
      bar.hideTooltip(root)
    }
  }

  onTooltipHoveredChanged: {
    if (tooltipHovered) {
      hideControlsTimer.stop()
      showControls = true
      updateTooltip()
    } else {
      hideControlsTimer.restart()
    }
  }

  onPopupOpenChanged: {
    if (popupOpen) {
      if (bar) bar.hideTooltip(root)
      pollPosition()
    }
  }

  onTooltipTextChanged: if (tooltipHovered) updateTooltip()
  onDisplayLabelChanged: {
    marqueeTrack.x = 0
    if (marqueeAnim.running) marqueeAnim.restart()
    if (popupOpen) refreshPositionSoon.restart()
  }
  onHasMediaChanged: {
    if (!hasMedia) {
      showControls = false
      popupOpen = false
      positionSec = 0
      lengthSec = 0
      if (bar) bar.hideTooltip(root)
    }
  }
  onPlayersChanged: {
    if (players.length === 0) {
      ctlStatus = ""
      ctlTitle = ""
      ctlArtist = ""
      ctlPlayer = ""
    }
  }
  Component.onDestruction: {
    if (bar) bar.hideTooltip(root)
  }

  HoverHandler {
    id: rootHover
  }

  PwObjectTracker {
    objects: root.audioSink ? [root.audioSink] : []
  }

  Timer {
    id: hideControlsTimer
    interval: 180
    repeat: false
    onTriggered: {
      if (!rootHover.hovered) {
        root.showControls = false
        if (root.bar) root.bar.hideTooltip(root)
      }
    }
  }

  Timer {
    id: positionPollTimer
    interval: 1000
    repeat: true
    running: root.popupOpen && root.hasMedia
    onTriggered: root.pollPosition()
  }

  Timer {
    id: refreshPositionSoon
    interval: 180
    repeat: false
    onTriggered: root.pollPosition()
  }

  Process {
    id: positionProcess
    command: [
      "bash", "-c",
      "playerctl metadata --format $'{{position}}\\t{{mpris:length}}' 2>/dev/null || true"
    ]
    stdout: SplitParser {
      onRead: function(line) {
        var parts = String(line || "").trim().split("\t")
        if (parts.length < 2) return
        var posUs = parseFloat(parts[0])
        var lenUs = parseFloat(parts[1])
        if (!isNaN(posUs) && posUs >= 0) root.positionSec = posUs / 1000000.0
        if (!isNaN(lenUs) && lenUs > 0) root.lengthSec = lenUs / 1000000.0
        else root.lengthSec = 0
      }
    }
  }

  // Event-driven playerctl follower (0% CPU idle; guarantees metadata updates for Zen/Firefox & all players)
  Process {
    id: playerctlFollow
    running: true
    command: [
      "setpriv", "--pdeathsig", "TERM",
      "bash", "-c",
      "command -v playerctl >/dev/null 2>&1 || exit 127; " +
      "exec playerctl --follow metadata --format $'{{status}}\\t{{title}}\\t{{artist}}\\t{{playerName}}'"
    ]

    stdout: SplitParser {
      onRead: function(line) {
        var raw = String(line || "")
        if (raw.trim() === "") {
          root.ctlStatus = ""
          root.ctlTitle = ""
          root.ctlArtist = ""
          root.ctlPlayer = ""
          return
        }
        var parts = raw.split("\t")
        root.ctlStatus = String(parts[0] || "").trim()
        root.ctlTitle = String(parts[1] || "").trim()
        root.ctlArtist = String(parts[2] || "").trim()
        root.ctlPlayer = String(parts[3] || "").trim()
      }
    }

    onExited: function(exitCode) {
      if (exitCode !== 127) playerctlRetryTimer.restart()
    }
  }

  Timer {
    id: playerctlRetryTimer
    interval: 3000
    repeat: false
    onTriggered: if (!playerctlFollow.running) playerctlFollow.running = true
  }

  // Single 20-bar cava process feeds both the 5-bar bar icon and the 20-bar popup spectrum
  Process {
    id: cavaProcess
    running: root.isPlaying && root.visible && !root.cavaDisabled && (!root.bar || (!root.bar.barHidden && !root.bar.sessionLocked))
    command: [
      "setpriv", "--pdeathsig", "TERM",
      "bash", "-c",
      "command -v cava >/dev/null 2>&1 || exit 127; " +
      "cfg=\"${XDG_RUNTIME_DIR:-/tmp}/omarchy-bar-music-cava.conf\"; " +
      "tmp=\"$cfg.$$\"; " +
      "printf '[general]\\nbars = 20\\nframerate = 30\\nautosens = 1\\nsleep_timer = 0\\n[output]\\nchannels = mono\\nmethod = raw\\nraw_target = /dev/stdout\\ndata_format = ascii\\nascii_max_range = 100\\nbar_delimiter = 59\\nframe_delimiter = 10\\n' > \"$tmp\" && mv -f \"$tmp\" \"$cfg\"; " +
      "exec cava -p \"$cfg\""
    ]

    stdout: SplitParser {
      onRead: function(line) {
        var parts = String(line || "").trim().split(";")
        if (parts.length < 20) return
        var levels = []
        var peak = 0
        for (var i = 0; i < 20; i++) {
          var v = parseInt(parts[i], 10)
          if (isNaN(v)) v = 0
          if (v > peak) peak = v
          var norm = Math.max(0.08, Math.min(1.0, Math.pow(v / 100.0, 0.85)))
          levels.push(norm)
        }
        if (peak > 1) {
          root.lastCavaActiveMs = Date.now()
          root.barLevels20 = levels
        }
      }
    }

    onExited: function(exitCode) {
      if (exitCode === 127) {
        root.cavaDisabled = true
      } else if (exitCode !== 0 && root.isPlaying) {
        root.cavaDisabled = true
        cavaRetryTimer.restart()
      }
    }
  }

  Timer {
    id: cavaRetryTimer
    interval: 5000
    repeat: false
    onTriggered: root.cavaDisabled = false
  }

  Timer {
    id: fallbackAnimTimer
    interval: 90
    repeat: true
    running: root.isPlaying && root.visible && (!root.showControls || root.popupOpen) && (!root.bar || (!root.bar.barHidden && !root.bar.sessionLocked))
    onTriggered: {
      if (Date.now() - root.lastCavaActiveMs < 1200) return
      root.fallbackPhase += 0.34
      var p = root.fallbackPhase
      var next = []
      for (var i = 0; i < 20; i++) {
        var wave = 0.18 + 0.74 * Math.abs(Math.sin(p * (0.88 + (i % 4) * 0.13) + i * 0.42))
        next.push(Math.min(1.0, wave))
      }
      root.barLevels20 = next
    }
  }

  Row {
    id: mainRow
    anchors.centerIn: parent
    spacing: 7

    // Left slot: 5-bar visualizer (idle) OR clickable controls (hover)
    Item {
      id: leftSlot
      anchors.verticalCenter: parent.verticalCenter
      implicitWidth: root.showControls ? controlsRow.implicitWidth : visualizerBox.implicitWidth
      implicitHeight: Math.max(visualizerBox.implicitHeight, controlsRow.implicitHeight)
      width: implicitWidth
      height: implicitHeight
      clip: true

      Behavior on implicitWidth {
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
      }

      // 5-bar music visualizer (shown when not hovered)
      Item {
        id: visualizerBox
        anchors.centerIn: parent
        implicitWidth: 25
        implicitHeight: 14
        width: implicitWidth
        height: implicitHeight
        visible: !root.showControls
        opacity: root.isPlaying ? 0.95 : 0.42

        Behavior on opacity {
          NumberAnimation { duration: 150 }
        }

        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          spacing: 2.5

          Repeater {
            model: 5

            Rectangle {
              required property int index
              width: 3
              radius: 1.5
              color: root.barFg
              anchors.bottom: parent.bottom
              height: root.isPlaying
                ? Math.max(3, Math.round(14 * (root.barLevels5[index] || 0.2)))
                : 3

              Behavior on height {
                NumberAnimation { duration: 65; easing.type: Easing.OutQuad }
              }
            }
          }
        }
      }

      // Transport controls (shown on hover)
      Row {
        id: controlsRow
        anchors.centerIn: parent
        spacing: 2
        visible: root.showControls

        component TransportButton: Rectangle {
          id: btn
          property string glyph: ""
          property bool enabledAction: true
          signal clicked()

          width: 20
          height: 20
          radius: 4
          color: btnMouse.pressed
            ? Qt.rgba(root.barFg.r, root.barFg.g, root.barFg.b, 0.28)
            : (btnMouse.containsMouse ? Qt.rgba(root.barFg.r, root.barFg.g, root.barFg.b, 0.16) : "transparent")
          opacity: enabledAction ? 1.0 : 0.45

          Text {
            anchors.centerIn: parent
            text: btn.glyph
            color: root.barFg
            font.family: root.fontName
            font.pixelSize: 13
          }

          MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: btn.enabledAction ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (btn.enabledAction) btn.clicked()
          }
        }

        TransportButton {
          glyph: "󰒮"
          enabledAction: !root.activePlayer || root.activePlayer.canGoPrevious !== false
          onClicked: root.triggerPrevious()
        }

        TransportButton {
          glyph: root.isPlaying ? "󰏤" : "󰐊"
          enabledAction: true
          onClicked: root.triggerPlayPause()
        }

        TransportButton {
          glyph: "󰒭"
          enabledAction: !root.activePlayer || root.activePlayer.canGoNext !== false
          onClicked: root.triggerNext()
        }
      }
    }

    // Compact scrolling marquee with song title & artist — click opens minimalist player popup
    Item {
      id: marqueeClip
      visible: root.displayLabel !== "" && (!root.bar || !root.bar.vertical)
      anchors.verticalCenter: parent.verticalCenter
      readonly property bool needsScroll: primaryLabel.implicitWidth > root.maxLabelWidth
      implicitWidth: visible ? Math.min(root.maxLabelWidth, Math.ceil(primaryLabel.implicitWidth)) : 0
      implicitHeight: Math.max(Math.ceil(primaryLabel.implicitHeight), 20)
      width: implicitWidth
      height: implicitHeight
      clip: true

      Item {
        id: marqueeTrack
        height: parent.height
        width: marqueeClip.needsScroll ? (primaryLabel.implicitWidth * 2 + root.marqueeGap) : primaryLabel.implicitWidth
        x: 0

        Text {
          id: primaryLabel
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: root.displayLabel
          color: root.barFg
          font.family: root.fontName
          font.pixelSize: 12
          opacity: root.isPlaying ? 0.92 : 0.55
        }

        Text {
          textFormat: Text.PlainText
          visible: marqueeClip.needsScroll
          x: primaryLabel.implicitWidth + root.marqueeGap
          anchors.verticalCenter: parent.verticalCenter
          text: root.displayLabel
          color: root.barFg
          font.family: root.fontName
          font.pixelSize: 12
          opacity: root.isPlaying ? 0.92 : 0.55
        }

        SequentialAnimation on x {
          id: marqueeAnim
          readonly property real distance: primaryLabel.implicitWidth + root.marqueeGap
          running: marqueeClip.visible
            && marqueeClip.needsScroll
            && root.isPlaying
            && root.visible
            && (!root.bar || (!root.bar.barHidden && !root.bar.sessionLocked))
          loops: Animation.Infinite
          onRunningChanged: if (!running) marqueeTrack.x = 0

          PauseAnimation { duration: 1400 }
          NumberAnimation {
            from: 0
            to: -marqueeAnim.distance
            duration: Math.max(4500, Math.round(marqueeAnim.distance * 30))
            easing.type: Easing.Linear
          }
        }
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.popupOpen = !root.popupOpen
      }
    }
  }

  // Minimalist Music KeyboardPanel (full title/artist, 10-bar green/yellow/red spectrum, progress, ±5s seek & transport)
  KeyboardPanel {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    focusTarget: popupKeyCatcher
    contentWidth: popup.fittedContentWidth(Style.space(304))
    contentHeight: popup.fittedContentHeight(popupCol.implicitHeight)

    Item {
      id: popupKeyCatcher
      Keys.onEscapePressed: root.close()
    }

    Column {
      id: popupCol
      width: parent.width
      spacing: Style.space(10)

      // Full song title, artist & status
      Column {
        width: parent.width
        spacing: Style.space(3)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.trackTitle !== "" ? root.trackTitle : (root.displayLabel !== "" ? root.displayLabel : "Sin reproducción")
          color: root.fg
          font.family: root.fontName
          font.pixelSize: Style.font.subtitle
          font.bold: true
          wrapMode: Text.WordWrap
          maximumLineCount: 3
          elide: Text.ElideRight
        }

        Text {
          width: parent.width
          visible: root.trackArtist !== ""
          textFormat: Text.PlainText
          text: root.trackArtist
          color: root.fgMuted
          font.family: root.fontName
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WordWrap
          maximumLineCount: 2
          elide: Text.ElideRight
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: (root.isPlaying ? "Reproduciendo" : "En pausa") + (root.playerIdentity !== "" ? (" · " + root.playerIdentity) : "")
          color: root.fgSubtle
          font.family: root.fontName
          font.pixelSize: Style.font.caption
        }
      }

      // 20-bar minimalist VU meter visualizer (green -> blue -> yellow -> orange -> red)
      BorderSurface {
        width: parent.width
        height: Style.space(66)
        radius: Style.cornerRadius
        color: Style.normalFillFor(root.fg, Commons.Color.accent)
        borderSpec: Border.controlSpec("normal", root.fg, Commons.Color.accent)

        Row {
          id: popupSpectrum
          anchors.fill: parent
          anchors.leftMargin: Style.space(10)
          anchors.rightMargin: Style.space(10)
          anchors.topMargin: Style.space(8)
          anchors.bottomMargin: Style.space(8)
          spacing: Style.space(5)

          readonly property real slotWidth: Math.max(3, (width - spacing * 19) / 20)
          readonly property real maxBarHeight: height

          Repeater {
            model: 20

            Item {
              required property int index
              width: popupSpectrum.slotWidth
              height: popupSpectrum.maxBarHeight

              // Subtle slot track
              Rectangle {
                anchors.fill: parent
                radius: 2
                color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.08)
              }

              // Rising clipped mask revealing green -> blue -> yellow -> orange -> red
              Item {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                clip: true
                height: root.isPlaying
                  ? Math.max(4, Math.round(popupSpectrum.maxBarHeight * (root.barLevels20[index] || 0.12)))
                  : 4
                opacity: root.isPlaying ? 0.96 : 0.45

                Behavior on height {
                  NumberAnimation { duration: 65; easing.type: Easing.OutQuad }
                }

                Rectangle {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.bottom: parent.bottom
                  height: popupSpectrum.maxBarHeight
                  radius: 2
                  gradient: Gradient {
                    GradientStop { position: 0.00; color: "#ef4444" }
                    GradientStop { position: 0.25; color: "#f97316" }
                    GradientStop { position: 0.50; color: "#facc15" }
                    GradientStop { position: 0.75; color: "#3b82f6" }
                    GradientStop { position: 1.00; color: "#22c55e" }
                  }
                }
              }
            }
          }
        }
      }

      // Minimalist clickable progress bar (shown when track length is reported)
      Column {
        width: parent.width
        spacing: Style.space(4)
        visible: root.lengthSec > 0

        Item {
          id: progressTrackArea
          width: parent.width
          height: Style.space(14)

          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 4
            radius: 2
            color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.18)

            Rectangle {
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              radius: 2
              color: root.fg
              width: parent.width * Math.max(0, Math.min(1, root.lengthSec > 0 ? (root.positionSec / root.lengthSec) : 0))

              Behavior on width {
                NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
              }
            }
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: function(mouse) {
              if (root.lengthSec <= 0 || width <= 0) return
              var ratio = Math.max(0, Math.min(1, mouse.x / width))
              root.seekTo(ratio * root.lengthSec)
            }
          }
        }

        Item {
          width: parent.width
          height: posLabel.implicitHeight

          Text {
            id: posLabel
            anchors.left: parent.left
            text: root.formatDuration(root.positionSec)
            color: root.fgMuted
            font.family: root.fontName
            font.pixelSize: Style.font.caption
          }

          Text {
            anchors.right: parent.right
            text: root.formatDuration(root.lengthSec)
            color: root.fgMuted
            font.family: root.fontName
            font.pixelSize: Style.font.caption
          }
        }
      }

      PanelSeparator {
        foreground: root.fg
      }

      // Transport + ±5s seek controls
      Row {
        width: parent.width
        spacing: Style.space(6)
        readonly property real btnW: Math.floor((width - spacing * 4) / 5)

        Button {
          width: parent.btnW
          iconText: "󰒮"
          foreground: root.fg
          bordered: true
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(5)
          enabled: !root.activePlayer || root.activePlayer.canGoPrevious !== false
          opacity: enabled ? 1.0 : 0.4
          onClicked: root.triggerPrevious()
        }

        Button {
          width: parent.btnW
          text: "-5s"
          fontFamily: root.fontName
          fontSize: Style.font.caption
          foreground: root.fg
          bordered: true
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(5)
          onClicked: root.seekBy(-5)
        }

        Button {
          width: parent.btnW
          iconText: root.isPlaying ? "󰏤" : "󰐊"
          foreground: root.fg
          bordered: true
          selected: root.isPlaying
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(5)
          onClicked: root.triggerPlayPause()
        }

        Button {
          width: parent.btnW
          text: "+5s"
          fontFamily: root.fontName
          fontSize: Style.font.caption
          foreground: root.fg
          bordered: true
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(5)
          onClicked: root.seekBy(5)
        }

        Button {
          width: parent.width - parent.btnW * 4 - parent.spacing * 4
          iconText: "󰒭"
          foreground: root.fg
          bordered: true
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(5)
          enabled: !root.activePlayer || root.activePlayer.canGoNext !== false
          opacity: enabled ? 1.0 : 0.4
          onClicked: root.triggerNext()
        }
      }

      PanelSeparator {
        foreground: root.fg
      }

      // Minimalist volume controls (mute, -5%, clickable/draggable bar, +5%, percentage)
      Row {
        width: parent.width
        spacing: Style.space(6)

        Button {
          id: muteBtn
          width: Style.space(30)
          iconText: root.volumeIcon
          foreground: root.fg
          bordered: true
          selected: root.sinkMuted
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(4)
          anchors.verticalCenter: parent.verticalCenter
          onClicked: root.toggleMute()
        }

        Button {
          id: volDownBtn
          width: Style.space(26)
          text: "-"
          fontFamily: root.fontName
          fontSize: Style.font.body
          foreground: root.fg
          bordered: true
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(4)
          anchors.verticalCenter: parent.verticalCenter
          onClicked: root.adjustVolume(-0.05)
        }

        Item {
          id: volumeTrackArea
          width: Math.max(Style.space(40), parent.width - muteBtn.width - volDownBtn.width - volUpBtn.width - volPctLabel.width - parent.spacing * 4)
          height: Style.space(22)
          anchors.verticalCenter: parent.verticalCenter

          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 4
            radius: 2
            color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.18)

            Rectangle {
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              radius: 2
              color: root.fg
              opacity: root.sinkMuted ? 0.35 : 0.95
              width: parent.width * root.sinkVolume

              Behavior on width {
                NumberAnimation { duration: 80; easing.type: Easing.OutQuad }
              }
            }
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: function(mouse) {
              if (width > 0) root.setVolume(mouse.x / width)
            }
            onPositionChanged: function(mouse) {
              if (pressed && width > 0) root.setVolume(mouse.x / width)
            }
            onWheel: function(wheel) {
              root.adjustVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
            }
          }
        }

        Button {
          id: volUpBtn
          width: Style.space(26)
          text: "+"
          fontFamily: root.fontName
          fontSize: Style.font.body
          foreground: root.fg
          bordered: true
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(4)
          anchors.verticalCenter: parent.verticalCenter
          onClicked: root.adjustVolume(0.05)
        }

        Text {
          id: volPctLabel
          width: Style.space(34)
          horizontalAlignment: Text.AlignRight
          anchors.verticalCenter: parent.verticalCenter
          text: Math.round(root.sinkVolume * 100) + "%"
          color: root.sinkMuted ? root.fgSubtle : root.fgMuted
          font.family: root.fontName
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
