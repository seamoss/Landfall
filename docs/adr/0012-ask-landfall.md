# 0012. Ask Landfall: plain-language requests become a reviewed plan

- **Status:** Accepted
- **Date:** 2026-12-01

## Context
Rules, Smart Filing and the Organizer each file one item at a time by Landfall's own judgment. People also want to say what they want done to a group of things in their own words ("put all the PDFs on the Desktop in a folder called Papers in Documents"). That's the first time a move starts from free text, so the free text must never reach a move unchecked.

## Decision
- **Claude plans, Landfall checks, you apply.** A request goes to Claude with a numbered list of what's in the watched folders; Claude answers in a fixed schema (item number, move or trash, destination, optional rename, a few words of why). Landfall keeps only steps that name a listed item, one per item, and move it into the library or a watched folder. It refuses `..`, paths outside those places, `_Sensitive`, `Dev`, and Never Touch folders, and says what it refused.
- **Names, never contents.** The list carries each item's name, kind, size, last-modified date and folder, plus the library's folder names. Never Touch folders and private items (credentials, other people's résumés, anything flagged sensitive or noAI) aren't listed at all. At most 500 items, the most recently changed.
- **Nothing moves until you click.** The plan opens in a window with a checkbox per step; moves start ticked, Trash steps unticked. `landfall ask` prints the plan and needs `--apply` (and `--trash` for Trash steps); `--dry-run` prints exactly what would be sent and sends nothing.
- **Every step is an ordinary move.** Applying goes through `Engine.execute` with rule `ask` and your request as the reason, so it's recorded, explained by `landfall why`, Never Touch-checked again, and undoable (Undo All in the window).
- **Your key, your consent.** It uses Smart Filing's API key and model and asks once, separately from Smart Filing, naming Anthropic and exactly what is sent. On models that support it, Anthropic's server-side fallback retries a request a safety check declines.

## Consequences
- A wrong plan costs a look, not a mess: you see every step first, and Undo All reverses what you applied.
- Requests about what's *inside* files ("the invoices from Acme") can't be answered from names alone. Reading contents would be a separate, opt-in step with Smart Filing's excerpt limits.
