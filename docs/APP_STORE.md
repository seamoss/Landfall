# App Store listing

What goes into App Store Connect for the **Mac App Store edition** of Landfall (bundle ID `com.heavystack.Landfall`, team 4J2T5H73JM). Keep this file in step with App Store Connect: change the copy here, then paste it there. How the edition differs from the GitHub one: [ADR 0010](adr/0010-mac-app-store-edition.md).

Items marked **Owner** are decisions or attestations only the account holder can make.

## Uploading

```bash
./scripts/mas.sh            # archive and export dist/mas/Landfall-<version>-<build>.pkg
./scripts/mas.sh --upload   # …and upload it; it shows in TestFlight once processed
```

Signing and upload use the App Store Connect API key in `.appstore/` (git-ignored): `AuthKey_<id>.p8`, plus its issuer ID in `.appstore/issuer` (one line) or `ASC_ISSUER`. No keychain certificate or Xcode sign-in is needed. Without a key, the account signed in to Xcode is used. The build number is the date and time (`yyyyMMddHHmm`), so every upload is higher than the last; the version is `VERSION`.

## App Information

| Field | Value |
|---|---|
| Name | Landfall |
| Subtitle (30 max) | Files what lands, undoably |
| Primary category | Productivity |
| Secondary category | Utilities |
| Content rights | No third-party content. |
| Age rating | 4+. Every answer is None or No. |

## Pricing and Availability

- **Price:** **Owner.** Free, or paid up front. Landfall has no in-app purchases; Smart Filing uses the person's own Anthropic key, so it costs Heavystack nothing per user.
- **Availability:** **Owner.** Suggest every country and region except China mainland (Smart Filing sends text to an AI service, which needs a filing there).
- **Distribution:** public.

## App Privacy

**Owner:** a privacy policy URL is required, and Landfall doesn't have one yet. It needs to say: everything stays on the Mac (the ledger, config and logs live in the app's container); nothing is sent to Heavystack; Smart Filing, only when turned on, sends the excerpt described below to Anthropic with the person's own API key.

Suggested answers. Landfall has no server, no analytics and no ads, and doesn't track.

| Data type | Collected for | Linked to the user | Tracking |
|---|---|---|---|
| User content: other user content | App functionality: Smart Filing, when turned on, sends part of a file's text, its name, type, size and download site, and your folder and client names to Anthropic to choose a folder; Ask Landfall, when used, sends your request and a list of file names, kinds, sizes, dates and folders | No | No |

**Owner:** the conservative reading above declares Smart Filing even though it's off by default and goes to the person's own Anthropic account. The alternative is "Data not collected", on the grounds that Heavystack never receives anything. Pick one, then press **Publish** on the App Privacy page: publishing attests that the answers are accurate.

## Version: product page

**Owner:** the version is `VERSION` (0.7.x today). The store accepts that, but a first store release is often `1.0.0`; change `VERSION` before archiving if so.

**Promotional text** (170 max):

> Landfall files what lands in Downloads, Desktop and Documents, and every move it makes is recorded, explained and undoable. New: Organize Desktop and Never Touch.

**Description** (4,000 max):

> Landfall watches your Downloads, Desktop and Documents, works out what each new file is, and files it: into your library in Documents, or into dated folders right where it landed. Every move is recorded, explained and undoable.
>
> IT EARNS YOUR TRUST FIRST
> Landfall starts in Watch mode: it shows what it would do and moves nothing until you click. When you're ready, Suggest asks before each move, and Auto files the confident ones on its own. "Remove" always means the Trash, every action can be undone, and anything you undo or drag back is left alone for good.
>
> IT KNOWS WHAT THINGS ARE
> Screenshots by month. Meeting transcripts by client and month. Contracts, invoices, résumés, fonts, installers, archives, audio and video. Duplicates and browser copies like "Report (2).pdf" go to the Trash, archives you've already unzipped too, and installers once you've used them. Credentials and recovery codes go to a private folder, with an alert.
>
> A CARD FOR EVERYTHING THAT LANDS
> When a file arrives, a card drops down under the menu bar: what it is, where it came from, any risk worth knowing about, and where it's going. File it now, keep it, or let the countdown file it for you.
>
> YOUR RULES, AND IT LEARNS
> Add your clients, their people and their sites, and your own rules. File the same kind of thing into the same folder twice and Landfall offers to make it a rule.
>
> ORGANIZE DESKTOP
> Your Desktop keeps recent things in dated folders while you use them. When you're done, Organize Desktop files each one into Documents for good or sends it to the Trash, your choice, with Undo All.
>
> NEVER TOUCH
> Folders you put on the Never Touch list are off-limits: nothing in them is ever filed, moved or cleaned.
>
> SPACE REPORT
> Finds rebuildable folders (node_modules, build caches) in code projects you haven't touched in weeks, and clears them to the Trash when you say so.
>
> ASK LANDFALL
> Say what you want in plain words: "put all the PDFs on the Desktop in a folder called Papers in Documents". Landfall shows the plan, file by file, and moves nothing until you click Apply. With your own Anthropic API key; it sends file names, never what's inside.
>
> SMART FILING, IF YOU WANT IT
> Optional: with your own Anthropic API key, Landfall can read what's inside a file it isn't sure about and pick its folder. Nothing is sent until you turn it on, you choose how much text, and credentials and other people's résumés are never sent.
>
> PRIVATE BY DESIGN
> No account, no server, no analytics. Everything Landfall knows stays on your Mac.

**Keywords** (100 max, no spaces; the name and subtitle already count):

> downloads,desktop,files,organize,organizer,folders,declutter,tidy,cleanup,sort,rules,automation

| Field | Value |
|---|---|
| Support URL | <https://github.com/seamoss/Landfall/issues> |
| Marketing URL | <https://github.com/seamoss/Landfall> |
| Copyright | 2026 Heavystack |
| Release | Manually release this version |

**Screenshots:** Mac, 2880 × 1800 (or 1440 × 900), at least one: a toast over the Desktop, the menu with Recently Landed, Organize Desktop, and Settings › Folders.

## App Review Information

- **Sign-in required:** no.
- **Contact:** **Owner.** Name, phone and email.
- **Notes:**

> Landfall is a menu bar app: after launch, click its icon in the menu bar. It opens Settings on first launch.
>
> To see it work: in Settings › General › Permissions, choose "Grant Access…" for Desktop and Documents (Downloads needs no grant). Then save or copy any file into Downloads. After a few seconds a card appears under the menu bar showing what the file is and where Landfall would file it. New installs start in Watch mode, so nothing moves unless you click File now or Apply.
>
> Every move can be undone from the menu (Undo Last Action) or the card. Organize Desktop and Space Report are in the menu. Space Report looks at ~/Documents/Dev and only lists folders, unless you ask it to move them to the Trash.
>
> Smart Filing (Settings › Smart Filing) is optional and off by default. It uses the reviewer's own Anthropic API key and asks for consent, naming Anthropic and what is sent, before it is turned on. It isn't needed to review the app.
>
> Landfall asks before adding itself to login items.
