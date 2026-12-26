# Weapon Evaluator

A mod for [Dungeon Rampage Haxe](https://github.com/Tutez64/Dungeon-Rampage-Haxe) that evaluates every weapon in your inventory, loot screen, and shop with a **0–100 score**, **S+ to D tier**, **ranked modifier combos (#1 BiS to #5)**, **legendary modifier evaluation**, **weapon line tier**, **sub-role tags**, and **smart comparisons** against your equipped gear.

<!-- drh:show -->
Hover any weapon in your inventory, loot screen, or shop to see a compact evaluation panel:

- **Tier & Score (`0–100`):** `S+` (God Roll), `S` (Meta), `A` (Great), `B` (Good), `C` (Average), `D` (Trash).
- **Ranked Combos (`#1`–`#5`):** Distinguishes true BiS pairs from secondary pairs, weighted by each modifier's stars (1–5).
- **Legendary Modifiers:** Scores legendary modifiers and bonus weapon synergy instead of ignoring them.
- **Weapon Line Tier & Sub-Role:** Shows how strong the weapon line is for its class (`S`–`C`) and what playstyle the roll fits (`Normal Atk`, `Hold Atk`, `Boss 1v1`, `Mobbing`, `CC`, `Buff`, `Mobility`).
- **Smart Comparison & Slot Marks:** Compares against your equipped weapon of the same line (or type) and marks upgrades, best-in-line crowns, and safe-to-sell items in your inventory and shop.

Inspired by **Weapon Rater** (replaces it if enabled, do not enable both at the same time).
<!-- /drh:show -->

## Customizing Ratings

All weapon tiers, ranked modifier combos, and legendary scores live in `Resources/ratings.json`. You can edit that JSON directly without modifying any Haxe code.

Enable **Debug IDs in log** in the game's `MODS` settings tab to print exact weapon IDs and legendary constants to the `--run-mod` console when hovering items.

## License

GPL-3.0-or-later
