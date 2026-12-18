import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons as Commons

Item {
  id: root

  property bool opened: false
  property string keyboardOutput: ""
  readonly property alias strings: catalog

  Commons.Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }

  function open() {
    if (opened) return
    keyboardOutput = Hyprland.focusedMonitor?.name || Quickshell.screens[0]?.name || ""
    Hyprland.refreshToplevels()
    opened = true
  }

  function close() {
    cancelDrag()
    opened = false
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "custom" && event.data === "stellar:toggle") {
        if (root.opened) root.close()
        else root.open()
      }
    }
  }

  // One pass over the compositor model, shared by every display and thumbnail.
  readonly property var windows: {
    const groups = {}
    if (opened) {
      for (const client of Hyprland.toplevels.values) {
        if (!client.workspace || !client.address) continue
        const id = client.workspace.id
        if (!groups[id]) groups[id] = []
        groups[id].push(client)
      }
    }
    return groups
  }

  function address(client) {
    return "0x" + client.address.replace(/^0x/i, "")
  }

  function nextOutput(name) {
    const screens = Quickshell.screens
    const index = screens.findIndex(screen => screen.name === name)
    return screens[(index + 1) % screens.length].name
  }

  // An exclusive layer on either monitor can receive the actual key event.
  function keyPressed(event, fallback) {
    const panel = surfaces.instances.find(surface => surface.screen.name === keyboardOutput) || fallback
    event.accepted = true
    if (event.key === Qt.Key_Escape || (event.key === Qt.Key_W && (event.modifiers & Qt.MetaModifier))) {
      close()
    } else if (!drag) {
      if ((event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) && (event.modifiers & Qt.ControlModifier))
        keyboardOutput = nextOutput(panel.screen.name)
      else
        panel.navigate(event)
    }
  }

  // A Wayland pointer grab stays on its original surface, even after crossing
  // an output edge. Translate in Hyprland's logical desktop coordinates, not
  // Qt's global window coordinates (layer surfaces have no global position).
  property var drag: null
  property var destination: null
  property point pointer

  function track(source, position) {
    const x = source.originX + position.x
    const y = source.originY + position.y
    for (const surface of surfaces.instances) {
      const dx = x - surface.originX
      const dy = y - surface.originY
      if (dx >= 0 && dy >= 0 && dx < surface.width && dy < surface.height) {
        pointer = Qt.point(dx, dy)
        destination = surface
        return
      }
    }
    destination = null
  }

  function drop() {
    const move = drag
    const target = destination
    const to = target ? target.dropIndex : -1
    cancelDrag()
    if (!target || !move?.source) return
    const stack = move.source.stack
    if (move.address) {
      if (to >= 0 && target.stack.rows[to].id !== move.id)
        target.stack.send(move.address, to)
    } else {
      const from = stack.rows.findIndex(row => row.id === move.id)
      if (from < 0) return
      if (move.source !== target) stack.transfer(from, target.screen.name)
      else if (to >= 0 && to !== from) stack.reorder(from, to)
    }
  }

  function cancelDrag() {
    destination = null
    drag = null
  }

  Variants {
    id: surfaces
    model: root.opened ? Quickshell.screens : []
    OverviewScreen { overview: root }
  }
}
