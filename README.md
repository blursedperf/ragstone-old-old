# Ragstone

An offline Markdown editor for macOS 15 and later. Choose a folder, pick a note in the
sidebar, and Markdown is rendered as you type. The line the caret is on shows its raw marks.

PDF, audio and video files in the folder open from the sidebar. To show one inside a note,
drag it in, choose Insert > Embed File…, or give it a line of its own:

    ![[Plan.pdf]]    ![[Plan.pdf#page=3]]    ![Label](files/clip.mp4)

Files from outside the folder are copied into `Attachments`. PDF markup (highlight, underline,
strike through, draw, notes) is saved into the PDF itself as standard annotations.

Files open in tabs. Click a file to open it in this tab, or Command-click for a new one. Drag tabs
to reorder them. ⌘T makes a tab, ⌘W closes one, ⌃⇥ and ⌘1 to ⌘9 switch between them.

To build:

    ./build.sh    # makes build/Ragstone.app
    ./test.sh     # runs every check (or: ./test.sh core, ui or app)

It needs Xcode's Swift compiler and nothing else: no packages, no downloads, no web view.

Source files stay under 300 lines, which `test.sh` checks. `Sources/Core` has the parsing and file
code, with no interface. `Sources/App` has one file for each part of the window.

## What protects your notes

| Protection | How |
|---|---|
| No network | App Sandbox with no network entitlement, so macOS itself refuses connections in and out |
| Only your folder | The sandbox allows the folder you choose and nothing else of yours; symbolic links are not listed or opened |
| No debuggers or injected code | Hardened runtime with no exceptions, plus Apple's hardened-process options |
| No key logging | Secure Keyboard Entry is on while Ragstone is in front (switch it off in the Ragstone menu if it blocks a text expander) |
| No side doors | No Services, Look Up, Translate, Share, Writing Tools, dictation menu or AppleScript dictionary |
| Copies stay on this Mac | Copy and Cut are marked as not for Universal Clipboard |
| Hostile files | Notes: 5 MB limit, UTF-8 only, bounded parsing work, no HTML. Web links are never opened, in notes or PDFs |
| Embedded files | Only from inside your folder, whatever the note says. Media cannot pull in other files or web streams, and AirPlay, sharing and Now Playing are off |
| PDF markup | Written without your name |
| No leftovers | No logs or core files, and the window is left out of saved application state |

`test.sh` checks the network, folder and signing protections by giving a small program the app's own entitlements and
having it try to connect, listen and read elsewhere, and by inspecting the finished app.

## What it cannot protect against

- A flaw in Apple's own PDF, audio or video code. The sandbox limits what one could reach to
  your chosen folder, with no network.
- An administrator, or malware running as one.
- Apps you have allowed to record the screen or control the Mac through Accessibility.
- Other apps reading the notes on disk. They are ordinary, unencrypted files; use FileVault.
- Syncing. If the folder is in iCloud Drive or Dropbox, that service still uploads it.

## Not rendered yet

Tables keep their pipes, in a fixed-width font. Images show their description. Emphasis has
to open and close on the same line.

## Limits of PDFs and media

- Password-protected PDFs, and form fields, can be read but not changed.
- Saving markup rewrites the PDF, which invalidates a digital signature.
- Renaming a file does not update the notes that embed it. Moving it within the folder is fine
  while its name is unique.
