import QtQuick
import qs.Commons
import qs.Commons as Commons

// A slider for a scrolling list, drawn like Omarchy's PanelSlider. Unlike it,
// the wheel passes through to the list, a parent can't take its drag, and a
// cancelled or unfinished drag can't leave it following the pointer.
Item {
  id: root

  property QtObject bar: null
  property real value: 0
  property real minimum: 0
  property real maximum: 1
  property real step: 0.05
  property bool integer: false
  // What the knob shows: the value, or where a drag has it.
  property real liveValue: value
  readonly property bool dragging: held.active

  property color trackColor: bar ? Style.selectedFillFor(bar.foreground, Commons.Color.accent) : Qt.rgba(1, 1, 1, 0.2)
  property color fillColor: bar ? bar.foreground : Commons.Color.foreground
  property color knobColor: fillColor
  property color knobBorderColor: bar ? bar.background : Commons.Color.background
  property real trackHeight: Math.max(4, Math.round(Style.spacing.controlHeight * 0.11))
  property real knobSize: Math.max(14, Math.round(Style.spacing.controlHeight * 0.38))

  // A drag let go: the value it ended on.
  signal released(real value)

  onValueChanged: if (!held.active) liveValue = value

  implicitWidth: Style.space(200)
  implicitHeight: Math.max(Style.space(22), knobSize + Style.spacing.md)

  readonly property real range: Math.max(0.0001, maximum - minimum)
  readonly property real progress: Math.max(0, Math.min(1, (liveValue - minimum) / range))
  readonly property bool mirrored: LayoutMirroring.enabled

  function trackX(fraction) {
    return track.x + track.width * (mirrored ? 1 - fraction : fraction)
  }

  function valueAt(x) {
    if (track.width <= 0) return minimum
    var fraction = Math.max(0, Math.min(1, (x - track.x) / track.width))
    if (mirrored) fraction = 1 - fraction
    var raw = minimum + fraction * range
    if (integer) raw = Math.round(raw)
    return Math.max(minimum, Math.min(maximum, raw))
  }

  // End a drag: keep where it was left, or put the value back.
  function finish(keep) {
    if (!held.active) return
    held.active = false
    if (keep) released(liveValue)
    liveValue = value
  }

  QtObject {
    id: held
    property bool active: false
  }

  Rectangle {
    id: track
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: root.knobSize / 2
    anchors.rightMargin: root.knobSize / 2
    height: root.trackHeight
    radius: height / 2
    color: root.trackColor
  }

  Rectangle {
    anchors.verticalCenter: track.verticalCenter
    anchors.left: track.left
    height: track.height
    radius: track.radius
    color: root.fillColor
    width: track.width * root.progress

    Behavior on width {
      enabled: !held.active
      NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
    }
  }

  Rectangle {
    id: knob
    width: root.knobSize
    height: root.knobSize
    radius: width / 2
    color: root.knobColor
    border.color: root.knobBorderColor
    border.width: Math.max(1, Style.space(2))
    anchors.verticalCenter: track.verticalCenter
    x: root.trackX(root.progress) - width / 2
    scale: mouse.containsMouse || held.active ? 1.15 : 1.0

    Behavior on x {
      enabled: !held.active
      NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
    }
    Behavior on scale {
      NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic }
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton
    hoverEnabled: true
    preventStealing: true
    cursorShape: Qt.PointingHandCursor
    // No onWheel: the wheel goes on to the list.

    onPressed: function(event) {
      held.active = true
      root.liveValue = root.valueAt(event.x)
    }
    onPositionChanged: function(event) {
      if (!held.active) return
      if (!(event.buttons & Qt.LeftButton)) {
        // The release went elsewhere. End the drag here, and drop the grab
        // the press took so the rest of the panel gets the pointer back.
        root.finish(true)
        mouse.enabled = false
        Qt.callLater(function() { mouse.enabled = true })
        return
      }
      root.liveValue = root.valueAt(event.x)
    }
    onReleased: root.finish(true)
    onCanceled: root.finish(false)
  }
}
