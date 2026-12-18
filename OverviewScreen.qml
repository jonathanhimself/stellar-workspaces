pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons as Commons
import qs.Commons

PanelWindow {
  id: panel
  required property var modelData
  required property var overview
  screen: modelData
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "stellar-workspaces"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
  color: Commons.Color.background

  Stack { id: stackModel; output: panel.modelData.name }
  readonly property alias stack: stackModel
  readonly property var monitor: Hyprland.monitorFor(modelData)
  readonly property real originX: monitor?.x ?? modelData.x
  readonly property real originY: monitor?.y ?? modelData.y
  readonly property var strings: overview.strings
  readonly property var workspace: stackModel.rows[stackModel.current]
  readonly property var clients: workspace ? overview.windows[workspace.id] || [] : []
  readonly property bool multiple: Quickshell.screens.length > 1
  readonly property bool keyboard: overview.keyboardOutput === stackModel.output
  readonly property bool movable: !!workspace && (workspace.pinned || !workspace.empty)
  readonly property color accent: Commons.Color.accent
  readonly property color ink: Commons.Color.foreground
  readonly property color surface: Util.mix(Commons.Color.background, ink, 0.065)
  readonly property color edge: Util.alpha(ink, 0.16)
  readonly property int gap: Style.space(12)
  readonly property int radius: Math.max(Style.cornerRadius, Style.space(8))
  property real wheelRemainder: 0
  property int selection: -1
  onClientsChanged: selection = clients.findIndex(client => client.activated)

  function workspaceName(index) {
    return strings.t("overview.workspace").arg(Commons.I18n.formatNumber(index + 1))
  }

  function choose(index) {
    if (!stackModel.rows[index]) return
    if (index === stackModel.current) overview.close()
    else stackModel.choose(index)
  }

  function focusWindow(client) {
    stackModel.activate(overview.address(client))
    overview.close()
  }

  function transfer() {
    if (multiple && movable) stackModel.transfer(stackModel.current, overview.nextOutput(stackModel.output))
  }

  function navigate(event) {
    const key = Util.readingKey(event, true)
    const shift = event.modifiers & Qt.ShiftModifier
    if (key === Qt.Key_Up || key === Qt.Key_K || key === Qt.Key_Down || key === Qt.Key_J) {
      const delta = key === Qt.Key_Up || key === Qt.Key_K ? -1 : 1
      if (!shift) stackModel.step(delta)
      else if (movable && stackModel.rows[stackModel.current + delta]) stackModel.reorder(stackModel.current, stackModel.current + delta)
    } else if (key === Qt.Key_Tab || key === Qt.Key_Backtab || key === Qt.Key_Left || key === Qt.Key_Right) {
      const backwards = key === Qt.Key_Backtab || key === Qt.Key_Left || (key === Qt.Key_Tab && shift)
      const count = clients.length
      if (count) selection = ((selection < 0 && backwards ? 0 : selection) + (backwards ? -1 : 1) + count) % count
    } else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) {
      if (clients[selection]) focusWindow(clients[selection])
      else overview.close()
    } else if (key >= Qt.Key_0 && key <= Qt.Key_9) {
      choose(key === Qt.Key_0 ? stackModel.rows.length - 1 : key - Qt.Key_1)
    } else if (key === Qt.Key_P && workspace && !event.isAutoRepeat) {
      stackModel.pin(stackModel.current)
    } else if (key === Qt.Key_M && !event.isAutoRepeat) {
      transfer()
    }
  }

  component Caption: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    font.pixelSize: Style.font.subtitle
    color: panel.ink
    elide: Text.ElideRight
    maximumLineCount: 1
    verticalAlignment: Text.AlignVCenter
  }

  component MoveArea: MouseArea {
    id: grip
    required property int workspaceId
    required property string label
    property string address: ""
    property bool movable: true
    property point start
    signal chosen()
    anchors.fill: parent
    hoverEnabled: true
    preventStealing: true
    cursorShape: panel.overview.drag ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    onPressed: mouse => {
      panel.overview.keyboardOutput = stackModel.output
      start = Qt.point(mouse.x, mouse.y)
    }
    onPositionChanged: mouse => {
      if (!pressed || !movable) return
      if (!panel.overview.drag) {
        if (Math.hypot(mouse.x - start.x, mouse.y - start.y) < Qt.styleHints.startDragDistance) return
        panel.overview.drag = { source: panel, id: workspaceId, address, label }
      }
      panel.overview.track(panel, grip.mapToItem(canvas, mouse.x, mouse.y))
    }
    onReleased: mouse => {
      if (panel.overview.drag) {
        panel.overview.track(panel, grip.mapToItem(canvas, mouse.x, mouse.y))
        panel.overview.drop()
      } else if (containsMouse) {
        chosen()
      }
    }
    onCanceled: panel.overview.cancelDrag()
  }

  readonly property bool receiving: overview.destination === panel
  readonly property bool crossing: receiving && overview.drag?.source !== panel
  readonly property point localPointer: Qt.point(overview.pointer.x - strip.x, overview.pointer.y - strip.y)
  readonly property bool overStrip: receiving && strip.contains(localPointer)
  readonly property int dropIndex: {
    if (!receiving) return -1
    if (!overStrip) return crossing ? stackModel.current : -1
    const slot = Math.floor((localPointer.y - strip.padding + gap / 2) / strip.pitch)
    return strip.first + Util.clamp(slot, 0, strip.capacity - 1)
  }

  Item {
    id: canvas
    anchors.fill: parent
    focus: true
    Keys.onPressed: event => panel.overview.keyPressed(event, panel)
    LayoutMirroring.enabled: Commons.I18n.rightToLeft
    LayoutMirroring.childrenInherit: true

    Image {
      anchors.fill: parent
      source: "file://" + Quickshell.env("HOME") + "/.local/state/omarchy/current/background"
      asynchronous: true
      cache: false
      sourceSize.width: 1280
      fillMode: Image.PreserveAspectCrop
      opacity: 0.28
    }
    MouseArea {
      anchors.fill: parent
      onClicked: panel.overview.close()
    }
    HoverHandler {
      onHoveredChanged: if (hovered) panel.overview.keyboardOutput = stackModel.output
    }
    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: event => {
        event.accepted = true
        if (panel.overview.drag || !stackModel.rows.length) return
        panel.overview.keyboardOutput = stackModel.output
        const wheel = Util.wheelSteps(panel.wheelRemainder, event.angleDelta.y || event.pixelDelta.y)
        panel.wheelRemainder = wheel.remainder
        if (!wheel.steps) return
        const count = stackModel.rows.length
        stackModel.choose((stackModel.current - wheel.steps + count) % count)
      }
    }

    Rectangle {
      id: strip
      anchors.left: parent.left
      anchors.leftMargin: panel.gap * 2
      anchors.verticalCenter: parent.verticalCenter
      readonly property int padding: Style.space(10)
      readonly property int thumbWidth: Math.min(Style.space(184), canvas.width * 0.24)
      readonly property int thumbHeight: Math.min(Style.space(126), thumbWidth * canvas.height / Math.max(1, canvas.width))
      readonly property int pitch: thumbHeight + Style.space(44) + panel.gap
      readonly property int capacity: Math.min(stackModel.rows.length, Math.max(1, Math.floor((canvas.height - 4 * panel.gap - 2 * padding + panel.gap) / pitch)))
      readonly property int lastStart: stackModel.rows.length - capacity
      property int offset: 0
      readonly property int centered: Util.clamp(Math.floor(stackModel.current - (capacity - 1) / 2), 0, lastStart)
      readonly property int first: Util.clamp(centered + offset, 0, lastStart)
      width: thumbWidth + 2 * padding + Style.space(16)
      height: Math.max(0, capacity * pitch - panel.gap) + 2 * padding
      visible: capacity > 0
      color: Util.alpha(Commons.Color.background, 0.93)
      radius: panel.radius + padding
      border.color: panel.edge

      // During a drag, pan the strip without switching the source workspace
      // or recycling its pressed MouseArea.
      Timer {
        readonly property int direction: panel.localPointer.y < strip.pitch / 4 ? -1 : panel.localPointer.y > strip.height - strip.pitch / 4 ? 1 : 0
        running: panel.overStrip && direction !== 0 && (direction < 0 ? strip.first > 0 : strip.first < strip.lastStart)
        interval: 380
        repeat: true
        onTriggered: strip.offset += direction
      }
      Connections {
        target: panel.overview
        function onDragChanged() { if (!panel.overview.drag) strip.offset = 0 }
      }

      Item {
        anchors.fill: parent
        anchors.margins: strip.padding
        clip: true
        Repeater {
          model: stackModel.rows.length
          delegate: Rectangle {
            id: thumb
            required property int index
            readonly property var row: stackModel.rows[index]
            readonly property var windows: row ? panel.overview.windows[row.id] || [] : []
            readonly property bool inView: index >= strip.first && index < strip.first + strip.capacity
            readonly property bool target: panel.dropIndex === index
            y: (index - strip.first) * strip.pitch
            width: parent.width
            height: strip.pitch - panel.gap
            radius: panel.radius
            color: Util.alpha(panel.accent, target ? 0.32 : row?.active ? 0.15 : hover.hovered ? 0.09 : 0)
            border.color: target || row?.active ? panel.accent : hover.hovered ? panel.edge : "transparent"
            border.width: target || row?.active ? Style.space(2) : 1
            opacity: panel.overview.drag?.id === row?.id && !panel.overview.drag?.address ? 0.52 : 1

            Rectangle {
              id: desktop
              anchors.horizontalCenter: parent.horizontalCenter
              y: Style.space(8)
              width: strip.thumbWidth
              height: strip.thumbHeight
              radius: panel.radius / 2
              color: panel.surface
              clip: true
              Caption {
                anchors.centerIn: parent
                visible: thumb.row?.empty ?? false
                text: "󰐕"
                font.pixelSize: Style.font.display
                opacity: 0.55
              }
              Repeater {
                model: thumb.inView ? thumb.windows.length : 0
                delegate: Rectangle {
                  id: mini
                  required property int index
                  readonly property var client: thumb.windows[index]
                  readonly property var info: client?.lastIpcObject
                  readonly property bool positioned: !!info?.at && !!info?.size
                  readonly property real fraction: 1 / Math.max(1, thumb.windows.length)
                  readonly property real scaleX: desktop.width / Math.max(1, canvas.width)
                  readonly property real scaleY: desktop.height / Math.max(1, canvas.height)
                  x: positioned ? (info.at[0] - panel.originX) * scaleX : index * fraction * desktop.width
                  y: positioned ? (info.at[1] - panel.originY) * scaleY : 0
                  width: positioned ? info.size[0] * scaleX : fraction * desktop.width
                  height: positioned ? info.size[1] * scaleY : desktop.height
                  color: Commons.Color.background
                  border.color: panel.edge
                  z: info?.floating ? 1 : 0
                  WindowPreview {
                    anchors.fill: parent
                    anchors.margins: 1
                    client: mini.client
                    miniature: true
                  }
                }
              }
            }
            Caption {
              anchors { left: desktop.left; right: pin.left; top: desktop.bottom; bottom: parent.bottom }
              text: panel.workspaceName(thumb.index)
              color: thumb.row?.active ? panel.accent : panel.ink
              font.bold: thumb.row?.active ?? false
            }
            HoverHandler { id: hover }
            MoveArea {
              workspaceId: thumb.row?.id ?? -1
              movable: !!thumb.row && (thumb.row.pinned || !thumb.row.empty)
              label: panel.workspaceName(thumb.index)
              onChosen: panel.choose(thumb.index)
            }
            Caption {
              id: pin
              anchors { right: parent.right; top: desktop.bottom; bottom: parent.bottom }
              width: height
              horizontalAlignment: Text.AlignHCenter
              text: thumb.row?.pinned ? "󰐃" : "󰤱"
              color: thumb.row?.pinned || pinButton.containsMouse ? panel.accent : panel.ink
              font.pixelSize: Style.font.iconLarge
              opacity: thumb.row?.pinned || hover.hovered ? 1 : 0.44
              Accessible.role: Accessible.Button
              Accessible.name: panel.strings.t(thumb.row?.pinned ? "overview.unpin" : "overview.pin")
              MouseArea {
                id: pinButton
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: stackModel.pin(thumb.index)
              }
            }
          }
        }
      }
    }

    Item {
      id: stage
      anchors { left: strip.right; right: parent.right; top: parent.top; bottom: parent.bottom; margins: panel.gap * 3 }
      Caption {
        id: heading
        anchors { left: parent.left; right: transferButton.left; rightMargin: panel.gap; top: parent.top }
        height: transferButton.height
        text: panel.strings.t("overview.display").arg(stackModel.output).arg(panel.workspaceName(stackModel.current))
        font.pixelSize: Style.font.heading
        font.bold: true
        color: panel.keyboard ? panel.accent : panel.ink
      }
      Rectangle {
        id: transferButton
        anchors { right: parent.right; top: parent.top }
        height: Style.space(36)
        width: visible ? Math.min(stage.width * 0.52, moveMetrics.advanceWidth + 2 * panel.gap) : 0
        TextMetrics {
          id: moveMetrics
          font: moveLabel.font
          text: moveLabel.text
        }
        radius: panel.radius
        visible: panel.multiple && panel.movable
        color: moveButton.containsMouse ? panel.accent : panel.surface
        border.color: panel.edge
        Caption {
          id: moveLabel
          anchors { fill: parent; leftMargin: panel.gap; rightMargin: panel.gap }
          text: panel.multiple ? panel.strings.t("overview.move").arg(panel.overview.nextOutput(stackModel.output)) : ""
          color: moveButton.containsMouse ? Commons.Color.background : panel.ink
        }
        MouseArea {
          id: moveButton
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          hoverEnabled: true
          onClicked: panel.transfer()
        }
      }
      Caption {
        id: help
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        horizontalAlignment: Text.AlignHCenter
        text: panel.strings.t(panel.overview.drag ? (panel.overview.drag.address ? "overview.dragWindow" : "overview.dragWorkspace") : "overview.keys")
        opacity: 0.82
      }
      Item {
        id: grid
        anchors { left: parent.left; right: parent.right; top: heading.bottom; bottom: help.top; topMargin: panel.gap * 2; bottomMargin: panel.gap * 2 }
        readonly property int count: panel.clients.length
        readonly property int gutter: 2 * panel.gap
        readonly property int titleBar: Style.space(38)
        function aspect(client) {
          const size = client?.lastIpcObject.size
          return size?.[1] > 0 ? Util.clamp(size[0] / size[1], 0.5, 3) : 16 / 9
        }
        // Fit portrait splits as well as maximized windows. Pick the grid
        // that gives a typical preview the most usable height after captions.
        readonly property int columns: {
          let aspectSum = 0
          for (const client of panel.clients) aspectSum += aspect(client)
          let best = 1, largest = 0
          for (let c = 1; c <= count; c++) {
            const h = Math.min(((width + gutter) / c - gutter) * count / aspectSum,
                               (height + gutter) / Math.ceil(count / c) - gutter - titleBar)
            if (h > largest) { best = c; largest = h }
          }
          return best
        }
        readonly property real cellWidth: (width + gutter) / columns
        readonly property real cellHeight: (height + gutter) / Math.max(1, Math.ceil(count / columns))
        Caption {
          anchors.centerIn: parent
          visible: !grid.count
          text: panel.strings.t("overview.empty")
          font.pixelSize: Style.font.display
          opacity: 0.8
        }
        Repeater {
          model: grid.count
          delegate: Item {
            id: tile
            required property int index
            readonly property var client: panel.clients[index]
            readonly property real ratio: grid.aspect(client)
            readonly property int row: Math.floor(index / grid.columns)
            readonly property int rowSize: Math.min(grid.columns, grid.count - row * grid.columns)
            readonly property int column: Commons.I18n.rightToLeft ? rowSize - index % grid.columns - 1 : index % grid.columns
            readonly property bool selected: panel.keyboard && index === panel.selection
            width: Math.max(1, Math.min(grid.cellWidth - grid.gutter, (grid.cellHeight - grid.gutter - grid.titleBar) * ratio))
            height: width / ratio + grid.titleBar
            x: Math.round((grid.width - width) / 2 + (column - (rowSize - 1) / 2) * grid.cellWidth)
            y: Math.round((row + 0.5) * grid.cellHeight - (height + grid.gutter) / 2)
            opacity: panel.overview.drag?.address === grip.address ? 0.44 : 1

            Rectangle {
              anchors { fill: parent; topMargin: grid.titleBar }
              color: panel.surface
              radius: panel.radius
              border.color: grip.containsMouse || tile.selected ? panel.accent : panel.edge
              border.width: grip.containsMouse || tile.selected ? Style.space(3) : 1
              WindowPreview {
                id: preview
                anchors.fill: parent
                anchors.margins: Style.space(5)
                client: tile.client
              }
            }
            Image {
              id: icon
              anchors.left: parent.left
              width: Style.space(22)
              height: width
              y: (grid.titleBar - height) / 2
              source: preview.icon
              sourceSize: Qt.size(width, height)
            }
            Caption {
              anchors { left: icon.right; leftMargin: Style.space(8); right: closeButton.left }
              height: grid.titleBar
              text: preview.label
              font.pixelSize: Style.font.title
            }
            MoveArea {
              id: grip
              workspaceId: panel.workspace?.id ?? -1
              label: preview.label
              address: tile.client ? panel.overview.address(tile.client) : ""
              onChosen: panel.focusWindow(tile.client)
            }
            Caption {
              id: closeButton
              visible: !!tile.client?.wayland
              anchors.right: parent.right
              width: grid.titleBar
              height: width
              horizontalAlignment: Text.AlignHCenter
              text: "󰅖"
              color: closeArea.containsMouse ? Commons.Color.urgent : panel.ink
              opacity: closeArea.containsMouse || grip.containsMouse ? 1 : 0.6
              font.pixelSize: Style.font.iconLarge
              Accessible.role: Accessible.Button
              Accessible.name: panel.strings.t("overview.close")
              MouseArea {
                id: closeArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tile.client.wayland.close()
              }
            }
          }
        }
      }
    }
    Rectangle {
      visible: panel.crossing
      anchors.fill: parent
      color: "transparent"
      border.color: panel.accent
      border.width: Style.space(4)
    }
    Rectangle {
      visible: panel.receiving
      width: Math.min(Style.space(300), ghost.implicitWidth + 2 * panel.gap)
      height: Style.space(40)
      x: Util.clamp(panel.overview.pointer.x + panel.gap, 0, canvas.width - width)
      y: Util.clamp(panel.overview.pointer.y + panel.gap, 0, canvas.height - height)
      radius: panel.radius
      color: panel.accent
      Caption {
        id: ghost
        anchors { fill: parent; leftMargin: panel.gap; rightMargin: panel.gap }
        text: panel.overview.drag?.label ?? ""
        color: Commons.Color.background
      }
    }
  }
}
