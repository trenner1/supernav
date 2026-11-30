<p align="center">
  <img src="docs/hero.svg" alt="SuperNav: Pop!_OS-style keyboard navigation for macOS" width="100%">
</p>

<p align="center">
  <a href="https://github.com/trenner1/supernav/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/trenner1/supernav?color=7b5cff"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-48b0f7">
  <img alt="Universal" src="https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-2fd6a7">
</p>

SuperNav brings the Pop!_OS habit of hopping around your desk with the keyboard to macOS. Hold left Control and an arrow key to jump to the next monitor. The cursor follows, and the top window there gets focus, so you can start typing straight away.

## Shortcuts

<p align="center">
  <img src="docs/shortcuts.svg" alt="Shortcuts: left Control + up/down for stacked monitors, left Control + Shift + left/right for side-by-side monitors, Control + left/right for workspaces" width="100%">
</p>

| Keys | Action |
| --- | --- |
| <kbd>⌃ left</kbd> <kbd>↑</kbd> / <kbd>↓</kbd> | Jump to the monitor above or below |
| <kbd>⌃ left</kbd> <kbd>⇧</kbd> <kbd>←</kbd> / <kbd>→</kbd> | Jump to the monitor on the left or right |
| <kbd>⌃ left</kbd> <kbd>⇧</kbd> <kbd>Space</kbd> | Jump back to the previous monitor and window |
| <kbd>⌃</kbd> <kbd>←</kbd> / <kbd>→</kbd> | Switch workspace on the current monitor (built into macOS) |

Jump Back remembers the monitor and focused window you left on a SuperNav jump. Press it again to toggle back. If the old window is unavailable, SuperNav focuses the frontmost window on that monitor. If the monitor is disconnected, the shortcut does nothing.

Right Control is left alone, so <kbd>⌃ right</kbd> <kbd>↑</kbd> / <kbd>↓</kbd> still opens Mission Control and App Exposé.


### Move a workspace

Choose **Arrange Workspaces…** from SuperNav’s menu to open Mission Control,
then hover over a Space thumbnail in the Spaces bar. If the bar is collapsed,
move your pointer to the top edge of the display.

| Keys | Action |
| --- | --- |
| <kbd>⌃ left</kbd> <kbd>⌘</kbd> <kbd>←</kbd> / <kbd>→</kbd> | Move that Space one position left or right on its display |
| <kbd>⌃ left</kbd> <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>←</kbd> / <kbd>→</kbd> / <kbd>↑</kbd> / <kbd>↓</kbd> | Move that Space to the end of the Spaces bar on the neighboring display |

SuperNav uses your saved screen arrangement to choose the neighboring display.
Cross-display moves require **Displays have separate Spaces** and at least two
Spaces on the source display. Mission Control applies macOS's usual rules for
moving Spaces. Keep the pointer still while the thumbnail moves. To keep a
manual order, turn off **Automatically rearrange Spaces based on most recent
use** in **System Settings → Desktop & Dock**.

## Install

### Homebrew

```sh
brew tap trenner1/tap
brew trust trenner1/tap
brew install --cask supernav
```

Homebrew only installs from taps you've trusted, which is what `brew trust` does.

### Download

Grab `SuperNav.zip` from the [latest release](https://github.com/trenner1/supernav/releases/latest), unzip it and drag **SuperNav.app** into Applications.

### From source

```sh
git clone https://github.com/trenner1/supernav.git
cd supernav
make install IDENTITY=-
```

This builds `~/Applications/SuperNav.app` and adds a LaunchAgent so it starts at login. `IDENTITY=-` signs it ad hoc. If you have a code-signing certificate, pass its name instead, so macOS keeps the Accessibility permission across rebuilds.

## First launch

1. **Open it.** Release downloads from version 1.0.1 are Developer ID signed and notarized by Apple. Open SuperNav normally.
2. **Grant Accessibility.** SuperNav needs it to read keys and focus windows. Turn it on under **System Settings → Privacy & Security → Accessibility**. It starts working within a couple of seconds, with no restart needed.
3. **Start at login** (Homebrew and download installs). Add SuperNav under **System Settings → General → Login Items**.

When SuperNav is running, its icon (two side-by-side rectangles) appears in the menu bar.

Workspace switching uses macOS's own Mission Control shortcuts. Keep **Move left/right a space** enabled under **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**, and **Displays have separate Spaces** on under **Desktop & Dock**.

## Arranging screens

Monitor jumps follow the macOS display arrangement by default. If that doesn't match how your screens sit on your desk:

1. Click the SuperNav menu bar icon and choose **Arrange Screens…**
2. Drag the screens into place. The hint underneath tells you which shortcut reaches each layout.
3. Click **Done**.

The layout is saved per display, so it survives reboots and replugging. **Use macOS Arrangement** in the same menu clears it.

## Uninstall

```sh
brew uninstall --cask supernav
```

For a source install, run `make uninstall` from the repo instead.

## License

SuperNav is available under the [MIT License](LICENSE).
