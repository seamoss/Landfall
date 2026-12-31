# Changelog

All notable changes to Landfall. Versions follow [Semantic Versioning](https://semver.org); the format follows [Keep a Changelog](https://keepachangelog.com).
`scripts/release.sh` turns the **Unreleased** section into the next version's release notes.

## [Unreleased]

## [0.10.0] - 2026-12-31

### Added
- **File with Landfall in Finder.** Right-click any files or folders, wherever they are in your home folder, and choose File with Landfall (it may be under Services). They go to their place in Documents, with Undo. If Landfall isn't sure, it asks you for a folder, and it never moves anything to the Trash without asking. Project files, app data and Never Touch folders are left alone. `landfall file <path…>` does the same from the command line.

## [0.9.1] - 2026-12-31

### Fixed
- Previewing the menu with `landfall menu` no longer hides the app's menu bar icon.

## [0.9.0] - 2026-12-31

### Added
- **Private screenshots are caught.** A screenshot or photo showing a payment card, an ID, a Social Security number, a recovery key, backup codes or an access token goes to `_Sensitive` with an alert, instead of in with your other screenshots. It's recognized on your Mac, kept out of search and never sent to Smart Filing. The alert says what kind of thing it is, never the number. Images filed before this version aren't rechecked.
- **Throwaway screenshots are suggested for the Trash.** One-time code and sign-in prompts, "check your email" pages, pages that didn't load, and blank screenshots, going by the text Landfall already reads on your Mac. It always asks, even in Auto mode, and only once the screenshot is more than an hour old. Everything else is filed as before.
- **Organize Desktop points out copies.** A file or folder that's also in one of your projects in `Dev`, byte for byte, says where the copy is. Landfall only reads `Dev`, skips Never Touch folders and build output, and doesn't change what's chosen.

### Fixed
- Images with names like `benchmark.png` are no longer filed as logos. The words have to stand on their own.

## [0.8.0] - 2026-12-31

### Added
- **Organize Desktop covers the whole Desktop.** It used to list only the dated folders. Files and folders loose on the Desktop are now listed too, including ones you chose to keep, with a suggested home but set to Leave until you pick. On the command line, `landfall organize --loose` includes them.
- **Invoices and receipts** go to `Personal/Receipts`; one that names a client in its title stays with the client.
- **Tax and state letters.** IRS notices and company filings go to the client or project they name, or are suggested for `Personal/Filings`. W-2s and 1099s always go to `Personal/Filings`, never to a client's folder. Landfall doesn't send them to Claude on its own.
- **Landfall learns from files you put away yourself**, not only from filings you corrected. It waits until you've finished moving things, asks about a pattern once, and ignores `Dev` and `_Sensitive`.
- **Keys inside zips** are caught by name, the same way as in folders. Nothing is unpacked to check.

### Changed
- **A shorter menu.** It shows the five latest files, with the rest under Show More; occasional tools (Scan Now, Smart File, Review Kept Items, Space Report, 1Password import, Open Log) are under More; and one line both says the mode and changes it. Undo names the file. About and Check for Updates are in Settings, and an available update still shows in the menu.

### Fixed
- Organize Desktop no longer cuts off the reason under a file's name, such as what to do with a folder of keys.

## [0.7.9] - 2026-12-31

### Added
- **Keys inside folders are caught.** Landfall used to check loose files only, so a folder of SSH keys looked like any other folder. A folder that's only keys now goes to `_Sensitive` with an alert, like a loose key does; one with keys among other things stays where it is, and Landfall names the files to move out. Code projects are skipped, since `.env` files and test keys belong there. Folders you already kept get another look with `landfall rescan --kept`.

### Fixed
- **A download's contents could be saved as its address.** Some sites hand over a file as a `data:` link, which holds the whole document, and Landfall recorded it as where the file came from. It no longer does, and any already saved are erased from its history the first time this version runs.

### Changed
- The Downloads, Desktop and Documents permission prompts explain what Landfall does with each folder, with an example.

## [0.7.8] - 2026-12-03

### Changed
- **New app icon**, matching the family style: an orange block coming in to land in the one empty slot of an isometric grid.

## [0.7.7] - 2026-12-03

### Fixed
- **Smart File no longer crashes Landfall.** Smart Filing finished its work off the main thread and could read the history database while the menu was using it; it now stays on the main thread except for the wait for Claude, and the database connection is serialized as a safeguard.

## [0.7.6] - 2026-12-01

### Added
- **The menu bar shows when Landfall is working.** While something long runs (a Space Report, Organize Desktop or Ask Landfall applying a batch, Ask Landfall planning, Smart Filing, search indexing), the arrow bobs above the shoreline, and the menu's first line says what it's doing. When a file is filed, the arrow drops onto the shoreline once; a batch plays it once. Quick work never flickers (it starts after a second), and with Reduce Motion on, nothing moves: the arrow just fades while working.

## [0.7.5] - 2026-12-01

### Changed
- Stacked toasts have twice the space between them (20pt instead of 10).
- Ask Landfall's request field is locked while a plan is showing (New Request unlocks it), so the plan always matches the request, and it no longer offers autocorrect or Writing Tools.
- Destinations on toasts read from your library or watched folder ("Documents › Clients › Acme") wherever the library lives.

### Fixed
- Ask Landfall accepted a plan's destination only in the "Documents/…" form; a full or `~` path inside the same place was dropped.

## [0.7.4] - 2026-12-01

### Added
- A [privacy policy](PRIVACY.md).

### Fixed
- Smart Filing's consent and the Calendar permission text now say that a meeting's title is sent with Smart Filing, when it's on. They said nothing left your Mac.

## [0.7.3] - 2026-12-01

### Added
- **Ask Landfall** (menu, ⌘K while the menu is open; or `landfall ask "…"`): say what to do in plain words, such as "put all the PDFs on the Desktop in a folder called Papers in Documents". Claude plans it from file names (never contents) with your own Anthropic key; you review every step before anything moves, Trash steps start unticked, and Undo All reverses the lot.

## [0.7.2] - 2026-12-01

### Added
- **File To** in the menu, for anything Landfall left in place ("Staying put", kept, waiting for you) or already filed: your most-used folders lately, or **Choose Folder…**. It's a normal recorded, undoable move, and filing similar things into the same folder twice makes Landfall offer a rule.
- **Never Touch**: a hard list of folders Landfall stays out of (Settings › Folders, `landfall never-touch add <folder>`, or `"neverTouch"` in the config). Nothing inside them is watched, filed, organized, measured by the Space Report or cleaned, and nothing is moved into them; every move is checked against the list.
- **Organize Desktop…** in the menu, and `landfall organize`: everything in the Desktop's dated folders, each with a suggestion to file it into Documents for good, send it to the Trash, or leave it. Choose per item or per day, Apply, and Undo All if you change your mind. The last week's folders start as Leave.

- **Space Report window**: opens at once and fills in as each folder is measured, then lists everything with idle projects ticked: Move to Trash…, Show in Finder, Measure Again, and how idle counts as idle. The weekly toast's Show report opens it too.

### Fixed
- Toasts with long button labels (e.g. "Import to 1Password…" with "Move to _Sensitive") ran past the card's edge. A toast now widens to fit its buttons (up to 480pt), and error messages get up to four lines instead of being cut off.
- **Space Report** from the menu seemed to do nothing: measuring takes minutes and nothing showed it had started. It now opens its window straight away, the menu item says it's measuring, and a second click doesn't start a second scan.
- **Organize Desktop** opens straight away and shows its progress while it reads, applies and undoes, instead of pausing first.

### Changed
- **New toast design**, matching Kronist: a colored bar down the left edge, ✕ on the title line, details with aligned icons, Keep on the right, and the countdown as a bar along the bottom edge in the card's color.

## [0.7.1] - 2026-11-05

### Added
- **`landfall rescan`** re-judges everything waiting with today's rules and clears out entries for files that have gone or been trashed. **`--kept`**, or **Review Kept Items** in the menu, suggests homes for things you kept. Those suggestions always wait for your click, even in Auto mode, and Keep puts them back.

### Fixed
- Items that were never filed (waiting, held, proposed, kept) no longer linger in the ledger after their file is deleted or trashed.
- A toast's warning line (e.g. "image isn't signed — the app inside is checked when opened") was cut off mid-sentence and overlapped the line below; it now wraps to two lines.

## [0.7.0] - 2026-11-05

### Added
- Groundwork for a **Mac App Store edition** (`com.heavystack.Landfall`): sandboxed build from `project.yml` via `scripts/mas.sh`, folder grants for Desktop and Documents, and Gatekeeper and git checks that work inside the sandbox.

### Changed
- Landfall asks before adding itself to login items, instead of doing it on first launch.
- Turning on Smart Filing asks for consent first, naming Anthropic and exactly what is sent.
- Copyright is now © Heavystack.

### Fixed
- Your own résumé was filed under Personal/Hiring as someone else's. Landfall now knows your name from your Mac account and matches it regardless of accents, case or underscores (`Seanan_Example_Resume.pdf`).
- Undo Last Action and Apply All no longer fail silently: a failure is logged and shown as a notification.
- In the App Store edition, the "can't read" warning points to Landfall's own Settings › General › Permissions.

## [0.6.4] - 2026-10-13

### Added
- **Clear Filed** in the menu's Recently Landed section hides everything that's been dealt with (filed, trashed, kept, moved). Items waiting for a decision stay; history, search and Undo keep working. Also `landfall recent --clear` (and `--all` to show cleared items).

## [0.6.3] - 2026-10-13

### Fixed
- The Settings window title now follows the selected tab.

### Changed
- The About window shows just the version, copyright and project link.

## [0.6.2] - 2026-10-13

### Added
- **About Landfall** in the menu: version, build, copyright and a link to the project. Also `landfall://about`.

### Fixed
- The Settings window was titled "Untitled"; it now shows the selected pane's name.

## [0.6.1] - 2026-10-13

### Added
- The menu shows which version of Landfall is running.
- `landfall://updates` checks for updates (for Raycast, Shortcuts and scripts).

## [0.6.0] - 2026-10-13

### Added
- **Automatic updates** with Sparkle: Landfall checks once a day for signed, notarized updates from GitHub, notifies you without interrupting, and offers "Update to …" in the menu. Settings › General › Updates has the switches and a Check Now button. Install this version manually once; later versions arrive by themselves.

## [0.5.1] - 2026-10-13

### Security
- The app no longer ships a starter configuration containing real client and people names; new installs start with no clients, and personal details live only in your own config file. Upgrade from 0.5.0.

### Added
- `scripts/release.sh`: one command from version bump to notarized GitHub release.
- Architecture decision records in `docs/adr/`.

### Changed
- README rewritten for the current app.

## [0.5.0] - 2026-10-13

### Added
- **Smart Filing** — an opt-in, bring-your-own-key add-on: Claude reads what's inside a file and picks its folder or client. Model choice (Haiku 5.5, Sonnet 5.5, Opus 5.5), scope (only unsure files, or every document with text), excerpt size (1,500 / 4,000 / 8,000 characters), "may file on its own", a payload preview ("Try on a File…") and a monthly usage count. Toasts wait for and show its pick.

### Changed
- Settings › Clients became Settings › Smart Filing (clients and projects are a section within it).
- The toast's "Ask Claude" action is now "Smart File" and only appears when an API key is set.

## [0.4.3] - 2026-10-13

### Added
- Settings › General › **File after**: an adjustable auto-file countdown (5 seconds to 5 minutes), separate from how long other toasts stay.

## [0.4.2] - 2026-10-13

### Changed
- Toasts appear top-center under the menu bar and drop down into place.

## [0.4.1] - 2026-10-13

### Fixed
- Toasts could hang off the right edge of the screen; they now appear on the display the pointer is on.

## [0.4.0] - 2026-10-13

### Changed
- Design pass for macOS 26: Icon Composer app icon with a Liquid Glass arrow; Liquid Glass toasts with capsule buttons, a round close button and an inset countdown; custom menu bar glyph; menu with section headers, file icons, subtitles and badges; Settings with toolbar tabs, instant apply, a permissions overview, and System Settings-style lists with editing sheets.
- Toasts respect Reduce Motion, Reduce Transparency and Increase Contrast, and are announced to VoiceOver.

## [0.3.4] - 2026-10-13

### Changed
- The toast's primary action is always drawn in the accent color.

## [0.3.3] - 2026-10-13

### Changed
- The toast's close button sits in the top-right corner.

## [0.3.2] - 2026-10-12

First version in the repository.

### Added
- Watches Downloads, Desktop and Documents; classifies arrivals (credentials, duplicates, archive twins, installers, code, meeting transcripts, screenshots, fonts, résumés, contacts, contracts, media, clients) and files them, with an undoable SQLite ledger.
- Modes: shadow, review, auto. Trash instead of delete; everything undoable.
- Actionable toasts with type-aware, safety-checked actions and a countdown that auto-files confident moves.
- Per-folder filing: the library, or dated cabinets in place (Desktop › 2026-10-12).
- Calendar context, OCR and full-text search, rename suggestions, rules learned from corrections, 1Password import, weekly space report, Downloads expiry.
- Settings window, URL scheme, Raycast script commands, `--json` output.
- Signed with Developer ID and notarized.
