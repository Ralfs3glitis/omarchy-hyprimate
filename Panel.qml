import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The bar icon and its panel. Settings and status belong to the service
// (Service.qml), so the effects are applied the same whether or not this
// icon is on the bar.
Panel {
  id: root

  moduleName: "sn0ke.hyprimate"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property var strings: Commons.Translations { directory: Qt.resolvedUrl("i18n") }

  // Services load asynchronously, and the scoped shell API has no change
  // signal for them, so look until it is there.
  property var service: null
  function findService() {
    service = bar && bar.shell && typeof bar.shell.serviceFor === "function"
      ? bar.shell.serviceFor("sn0ke.hyprimate") : null
  }
  onBarChanged: findService()
  Component.onCompleted: {
    findService()
    refreshRows()
  }
  Timer {
    interval: 500
    repeat: true
    running: !root.service
    onTriggered: root.findService()
  }

  onOpenedChanged: if (opened && service) service.refresh()

  // From this widget's entry in shell.json: omarchy bar set sn0ke.hyprimate panelWidth 900.
  // Wide enough, the settings take two columns.
  readonly property int panelWidth: {
    var width = Number(setting("panelWidth", 760))
    return isFinite(width) ? Math.max(360, Math.min(1600, Math.round(width))) : 760
  }

  readonly property color textColor: bar ? bar.foreground : Commons.Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property color dim: Qt.darker(textColor, 1.4)
  readonly property color urgent: bar && bar.urgent ? bar.urgent : Commons.Color.urgent
  readonly property string state: service ? service.state : "checking"
  readonly property bool ready: !!service && service.loaded
  readonly property var values: service ? service.values : ({})

  function current(key) {
    return service && values ? service.value(key) : undefined
  }

  function styleName(name) {
    var id = "style." + name
    var text = strings.t(id)
    return text && text !== id ? text : String(name)
  }

  readonly property string windowStyle: String(current("window:style") || "liquid")
  readonly property string workspaceStyle: String(current("workspace:style") || "rotation")
  readonly property bool workspacesOn: current("workspace:enabled") === true

  // Settings of one style, minus the ones its variant does not read.
  function optionsFor(style) {
    if (!service) return []
    var list = []
    var all = service.options
    for (var i = 0; i < all.length; i++) {
      var option = all[i]
      if (option.style !== style) continue
      if (option.when) {
        var gate = service.value(option.when.key)
        if (gate === null || gate === undefined) gate = option.when.def
        if (gate !== option.when.value) continue
      }
      list.push(option)
    }
    return list
  }

  function keysOf(style) {
    if (!service) return []
    return service.options.filter(function(o) { return o.style === style }).map(function(o) { return o.key })
  }

  // The rows on show. Replaced only when which settings are shown changes
  // (another style, another variant), never just because a value changed:
  // replacing them rebuilds every row, which throws away the one in use.
  property var windowRows: []
  property var workspaceRows: []

  function sameRows(a, b) {
    if (a.length !== b.length) return false
    for (var i = 0; i < a.length; i++) {
      if (a[i].key !== b[i].key) return false
    }
    return true
  }

  // Reads the values itself: the properties derived from them may not have
  // caught up yet when a change arrives.
  function refreshRows() {
    var rows = optionsFor(String(current("window:style") || "liquid"))
    if (!sameRows(windowRows, rows)) windowRows = rows
    rows = current("workspace:enabled") === true
      ? optionsFor("ws:" + String(current("workspace:style") || "rotation")) : []
    if (!sameRows(workspaceRows, rows)) workspaceRows = rows
  }

  onValuesChanged: Qt.callLater(refreshRows)
  onServiceChanged: Qt.callLater(refreshRows)

  function scrollBy(flick, wheel) {
    var limit = Math.max(0, flick.contentHeight - flick.height)
    var delta = wheel.pixelDelta.y !== 0 ? wheel.pixelDelta.y : wheel.angleDelta.y / 120 * Style.space(64)
    flick.contentY = Math.max(0, Math.min(limit, flick.contentY - delta))
  }

  function stateText() {
    if (!service) return strings.t("state.checking")
    var s = service
    switch (state) {
    case "active":
      return strings.t("state.active").arg(s.hyprimateCommit || "?").arg(s.hyprlandVersion)
    case "rebuildRecommended":
      return strings.t("state.rebuildRecommended").arg(s.buildInfo.package || "?").arg(s.hyprlandPackage)
    case "unsupported":
      return strings.t("state.unsupported").arg(s.minimumHyprland).arg(s.hyprlandVersion || "?")
    case "rebuild":
      return strings.t("state.rebuild").arg(s.buildInfo.hyprland || "?").arg(s.hyprlandVersion)
    case "relogin":
      return strings.t("state.relogin").arg(s.buildInfo.hyprland || "?")
    case "failed":
      return s.loadError !== "" ? strings.t("state.failed") + " " + s.loadError : strings.t("state.failed")
    default:
      return strings.t("state." + state)
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // nf-md-animation
    text: String.fromCodePoint(0xF05D8)
    tooltipText: root.strings.t("tooltip")
    dimmed: !root.ready
    onPressed: function(which) {
      if (which === Qt.RightButton && root.service) root.service.setEnabled(!root.service.enabled)
      else root.toggle()
    }
  }

  // ---------------------------------------------------------------- panel

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(root.panelWidth))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(10)

        Text {
          textFormat: Text.PlainText
          text: root.strings.t("title")
          color: root.textColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.title
          font.bold: true
        }

        Text {
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: root.stateText()
          color: root.ready || root.state === "checking" || root.state === "disabled" ? root.dim : root.urgent
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        // What the state calls for: build, add the loader line, rebuild, or retry.
        Button {
          readonly property string kind: ({
            notBuilt: "build", notHooked: "setup", rebuild: "rebuild", update: "rebuild",
            rebuildRecommended: "rebuild", failed: "rebuild", guard: "retry"
          })[root.state] || ""
          visible: !!root.service && kind !== ""
          text: kind !== "" ? root.strings.t("action." + kind) : ""
          bordered: true
          foreground: root.textColor
          fontFamily: root.fontFamily
          onClicked: {
            if (kind === "retry") {
              root.service.retryLoad()
            } else {
              root.service.build()
              root.close()
            }
          }
        }

        Toggle {
          width: parent.width
          label: root.strings.t("load")
          description: root.strings.t("load.detail")
          checked: !!root.service && root.service.enabled
          foreground: root.textColor
          fontFamily: root.fontFamily
          onClicked: if (root.service) root.service.setEnabled(!root.service.enabled)
        }

        Text {
          width: parent.width
          visible: !!root.service && root.service.failedKeys.length > 0
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: root.service ? root.strings.t("failedKeys").arg(root.service.failedKeys.join(", ")) : ""
          color: root.urgent
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }

        PanelSeparator {
          width: parent.width
          foreground: root.textColor
        }

        // Everything below scrolls, on the wheel or the scroll bar only.
        // Drag-to-scroll stays off: a list that can be dragged takes over a
        // slider dragged slightly off level, and swallows the first click
        // after a wheel turn while it coasts to a stop.
        Flickable {
          id: scroller
          width: parent.width
          // As tall as the screen leaves room for, up to a point.
          height: Math.min(settings.implicitHeight, Style.space(900),
            Math.max(Style.space(200), panel.availableCardHeight - panel.verticalContentInset - y))
          contentWidth: width
          contentHeight: settings.implicitHeight
          clip: true
          interactive: false
          boundsBehavior: Flickable.StopAtBounds
          readonly property bool scrollable: contentHeight > height
          opacity: !!root.service && root.service.enabled ? 1 : 0.5

          ScrollBar.vertical: ScrollBar {
            id: scrollBar
            policy: scroller.scrollable ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            contentItem: Rectangle {
              implicitWidth: Style.space(4)
              radius: width / 2
              color: root.textColor
              opacity: scrollBar.pressed ? 0.6 : scrollBar.hovered ? 0.45 : 0.25
            }
          }

          // Behind the settings: the wheel anywhere in the list scrolls it.
          // The controls on top have no wheel handlers, so they pass it on.
          MouseArea {
            width: scroller.width
            height: Math.max(scroller.height, settings.implicitHeight)
            acceptedButtons: Qt.NoButton
            onWheel: function(wheel) { root.scrollBy(scroller, wheel) }
          }

          Column {
            id: settings
            width: scroller.width - (scroller.scrollable ? Style.space(14) : 0)
            spacing: Style.space(12)

            readonly property real gap: Style.space(16)
            readonly property int columns: width >= Style.space(600) ? 2 : 1
            readonly property real cellWidth: (width - gap * (columns - 1)) / columns

            // ----------------------------------------------------- windows

            PanelSectionHeader {
              text: root.strings.t("section.windows")
              foreground: root.dim
              fontFamily: root.fontFamily
            }

            Grid {
              columns: settings.columns
              columnSpacing: settings.gap
              rowSpacing: Style.space(10)

              Toggle {
                width: settings.cellWidth
                label: root.strings.t("general.window:enabled")
                description: root.strings.t("general.window:enabled.detail")
                checked: root.current("window:enabled") === true
                foreground: root.textColor
                fontFamily: root.fontFamily
                onClicked: root.service.set("window:enabled", !(root.current("window:enabled") === true))
              }

              Dropdown {
                width: settings.cellWidth
                label: root.strings.t("general.window:style")
                foreground: root.textColor
                fontFamily: root.fontFamily
                value: root.windowStyle
                options: !root.service ? [] : root.service.windowStyles.map(function(name) {
                  return { value: name, label: root.styleName(name) }
                })
                onChanged: function(value) { root.service.set("window:style", value) }
              }

              Repeater {
                model: [
                  "window:open:enabled",
                  "window:close:enabled",
                  "window:movement:enabled",
                  "window:movement:workspace_movement",
                  "window:during_workspace_switch"
                ]

                delegate: Toggle {
                  required property string modelData
                  width: settings.cellWidth
                  label: root.strings.t("general." + modelData)
                  description: root.strings.t("general." + modelData + ".detail")
                  checked: root.current(modelData) === true
                  foreground: root.textColor
                  fontFamily: root.fontFamily
                  opacity: root.current("window:enabled") === true ? 1 : 0.45
                  onClicked: root.service.set(modelData, !(root.current(modelData) === true))
                }
              }
            }

            PanelSectionHeader {
              text: root.strings.t("section.style").arg(root.styleName(root.windowStyle))
              foreground: root.dim
              fontFamily: root.fontFamily
            }

            Grid {
              columns: settings.columns
              columnSpacing: settings.gap
              rowSpacing: Style.space(14)

              Repeater {
                model: root.windowRows

                delegate: OptionRow {
                  required property var modelData
                  option: modelData
                  width: settings.cellWidth
                  service: root.service
                  strings: root.strings
                  bar: root.bar
                  textColor: root.textColor
                  fontFamily: root.fontFamily
                }
              }
            }

            // -------------------------------------------------- workspaces

            PanelSectionHeader {
              text: root.strings.t("section.workspaces")
              foreground: root.dim
              fontFamily: root.fontFamily
            }

            Grid {
              columns: settings.columns
              columnSpacing: settings.gap
              rowSpacing: Style.space(10)

              Toggle {
                width: settings.cellWidth
                label: root.strings.t("general.workspace:enabled")
                description: root.strings.t("general.workspace:enabled.detail")
                checked: root.workspacesOn
                foreground: root.textColor
                fontFamily: root.fontFamily
                onClicked: root.service.set("workspace:enabled", !root.workspacesOn)
              }

              Dropdown {
                width: settings.cellWidth
                label: root.strings.t("general.workspace:style")
                foreground: root.textColor
                fontFamily: root.fontFamily
                opacity: root.workspacesOn ? 1 : 0.45
                value: root.workspaceStyle
                options: !root.service ? [] : root.service.workspaceStyles.map(function(name) {
                  return { value: name, label: root.styleName(name) }
                })
                onChanged: function(value) { root.service.set("workspace:style", value) }
              }
            }

            Grid {
              visible: root.workspaceRows.length > 0
              columns: settings.columns
              columnSpacing: settings.gap
              rowSpacing: Style.space(14)

              Repeater {
                model: root.workspaceRows

                delegate: OptionRow {
                  required property var modelData
                  option: modelData
                  width: settings.cellWidth
                  service: root.service
                  strings: root.strings
                  bar: root.bar
                  textColor: root.textColor
                  fontFamily: root.fontFamily
                }
              }
            }

            Flow {
              width: settings.width
              spacing: Style.space(8)

              Button {
                visible: root.keysOf(root.windowStyle).some(function(key) { return root.values.hasOwnProperty(key) })
                text: root.strings.t("resetGroup").arg(root.styleName(root.windowStyle))
                bordered: true
                foreground: root.dim
                fontFamily: root.fontFamily
                onClicked: root.service.clear(root.keysOf(root.windowStyle))
              }

              Button {
                visible: root.workspacesOn
                  && root.keysOf("ws:" + root.workspaceStyle).some(function(key) { return root.values.hasOwnProperty(key) })
                text: root.strings.t("resetGroup").arg(root.styleName(root.workspaceStyle))
                bordered: true
                foreground: root.dim
                fontFamily: root.fontFamily
                onClicked: root.service.clear(root.keysOf("ws:" + root.workspaceStyle))
              }

              Button {
                visible: Object.keys(root.values).length > 0
                text: root.strings.t("resetAll")
                bordered: true
                foreground: root.dim
                fontFamily: root.fontFamily
                onClicked: root.service.clearAll()
              }
            }
          }
        }
      }
    }
  }
}
