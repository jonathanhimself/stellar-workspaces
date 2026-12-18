import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons as Commons

Item {
  id: preview
  required property var client
  property bool miniature: false
  readonly property string appId: client?.wayland?.appId || client?.lastIpcObject.class || ""
  readonly property var entry: appId ? DesktopEntries.heuristicLookup(appId) : null
  readonly property string icon: {
    const name = entry?.icon || (/^[\w.-]+$/.test(appId) ? appId : "")
    return (name && Quickshell.iconPath(name, true)) || Quickshell.iconPath("application-x-executable", true)
  }
  readonly property string label: client?.title || entry?.name || appId

  ScreencopyView {
    id: stream
    anchors.centerIn: parent
    captureSource: preview.client?.wayland ?? null
    live: !preview.miniature
    paintCursor: false
    constraintSize: Qt.size(preview.width, preview.height)
    visible: hasContent
  }

  // A compositor can decline capture (notably for hidden workspaces). Keep
  // the app recognizable and the entire tile interactive without a frame.
  Image {
    id: fallback
    anchors.centerIn: parent
    visible: !stream.hasContent
    width: Math.min(preview.width, preview.height, Commons.Style.space(preview.miniature ? 28 : 80))
    height: width
    sourceSize: Qt.size(width, height)
    fillMode: Image.PreserveAspectFit
    source: visible ? preview.icon : ""
  }
  Text {
    anchors.centerIn: parent
    visible: fallback.visible && fallback.status !== Image.Ready
    textFormat: Text.PlainText
    text: (preview.appId || preview.label || "?").slice(0, 1).toUpperCase()
    font.family: Commons.Style.font.family
    font.pixelSize: Math.max(1, Math.round(fallback.width * 0.7))
    color: Commons.Color.foreground
  }
}
