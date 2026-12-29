# Weapon Evaluator

A mod for [Dungeon Rampage Haxe](https://github.com/Tutez64/Dungeon-Rampage-Haxe) that evaluates every weapon across all 8 heroes with a **0–100 score**, **S+ to D tier**, **3 evaluation profiles** (`Ultimate DPS`, `Ultimate Tank / CC`, `Leveling / Historia`), **official smoothed weapon & modifier icons**, a **full upcoming shop calendar**, **36 curated 3-weapon builds**, and an **on-demand Inventory + Shop Loadout Optimizer**.

<!-- drh:show -->
Hover any weapon in your inventory, loot screen, or shop to see a compact, zero-lag evaluation panel:

- **Tier & Score (`0–100`):** `S+` (God Roll), `S` (Meta), `A` (Great), `B` (Good), `C` (Average), `D` (Trash), calibrated across all 8 heroes using Dec 2026 patch mechanics (`Charge Damage`, `Scaling / +5 Projectiles`, `Area+`).
- **3 Live Profiles (`F9`):** Switch instantly between **Ultimate DPS**, **Ultimate Tank / CC**, and **Leveling / Historia** (automatically penalizes `Brain Trust` XP on level 95+ endgame weapons outside Leveling).
- **Official Game Icons Everywhere:** Shows smoothed official modifier icons inline next to every rolled modifier, BiS target, legendary, and warning, plus smoothed weapon & modifier icons inside the Calendar, Builds, and Planner windows.
- **Target BiS & Non-Stacking Warnings:** Shows the #1 recommended combo to look for when off-BiS, and warns if a non-stacking legendary (`Barrier`, `Cover`, `Comprehend`, `Brain Trust`, `Midas Touch`) is already equipped in another slot (`[J]/[K]/[L]`).
- **Full Upcoming Shop Calendar:** Click the calendar button under the town settings gear to browse all ~1,400 scheduled shop offers sorted best-to-worst, with pagination, weapon & hero filters, a **BiS Reference Banner** when filtering by weapon, `VS EQ` comparison, **Upgrades Only** filter, clear shop forecast sentences, and a green alert dot when a top deal is live **TODAY**.
- **Curated 3-Weapon Builds & On-Demand Loadout Optimizer:** Open the discreet `Builds` button at the bottom of your Inventory to inspect 36 ranked `[J]/[K]/[L]` builds across all 8 heroes and 3 profiles, or click **Generate Best Build (Inv + Shop)** to analyze your actual inventory + upcoming shop on demand (with strict value-for-gold filtering in Ultimate and a 6-bracket Ascension leveling ladder from Lv 1 to 100+ in Historia).
- **Smart Comparison & Slot Marks (`F6` / `F7`):** Compares against equipped gear and draws upgrade arrows, best-in-line crowns, and sell dots on inventory/shop slots.

Inspired by **Weapon Rater** (replaces it if enabled — do not enable both at the same time).
<!-- /drh:show -->

## Customizing Ratings & Builds

All weapon tiers, ranked combos, legendary profiles, and 3-weapon builds live in `Resources/ratings.json` and can be edited without touching any Haxe code.

## License

GPL-3.0-or-later
