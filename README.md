<p align="center"><img src="Resources/icon-1024.png" width="128" alt="Landfall icon"></p>

# Landfall

Landfall watches **Downloads**, **Desktop** and **Documents**, works out what each new file is, and files it — into your library at `~/Documents`, or into dated folders right where it landed. Everything it does is recorded, explainable and undoable.

A native macOS menu bar app and command-line tool. macOS 14+, designed for macOS 26. No dependencies.

[Install](#install) · [How it works](#how-it-works) · [Toasts](#toasts) · [Smart Filing](#smart-filing) · [Ask Landfall](#ask-landfall) · [Organize Desktop](#organize-desktop) · [The menu and Settings](#the-menu-and-settings) · [Command line](#command-line) · [Configuration](#configuration) · [Development](#development) · [Releasing](#releasing) · [Decisions](docs/adr/README.md) · [Changelog](CHANGELOG.md) · [Privacy](PRIVACY.md)

## Install

Download the latest `Landfall-x.y.z.dmg` from [Releases](https://github.com/seamoss/Landfall/releases), open it and drag Landfall to Applications. It's signed with Developer ID and notarized.

On first launch Landfall adds itself to login items, opens Settings and asks for Calendar access; macOS asks once each for Desktop, Documents and Downloads. Settings › General › Permissions shows what's granted, with a fix for anything that isn't.

From source: `./scripts/package.sh && ./scripts/install.sh` (see [Development](#development)).

**Updates** arrive automatically (from 0.6.0): Landfall checks GitHub once a day, verifies the update's signature, and offers it in the menu and a notification — it never interrupts you with a window. Settings › General › Updates turns checking and background installs on or off, and has Check Now.

## How it works

### Watched folders

| Folder | Role | Files after | Goes to |
|---|---|---|---|
| Downloads | intake | 5 minutes, once the download settles | the library; untouched items expire to the Trash after 30 days |
| Desktop | shelf | 2 hours after you last opened it | dated folders on the Desktop, e.g. `Desktop/2026-10-13/` |
| Documents | library | 30 minutes after last use | the library — loose top-level files only; folders (including `Dev`) are never touched |

Each folder's role, timing and destination are adjustable in Settings › Folders. Destinations can be the library or a cabinet in place, organized by day, day then type, month, or type ([ADR 0005](docs/adr/0005-per-folder-filing.md)).

### Modes

- **Watch** (`shadow`, the default for new installs): Landfall records what it would do and proposes it; nothing moves unless you click.
- **Suggest** (`review`): every decision waits for you in the menu bar.
- **Auto**: confident decisions happen on their own — moves at ≥ 85% confidence, trashing at ≥ 90%. The rest wait for you.

**Never Touch** folders (Settings › Folders, or `landfall never-touch add ~/Documents/Dev/Setl`) are a hard stop: nothing inside them is watched, filed, organized, measured by the Space Report or cleaned, and nothing is ever moved into them. The check sits where every move happens, so no feature can get around it. Undo still works, because it only reverses something you asked for.

"Remove" always means the macOS Trash, every action can be undone, and anything you undo or drag back is left alone for good ([ADR 0003](docs/adr/0003-safety-model.md)).

### What it recognizes

Checked in this order; the first match decides ([ADR 0004](docs/adr/0004-ordered-deterministic-rules.md)):

1. **Ignored:** hidden files, partial downloads, anything tagged *Keep* in Finder, and your **Never Touch** folders: everything inside them is off-limits to all of Landfall, see below.
2. **Credentials** — `.p12`, `.pem`, `.env`, `client_secret*.json`, private keys, API tokens, recovery codes → `_Sensitive`, with an alert and an offer to import into 1Password. A folder that's only keys goes there whole; a folder with keys among other things stays put, with an alert naming them. Zips are checked by the names inside. Code projects are left alone. Screenshots and photos that show a payment card, an ID, a Social Security number, a recovery key or backup codes go to `_Sensitive` too, recognized on your Mac, and stay out of search and Smart Filing.
3. **Your rules.**
4. **Duplicates** of files Landfall already tracks, and identical browser copies (`name (2).pdf`) → Trash.
5. **Zips already unzipped** beside themselves → Trash. **Near-empty `Untitled` files** → Trash.
6. **Installers** → Trash a day after you've opened them.
7. **Code** (git repos, projects) → `Dev/`, unless uncommitted or the name is taken.
8. **Meeting transcripts** (Tactiq) → `Meetings/<Client>/YYYY-MM/`, renamed `YYYY-MM-DD Title.txt`.
9. **Screenshots** → `Screenshots/YYYY-MM/`; localhost browser captures → `Screenshots/Dev Captures/port-N/`, older captures of the same page proposed for the Trash.
10. **Fonts, résumés** (yours → `Personal`, other people's → `Personal/Hiring`, kept private), **contact cards, 3D/CAD files, invoices and receipts** (→ `Personal/Receipts`), **tax and state letters** (→ the client or project they name, else `Personal/Filings`; W-2s and 1099s always the latter), **contracts, audio, video.**
11. **Clients** — by name, title, content, meeting participants, download site, or the meeting you were in when it arrived → `Clients/<Client>/`.
12. **Images**, then anything else stays put until you or Smart Filing decide.

Along the way it renames sensibly (`Report (2).pdf` → `Report.pdf`, `My Resu,e.pdf` → `My Resume.pdf`, hash-named images → a title or date), reads text in screenshots for search, and learns: when you file the same kind of thing in the same place twice, it offers to make a rule.

### Tracking

Every item is followed from the moment it lands — even when you move it yourself — in a local ledger ([ADR 0002](docs/adr/0002-sqlite-ledger-and-item-identity.md)). The menu shows what landed recently and where it went; `Desktop/Recent Landings` holds aliases to everything filed this week; an evening notification summarizes the day; `landfall why <file>` shows the full history and reasoning for any item.

## Toasts

When something new finishes landing, a card drops down under the menu bar, laid out like Kronist's:

- a **colored bar** down the left: green for a receipt, red or orange when there's a risk, purple when Smart Filing chose, otherwise the folder it landed in (Downloads blue, Desktop teal, Documents indigo);
- the file's name with **✕** on the same line, then its kind, size and the countdown ("files in 12s");
- where it came from, or a **trust line** when there's something to say: downloaded and unsigned, rejected by Gatekeeper, contains macros, contains secrets;
- **→ where it's going** (✦ when Smart Filing chose it);
- the primary action filled, the rest under ⌄, and **Keep** on the right;
- a **countdown bar** along the bottom edge in the card's color: when it runs out, a confident move of an ordinary file is filed, and the card becomes "Filed → …" with Undo. Hover to pause.

Actions by type:

| Kind | Actions |
|---|---|
| Documents, PDFs, transcripts | Open · Preview |
| Images, screenshots | Copy · Preview · Open |
| Archives | Unzip (refused if any entry would land outside the folder) · Preview |
| Fonts · calendar invites · contact cards | Install font · Add to Calendar · Add to Contacts |
| Code | Open in Cursor / VS Code / Zed |
| Apps | Move to Applications · Open (signed and notarized); Open… with confirmation (unsigned); nothing (rejected by Gatekeeper) |
| Installers | Install… (confirmation unless signed) |
| Disk images | Open disk image — no confirmation, since most vendors sign the app inside rather than the image, and Gatekeeper checks it when it opens; an unsigned image gets a caution line |
| Scripts | View source first; Run in Terminal… always confirms and runs visibly |
| `.webloc` / `.fileloc` links | Open link… confirms and shows the target |
| Office documents with macros | Preview first; Open… warns |
| Credentials | Import to 1Password… · Move to _Sensitive — never Open or Preview |
| Configuration profiles | Show in Finder only |

Nothing runs without a click, and anything that can execute code asks twice. The countdown never trashes and never applies to credentials, apps, scripts, installers or code. Four or more arrivals at once collapse into one card. Details and reasoning: [ADR 0006](docs/adr/0006-custom-toasts-and-countdown.md).

## Smart Filing

An optional add-on that **reads what's inside a file** and picks its folder or client, using **your own Anthropic API key** — you pay Anthropic directly, and nothing is sent until you turn it on ([ADR 0007](docs/adr/0007-smart-filing-byok.md)).

Settings › Smart Filing:

- **API key** (kept in your login keychain) and **model**: Claude Haiku 5.5 (default — fastest, lowest cost), Sonnet 5.5 or Opus 5.5. A counter shows how many files it read this month.
- **When to use it:** only files Landfall isn't sure about, or every document with readable text. Your rules and the safety rules always come first.
- **Let Smart Filing file on its own:** off, its picks are suggestions; on, confident picks file like any other decision.
- **Privacy:** choose how much text is sent (1,500 / 4,000 / 8,000 characters). Also sent: file name, type, size, download site, the title of the meeting it arrived during, your folder names, client names and aliases. **Never sent:** credentials or anything that looks like a secret, résumés and contact cards, people's names from your client list. **Try on a File…** shows the exact text before anything is sent.
- **Clients & Projects:** the names, aliases, people, sites and meetings that both Smart Filing and the built-in rules use.

## Ask Landfall

**Ask Landfall…** in the menu (or `landfall ask "…"`) takes a request in plain words, such as *"Put all the PDFs on the Desktop in a folder called Papers in Documents"*, and shows Claude's plan before anything happens: each file and where it would go, with a checkbox. Moves start ticked, Trash steps unticked. Apply carries out the ticked ones as ordinary recorded moves, and Undo All reverses them.

Claude sees a list of what's in Downloads, on the Desktop and loose in Documents (names, kinds, sizes, dates, folders) and your library's folder names; never what's inside a file, never your Never Touch folders, never credentials or other private files. Landfall checks the plan before you see it and drops anything outside your library and watched folders. It uses your Smart Filing API key and asks once before the first request. `landfall ask "…" --dry-run` prints exactly what would be sent ([ADR 0012](docs/adr/0012-ask-landfall.md)).

## File with Landfall

Right-click files or folders in Finder and choose **File with Landfall** (it may be under *Services*). It works anywhere in your home folder, not only in the folders Landfall watches, and in any mode. Things go straight to their place in Documents, even from the Desktop, and a card shows where, with Undo. When there's no confident home the card offers **Choose Folder…**, and when the rules would trash something it asks first. Files inside projects and apps, hidden files, app data, folders already in Documents and your Never Touch folders are left alone, and the card says why ([ADR 0013](docs/adr/0013-file-with-landfall.md)).

If it's missing from the menu, turn it on in System Settings › Keyboard › Keyboard Shortcuts › Services › Files and Folders.

## Organize Desktop

The Desktop files into dated folders (`Desktop/2026-10-13/`) so things stay at hand while you use them. **Organize Desktop…** in the menu finishes the job: every item in those folders is listed by date with a suggestion: **file it into Documents for good** (the same rules, asked where it would go if the Desktop filed into the library), **Trash** (duplicates, opened installers, archives already unzipped), or **Leave**. Change any of them, or a whole day at once, then Apply. Things loose on the Desktop are listed too. Those, and folders from the last 7 days, start as Leave, since the Desktop is a working shelf. Dated folders left empty go to the Trash. Every move is an ordinary recorded event: **Undo All** reverses the batch, and `landfall why` explains any item ([ADR 0011](docs/adr/0011-desktop-organizer.md)).

A line under each name says why, and points out anything that's also in one of your projects in `Dev`, byte for byte, with the path of that copy. Landfall only reads `Dev`; the choice stays yours.

Screenshots that were only useful for a moment (one-time codes, "check your email" pages, pages that didn't load, blank ones) are suggested for the Trash, here and in the menu. They always start as Leave and wait for you, whatever the mode.

From the command line: `landfall organize` previews, `--apply` does the suggested moves (`--all` includes the last week, `--loose` what's loose on the Desktop).

## The menu and Settings

The menu bar glyph shows a count when decisions are waiting; its arrow bobs while long work runs (the menu's first line says what) and touches down once when something is filed. With Reduce Motion on, it only fades while working. The menu lists what needs a decision (with Apply All), then the last few things that landed and where they went, with older ones under **Show More**. Each has **File To ▸** your most-used folders or Choose Folder…, for anything left in place or filed somewhere you'd rather it wasn't.

Below that are Organize Desktop…, Ask Landfall… (⌘K) and Undo (⌘Z), which names the file it would put back. **More** holds the occasional tools: Scan Now (⌘R), Smart File Unplaced Items, Review Kept Items, Import Credentials to 1Password, Space Report and Open Log. The next line says what Landfall is doing, such as "Filing Automatically"; click it to switch modes. About and update checks are in Settings (⌘,), and an available update appears in the menu.

Settings has four panes; changes apply immediately:

- **General** — mode, permissions, toast and countdown timing (*File after*), notifications, calendar, 1Password vault, weekly disk-space report.
- **Folders** — each watched folder's role, grace period, expiry and where its items go.
- **Smart Filing** — see above.
- **Rules** — your own rules, including ones accepted from Landfall's suggestions.

## Command line

`landfall` is on your PATH after installing. Highlights:

```bash
landfall recent --since 3d          # what landed, and where it went
landfall why "Weekly sync"           # history and reasoning for one item
landfall where invoice               # find something by name
landfall search installer portal     # names, document text, text in screenshots
landfall review                      # decisions waiting for you
landfall rescan --kept               # look again at everything waiting, and suggest homes for kept items
landfall never-touch add ~/Documents/Dev/Setl   # off-limits to Landfall, for anything
landfall apply --all                 # accept them
landfall file ~/Projects/invoice.pdf # file something now, wherever it is
landfall undo                        # reverse the last move or trash
landfall mode auto                   # shadow | review | auto
landfall ai --held --dry-run         # what Smart Filing would send for unplaced items
landfall space --trash --idle 30 --yes   # clear rebuildable folders in idle projects
```

`landfall help` lists everything. `recent`, `where`, `review` and `search` take `--json`. Raycast script commands and `landfall://` URLs for Shortcuts are in [`extras/raycast`](extras/raycast/README.md).

## Configuration

`~/.config/landfall/config.json`. Settings writes it; you can also edit it by hand — partial files are fine, missing keys use defaults, and the running app reloads it within 10 seconds.

```json
{
  "mode": "auto",
  "autoFileSeconds": 15,
  "neverTouch": ["~/Documents/Dev/Setl"],
  "rules": [
    { "name": "Bike manuals", "nameRegex": "(?i)(vulcan|carburetor)", "to": "Personal/Vehicles" },
    { "name": "Acme calls", "participantsAny": ["Jane Doe"], "to": "Meetings/Acme/{yyyy-mm}", "rename": "{date} {title}" }
  ],
  "clients": [{ "name": "Acme", "people": ["Jane Doe", "Sam Lee"], "domains": ["acme.example"] }],
  "ai": { "enabled": true, "scope": "unsure", "model": "claude-haiku-5-5" }
}
```

| Where | What |
|---|---|
| `~/Library/Application Support/Landfall/ledger.sqlite` | items, history, search index |
| `~/Library/Logs/Landfall/landfall.log` | log; `space-report.txt` beside it |
| Login keychain, service `dev.landfall` | Anthropic API key |

## Development

```bash
swift build                      # debug build
swift test                       # core engine, rules, safety, Smart Filing eligibility
swift run landfall scan          # run the CLI against your real folders (respects mode)
.build/release/landfall toast <file> --snapshot out.png [--dark]   # render a toast offscreen
.build/release/landfall menu [--snapshot out.png] [--dark]         # print the menu, or capture it
.build/release/landfall settings --snapshot out.png --tab 0        # render a Settings pane
swift scripts/make-icon.swift icon Resources/Landfall.icon         # regenerate the icon layers
```

Layout: `Sources/LandfallCore` (engine, classifier, ledger, actions — no UI), `Sources/landfall` (app, menu, toasts, Settings, CLI), `Tests/LandfallCoreTests`, `scripts/`, `docs/adr/`. Why it's built this way: [ADR 0001](docs/adr/0001-native-swift-app-and-cli.md).

## Mac App Store edition

A sandboxed edition for the Mac App Store is built from the same sources ([ADR 0010](docs/adr/0010-mac-app-store-edition.md)):

```bash
./scripts/mas.sh            # generate Landfall.xcodeproj, archive, export dist/mas/Landfall-<version>-<build>.pkg
./scripts/mas.sh --upload   # …and upload it to App Store Connect (TestFlight)
```

It needs XcodeGen (`brew install xcodegen`). Signing and upload use an App Store Connect API key in `.appstore/` (git-ignored): `AuthKey_<id>.p8` and its issuer ID in `.appstore/issuer`, so no keychain certificate or Xcode sign-in is needed; without one, the account signed in to Xcode is used. The listing copy, privacy answers and review notes are in [docs/APP_STORE.md](docs/APP_STORE.md). Differences from the GitHub edition: Desktop and Documents are granted once in Settings › General › Permissions; updates come from the App Store; no command-line tool, Run in Terminal, Move to Applications or 1Password CLI import.

## Releasing

One-time setup on the release machine: the Developer ID Application certificate in the keychain, a notary profile, `gh` signed in, and the Sparkle update-signing key in the login keychain:

```bash
xcrun notarytool store-credentials landfall-notary --apple-id <apple-id> --team-id 4J2T5H73JM
.build/artifacts/sparkle/Sparkle/bin/generate_keys -p    # prints the public key if the private key is present
```

**Back up the Sparkle private key** (`generate_keys -x <file>`, then keep that file somewhere safe such as 1Password and delete it). Without it, installed copies can't verify future updates. On a new machine, import it with `generate_keys -f <file>`.

Then add notes under `## [Unreleased]` in [CHANGELOG.md](CHANGELOG.md) and run:

```bash
./scripts/release.sh 0.5.1 --dry-run   # build, sign and notarize only
./scripts/release.sh 0.5.1             # …then commit, tag, push, publish the GitHub release, install locally
```

The script refuses to publish from a dirty or out-of-date `main`, with failing tests, without notarization, or without the Sparkle key. It signs the DMG for Sparkle, adds it to [`appcast.xml`](appcast.xml), pushes the tag, publishes the release, and only then pushes `main` — which is what makes the update visible to installed copies. Details: [ADR 0008](docs/adr/0008-distribution.md), [ADR 0009](docs/adr/0009-sparkle-updates.md).
