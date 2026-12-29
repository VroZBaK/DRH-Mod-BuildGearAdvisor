# Weapon Evaluator

A mod for [Dungeon Rampage Haxe](https://github.com/Tutez64/Dungeon-Rampage-Haxe) that evaluates every weapon across all 8 heroes with a **0–100 score**, **S+ to D tier**, **3 evaluation profiles** (`Ultimate DPS`, `Ultimate Tank / CC`, `Leveling / Historia`), **non-stacking legendary warnings**, **BiS targets**, **real game modifier icons**, and a **native upcoming shop calendar**.

<!-- drh:show -->
Hover any weapon in your inventory, loot screen, or shop to see a compact, zero-lag evaluation panel:

- **Tier & Score (`0–100`):** `S+` (God Roll), `S` (Meta), `A` (Great), `B` (Good), `C` (Average), `D` (Trash), calibrated across all 8 heroes using Dec 2026 patch mechanics (`Charge Damage`, `Scaling / +5 Projectiles`, `Area+`).
- **3 Live Profiles (`F9`):** Switch instantly between **Ultimate DPS**, **Ultimate Tank / CC**, and **Leveling / Historia** (automatically penalizes `Brain Trust` XP on level 95+ endgame weapons outside Leveling).
- **Target BiS & Non-Stacking Warnings:** Shows the #1 recommended combo to look for when a roll is off-BiS, and warns if a non-stacking legendary (`Barrier`, `Cover`, `Comprehend`, `Brain Trust`, `Midas Touch`) is already equipped in another slot (`[J]/[K]/[L]`).
- **Native Upcoming Shop Calendar:** Click the calendar button under the town settings gear to browse all upcoming scheduled shop offers sorted best-to-worst, with pagination, weapon & hero filters, `VS EQ` comparison, **Upgrades Only** filter, price-value highlights, and a green notification dot when a top deal is live **TODAY**.
- **Smart Comparison & Slot Marks (`F6` / `F7`):** Compares against equipped gear and draws upgrade arrows, best-in-line crowns, and sell dots on inventory/shop slots.

Inspired by **Weapon Rater** (replaces it if enabled — do not enable both at the same time).
<!-- /drh:show -->

## Customizing Ratings

All weapon tiers, ranked combos, and legendary profiles live in `Resources/ratings.json` and can be edited without touching any Haxe code.

## License

GPL-3.0-or-later
