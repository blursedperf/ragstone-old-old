# Cloister

An offline Markdown editor for macOS 15 and later. Choose a folder, pick a note in the
sidebar, and Markdown is rendered as you type. The line the caret is on shows its raw marks.

    ./build.sh    # makes build/Cloister.app
    ./test.sh     # runs every check (or: ./test.sh core, ui or app)

It needs Xcode's Swift compiler and nothing else: no packages, no downloads, no web view.

## What protects your notes

| Protection | How |
|---|---|
| No network | App Sandbox with no network entitlement, so macOS itself refuses connections in and out |
| Only your folder | The sandbox allows the folder you choose and nothing else of yours; symbolic links are not listed or opened |
| No debuggers or injected code | Hardened runtime with no exceptions, plus Apple's hardened-process options |
| No key logging | Secure Keyboard Entry is on while Cloister is in front (switch it off in the Cloister menu if it blocks a text expander) |
| No side doors | No Services, Look Up, Translate, Share, Writing Tools, dictation menu or AppleScript dictionary |
| Copies stay on this Mac | Copy and Cut are marked as not for Universal Clipboard |
| Hostile files | 5 MB limit, UTF-8 only, bounded parsing work, no HTML, and images and links are never loaded or opened |
| No leftovers | No logs or core files, and the window is left out of saved application state |

`test.sh` checks the network, folder and signing protections by giving a small program the app's own entitlements and
having it try to connect, listen and read elsewhere, and by inspecting the finished app.

## What it cannot protect against

- An administrator, or malware running as one.
- Apps you have allowed to record the screen or control the Mac through Accessibility.
- Other apps reading the notes on disk. They are ordinary, unencrypted files; use FileVault.
- Syncing. If the folder is in iCloud Drive or Dropbox, that service still uploads it.

## Not rendered yet

Tables keep their pipes, in a fixed-width font. Images show their description. Emphasis has
to open and close on the same line.
