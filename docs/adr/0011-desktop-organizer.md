# 0011. An Organizer that empties the Desktop's dated folders, by explicit choice

- **Status:** Accepted
- **Date:** 2026-11-16

## Context
The Desktop files in place (0005): arrivals go into dated folders on the Desktop itself, so recent things stay at hand. Nothing ever moved them on, so the dated folders piled up: 21 of them holding about 50 items after five weeks.

## Decision
- An **Organizer** (menu: Organize Desktop…; CLI: `landfall organize`) lists everything in Landfall's marked filing folders, grouped by date, with a suggestion per item.
- **Suggestions reuse the rules:** each item is classified as if its folder filed into the library, so the answer is its permanent home in Documents. Trash is suggested only where the rules already say so (duplicates, opened installers, archives already unzipped); otherwise the choice is yours. No confident home means Leave.
- **Nothing moves until Apply**, and folders from the last 7 days start as Leave, because the Desktop is a working shelf. `organize --apply` follows the same default unless `--all`.
- Every move goes through the ordinary `execute` path with rule `organizer`, so it's recorded, explainable and undoable (0003). Undo All reverses a batch. Items put in a dated folder by hand are tracked when first organized.
- Dated folders left empty are moved to the Trash (they're Landfall's own). Undo recreates and re-marks a folder it needs.

## Consequences
- The Desktop's dated folders are a stage, not a destination.
- Bulk Trash is always a visible, deliberate choice; the Organizer never deletes by default.

## Amendment (2026-12-31): loose items are listed too
The Organizer only saw dated folders, so anything kept on the Desktop itself never came up again: on one Desktop, about half of everything there. It now lists those as well, under "Loose on Desktop". They were often left out on purpose, so their suggestion is shown but the choice always starts as Leave (`organize --apply` skips them unless `--loose`), and items tagged *Keep* aren't listed. A loose folder counts as one item.

## Amendment (2026-12-31): throwaway screenshots and copies in projects
- **Throwaway screenshots** (one-time codes, "check your email" pages, pages that didn't load, blank ones) are suggested for the Trash with `askFirst` (0003), so no mode, countdown or `organize --apply` carries it out. The rule is narrow on purpose. Tried on about 80 real screenshots, text could not tell junk from pictures someone wanted: many with no text at all had been kept. Text that mentions recovery keys, backup codes or secrets is never called junk.
- **Copies in `Dev`** are pointed out, not acted on, because the same file can belong in both places. Nothing is indexed or stored: one walk collects files the same size as something on the Desktop, and only those are hashed (about 3 seconds for 300,000 files). A folder counts only if everything in it matches; a git repository never does, since its history may exist only there. Build output doesn't count as a copy.
