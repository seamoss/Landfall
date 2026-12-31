# 0013. File with Landfall: a Finder right-click files what you picked, wherever it is

- **Status:** Accepted
- **Date:** 2026-12-31

## Context
Landfall only acted on the top level of the folders it watches. Something in another folder had to be moved to Downloads first, or filed by hand.

## Decision
- **A macOS Service, not a Finder Sync extension.** One entry in Info.plist and one method in the app. An extension would need its own sandboxed target and signing, and you'd have to turn it on. The cost is that the item may sit under *Services* in the right-click menu. `landfall file <path…>` does the same from the command line.
- **It files into the library for good**, even from the Desktop, where Landfall's own filing uses dated folders. Same rules, and Smart Filing if it's on. Your click works in any mode (0003), so a move doesn't need the auto threshold.
- **It never trashes on that click.** If the rules say Trash, a card asks. With no confident home, a card offers Choose Folder….
- **A right-click can reach anything, so some things are refused:** Never Touch folders, anything outside your home folder or watched folders, hidden files, app data in `~/Library` (iCloud Drive and other cloud folders are fine), files inside a git repository, an app or `Dev`, folders already in the library, folders Landfall works with or that contain one, and symbolic links (following one would move the file it points to).
- Items are recorded in the ledger only when something happens to them.
- `landfall://file` is unchanged: it files watched items by their folder's own setting.

## Consequences
- The ledger can hold items from outside the watched folders. Undo puts them back where they were.
- Files are read off the main thread, one at a time, so picking many images doesn't freeze the menu.
