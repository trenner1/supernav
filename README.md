<p align="center">
  <img src="docs/hero.svg" alt="SuperNav: Pop!_OS-style keyboard navigation for macOS" width="100%">
</p>

<p align="center">
  <a href="https://github.com/trenner1/supernav/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/trenner1/supernav?color=7b5cff"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-48b0f7">
  <img alt="Universal" src="https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-2fd6a7">
</p>

SuperNav brings the Pop!_OS habit of hopping around your desk with the keyboard to macOS. Hold left Control and Shift, then press an arrow key to jump to the next monitor. The cursor follows, and the top window there gets focus, so you can start typing straight away.

## Shortcuts

<p align="center">
  <img src="docs/shortcuts.svg" alt="Shortcuts: left Control + Shift + arrows for monitor jumps, Control + left/right for switching Spaces" width="100%">
</p>

| Keys | Action |
| --- | --- |
| <kbd>⌃ left</kbd> <kbd>⇧</kbd> <kbd>←</kbd> / <kbd>→</kbd> / <kbd>↑</kbd> / <kbd>↓</kbd> | Jump to the monitor in that direction |
| <kbd>⌃ left</kbd> <kbd>⇧</kbd> <kbd>Space</kbd> | Jump back to the previous monitor and window |
| <kbd>⌃</kbd> <kbd>←</kbd> / <kbd>→</kbd> | Switch workspace on the current monitor (built into macOS) |
| <kbd>⌃</kbd> <kbd>↑</kbd> / <kbd>↓</kbd> | Open Mission Control or App Exposé (built into macOS) |

Jump Back remembers the monitor and focused window you left on a SuperNav jump. Press it again to toggle back. If the old window is unavailable, SuperNav focuses the frontmost window on that monitor. If the monitor is disconnected, the shortcut does nothing.

### Move a workspace

Press <kbd>⌃ left</kbd> <kbd>⌘</kbd> <kbd>←</kbd> or <kbd>→</kbd> to move
the active full-screen Space one slot left or right on its display. It can
move past regular desktops, and focus stays on the same Space. When the Spaces
bar is open in Mission Control, the same shortcut moves the selected thumbnail
on the display you’re using.

Add Shift and press an arrow to move the Space to a neighboring monitor. The
pointer and focus follow it.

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
