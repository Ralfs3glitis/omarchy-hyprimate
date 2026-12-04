import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One hyprimate setting from Schema.js: a switch, a list, or a slider with
// its value and a way back to hyprimate's default.
Item {
  id: row

  required property var option
  property var service: null
  property var strings: null
  property QtObject bar: null
  property color textColor: Commons.Color.foreground
  property string fontFamily: Style.font.family
  readonly property color dim: Qt.darker(textColor, 1.4)

  readonly property string key: option.key
  // Read through service.values so these follow every change.
  readonly property var current: service && service.values ? service.value(key) : option.def
  readonly property bool changed: !!service && !!service.values && service.isSet(key)
  readonly property string label: translated("opt." + key, humanize(key.split(":").pop()))
  readonly property string detail: translated("opt." + key + ".detail", "")

  function translated(id, fallback) {
    if (!strings) return fallback
    var text = strings.t(id)
    return text && text !== id ? text : fallback
  }

  function humanize(name) {
    var words = String(name).replace(/_/g, " ")
    return words.charAt(0).toUpperCase() + words.slice(1)
  }

  function formatted(value) {
    if (value === null || value === undefined) {
      return option.unset === "natural" ? translated("natural", "Natural") : translated("default", "Default")
    }
    if (/duration$/.test(key)) return translated("milliseconds", "%1 ms").arg(Commons.I18n.formatNumber(Math.round(value)))
    var places = option.type === "int" ? 0 : Math.min(3, Math.max(0, service ? service.decimals(option.step) : 2))
    // 0.80 rather than 0.800, unless the third decimal says something.
    if (places === 3 && Math.abs(value * 100 - Math.round(value * 100)) < 1e-6) places = 2
    return Commons.I18n.formatNumber(value, places)
  }

  implicitHeight: loader.item ? loader.item.implicitHeight : 0

  Loader {
    id: loader
    width: row.width
    sourceComponent: row.option.type === "bool" ? toggleRow
      : row.option.type === "enum" ? listRow
      : sliderRow
  }

  Component {
    id: toggleRow

    Toggle {
      label: row.label
      description: row.detail
      checked: row.current === true
      foreground: row.textColor
      fontFamily: row.fontFamily
      onClicked: if (row.service) row.service.set(row.key, !(row.current === true))
    }
  }

  Component {
    id: listRow

    Dropdown {
      label: row.label
      foreground: row.textColor
      fontFamily: row.fontFamily
      // "" stands for unset, offered when hyprimate has no single default.
      value: row.current === null || row.current === undefined ? "" : String(row.current)
      options: {
        var list = row.option.def === null ? [{ value: "", label: row.translated("default", "Default") }] : []
        for (var i = 0; i < row.option.choices.length; i++) {
          var choice = row.option.choices[i]
          list.push({ value: choice, label: row.translated("style." + choice, row.humanize(choice)) })
        }
        return list
      }
      onChanged: function(value) {
        if (!row.service) return
        if (value === "") row.service.clear([row.key])
        else row.service.set(row.key, value)
      }
    }
  }

  Component {
    id: sliderRow

    Column {
      spacing: Style.space(4)

      Item {
        width: parent.width
        height: Math.max(name.implicitHeight, reset.height)

        Text {
          id: name
          anchors.left: parent.left
          anchors.right: amount.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: row.label
          color: row.textColor
          font.family: row.fontFamily
          font.pixelSize: Style.font.body
        }

        Text {
          id: amount
          anchors.right: reset.left
          anchors.rightMargin: Style.space(4)
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: slider.dragging ? row.formatted(slider.liveValue) : row.formatted(row.current)
          color: row.changed ? row.textColor : row.dim
          font.family: row.fontFamily
          font.pixelSize: Style.font.body
        }

        PanelActionButton {
          id: reset
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          visible: row.changed
          width: visible ? size : 0
          // nf-md-restore
          iconText: String.fromCodePoint(0xF099B)
          tooltipText: row.translated("reset", "Back to hyprimate's default")
          foreground: row.dim
          hoverColor: row.textColor
          fontFamily: row.fontFamily
          fontSize: Style.font.body
          onClicked: if (row.service) row.service.clear([row.key])
        }
      }

      Text {
        width: parent.width
        visible: row.detail !== ""
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: row.detail
        color: row.dim
        font.family: row.fontFamily
        font.pixelSize: Style.font.caption
      }

      // Not Omarchy's PanelSlider: see SettingSlider.qml for why.
      SettingSlider {
        id: slider
        width: parent.width
        bar: row.bar
        minimum: row.option.min
        maximum: row.option.max
        step: row.option.step
        integer: row.option.type === "int"
        value: row.current === null || row.current === undefined
          ? (row.option.hint !== undefined ? row.option.hint : (row.option.min + row.option.max) / 2)
          : Number(row.current)
        opacity: row.changed || row.option.def !== null ? 1 : 0.6
        onReleased: function(value) { if (row.service) row.service.set(row.key, value) }
      }
    }
  }
}
