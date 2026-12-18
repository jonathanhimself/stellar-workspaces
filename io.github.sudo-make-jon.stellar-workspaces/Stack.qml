import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

QtObject {
    id: root
    property string output
    readonly property FileView source: FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/stellar-stacks"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    readonly property var rows: {
        const result = []
        for (const line of source.text().split("\n")) {
            const fields = line.split("\t")
            if (fields[0] !== output || !/^\d+$/.test(fields[1]) || !/^[0-7]$/.test(fields[2])) continue
            const flags = Number(fields[2])
            result.push({ id: Number(fields[1]), active: !!(flags & 1), pinned: !!(flags & 2), empty: !(flags & 4) })
        }
        return result
    }
    readonly property int current: rows.findIndex(row => row.active)

    // Only connector names, positive IDs and hex addresses cross into Lua.
    function dispatch(op, value, arg) {
        if (!/^[a-zA-Z0-9._:-]+$/.test(output)) return
        const params = [op, output, value, arg].map(v => v === undefined ? "nil" : JSON.stringify(v))
        Hyprland.dispatch("o.stellar.action(" + params.join(",") + ")")
    }
    function choose(i) { if (rows[i]) dispatch("choose", rows[i].id) }
    function step(delta) { if (Number.isInteger(delta)) dispatch("step", delta) }
    function pin(i) { if (rows[i]) dispatch("pin", rows[i].id) }
    function reorder(i, j) { if (rows[i] && rows[j]) dispatch("reorder", rows[i].id, rows[j].id) }
    function transfer(i, to) {
        if (rows[i] && /^[a-zA-Z0-9._:-]+$/.test(to)) dispatch("transfer", rows[i].id, to)
    }
    function send(address, i) {
        if (rows[i] && /^0x[0-9a-fA-F]+$/.test(address)) dispatch("send", rows[i].id, address)
    }
    function activate(address) {
        if (/^0x[0-9a-fA-F]+$/.test(address)) dispatch("activate", address)
    }
}
