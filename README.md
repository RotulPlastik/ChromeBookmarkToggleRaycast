# ChromeBookmarkToggleRaycast

https://github.com/user-attachments/assets/6cb91143-b8ba-43d0-9aea-3e9083f50d2c

A [Raycast](https://www.raycast.com/) script command that toggles Chrome's bookmarks side panel with a single keystroke.

Chrome's Bookmarks side-panel button has no built-in keyboard shortcut. This project uses the macOS Accessibility API to find and press that toolbar control programmatically, without hardcoded screen coordinates.

## Requirements

- macOS 13+
- [Raycast](https://www.raycast.com/)
- Google Chrome
- The Bookmarks side-panel button visible in Chrome's toolbar
  Chrome > Settings > Appearance > Customize your toolbar > Bookmarks
- Xcode Command Line Tools (`xcode-select --install`)

## Installation

1. Clone the repo:
   ```bash
   git clone https://github.com/<your-username>/ChromeBookmarkToggleRaycast.git
   cd ChromeBookmarkToggleRaycast
   ```

2. Build the binary:
   ```bash
   ./build.sh
   ```
   This compiles `open-chrome-bookmarks.swift` and places the binary at `~/raycast-scripts/bin/open-chrome-bookmarks`.

3. Copy the Raycast wrapper:
   ```bash
   cp open-chrome-bookmarks.sh ~/raycast-scripts/
   ```

4. Add `~/raycast-scripts/` as a Script Command directory in Raycast if needed.

5. Grant Raycast Accessibility access in System Settings > Privacy & Security > Accessibility.

## Usage

Open Raycast and run `Toggle Chrome Bookmarks`, or assign it a hotkey in Raycast settings.

## How It Works

1. Finds Chrome via its bundle identifier, `com.google.Chrome`
2. Reads Chrome's Accessibility tree through `AXUIElement`
3. Locates the toolbar button whose accessibility label contains `Bookmarks`
4. Presses that button with `AXUIElementPerformAction`

## Files

| File | Description |
|------|-------------|
| `open-chrome-bookmarks.swift` | Swift source for the native CLI |
| `open-chrome-bookmarks.sh` | Bash wrapper with Raycast metadata |
| `build.sh` | Compiles the binary into `~/raycast-scripts/bin/` |

## Notes

- This command assumes an English Chrome UI because it matches the term `Bookmarks` in the accessibility tree.
- The Bookmarks button needs to be pinned and visible in Chrome's toolbar.
  Chrome > Settings > Appearance > Customize your toolbar > Bookmarks
- The current implementation favors reliability over aggressive micro-optimizations.

## Rebuilding

After editing `open-chrome-bookmarks.swift`:

```bash
./build.sh
```
