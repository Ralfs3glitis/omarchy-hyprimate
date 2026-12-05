import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons as Commons
import "Schema.js" as Schema

// Keeps the settings (~/.config/omarchy/hyprimate.json), applies each change
// live through hypr/init.lua, and works out what state hyprimate is in for the
// bar panel. bin/hyprimate-build builds hyprimate; hypr/init.lua loads it.
Item {
  id: root

  // Injected by the shell.
  property string omarchyPath: ""
  property var shell: null
  property var manifest: null

  readonly property string minimumHyprland: "0.57.0"
  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string dataDir: home + "/.local/share/hyprimate"
  readonly property string pluginDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "").replace(/\/$/, ""))

  // ------------------------------------------------------------ settings

  readonly property var options: Schema.options
  readonly property var windowStyles: Schema.windowStyles
  readonly property var workspaceStyles: Schema.workspaceStyles
  readonly property var optionsByKey: {
    var byKey = {}
    for (var i = 0; i < Schema.options.length; i++) byKey[Schema.options[i].key] = Schema.options[i]
    return byKey
  }

  // Load hyprimate at all. Off unloads it on the next config pass.
  property bool enabled: true
  // Only the settings that differ from hyprimate's defaults. Hand-edited
  // settings the panel does not show are kept and applied too.
  property var values: ({})

  function value(key) {
    if (values.hasOwnProperty(key)) return values[key]
    var option = optionsByKey[key]
    return option ? option.def : undefined
  }

  function isSet(key) {
    return values.hasOwnProperty(key)
  }

  function decimals(step) {
    var text = String(step)
    var dot = text.indexOf(".")
    return dot < 0 ? 0 : text.length - dot - 1
  }

  // A value the option takes, or undefined.
  function normalize(option, raw) {
    if (!option) return undefined
    if (option.type === "bool") return typeof raw === "boolean" ? raw : undefined
    if (option.type === "enum") return option.choices.indexOf(String(raw)) >= 0 ? String(raw) : undefined
    var number = Number(raw)
    if (raw === null || raw === "" || typeof raw === "boolean" || !isFinite(number)) return undefined
    number = Math.min(option.max, Math.max(option.min, number))
    if (option.type === "int") return Math.round(number)
    return Number(number.toFixed(decimals(option.step)))
  }

  // On the slider's step: 369 ms becomes 370 ms.
  function snapped(option, value) {
    if (option.type !== "real" || !(option.step > 0)) return value
    var number = option.min + Math.round((value - option.min) / option.step) * option.step
    return Number(Math.min(option.max, Math.max(option.min, number)).toFixed(decimals(option.step)))
  }

  function parseSettings(text) {
    var parsed = null
    try { parsed = JSON.parse(text) } catch (e) { parsed = null }
    if (!parsed || typeof parsed !== "object") parsed = {}
    var raw = parsed.values && typeof parsed.values === "object" ? parsed.values : {}
    var next = {}
    for (var key in raw) {
      if (!/^(window|workspace|wallpaper):[a-z0-9_:]+$/.test(key) || key.length > 128) continue
      var option = optionsByKey[key]
      if (option) {
        var clean = normalize(option, raw[key])
        if (clean !== undefined && clean !== option.def) next[key] = clean
      } else if (typeof raw[key] === "boolean" || typeof raw[key] === "number"
          || (typeof raw[key] === "string" && /^[A-Za-z0-9_.,-]{0,64}$/.test(raw[key]))) {
        next[key] = raw[key]
      }
    }
    enabled = parsed.enabled !== false
    values = next
  }

  function save() {
    var sorted = {}
    var keys = Object.keys(values).sort()
    for (var i = 0; i < keys.length; i++) sorted[keys[i]] = values[keys[i]]
    settingsFile.lastWrite = Date.now()
    settingsFile.setText(JSON.stringify({ enabled: enabled, values: sorted }, null, 2) + "\n")
  }

  FileView {
    id: settingsFile
    path: root.home + "/.config/omarchy/hyprimate.json"
    watchChanges: true
    atomicWrites: true
    printErrors: false
    // Reload on hand edits only: reloading after our own writes would race
    // the next change made in the panel.
    property double lastWrite: 0
    onLoaded: root.parseSettings(text())
    onFileChanged: if (Date.now() - lastWrite > 1000) reload()
  }

  // Returns false for a value the setting does not take.
  function set(key, raw) {
    var option = optionsByKey[key]
    var clean = normalize(option, raw)
    if (clean === undefined) return false
    clean = snapped(option, clean)
    var next = Object.assign({}, values)
    if (option.def !== null && clean === option.def) delete next[key]
    else next[key] = clean
    values = next
    save()
    push(key, clean)
    return true
  }

  // Back to hyprimate's defaults. A setting with no single default (one per
  // animation) can only be unset by rerunning the config.
  function clear(keys) {
    var next = Object.assign({}, values)
    var pushes = []
    var rerun = false
    for (var i = 0; i < keys.length; i++) {
      if (!next.hasOwnProperty(keys[i])) continue
      delete next[keys[i]]
      var option = optionsByKey[keys[i]]
      if (!option || option.def === null) rerun = true
      else pushes.push([keys[i], option.def])
    }
    values = next
    save()
    if (rerun) reloadHyprland()
    else for (var j = 0; j < pushes.length; j++) push(pushes[j][0], pushes[j][1])
  }

  function clearAll() {
    clear(Object.keys(values))
  }

  function setEnabled(on) {
    if (enabled === (on === true)) return
    enabled = on === true
    save()
    reloadHyprland()
  }

  function luaLiteral(value) {
    if (typeof value === "boolean") return value ? "true" : "false"
    if (typeof value === "number") return isFinite(value) ? String(value) : "nil"
    return '"' + String(value).replace(/[^A-Za-z0-9_.,-]/g, "") + '"'
  }

  function push(key, value) {
    if (!loaded || !/^[a-z0-9_:]+$/.test(key)) return
    Hyprland.dispatch('function() if hyprimate_omarchy_set then hyprimate_omarchy_set("' + key + '", '
      + luaLiteral(value) + ') end end')
    statusSoon.restart()
  }

  // ------------------------------------------------------------ actions

  function reloadHyprland() {
    Quickshell.execDetached(["hyprctl", "reload", "config-only"])
    statusSoon.restart()
  }

  function build() {
    Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", pluginDir + "/bin/hyprimate-build"])
  }

  // After Hyprland stopped while loading hyprimate, it is left alone until asked again.
  function retryLoad() {
    Quickshell.execDetached(["bash", "-c", 'rm -f -- "$1" && hyprctl reload config-only', "hyprimate-retry", dataDir + "/load-guard"])
    statusSoon.restart()
  }

  // ------------------------------------------------------------ status

  property bool checked: false
  property var luaStatus: ({ hooked: false })
  property string hyprlandVersion: ""
  property string hyprlandPackage: ""
  property var buildInfo: ({})

  // What bin/hyprimate-build builds: the hyprimate commit and the script's own
  // revision. A plugin update can change either, and the build installed
  // before then is outdated.
  property string pinnedCommit: ""
  property string pinnedRevision: ""
  FileView {
    path: root.pluginDir + "/bin/hyprimate-build"
    printErrors: false
    onLoaded: {
      var commit = /^HYPRIMATE_COMMIT=([0-9a-f]{40})$/m.exec(text())
      var revision = /^BUILD_REVISION=([0-9]+)$/m.exec(text())
      root.pinnedCommit = commit ? commit[1] : ""
      root.pinnedRevision = revision ? revision[1] : ""
    }
  }

  readonly property bool loaded: luaStatus.loaded === true
  // Builds from before revisions were recorded are revision 1.
  readonly property bool outdated: typeof buildInfo.hyprimate === "string" && buildInfo.hyprimate !== ""
    && ((pinnedCommit !== "" && buildInfo.hyprimate !== pinnedCommit)
      || (pinnedRevision !== "" && (buildInfo.revision || "1") !== pinnedRevision))
  readonly property var failedKeys: Array.isArray(luaStatus.failedKeys) ? luaStatus.failedKeys : []
  readonly property string loadError: typeof luaStatus.loadError === "string" ? luaStatus.loadError : ""
  readonly property string hyprimateCommit: typeof buildInfo.hyprimate === "string" ? buildInfo.hyprimate.slice(0, 7) : ""

  function compareVersions(a, b) {
    var x = String(a).split(".")
    var y = String(b).split(".")
    for (var i = 0; i < Math.max(x.length, y.length); i++) {
      var d = (parseInt(x[i], 10) || 0) - (parseInt(y[i], 10) || 0)
      if (d !== 0) return d < 0 ? -1 : 1
    }
    return 0
  }

  // checking, active, update, rebuildRecommended, unsupported, notBuilt,
  // rebuild, relogin, notHooked, disabled, guard or failed.
  readonly property string state: {
    if (!checked) return "checking"
    if (loaded) {
      if (outdated) return "update"
      return buildInfo.package && hyprlandPackage && buildInfo.package !== hyprlandPackage
        ? "rebuildRecommended" : "active"
    }
    if (hyprlandVersion === "" || compareVersions(hyprlandVersion, minimumHyprland) < 0) return "unsupported"
    if (!buildInfo.hyprland) return "notBuilt"
    if (outdated) return "update"
    if (buildInfo.hyprland !== hyprlandVersion) {
      // Built for an updated Hyprland that starts at the next login.
      return hyprlandPackage.replace(/-[^-]*$/, "") === buildInfo.hyprland ? "relogin" : "rebuild"
    }
    if (luaStatus.hooked !== true) return "notHooked"
    if (!enabled) return "disabled"
    if (luaStatus.guard === true) return "guard"
    return "failed"
  }

  function refresh() {
    if (!luaProbe.running) luaProbe.running = true
    if (!versionProbe.running) versionProbe.running = true
    buildInfoFile.reload()
  }

  Process {
    id: luaProbe
    command: ["hyprctl", "repl", 'return hyprimate_omarchy_status and hyprimate_omarchy_status() or "{}"']
    stdout: StdioCollector { id: luaOut }
    onExited: {
      var parsed = null
      try { parsed = JSON.parse(String(luaOut.text || "").slice(0, 65536)) } catch (e) { parsed = null }
      if (!parsed || typeof parsed !== "object") parsed = {}
      var failed = Array.isArray(parsed.failedKeys) ? parsed.failedKeys : []
      root.luaStatus = {
        hooked: parsed.hooked === true,
        loaded: parsed.loaded === true,
        guard: parsed.guard === true,
        loadError: typeof parsed.loadError === "string" ? parsed.loadError.slice(0, 300) : "",
        failedKeys: failed.filter(function(k) { return typeof k === "string" && /^[a-z0-9_:]{1,128}$/.test(k) }).slice(0, 20)
      }
      root.checked = true
    }
  }

  // The running Hyprland, and the installed package (newer after an update, until the next login).
  Process {
    id: versionProbe
    command: ["bash", "-c", "hyprctl version -j | jq -r '.version // empty'; pacman -Q hyprland 2>/dev/null | cut -d' ' -f2"]
    stdout: StdioCollector { id: versionOut }
    onExited: {
      var lines = String(versionOut.text || "").split("\n")
      var version = (lines[0] || "").trim()
      var pkg = (lines[1] || "").trim()
      root.hyprlandVersion = /^[0-9][0-9A-Za-z._+-]{0,31}$/.test(version) ? version : ""
      root.hyprlandPackage = /^[0-9][0-9A-Za-z._+:-]{0,47}$/.test(pkg) ? pkg : ""
    }
  }

  // Written by bin/hyprimate-build: hyprland=, package=, hyprimate=, built=
  FileView {
    id: buildInfoFile
    path: root.dataDir + "/build-info"
    watchChanges: true
    printErrors: false
    onLoaded: {
      var info = {}
      var lines = text().split("\n").slice(0, 20)
      for (var i = 0; i < lines.length; i++) {
        var match = /^([a-z]+)=([0-9A-Za-z._+:-]{1,64})$/.exec(lines[i].trim())
        if (match) info[match[1]] = match[2]
      }
      root.buildInfo = info
    }
    onLoadFailed: root.buildInfo = ({})
    onFileChanged: { reload(); root.statusSoon.restart() }
  }

  property alias statusSoon: statusSoonTimer
  Timer {
    id: statusSoonTimer
    interval: 1500
    onTriggered: root.refresh()
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event && String(event.name) === "configreloaded") statusSoonTimer.restart()
    }
  }

  Component.onCompleted: refresh()

  // ------------------------------------------------------------ IPC

  Commons.ShellIpc {
    target: "hyprimate"

    // omarchy-shell hyprimate status
    function status(): string {
      return JSON.stringify({
        state: root.state,
        enabled: root.enabled,
        hyprland: root.hyprlandVersion,
        builtFor: root.buildInfo.hyprland || "",
        hyprimate: root.hyprimateCommit,
        windowStyle: root.value("window:style"),
        workspaceStyle: root.value("workspace:style"),
        failedKeys: root.failedKeys
      })
    }

    // omarchy-shell hyprimate toggle
    function toggle(): string {
      root.setEnabled(!root.enabled)
      return root.enabled ? "on" : "off"
    }

    // omarchy-shell hyprimate set window:style paper
    function set(key: string, value: string): string {
      var option = root.optionsByKey[key]
      if (!option) return "unknown setting: " + key
      if (value === "") return "no value given for " + key
      var raw = value === "true" ? true : value === "false" ? false
        : option.type === "enum" ? value : Number(value)
      if (!root.set(key, raw)) return key + " does not take " + value
      return key + " = " + JSON.stringify(root.value(key))
    }
  }
}
