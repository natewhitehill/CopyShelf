# CopyShelf

CopyShelf is a native menu bar app for macOS 26 or later. Click a saved link, email address, or reply to copy it, then paste with **Command + V**.

Look for **two overlapping squares** near the clock. CopyShelf has no Dock icon.

## Screenshots

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/library-dark.png">
  <img src="docs/screenshots/library-light.png" width="856" alt="CopyShelf library with six sample snippets, three favorites, and a Links folder nested inside Studio.">
</picture>

In this fictional studio’s library, clicking **Design review** in the picker or pressing **Control + Option + R** copies the full reply shown in the editor, including line breaks.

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

## Install on a second Mac

The universal disk image supports Apple silicon and Intel Macs. The installer copies CopyShelf to the current user’s Applications folder. It leaves existing installations alone.

1. In Finder, open **iCloud Drive → Documents → CopyShelf → Install CopyShelf.dmg**.
2. Open **Install CopyShelf**, then click **Install & Open**.
3. Check that the selected folder is **iCloud Drive → Documents → CopyShelf → CopyShelf Sync**. Click **Enable Sync**. Cancel to continue with a local library.
4. Open **Manage** and check the number of snippets. After setup, eject the disk image. You can turn on **Launch at login** separately in Settings.

If you already have the app or the folder is still downloading, use **Settings → Choose Sync Folder** when the files appear. Both Macs need access to the same private iCloud Drive folder. Each Mac grants folder access separately.

## Copy your first snippet

1. Click the menu bar icon, or press **Control + Option + Space**.
2. Choose **CryptoSlate website**. A checkmark briefly replaces the menu bar icon.
3. Press **Command + V** to paste the URL in the app you were using.

The title is a label. CopyShelf copies only the saved text, including line breaks and spaces. The website example and the Work and Personal folders are editable and removable.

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

The project uses SwiftUI, AppKit and Apple system frameworks. It has no third-party package dependencies. The supplied build is locally signed for personal use. It has no Developer ID notarization.

Open **CopyShelf.xcodeproj** in Xcode. The scripts use the full Xcode installation and put their products under the temporary directory by default.

| Command from the project directory | Purpose |
| --- | --- |
| `Tools/build.sh` | Build and verify the release app |
| `Tools/installer.sh` | Build a universal disk image and test the installer in a temporary directory |
| `Tools/check.sh` | Test the data model and sync with two simulated Macs |
| `Tools/app-check.sh` | Run an isolated test build with a private pasteboard and temporary sample data |

Quit the release app before running the app checks so the global shortcut is available. The QA target uses a separate bundle identifier. Its sample data resets on each test run.
