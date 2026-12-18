# Cosmicland — workspaces inspirados en COSMIC™ para Omarchy

> Independent project, not affiliated with or endorsed by System76. COSMIC™ is a trademark of System76, Inc.

Dynamic, vertical workspaces on each display, with a workspace overview and bar indicator. This is a Hyprland Lua module and an Omarchy shell plugin, **not** an installation of COSMIC or a replacement compositor.

## Install or update

From the checkout, as the desktop user in an active Omarchy session:

```sh
./install
```

Target: Omarchy 4.6 with Lua Hyprland 0.57, Omarchy shell (Quickshell), Python 3 and Linux/glibc. Needs the normal `~/.config/hypr/hyprland.lua` module imports, one `omarchy.workspaces` widget in `~/.config/omarchy/shell.json`, and real directories/files rather than symlinks. No root, downloads, daemon or build step. The installer copies the files, so the checkout can move. Run it again after updating the checkout. `--no-reload` skips the explicit `hyprctl` calls, not the desktop's own file watchers.

The installer backs up changes under `~/.local/state/omarchy-cosmic-workspaces/backups/`. It installs `~/.config/hypr/cosmic.lua` and `~/.config/omarchy/plugins/io.github.sudo-make-jon.cosmicland/`, wires them into the two configs and checks `hyprctl configerrors`. It disables a marked `omarchy-5x2` block and the known `hypr.monique-workspaces` override if present. Monique can still regenerate display settings: the loader ignores numeric workspace assignments in `hypr/monitors.lua`. Other custom workspace plugins, binding scripts and explicit persistent workspace rules can conflict; disable those first.

## Use

Each display starts numbering at 1. The last slot is always empty and unpinned. Use it and another appears. Empty middle slots disappear when you leave them, unless pinned. The bar shows the active number, a dot under pins and `+` for an unused last slot. Click a number to switch; click the active number or right-click for the overview. Middle-click toggles a pin. Scroll the indicator to switch.

| Shortcut | Action |
| --- | --- |
| Super + W | Show or dismiss the workspace overview |
| Super + Ctrl + ↑ / ↓ or K / J | Previous / next workspace, wrapping at the ends |
| Super + wheel | Previous / next workspace |
| Super + 1–9 / 0 | Existing slot / last slot on the focused display |
| Super + Alt + direction | Focus the display in that direction |
| Super + direction | Focus a neighboring tile, then a display or vertical workspace at the edge |
| Super + Shift + direction | Swap with an adjacent tile or move across the edge |
| Super + Tab / Super + Shift + Tab | Cycle windows forward / backward |
| Super + Y | Toggle floating / tiling on this workspace |

Directions are arrows or H/J/K/L. Add **Shift** to a workspace or display shortcut to move the focused window and follow it. **Super + Shift + Alt + number** sends without following. Four-finger vertical swipes switch workspaces; natural scrolling reverses their direction. Swipes switch on release. The three-finger up/down console and menu gestures remain.

In the overview, select a workspace to inspect it, then click it again or choose a window to exit. Drag windows onto workspace thumbnails, or drag workspaces to reorder or move between displays. Use ↑/↓ to switch, ←/→ to select a window, Enter to activate, P to pin, Shift + ↑/↓ to reorder, M to move a workspace to the next display, Ctrl + Tab to change display, and Escape to leave.

### Binding changes

Super + W formerly closed a window (**Super + Q** still does). Super + Tab replaces workspace cycling. Numbers no longer jump to global IDs or ten fixed slots. The direction bindings replace Omarchy's swaps, group moves, monitor moves, split toggle (J), keybinding menus (K, Alt + K, Ctrl + K) and reverse layout cycle (Alt + L). Use `omarchy menu keybindings` for the shortcut list. Super + Ctrl + L still locks. Four-finger down no longer toggles fullscreen. Horizontal workspace and window swipes are removed.

### Compatibility boundaries

This targets the [current compositor defaults](https://github.com/pop-os/cosmic-comp/blob/master/cosmic-comp-config/src/workspace.rs) and [System76 shortcuts](https://system76.com/support/pop-cosmic-keyboard-shortcuts/), not every COSMIC Settings option. There is no global spanning or horizontal mode. Hyprland keeps its own tiling tree, focus rules, animation and window cycling. The overview uses Wayland previews where available. Hidden or protected windows may not supply frames. Scratchpads and special workspaces are outside the numbered stacks.

Slots are not raw Hyprland IDs. Empty slots materialize on demand. A command or another plugin using raw IDs bypasses slot order. Use `hyprctl dispatch 'o.cosmic.action("slot",nil,0)'` for the last workspace or `hyprctl dispatch 'o.cosmic.action("step",nil,-1)'` for the previous one. Session order lives in `$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/cosmic-stacks`; pins are stored by monitor identity under `${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/cosmic-pins`. No window contents are written by this plugin.

## Remove

```sh
./install --uninstall
```

This restores the earlier workspace hooks and stock widget, preserving unrelated config edits. Backups and pin preferences remain. The installer refuses to overwrite locally edited managed assets; save those edits separately and restore the installed versions before retrying. If a config check fails, use the same uninstall command from a terminal or `./install --uninstall --no-reload` from a TTY, then log back in.

## License

MIT. See [LICENSE](LICENSE).
