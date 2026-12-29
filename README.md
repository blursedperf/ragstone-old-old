# Ragstone (the older Swift app)

> **This app is no longer maintained.** Ragstone is now a different app, for Windows, macOS and Linux:
> [blursedperf/ragstone](https://github.com/blursedperf/ragstone). What follows describes the older app, as it was.

An offline Markdown editor for macOS 15 and later. Choose a folder, press ⌘J to
find a note, and Markdown is rendered as you type. Marks show only beside the caret.

[Download the old alpha](https://github.com/blursedperf/ragstone-old-old/releases)

## Trying it

Ragstone is an **alpha**: it works, but it is young, so keep a backup of your notes. It needs a Mac with Apple silicon and
macOS 15 or later.

1. Download the newest `Ragstone-…-Mac.dmg` from [Releases](https://github.com/blursedperf/ragstone-old-old/releases), open it, and
   drag Ragstone to Applications.
2. Open Ragstone. macOS says it could not check it, because this build has not been sent to Apple. Choose **Done**.
3. In System Settings › Privacy & Security, scroll down and choose **Open Anyway** beside Ragstone. This is needed once.

If you would rather not, [build it yourself](#building): it takes one command. To check a download, compare
`shasum -a 256 Ragstone-…-Mac.dmg` with the `.sha256` file beside it. There is no iPhone download yet.

Notes are ordinary Markdown files, and stay where they are. Ragstone has no network access, so it can't tell you when there is a
new version, and nobody is told that you use it.

## Using it

PDF, audio and video files in the folder open in the same way. To show one inside a note,
drag it in, choose Insert > Embed File…, or give it a line of its own:

    ![[Plan.pdf]]    ![[Plan.pdf#page=3]]    ![Label](files/clip.mp4)

Files from outside the folder are copied into `Attachments`. PDF markup (highlight, underline,
strike through, draw, notes) is saved into the PDF itself as standard annotations.

Each file opens in its own tab, and a file that is already open, in any pane, is brought forward. Drag tabs to
reorder them. ⌘T makes a tab, ⌘W closes one, ⇧⌘T opens it again, ⌃⇥ and ⌘1 to ⌘9 switch between them. Open tabs come back at the next launch.

↑ from the top of a page goes to its tab. There ← and → go along the tabs and the button that adds one, ↩ shows a tab, ↓
goes into it, ⌥← and ⌥→ move it, and ⎋ goes back to the page. ↑ again is the Drawbridge's button, which ↩ opens. Holding
↑ down stops at the top of the page.

### Coffers

A **Coffer** is an ordinary folder of notes. The open one's name is at the top left of the window: click it to switch to
another, make a new one, or open any folder as one. ⇧⌘O lists them in the Drawbridge, where ⇥ takes one off the list and
leaves its folder alone. Each Coffer keeps its own tabs, pins, recent notes and settings.

A new tab offers a new note or database, today's note, the planner, tasks and search. ↑ ↓ and ↩ choose.

### Panes

⌘\ splits the window to the right and ⇧⌘\ splits it down, showing the same file in both, with one text and one undo
history. Or drag a tab to the side of a pane to split it, into its middle or its tabs to move there, or to the edge of
the window. Closing a pane's last tab closes the pane.

⌥⌘ with an arrow goes to the pane that way, and with ⇧ as well it takes the tab along. ⌃⌘ with an arrow changes the
pane's size, as dragging the line does, ⇧⌘= makes them equal, and ⇧⌘↩ shows one alone. The **Panes** menu has the rest.
Panes come back at the next launch.

Looseleaf Tabs, in the Panes menu and a tab's own menu, lays a pane's tabs side by side like loose pages. They scroll
sideways, and fold at the edges into spines with their names. Click a spine to bring its page back, or drag it as you
would a tab. Settings can keep the tabs above the pages as well. Notes opened from the planner go in a pane like this
beside it.

### Links

`[[Note]]` links to a note by name, and `[label](Folder/Note.md)` by its place. Typing `[[` suggests names. Click a link to follow it, or
Command-click on the line you are editing. A link to a note that does not exist yet looks different,
and clicking it offers to make the note. Renaming or moving a file or folder updates the links
and embeds that lead to it, in every note.

    [[Note]]   [[Folder/Note]]   [[Note|other words]]   [[Note#Heading]]   [[#Heading]]   [[Plan.pdf]]

### The window

The button in the middle of the top bar opens the Drawbridge. The bottom bar has the settings cog (⌘,),
the length of the note and what is due.

### The Drawbridge

⌘J opens the Drawbridge, for getting anywhere from the keyboard. It is a tray that comes down from the top, or a sidebar on the left or right: use the window button beside its search
box, View > Drawbridge, or Settings. As a sidebar it stays open while you write. ⌘J goes to it, and ⌘J again folds it
to a strip. Drag its edge to change its width.

To rename, move, pin or remove a file or folder, choose it in the Coffer and press ⇥, or right-click it.

Type in it to search note names, headings and text, and commands.
Words match from their start, `"a phrase"` matches exactly, `-word` leaves notes out, and initials work for names.
Start with `>` for commands, `+` for a new note, `#` for tags and folders, `/` for headings in this note, or `?` for
every shortcut. ↩ opens, ⇧↩ inserts a link in your note, and ⎋ goes back.

With nothing typed it shows a **slab**: **Coffer** has your pinned notes, recent ones and every file, and **Outline** has
this note's headings and its links in both directions. ← and → change slabs, and ↓ goes into the list, where ← and →
close and open folders. On the Outline, ⌥↑ and ⌥↓ move a whole section, and ⌥← and ⌥→ change its level.
**File > Pin or Unpin in Coffer** pins the open file.

**Tasks** has every task in your notes: a line such as `- [ ] Read Mabo 📅 2026-12-28 ⏰ 14:30 ⏫`, or the same with
`[due:: 2026-12-28T14:30] [priority:: high]`. `[/]` is in progress, `[x]` done and `[-]` cancelled. Space checks a task
off and writes the day, ↩ goes to it, and → offers its dates and priorities. The first row chooses which tasks show and
how they are grouped. Type `!` and a task to add it to `Tasks.md`.

**Daily** is for planning a day. Each day has a note, `Daily/2026-12-28.md`, with headings for its schedule, tasks and
notes, and is only made when there is something to put in it. ↓ then ← and → choose a day, and ⌥← and ⌥→ change the
week. **Open in Planner**, under the week, shows the chosen day in the planner. `!9am-10:30am Torts` goes in the schedule and `!Read Mabo` in the tasks. Tasks due that day in other notes show
too, and today can carry over what an earlier day left unfinished.

**Properties** has every property your notes have, by kind, with how many notes have each. ← and → close and open a
property to show its values, and a value to show its notes. ⇥, or the other mouse button, makes a database of the notes
with a property, grouped by its values, beside the open note.

To put likely notes first, Ragstone remembers how often and when you opened each note in each Coffer. It keeps only
file names and counts, in its own sandbox folder.

### Writing

Marks such as ** and [[ ]] show while the caret is in or right beside what they mark, and hide once it moves away. The
rest of the line stays as it reads. The same goes for the # of a heading, the > of a quote, bullets, and the cells of a
table.

Type / at the start of a line or after a space for a menu of things to insert: headings, lists, a task, tables,
callouts, a quote, code, a divider, links, files, the date, and the headings of a case brief or an IRAC answer. A few
letters find one (/tab, /h2, /todo), and ↩ puts it in. /table 4x5 makes a table of that size. ⎋ leaves the / as text. It
stays closed in words such as and/or, and in code.

A callout is a quote whose first line starts with its kind, such as > [!tip] Water early. The kinds are note, tip,
question, warning, danger, example and quote. It is drawn as a coloured box, headed by its title, or by its kind if it
has none.

### Properties

The lines between --- at the top of a note are drawn as a box of names and values. ⌘; adds a property, as does
/property. Names and values that other notes use are suggested. The icon beside a name is its kind (text, list, number,
checkbox or date): click it to change that, or to remove the property. Dates can be typed as 28/12/2026, 28 Dec or
tomorrow.

From the first line of the text, ↑ goes into the box. The arrows move about, ↩ changes what they are on and then saves
it, ⌫ removes the property, and ⎋ goes back, first from the field and then to the text. In a list, ↩ or a comma adds an
item. ↩ on Properties folds the box.

Changes are written to the note at once, and leave comments and the order alone. The </> button shows the lines as they
are written until the caret leaves them. So does Find. Lines that are not understood always show, and a value with
others inside it can only be changed there.

### Templates

Notes in the folder Templates are templates. ⌘N asks for a name, a folder and a template to start from, which can also
be one of those built in. In a note, / lists templates with everything else, and Insert Template… in the Insert menu
lists only them. A template's properties join those the note has. Save as Template… makes one from the note, or from
what is selected in it.

{{title}}, {{date}}, {{time}}, {{day}}, {{yesterday}} and {{tomorrow}} are filled in, {{date:D MMMM YYYY}} is written
that way, and {{cursor}} is where the caret goes. Settings has the templates folder under Files. Under Daily Notes it
has the folder, names, template and headings of the notes for days. Both are kept for each notes folder.

### Tables

A table is drawn as one, and stays drawn while you type in it. Click a cell, or go in with the arrows. Every change is
written to the note at once, as a plain Markdown table with its columns lined up. **Table > Insert Table** starts a new
one, and a table typed by hand is drawn once the caret leaves it.

Tab and ⇧Tab go from cell to cell, and ↩ goes down a row, adding one at the end. ↩ on an empty last row, or ⎋, leaves
the table. ⇧↩ makes a line break in a cell. ⌥ with the arrows moves the row or column, ⌥↩ adds a row and ⇧⌥↩ a column.

Drag over cells, or hold ⇧ with the arrows, to choose a block. ⌫ empties it, and copying and pasting work with
spreadsheets. Point at a table for handles that move its rows and columns, and a + at each edge. The Table menu and a
right-click have the rest, such as sorting and alignment.

A table with more than 5,000 cells stays as text. So does one while Find is showing something in it.

### The planner

**Day > Planner** opens a tab with a day, a week or a month, drawn from the same notes. A day has its hours on the left,
and its tasks and notes on the right. Click an hour, or drag down the hours, then type a name to add a time block. Drag
a block to move it, or its top or bottom edge to change how long it is. Drag tasks onto the hours, off them, up and down
the list, or in the week to another day. Hold one over ‹ or › to turn the page. Everything is written to the notes at
once.

A month lists the first few things in each day. Drag one to another day, or click a day to open it. Beside a day is a
small calendar, with a dot on days that have a note and a ring on days with something still to do.

A click on a box goes from to do to done, in progress and cancelled. A click on a name opens it in its note, and a
right-click offers the rest. Open Beside puts the day's note in the next pane.

From the keyboard, ← and → change the day or week, T goes to today, and D, W and M choose the day, the week or the
month. In a month or the small calendar the arrows go from day to day, ↩ opens one, and ⇧↩ opens its note. Tab and the
arrows go from one thing to the next, ↩ opens or chooses, Space checks off, and ⎋ goes back. ⌥ with the arrows moves a
task or block: ⌥← and ⌥→ by a day, ⌥↑ and ⌥↓ along the list, by a quarter hour on the hours, or by a week in the week.
⇧⌥↑ and ⇧⌥↓ make a block shorter or longer.

**Settings > Planner** has the hours shown, how long new blocks are, the first day of the week, and whether today's note
or the planner opens at launch.

### Databases

**New Database…** in the Drawbridge asks for a name and makes a `.base` file beside the open note: a table of your notes, with a
row for each and a column for each property. It is the same YAML as Obsidian's Bases, so a file opens in either app, and
settings Ragstone does not know are kept. Every change is saved at once, and the table follows your notes.

- **Filter** has a row for each filter, which reads as a sentence: *Where* court *is* HCA. The table follows as you type,
  and the value box offers the values your notes already have.
  **and** can be switched to **or**, and **Expression…** takes a filter written by hand, such as `year >= 1990 && year < 2000`.
- **Sort** orders by one property, then by others. **Group** puts notes under a folder or a property's values, and a list puts
  its note under each of its items. **Columns** chooses what shows, and **Layout** how many lines a cell has and how many
  notes there are.
- A **heading** sorts by its column: again for the other way, and a third time to stop. ⇧-click sorts by it as well. Drag it to
  move the column, or its edge to change the width; double-click the edge to fit the values. Its menu has all this too.
- **Click** a value, or press ↩ or start typing, to change it. ↩ keeps it, ⇥ keeps it and goes on, ⎋ puts it back, ⌫ clears it
  and Space ticks a box. Only that property is rewritten in the note. A name opens its note in a new tab, or with ⌘ in this one.
- **Layout** also turns the table into a **Kanban** board: a column for each value of the Group property (*status*, if your notes
  have one), with the notes that have none last. Drag a card to another column to give its note that value, or use **Move to**
  in its menu, or ⌥← and ⌥→. In a list, only that item is swapped. **↑ ↓ ← →** move through the cards, and ↩ opens one.
- **New**, or ⌘N in the table, makes a note that the filters will show, and goes to its first empty value.
- **↑ ↓ ← →** move through the cells, up to the headings and on to the bar; ⌥← and ⌥→ on a heading change its width, and
  ⇧F10 opens a menu. ⌘Z undoes changes to the notes and to the database.

#### In a note

- **`![[Cases.base]]`** on a line of its own shows that database in the note, and **`![[Cases.base#To review]]`** shows its view
  of that name. A **```` ```base ````** block holds a database written in the note itself, in the same YAML.
- **/database** asks for a name, makes the file beside the note and embeds it, showing the notes in that folder. **/database
  written in this note** makes a block instead, and the `/` menu lists the databases you have, to embed one.
- Everything works as it does in a tab. A change to the view is saved where it is written: in the file, or in the block.
- **↓** from the line above goes to its buttons and **↑** from the line below to its last row; the same keys lead out again.
  **</>** shows how it is written, until the caret leaves it, and the arrow beside that opens a file's database in a tab.

A filter that can't be read is named above the table, and every note shows until it is put right. Filters and formulas
can only compare and work out values: they can't run anything, open files, or take more than a moment.

### Citations

Ragstone checks footnotes against the Australian Guide to Legal Citation, 4th edition, as Reedlight does. **Insert > Check
This Note Against AGLC4** ticks a note's `aglc` property, and from then on:

- What is wrong or missing in `[^1]` and `^[…]` footnotes is underlined: red for errors, orange for warnings, and dotted for
  lesser points. Rest the pointer on an underline for the rule, and a button that puts it right.
- “Ibid”, “(n 3)” and sources cited in full twice are checked across the whole note. Rest the pointer on a footnote's number to
  read the footnote.
- The foot of the window counts the problems. Click it to list them, go to one, or fix all that can be fixed.

**Settings > Citations** can check every note, and has the rules you have told it to ignore.

### Footnotes

**Insert > Add Footnote** (⌥⌘F, or “footnote” in the / menu) puts a number after the punctuation at the caret, and opens a
strip below the note to write the footnote in. The strip shows the same note, so your sentence stays in sight. Return after the
footnote's last full stop closes it and goes back to the sentence. **Go Between Footnote and Text** goes either way.

In a note that is checked against AGLC4, footnotes look after themselves: when a number is moved, added or taken out, the rest
are numbered again and each “(n 3)” stays on the footnote it was written about. When you go to another note, any footnotes
written elsewhere in the text are moved to the bottom. Other notes are only changed by **Tidy Footnotes**. Every change can be
undone, and none is made unless all that is written is sure to be kept.

**Settings > Citations** can turn any of this off, and leave footnotes out of the word count.

### Shortcuts

**Ragstone > Keyboard Shortcuts…** lists every command. Click a shortcut, then type a new one, or press ⌫ for none.
Shortcuts that are the same in every Mac app, such as ⌘C, stay as they are.

### Themes

Choose one for light mode and one for dark in Settings or View > Theme. To begin with, both are Ragstone. Reedlight's 23 palettes are built in, with its
tabs that join the page. The Drawbridge can follow the theme or be set apart, in Settings. To make your own, choose Save
a Copy to Edit…, change the file, and import it. A theme is a JSON file:

    {
      "name": "Mine",
      "font": { "body": "serif", "mono": "mono", "size": 16, "lineSpacing": 4, "columnWidth": 700 },
      "light": { "background": "#FFFFFF", "text": "#222222", "link": "#2F6655" },
      "dark": { "background": "#1E1E1E", "text": "#DDDDDD", "link": "#8CC5B0" },
      "drawbridge": { "dark": { "background": "#2C1F15", "text": "#F7EFE4", "accent": "#E2B659" } },
      "tabs": { "style": "joined", "corner": 6, "width": 200, "height": 34 }
    }

A font is `system`, `serif`, `rounded`, `mono`, or a font family on your Mac. Tabs are `joined` or `pills`. A theme can have
only light or only dark colours. Of the colours, only `background` and `text` are needed. The others are:

- in the page: `secondary`, `faint`, `heading`, `heading2` to `heading6`, `strong`, `emphasis`, `link`, `missingLink`,
  `accent`, `marks`, `codeText`, `codeBackground`, `highlight`, `selection`
- around it: `chrome` (tabs and the bottom bar), `topBar`, `sidebar` (the Drawbridge), `line`, `hairline`, and `fill`
  with `onFill` for something chosen
- the Drawbridge's button: `button`, `buttonText`, `buttonLine`, `buttonKey`

### On an iPhone

The iPhone app needs iOS 18. It keeps its Coffers in a folder of its own, iCloud Drive › Ragstone, where your Mac can
open them too. It can also keep them on the phone, or open any other folder. Tap the Coffer’s name at the top to switch. Markdown is rendered as you type, as on the Mac. Tap a box to check off a task, and a link to
follow it. A row of tools sits above the keyboard, and suggests notes while you type a `[[` link.

The **Drawbridge** rises from the bottom, with the same slabs and search as the Mac's. The ⋯ beside a file or task
has what else can be done with it. If a note was also changed on another device, the phone shows that version and
keeps yours beside it as “Name (conflict 2026-12-29)”. If iCloud itself chose between two versions, both apps
bring the hidden one out beside the note in the same way. Notes that are only in iCloud are fetched so that they can be searched.

A note's **properties** are a box at its top, folded until you tap it. Tap a value to change it, or a check box to check it off. The symbol beside a
name changes its kind, renames or removes it, and `</>` shows them as text. ⋯ › Add Property starts a note's first.

Not on the phone yet: citation checks, adding and numbering footnotes, tables as boxes (they show as they are written), databases, the planner's page,
marking up PDFs, and showing files inside notes (tap one to open it).

`./phone.sh run` opens it in the Simulator, and `./phone.sh touch` tries scrolling and tapping there with real touches. To put it on a phone, put `DEVELOPMENT_TEAM = ` and your Apple team's ID in
`Phone/Local.xcconfig`, open `Phone/Ragstone.xcodeproj` and choose the phone.

### Building


    ./build.sh    # makes build/Ragstone.app
    ./test.sh     # runs every check (or: ./test.sh core, ui or app)
    ./release.sh  # packs a version for GitHub

It needs Xcode's Swift compiler and nothing else: no packages, no downloads, no web view.

Source files stay under 300 lines, which `test.sh` checks. `Sources/Core` has the parsing and file
code, with no interface. `Sources/Shared` has what looks the same on both, such as themes and the Drawbridge's lists.
`Sources/App` has one file for each part of the Mac's window, and `Sources/Phone` one for each part of the phone's screen.

## What protects your notes

| Protection | How |
|---|---|
| No network | App Sandbox with no network entitlement, so macOS itself refuses connections in and out |
| Only your folders | The sandbox allows the folders you open as Coffers, one at a time, and nothing else of yours; symbolic links are not listed or opened |
| No debuggers or injected code | Hardened runtime with no exceptions, plus Apple's hardened-process options |
| No key logging | Secure Keyboard Entry is on while Ragstone is in front (switch it off in the Ragstone menu if it blocks a text expander) |
| No side doors | No Services, Look Up, Translate, Share, Writing Tools, dictation menu or AppleScript dictionary |
| Copies stay on this Mac | Copy and Cut are marked as not for Universal Clipboard |
| Hostile files | Notes: 5 MB limit, UTF-8 only, bounded parsing work, no HTML. Web links are never opened, in notes or PDFs |
| Embedded files | Only from inside your folder, whatever the note says. Media cannot pull in other files or web streams, and AirPlay, sharing and Now Playing are off |
| Themes | Only data: colours, fonts and numbers, checked on import. No code, file paths or web addresses |
| PDF markup | Written without your name |
| Few leftovers | No logs or core files, and the window is left out of saved application state. The app remembers where your Coffers are, the names of open files and your settings, in its own container |

`test.sh` checks the network, folder and signing protections by giving a small program the app's own entitlements and
having it try to connect, listen and read elsewhere, and by inspecting the finished app.

- What Ragstone knows about your notes, for finding text, tags, links and tasks, is worked out afresh at each launch
  and is only in memory. Notes that iCloud has moved off this Mac are left alone, so nothing is downloaded.

On an iPhone, the same holds: no network code, and links in PDFs do nothing. Keyboards from other apps are refused,
because they can send what is typed to their makers. Look Up, Translate, Search Web and Share are left out of the
menu for selected text, and what you copy stays on the phone. iOS has no permission that keeps an app offline, as the
Mac's sandbox does, so there it rests on the app having no code for it, which the tests check.

## What it cannot protect against

- A flaw in Apple's own PDF, audio or video code. The sandbox limits what one could reach to
  your chosen folder, with no network.
- An administrator, or malware running as one.
- Apps you have allowed to record the screen or control the Mac through Accessibility.
- Other apps reading the notes on disk. They are ordinary, unencrypted files; use FileVault.
- Syncing. If the folder is in iCloud Drive or Dropbox, that service still uploads it.

## Not rendered yet

Images show their description. Emphasis has
to open and close on the same line.

## Limits of PDFs and media

- Password-protected PDFs, and form fields, can be read but not changed.
- Saving markup rewrites the PDF, which invalidates a digital signature.
- Links are not updated when a file is renamed outside Ragstone, such as in Finder. Moving it within the folder is fine
  while its name is unique.
