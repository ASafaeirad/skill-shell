# Skill Shell

My Personal shell for Hyprland on Arch Linux.

## Screenshots

<table>
  <tr>
    <td>
      <strong>Media Downloader</strong><br>
      <img src="docs/screenshots/media-downloader.png" alt="Media Downloader showing a saved video and file actions" width="320">
    </td>
    <td>
      <strong>AI Usage Limits</strong><br>
      <img src="docs/screenshots/ai-usage-limits.png" alt="AI limits popover with remaining usage, pace and reset times for Claude and Codex" width="320">
    </td>
    <td rowspan="4" valign="top">
      <strong>Side Panel</strong><br>
      <img src="docs/screenshots/side-panel.png" alt="Side panel with quick toggles, notifications, and a calendar" width="190">
    </td>
  </tr>
  <tr>
    <td>
      <strong>Process Explorer</strong><br>
      <img src="docs/screenshots/process-explorer.png" alt="Process Explorer with resource charts and a sortable process list" width="320">
    </td>
    <td>
      <strong>CPU Fan Controller</strong><br>
      <img src="docs/screenshots/cpu-fan-controller.png" alt="Fan speeds, profile controls, and an editable CPU temperature curve" width="320">
    </td>
  </tr>
  <tr>
    <td>
      <strong>Bar Settings</strong><br>
      <img src="docs/screenshots/settings.png" alt="Bar settings with positioning, tray, and weather controls" width="320">
    </td>
    <td>
      <strong>Design System</strong><br>
      <img src="docs/screenshots/design-system.png" alt="Material 3 explorer showing chip variants and live controls" width="320">
    </td>
  </tr>
  <tr>
    <td colspan="2">
      <strong>Agent Center</strong><br>
      <img src="docs/screenshots/agent-center.png" alt="Agent Center listing coding agent sessions, with the one that needs an answer expanded" width="650">
    </td>
  </tr>
</table>

## Prerequisites

- An up-to-date Arch Linux installation with a working Hyprland session.
- A Git checkout of this repository, internet access, and `sudo` access to install missing Arch packages.
- NetworkManager and PipeWire with WirePlumber if you want network and audio controls. Use the services configured for your session.
- Optional fonts for the intended typography are Google Sans Flex, Readex Pro, and Space Grotesk.

## Setup

Run the setup script as your desktop user from the Git checkout.

```sh
./setup.sh
```

Then start Skill Shell from your Hyprland session:

```sh
qs -c skill
```

To start it on login, add `hl.exec_cmd("qs -c skill")` to your Hyprland configuration.
Skill Shell provides the notification daemon and polkit agent, so use a single provider for each in your session.

For wallpaper-based theming, export the environment path printed by setup before launching the shell.
If you use Hyprland autostart, set the variable in your Hyprland session.

```sh
export SKILL_SHELL_VIRTUAL_ENV="${XDG_STATE_HOME:-$HOME/.local/state}/skill-shell/venv"
```

Configure Matugen to write a flat JSON map of Material 3 color names to hex values at `${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated/colors.json`.
The shell has a built-in palette for use without wallpaper-based theming.

From the checkout, open the settings app with `qs -p settings.qml` or the component explorer with `qs -p design-system.qml`.

See the [widget catalog](widget-catalog.html) for the full list of widgets.

## Presentation tools

Run `qs -c skill ipc call screenZoom toggle` to freeze the focused monitor and open the toolbar.
Zoom is selected first. Switch tools with the toolbar or the keys below.
Annotations stay attached to the captured content as you zoom and pan.
**Esc** cancels an unfinished stroke or label. Otherwise it closes the session and discards the annotations.

| Action | Shortcut |
| --- | --- |
| Zoom around the pointer and pan | Z, then scroll to zoom or drag to pan |
| Spotlight the pointer and dim the surrounding area | D, then scroll to resize the circle |
| Zoom in, zoom out, reset the view | +, −, 0 |
| Pen, line, arrow, rectangle, ellipse | P, L, A, R, O |
| Snap lines and arrows to 45° increments, draw squares and circles | Hold Shift while dragging |
| Place a text label | T, then click. Enter finishes, Shift+Enter adds a line, Esc cancels |
| Move or erase a mark | V and drag, E and click, or right-click to erase |
| Pick ink or cycle stroke and text size | 1–5 or S |
| Undo or redo | Ctrl+Z or Ctrl+Shift+Z |
| Clear all marks (undoable) | Delete |
| Hide or show the toolbar | Tab |
