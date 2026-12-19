# CopyShelf

CopyShelf is a native Mac menu bar app. Click a saved link, email address, or reply to copy it, then paste with **Command + V**.

**[Download CopyShelf.dmg](https://github.com/natewhitehill/CopyShelf/releases/latest/download/CopyShelf.dmg)** · [Release notes and checksum](https://github.com/natewhitehill/CopyShelf/releases/latest)

## Install

Requires **macOS 26 or later** on Apple silicon or Intel.

1. Open **CopyShelf.dmg** and drag **CopyShelf** to **Applications**.
2. Eject the disk image, then open **CopyShelf** from Applications.
3. On first launch, click **New Snippet** in the empty library. After you close the window, look for **two overlapping squares** near the clock. CopyShelf has no Dock icon.

This build uses an ad hoc signature and has not been notarized by Apple. If macOS blocks the first launch, check the download against the release checksum. If you trust the app, follow [Apple’s instructions](https://support.apple.com/en-us/102445) for **System Settings → Privacy & Security → Open Anyway**.

New libraries contain two empty folders, **Work** and **Personal**. Snippets stay on your Mac unless you choose a sync folder. Updating the app preserves your existing library.

## Screenshots

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/library-dark.png">
  <img src="docs/screenshots/library-light.png" width="856" alt="CopyShelf library with six sample snippets, three favorites, and a Links folder nested inside Studio.">
</picture>

The screenshots show fictional examples. In this demo, clicking **Design review** in the picker or pressing **Control + Option + R** copies the full reply shown in the editor, including line breaks.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/picker-dark.png">
    <img src="docs/screenshots/picker-light.png" width="312" alt="Menu bar picker with search, favorite snippets, folders, and keyboard shortcuts.">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/editor-dark.png">
    <img src="docs/screenshots/editor-light.png" width="449" alt="Snippet editor with the multiline Design review reply, its Replies folder, and its copy shortcut.">
  </picture>
</p>

## Copy your first snippet

1. Choose **New Snippet**, give it a name, and enter the text you want to reuse.
2. Click the star to pin it to Favorites, then click **Save Snippet**.
3. In another app, press **Control + Option + Space** and click your snippet. A checkmark briefly replaces the menu bar icon.
4. Press **Command + V** to paste.

The title is a label. CopyShelf copies only the saved text, including line breaks and spaces.

## Save and organize text

- Choose **New Snippet**. Give it a name, enter the text to copy, and choose a folder. Click the colored tile to choose a symbol, an emoji or an initial. Select the star to pin it to Favorites. Save with **Command + Return**.
- Right-click the menu bar icon or choose **Manage** to open the library. Click the body of a row to edit it. Use the copy button to copy directly, or open the row’s **…** menu to move or remove it.
- Reorder snippets by dragging a row above or below another. Drag to a folder, Unfiled or Favorites in the sidebar. The row menu also offers **Move Up**, **Move Down** and **Move to Folder**.
- Use the folder-plus button to create a folder. Right-click a folder to create a subfolder, rename it, change its parent or remove it. Removing a folder moves its contents up one level.
- Use the gear in the picker to change settings. The **…** menu includes Quit. Closing the library window leaves the menu bar app running.

## Keyboard controls

| Action | Keys |
| --- | --- |
| Open or close the picker | Control + Option + Space |
| Search across all snippets | Start typing a name, part of the text or a folder name |
| Move the selection, then copy or open | Up or Down, then Return |
| Enter a folder or go up a level with an empty search | Right or Left |
| Copy one of the first nine visible snippets | Command + 1 through 9 |
| Clear search, go back or close the picker | Escape |
| Create a snippet or folder | Command + N or Command + Shift + N |
| Save an edit | Command + Return |
| Open Settings | Command + comma |

To copy from any app without opening the picker, edit a snippet and choose **Record shortcut**. Hold two modifiers such as Control and Option, then press a letter or number. Shortcuts belong to this Mac. If a combination is already in use, choose another.

## Login and iCloud Drive

**Launch at login** is optional in Settings. If macOS requests approval, use the Login Items link. Keep the app in its installed location.

The library starts on this Mac. To sync between Macs, use **Settings → Choose Sync Folder** and choose a private folder in iCloud Drive. Select the same folder on each Mac. CopyShelf creates a **CopyShelf Sync** subfolder and merges the libraries. It checks for changes when you open the picker, after edits and about every 45 seconds. **Sync Now** requests an immediate check. iCloud Drive controls the transfer time.

Each Mac writes a separate JSON file. When the same item changes on two Macs, the latest saved version wins. Deletions sync too. **Disconnect** keeps both the local and shared files in place. Anyone with access to the folder can read its contents. Use a password manager for secrets.

CopyShelf writes your selection to the clipboard. It never keeps clipboard history. **Show Local Library in Finder** opens the folder containing Library.json. Quit the app before restoring a backup.

## Project and checks

The project uses SwiftUI, AppKit and Apple system frameworks. It has no third-party package dependencies.

Open **CopyShelf.xcodeproj** in Xcode. The scripts use the full Xcode installation and put their products under the temporary directory by default.

| Command from the project directory | Purpose |
| --- | --- |
| `Tools/build.sh` | Build and verify the universal app |
| `Tools/dmg.sh` | Package a fresh build and an Applications shortcut as CopyShelf.dmg, verify the image, and print its SHA-256 checksum |
| `Tools/installer.sh` | Build and test a separate installer for setting up a second Mac with an existing iCloud library |
| `Tools/check.sh` | Test the data model and sync with two simulated Macs |
| `Tools/app-check.sh` | Run an isolated test build with a private pasteboard and temporary sample data |

The QA target uses a separate bundle identifier and picker shortcut. Its sample data resets on each test run.
