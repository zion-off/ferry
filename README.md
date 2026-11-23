# ferry

Drop a file on ferry's Dock icon and it's copied to your VM with `scp`. The remote path goes on your
clipboard when the copy finishes, ready to paste.

## Use it

- **Drop files or folders on the Dock icon.** Right-click the icon → *Options → Keep in Dock* so it's
  always there. Move `ferry.app` to `/Applications` first if you want the Dock to keep pointing at it.
- **Right-click the Dock icon → upload from clipboard** to upload copied files (⌘C in Finder) or a copied
  image, such as a screenshot. Images are saved as a PNG first. The item is grayed out when the clipboard
  has nothing to upload.
- **While it uploads,** a spinner appears in the menu bar next to Wi-Fi and Bluetooth. It turns into a ✓
  for a moment when the upload is done, and into a ⚠ after a failure. The ⚠ stays until you click it,
  which opens the uploads list. Otherwise there's no menu bar icon.

Click the Dock icon, or press ⌘, to open Settings.

## Settings

- **uploads** lists what you've uploaded, newest first, and survives a restart. Copy a path again, or
  delete the files from the VM (trash, then confirm). *clear list* only empties the list.
- **remote server** has the address (`user@host` or a `~/.ssh/config` alias), port, upload folder
  (created if missing, `~` allowed), an optional SSH key, and a connection test. You need key-based SSH
  login; password prompts aren't supported. New host keys are accepted on first connect, and a file with
  the same name as one already in the upload folder is overwritten.

To add a section, add a case to `SettingsSection` and return its view from `SettingsDetail`.

## Build

    scripts/build-app.sh --open     # builds build/ferry.app and launches it
    swift test

The Dock only accepts a drop when the app declares the file types it can open. `Resources/Info.plist`
declares every file and folder, with the lowest handler rank so ferry doesn't show up in Finder's
*Open With* menus. To redraw the icon: `swift scripts/make-icon.swift`.

## Layout

    Sources/Ferry/
      App/        app delegate: Dock drops, Dock menu, main menu
      Upload/     config, scp/ssh transfer, clipboard reading, upload queue and history
      MenuBar/    the temporary menu bar spinner
      Settings/   sidebar window, uploads list, remote server form
