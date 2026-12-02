# Landfall Privacy Policy

**Effective 1 December 2026.** This policy covers Landfall for Mac, both the Mac App Store edition and the edition downloaded from GitHub, made by Heavystack.

## The short version

Landfall works on your Mac. It has no account, no server, no analytics, no advertising and no tracking. Heavystack never receives your files, their names, or anything Landfall knows about them.

Two optional features, **Smart Filing** and **Ask Landfall**, send limited information to Anthropic, using an API key you supply. They are off until you use them, and each asks for your consent first. Details are below.

## What Landfall keeps, and where

To file things and let you undo every move, Landfall keeps a record on your Mac:

- **A ledger of the files it tracks:** names, locations, sizes, kinds, where they were downloaded from, and the history of every move, with the reason for each.
- **A search index:** text from documents and text recognised in screenshots, so you can search for them.
- **Your settings:** your rules, folder choices, and any client and project names you add.
- **A log** of what Landfall did.

In the Mac App Store edition these live in the app's own container (`~/Library/Containers/com.heavystack.Landfall`). In the GitHub edition they live in `~/Library/Application Support/Landfall`, `~/.config/landfall` and `~/Library/Logs/Landfall`. Your Anthropic API key, if you add one, is kept in your login keychain. None of this leaves your Mac except as described below. Deleting the app and these folders removes it.

## Calendar

If you allow it, Landfall reads the calendar events happening when a file arrives, to work out which client the file belongs to. Events are read on your Mac. The only time any of it leaves your Mac is the meeting's **title**, sent with Smart Filing as described below, when Smart Filing is on.

## Smart Filing (optional)

When you turn on Smart Filing and add your own Anthropic API key, Landfall asks Claude, Anthropic's AI, where a file belongs. For each file it sends: the file's name, type, size and download site; up to the number of characters of its text you choose in Settings (1,500 to 8,000); the title of the meeting you were in when it arrived, if any; your library's folder names; and your client and project names, aliases and web domains.

It never sends credentials or anything that looks like a secret, résumés or contact cards, or the names of people in your client list.

## Ask Landfall (optional)

When you ask Landfall to do something in plain words, it sends your request to Claude with a list of what's in Downloads, on the Desktop and loose in Documents: each item's name, kind, size, last-modified date and folder, and your library's folder names. It never sends what's inside a file, anything in folders on your Never Touch list, or credentials and other private files. Nothing is moved until you review the plan and choose Apply.

## How Anthropic handles what is sent

Smart Filing and Ask Landfall send requests directly from your Mac to Anthropic's API, using your own API key. Heavystack is not involved and never sees them. What Anthropic does with them is governed by your agreement with Anthropic and its policies for API use: see [anthropic.com/legal/privacy](https://www.anthropic.com/legal/privacy) and [anthropic.com/legal/commercial-terms](https://www.anthropic.com/legal/commercial-terms). You can turn either feature off, or remove your key, at any time in Settings.

## 1Password (GitHub edition)

If you choose to import credential files into 1Password, Landfall hands each file to the 1Password command-line tool on your Mac, which stores it in your own 1Password account. Heavystack never sees it.

## Updates

The Mac App Store edition is updated by the App Store. The GitHub edition checks for updates once a day by downloading a small update feed from GitHub, and downloads an update from GitHub when you choose to install it. These requests go to GitHub, which can see your IP address and Landfall's version, as with any download; Landfall sends nothing else with them.

## Children

Landfall is a general-purpose utility, not directed at children, and collects no personal information from anyone.

## Changes

If this policy changes, the new version will be published at this address with a new effective date, and noted in Landfall's release notes.

## Contact

Questions about privacy: open an issue at [github.com/seamoss/Landfall/issues](https://github.com/seamoss/Landfall/issues).
