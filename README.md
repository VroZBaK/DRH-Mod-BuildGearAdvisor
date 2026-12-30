# Build & Gear Advisor

A mod for [Dungeon Rampage Haxe](https://github.com/Tutez64/Dungeon-Rampage-Haxe) that acts as a complete build & progression companion across all 8 heroes: **0–100 weapon evaluator** (`S+` to `D`, Ascension-aware), **3 meta profiles** (`Ultimate DPS`, `Ultimate Tank / CC`, `Leveling / Historia`), **full upcoming shop calendar with Wishlist & live Shop highlights**, **36 curated 3-weapon builds with 1-click Pet & Potions equip**, an **on-demand Inventory + Shop Loadout Optimizer with Presets & Auto-Equip**, and a **Training Stats Guide with 1-click Train/Retrain and Auto-Leveling in dungeons**.

<!-- drh:show -->
Everything stays discreet, on-demand, and zero-lag during dungeon runs:

- **Ascension-Aware Weapon Evaluator (`0–100`, `S+` to `D`):** Hover any weapon in your inventory, loot screen, or shop for an instant score (scaling properly with your hero's Ascension level cap `Lv 100–150` via DRH's `Level^1.5` power curve), ranked combo breakdown, legendary synergy, target BiS combo, and non-stacking legendary warnings (`Barrier`, `Cover`, `Comprehend`, `Brain Trust`, `Midas Touch`).
- **3 Live Profiles (`F9`):** Switch instantly between **Ultimate DPS**, **Ultimate Tank / CC**, and **Leveling / Historia** (automatically penalizes `Brain Trust` XP on endgame weapons near your Ascension cap outside Leveling).
- **Upcoming Shop Calendar & Wishlist System:** Click the calendar button under the town settings gear to browse ~1,400 scheduled shop offers with large `36×36` icons, Hero dropdowns in exact in-game order with your equipped skins, Weapon dropdowns grouped by Hero, a **BiS Reference Banner**, `VS EQ` comparison, **TODAY** top-deal spotlight, and a persistent **Wishlist** with a live **Gold/Gems Budget Bar** and 1-click clipboard reminders.
- **Live Shop Wishlist Highlights & Auto-Remove:** Offers in your Wishlist are highlighted directly on the Shop card with a golden frame & `[★ WISHLIST]` badge (and golden tooltip banner), and are automatically removed from your Wishlist as soon as you buy them.
- **Curated 3-Weapon Builds, 1-Click Pet & Potions Equip:** Open the `Builds` button in your Inventory to view 36 ranked `[J]/[K]/[L]` builds across all 8 heroes and 3 profiles, equip the meta Pet and equippable Potions (`[1]` & `[2]`) in 1 click, or click **Generate Best Build (Inv + Shop)** to analyze your actual inventory + upcoming shop on demand, add recommended shop rolls directly to your Wishlist, save/equip 3-weapon Presets, or enable per-hero Auto-Equip.
- **Training Stats Guide (`Lv 1–99` Story & `Asc 0–10 / Lv 100–150` UR):** Open the `Stats` button in Training to see the optimal 4-stat split for every hero, level milestone, and Ascension (auto-syncs when switching heroes in the bottom bar), with **1-click Train (Free) / Retrain (20 Gems)** confirmation and **Persistent Auto-Train on Level Up** (works inside dungeons & town).
- **Smart Comparison & Slot Marks (`F6` / `F7`):** Compares against equipped gear and draws upgrade arrows, best-in-line crowns, and sell dots on inventory/shop slots.

Inspired by **Weapon Rater** (replaces it if enabled — do not enable both at the same time).
<!-- /drh:show -->

## Customizing Ratings, Builds & Stat Plans

All weapon tiers, ranked combos, legendary profiles, 3-weapon builds, and Training stat allocations live in `Resources/ratings.json` and can be edited without touching any Haxe code.

## License

GPL-3.0-or-later
