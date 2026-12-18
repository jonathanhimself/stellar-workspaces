import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
    id: root
    moduleName: "io.github.jonathanhimself.stellar-workspaces"
    implicitWidth: grid.implicitWidth
    implicitHeight: grid.implicitHeight
    property real remainder: 0

    Stack {
        id: stack
        output: root.QsWindow.window?.screen?.name ?? Hyprland.focusedMonitor?.name ?? ""
    }
    GridLayout {
        id: grid
        anchors.centerIn: parent
        columns: root.vertical ? 1 : Math.max(1, stack.rows.length)
        columnSpacing: 0
        rowSpacing: 0
        Repeater {
            model: stack.rows
            WidgetButton {
                required property var modelData
                required property int index
                readonly property bool spare: index === stack.rows.length - 1
                bar: root.bar
                text: spare && !modelData.active ? "+" : Commons.I18n.formatNumber(index + 1)
                active: modelData.active
                opacity: modelData.empty && !modelData.active ? 0.65 : 1
                fixedWidth: root.vertical ? root.barSize : Style.space(index < 9 ? 23 : 30)
                fixedHeight: root.barSize
                horizontalMargin: 3
                verticalPadding: 4
                onPressed: function(button) {
                    if (button === Qt.MiddleButton) stack.pin(index)
                    else if (button === Qt.RightButton || modelData.active) Hyprland.dispatch('hl.dsp.event("stellar:toggle")')
                    else stack.choose(index)
                }
                onWheelMoved: function(delta) {
                    const wheel = Util.wheelSteps(root.remainder, delta)
                    root.remainder = wheel.remainder
                    if (wheel.steps) stack.step(-wheel.steps)
                }
                Rectangle {
                    visible: modelData.pinned
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Style.space(2)
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Style.space(5)
                    height: Style.space(2)
                    radius: height / 2
                    color: Commons.Color.accent
                }
            }
        }
    }
}
