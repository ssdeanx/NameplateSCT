# 🎯 <span style="color:#ff8d0a"><strong><em><span style="text-decoration:underline">nSCT: Nameplate Scrolling Combat Text</span></em></strong></span>

<p style="text-align:center;">**Your damage numbers, on the nameplate they actually landed on.**</p>

<p style="text-align:center;">[![Version](https://img.shields.io/badge/version-1.82-FF8D01?style=for-the-badge)](CHANGELOG.md) [![License](https://img.shields.io/badge/license-MIT-3DA639?style=for-the-badge)](LICENSE) [![Lua](https://img.shields.io/badge/Lua-5.1-2C2D72?style=for-the-badge)](https://www.lua.org/) [![Clients](<https://img.shields.io/badge/WoW-Retail | Classic | Forever-4A90D9?style=for-the-badge>)](#-compatibility) [![Checks](<https://img.shields.io/badge/offline checks-856 passing-3DA639?style=for-the-badge>)](Tests/run.sh) [![Discord](<https://img.shields.io/badge/Discord-Join the server-5865F2?style=for-the-badge&logo=discord&logoColor=white>)](https://discord.gg/xJBnDmv59)</p>

**Version 1.82** · MIT · Lua 5.1 · Retail / Classic / Forever · 856 offline checks

![NameplateSCT](https://media.forgecdn.net/attachments/2211/911/image-png.png)

---

<span style="color:#FF8D0A">**NameplateSCT**</span> draws scrolling combat text out of the unit it
actually happened to, instead of one pile of numbers in the middle of the screen. Big crits on the
mob you are fighting, greyed-out numbers on the ones you are not, damage you take on your own
plate — and an optional screen area for when you play without nameplates.

****Anchored to the unit. Not to the middle of your screen.****

---

## ✨ Highlights

🎯 **Directional text** — damage is drawn from the plate that took it, on target or off target.

🕶️ **Shadow you control** — size, distance, angle, opacity and colour, per number.

🧪 **Live preview** — the Appearance page shows your number *and* the off-target style while you tune it.

🖥️ **Dashboard** — events, numbers, drops, seven automatic checks, counters, shadow and quick settings.

🔎 **Search** — type in the title bar; every matching setting appears as a live control.

🌐 **Chinese, Russian & Korean** — full zhCN/zhTW settings translation with a bundled CJK font; core ruRU/koKR terms, English fallback per key.

🎨 **Colour swatches** — pick a colour from a palette, or type the hex value.

💾 **Backup** — export your look as a text block and paste it back.

🔤 **Your type** — any LibSharedMedia font, outline presets, text shadow, per-school colours.

⚕️ **Healing** — incoming heals with their own colour, crit colour, animation and switch.

🎚️ **Kinds of hit** — melee, spell, ranged, DoT, heals and pet damage each switch on their own.

🏷️ **Icons** — spell icons on the number, with Masque skinning if you use it — off by default.

🎞️ **Animations** — fifteen styles, one per hit type.

🚫 **Filters** — hide specific spells or NPCs, or allow only the listed ones.

💾 **Profiles** — AceDB profiles: new, copy, delete, reset — settings follow the profile.

🧹 **No clutter** — one self-contained addon; libraries are vendored, no external dependencies.

## 🆕 What's new in 1.82

Forever PTR readiness: the manifests accept the PTR's interface number, range refusals use the client's pushed answer, and caster spell hits match their casts more reliably.

- **Forever PTR interface (`NameplateSCT_Forever.toc`, `NameplateSCT.toc`)** — the Forever manifests now list `16002` (PTR build 1.60.2) alongside `16001`, so the same files load on live Forever and on the PTR. The live number stays first, so nothing changes for players on 1.60.1.
- **Client-pushed swing range (`NameplateSCT.lua`)** — `PLAYER_SWING_RANGE_UPDATE` is now cached per swing type and pinned to the target plate, so the auto-attack fallback uses the client's answer instead of polling `IsTargetWithinSwingRange` on every hit. The answer is dropped on target change and falls back to the poll if the client does not send it.
- **Caster cast matching (`NameplateSCT.lua`, `Data/Spells.lua`)** — single-target casts now check the hit's school (as AoE casts already did), so a pending Fireball can no longer claim a wand's physical hit. Projectile spells (Shadow Bolt, Fireball, Smite, Holy Light, Lightning Bolt, Wrath) keep their cast entry for 3.0 s instead of 2.0 s, so a hit that confirms late still matches. The copied diagnostics report now carries a CASTS line with late matches, school-checked matches and channel school misses, so you can see which path a spell hit took.
- **All seven client TOCs report 1.82.** The in-game About page and sidebar read that metadata directly.
- **Verification is current:** `wowlua_ls check .` passes with no errors or warnings and `bash Tests/run.sh` passes 856 checks.

## 📋 Earlier in 1.81

Crit shadow animates on the same keyframes as its number, the classic styles get their own spacing and linger controls, and the classic diamond layout is secret-safe.

## 📋 Earlier in 1.79

Damage numbers now default to the straight Classic float, Forever spell data moves into its own file with complete ranks and school masks, AoE attribution checks school and caps single-hit AoEs per plate, and the Backup page is clickable again.

- **Classic damage defaults (`NameplateSCT.lua`, `Options/Settings.lua`)** — ability hits, crits, auto attacks, auto attack crits, misses and on-you damage all default to the **Classic** preset's straight float; heals and heal crits keep **Vertical Up**. Existing profiles still on the old defaults move once, while custom animation choices are preserved.
- **Forever spell data (`Data/Spells.lua`, `NameplateSCT.lua`)** — spell IDs and school bitmasks live in their own file, populated for WoW Forever (Camelot, build 1.60.1.71427): all player ranks, the missing Forever abilities (Wild Growth, Penance, Prayer of Mending, Fire Nova, Riptide, Volley, Frost Nova and more), corrected Sweeping Strikes (`12292`) and a lazy name fallback for unlisted ranks. The main chunk's top-level locals drop from 196 to 133.
- **Off-target AoE restored (`NameplateSCT.lua`, `Options/Settings.lua`, `Locales/*.lua`)** — the Damage & heal filter now defaults to **Auto**: Balanced in solo / 5-man play so your off-target AoE shows, Strict in raids. Old `strict` defaults migrate once; manual Strict / Balanced / All overrides stay.
- **Safer AoE attribution (`NameplateSCT.lua`, `Data/Spells.lua`)** — Forever AoE casts check the hit's `schoolMask` and single-hit AoEs are capped to one number per plate, while ground effects, channels and multi-hit spells keep ticking.
- **Classic Anniversary verified (`NameplateSCT_TBC.toc`, `Data/Spells.lua`)** — checked against the local `origin/classic_anniversary` TBC 2.5.6 UI source: all spell APIs used by the new data file exist there, the TBC manifest targets interface `20506`, and the CLEU path is untouched.
- **Backup and Filters pages fixed (`Options/Widgets.lua`, `Options/Settings.lua`)** — multiline text boxes are wrapped in native clipping ScrollFrames (`W.MultiLineBox`), so long blocks stay inside the field and the buttons below stay clickable.
- **Dashboard layout polish (`Options/Settings.lua`, `Options/Widgets.lua`)** — aligned matching column headers, separated check-row label/status widths, full-width action buttons, a symmetric 4×4 preview grid, a footer status line that stops before the client label, wider select controls, and a scroll-clipped Copy details popup.
- **All seven client TOCs report 1.79.** The in-game About page and sidebar read that metadata directly.
- **Verification is current:** `wowlua_ls check .` passes with no errors or warnings and `bash Tests/run.sh` passes 803 checks.

## 📋 Earlier in 1.78

Full Chinese localisation with a bundled CJK font, a smarter settings search, core Russian/Korean terms, a dashboard palette resampled from the logo, and white auto-attacks enforced on.

- **Full Chinese localisation, bundled font (`Locales/zhCN.lua`, `Locales/zhTW.lua`, `Media/Fonts/WenQuanYiMicroHei.ttf`)** — the whole settings window is translated in Simplified and Traditional Chinese (564 aligned keys, based on TomFord90's patch), rendered in the bundled WenQuanYi Micro Hei so glyphs are complete on any client. Russian and Korean get the core terms; anything untranslated falls back to English per key.
- **Smarter search (`Options/Settings.lua`)** — the first search builds every page so nothing is unfindable, hits resolve to their owning page instead of a dashboard duplicate, and search indexes localised labels, tips and options, with the spell/NPC filters as proper multiline rows.
- **Logo-matched dashboard (`Options/Widgets.lua`)** — the palette is resampled from `logo.jpeg`: neutral near-black surfaces, white text, and the logo's red-orange to amber accent. Sliders now fill like progress bars with a white thumb, so the filled portion is easy to see.
- **White auto-attacks on by default (`NameplateSCT.lua`)** — melee damage and white auto-attacks were always the defaults; a one-time correction now turns both on for existing profiles that had them saved off.
- **All seven client TOCs report 1.78.** The in-game About page and sidebar read that metadata directly.
- **Verification is current:** `wowlua_ls check .` passes with no errors or warnings, `luac5.1 -p` passes on all Lua files, and `bash Tests/run.sh` passes 688 checks.

## 📋 Earlier in 1.77

White damage is reliable again on every client (including Forever), the dashboard is regrouped with animation quick controls and a new logo, sliders become progress bars you can type into, travel distances are tunable, and a What's New popup summarises every update.

- **White damage restored (`NameplateSCT.lua`)** — the 1.76 swing-stamp hardening ships switched on: auto-attacks draw reliably solo and in groups/raids.
- **What's New popup (`Options/Settings.lua`, `NameplateSCT.lua`)** — opens once per version with the release notes; toggle it in the popup footer or on the About page, and reopen it on demand from About.
- **Dashboard regrouped, progress-bar sliders (`Options/Widgets.lua`, `Options/Settings.lua`)** — accent-banded section headers, animation quick controls on the dashboard, and sliders that fill, accept typed values, step with the wheel (Shift for five steps), reset on right-click, and dot values that differ from their default. Switch knobs slide, and the scrollbar thumb drags.
- **Travel distances (`NameplateSCT.lua`, `Options/Settings.lua`)** — vertical and classic travel are settings now (defaults 75 and 32), clamped at read so they always match the sliders.
- **New logo** — NAMEPLATE SCT artwork in the dashboard header and the addon icon.
- **All seven client TOCs report 1.77.** The in-game About page and sidebar read that metadata directly.
- **Verification is current:** `wowlua_ls check .` passes with no errors or warnings, `luac5.1 -p` passes on all Lua files, and `bash Tests/run.sh` passes 685 checks.

## 📋 Earlier in 1.76

Integrates **LibAnimate** for keyframe-driven animations and smooth anchor reflow, fixes overlapping numbers in **ClassicNumbers** and **Classic**, and hardens Forever melee white-swing attribution for solo and group/raid play.

- **LibAnimate integration (`embeds.xml`, `NameplateSCT.lua`, `Libs/LibAnimate/LibAnimate.lua`)** — drives `classicnumbers`, `classic`, `verticalUp`, `verticalDown`, and `rainfall` directly on each `FontString` via `LibAnimate:Animate` and `LibAnimate:SlideAnchor` with zero-GC state pooling and pre-resolved easings.
- **Dashboard & UI polish (`Options/Settings.lua`, `Options/Widgets.lua`)** — subtle `LibAnimate` entrance, page-switch, KPI-card, status-bar, and dropdown-menu transitions.
- **Unified non-overlapping group (`LayoutClassicGroup`)** — all hit types using `classicnumbers` on the same anchor share one dynamically-reflowing 3-column grid, and rapid `classic` hits push older numbers upward so they never overlap.
- **Forever white-swing reliability & group hardening (`NameplateSCT.lua`)** — per-hand/type `PLAYER_SWING` stamps pinned to the target nameplate, bidirectional `UNIT_COMBAT` ↔ `PLAYER_SWING` matching, target-plate fallback when `CanCompareUnitTokens` refuses `UnitIsUnit`, and removal of the `GLANCING` raid leak.
- **All seven client TOCs report 1.76.** The in-game About page and sidebar read that metadata directly.
- **Verification is current:** `wowlua_ls check .` and `wowlua_ls check Libs/LibAnimate/` pass with no errors or warnings, `luac5.1 -p` passes on all Lua files, and `bash Tests/run.sh` passes 532 checks.

## 📋 Earlier in 1.75

Adds the **ClassicNumbers** animation style and hardens the animation loop for reliability and frame-time efficiency.

- **New animation style: ClassicNumbers (`classicnumbers`)** — adapted from ClassicNumbers: normal hits spread across alternating horizontal lanes and pop upward with `OutQuad` easing, crits fan around the nameplate without drifting while `powSizing` pops their scale, and numbers fade in (`OutQuint` over the first 30%) before fading out (`InExpo`).
- **Animation loop reliability & optimization (`NameplateSCT.lua`)** — recycles dead or hidden-anchor numbers before running alpha/sizing/trajectory math, clamps `animatingDuration` to `>= 0.05` s, and skips `MSQGroup:ReSkin()` when icons are disabled.
- **All seven client TOCs report 1.75.** The in-game About page and sidebar read that metadata directly.
- **Verification is current:** `wowlua_ls check .` passes with no errors or warnings, `luac5.1 -p` passes on all Lua files, and `bash Tests/run.sh` passes 466 checks.

## 📋 Earlier in 1.74

Maintenance release focused on static-analysis hygiene, secret-access guards, and version alignment.

- **Pre-guarded `UnitAttackSpeed` results (`NameplateSCT.lua`)** — `strictSwingGap` and `isYourDamageOrMiss` now wrap `pcall(UnitAttackSpeed, ...)` returns in `canaccessvalue(...)` before inspecting numeric bounds.
- **Cleaner static-analysis annotations (`NameplateSCT.lua`, `.wowluarc.json`)** — declared `screenAnchors`, `migratedSettings`, `defaultsUpdated`, and `castFrame` on `NameplateSCT`, added `NameplateSCTFontString` and `NameplateSCTIcon` classes, narrowed `castFrame` in `RegisterCastAttribution`, added `@return` annotations to `DrawHeal`, `HealEvent`, and `iconTexture`, and removed `multi-return-projection` from `.wowluarc.json`.
- **All seven client TOCs report 1.74.** The in-game About page and sidebar read that metadata directly.
- **Verification is current:** `wowlua_ls check .` passes with no errors or warnings, `luac5.1 -p` passes on all Lua files, and `bash Tests/run.sh` passes 454 checks.

## 📋 Earlier in 1.73

Every number is now gated on evidence the client fired for **you** — and the procs that ride your
auto attacks draw again.

- **Windfury, seals and weapon procs draw.** On Forever the only damage source is `UNIT_COMBAT`,
  which reports the victim and the amount but no attacker. A proc is a spell hit with no cast behind
  it, so nothing could vouch for it and it was refused. It is now admitted inside the window your
  own swing timer opened (never an estimate from attack speed) — on your current target, while your
  auto attack is running, at most two numbers per swing, which is exactly a Windfury proc's two
  extra attacks. A plain physical swing in that window is still refused.
- **White swings need your swing timer.** The attack-speed fallback no longer admits a hit once the
  client has shown it reports `PLAYER_SWING`, and a stamp only authorises the kind of attack that
  produced it — an Auto Shot stamp cannot consume a melee hit, and vice versa. Swing windows are now
  0.10 s instead of 0.20 s: a solo test kept drawing at 0.05 s, so the damage arrives with the stamp,
  and 0.10 s is the floor that still covers a slow client.
- **Healing was the biggest raid leak and is tightened.** The strict direct-heal window drops from
  1.6 s to 0.8 s, and a HoT's tail now admits one number per tick instead of *every* heal the
  recipient takes for 12 s — with several healers on the same tank that was dozens of other people's
  numbers from a single cast.
- **Your pet's numbers follow its own attack speed** instead of a flat 0.75 s interval.
- **Raptor Strike and friends read as the ability.** Heroic Strike, Cleave, Maul, Mongoose Bite and
  Raptor Strike ride your next swing and consume it; the client's separate report of that swing no
  longer draws a white number, and the ability's hit keeps its icon.
- **A zero is never a number.** Both damage paths drop a zero amount, matching Blizzard's own
  floating text. A fully absorbed hit still draws, because its value lives in the absorbed amount.
- **The dashboard tells you which side of the client a hit came from:** swing stamps, admitted
  procs, the measured stamp-to-damage histogram, your latency, an action histogram, and a **Window
  probe** that narrows the swing windows in game for testing.
- **All seven client TOCs report 1.73.** The in-game About page and sidebar read that metadata
  directly, so there is no duplicated release-version literal in Lua.
- **Verification is current:** no `wowlua_ls` errors or warnings, every Lua file parses with Lua
  5.1, and the runtime harness passes 454 checks. `luacheck` is not used.

## 🧩 Compatibility

| Client | Interface | Combat source |
| :--- | :--- | :--- |
| Retail (Midnight) | 120105 | combat log, or `UNIT_COMBAT` where restricted |
| <span style="color:#FF8D0A">Forever (Camelot)</span> | 16001 (PTR 16002) | `UNIT_COMBAT` (combat log is not available) |
| Mists | 50504 | combat log |
| Cataclysm | 40402 | combat log |
| Wrath | 38002 | combat log |
| TBC / Classic Anniversary | 20506 | combat log |
| Vanilla | 11509 | combat log |

On clients that hide the combat log, the addon automatically switches to `UNIT_COMBAT` and treats
the damage amount as a secret value it never does maths on. The amount is passed straight to the
font, so nothing is ever formatted, compared or cached in a way that would break.

## 📥 Install

**CurseForge app** — press **Install**, updates arrive the usual way.

**Manual**

**1.** Download and unzip.

**2.** Copy the `NameplateSCT` folder into `World of Warcraft\_retail_\Interface\AddOns\` (or
`_classic_`, `_forever_`, …).

**3.** Restart the client or type `/reload`.

The addon is enabled by default. If nothing appears, check **AddOns** on the character screen — a
disabled addon draws nothing at all.

## ⚙️ First run

Type **`/nsct`** (or open **Menu → Options → AddOns → NameplateSCT → Open dashboard**).

The dashboard tells you what is happening right now:

🟢 **Events received** — the addon is being fed combat events.

🟢 **Numbers drawn** — numbers actually reached a plate.

🟢 **Combat source** — `UNIT_COMBAT` or combat log, per client.

If events stay at **0** after a fight, the source is the problem, not your styling. If events
climb but numbers stay at **0**, look at Filters, the damage threshold and the size floor.

## 🖥️ The window

| Page | What it is for |
| :--- | :--- |
| 🏠 **Dashboard** | Health checks, counters, test numbers, shadow and quick settings |
| ⚙️ **General** | Where numbers appear, what counts, off-target text |
| 🔢 **Numbers** | Number style, sizes, opacity, hit filtering, size modifiers |
| 🎨 **Appearance** | Preview, font, outline, **shadow**, icons, colours |
| 🎞️ **Animations** | One animation per hit type, speed, fireworks |
| 📍 **Position** | Plate offsets, personal offsets, scatter, screen areas |
| 🚫 **Filters** | Spell and NPC lists, inverted modes |
| 💾 **Backup** | Export a settings block, or paste one back in |
| ℹ️ **About** | Version, client, profiles, reset |

Everything saves as you change it. **Reset page** restores one page; the profile reset on
**About** asks for a second click, because it erases every setting in the profile.

The window opens at **1200 × 800** and scales itself down if your screen is smaller, so it never
runs off the edge. The box in the title bar searches every setting: type `shadow`, and the shadow
options appear as live controls on one page. Escape clears the search and returns you to where you
were.

## 🩺 Diagnostics

The dashboard is a diagnostic tool, not just a settings page.

**Nine automatic checks** run continuously, each with a colour and a one-line fix:

✅ Addon enabled.

✅ Event source subscribed.

✅ Enemy nameplates visible (skipped in screen mode).

✅ Combat events arriving in the last 15 seconds.

✅ Your swings detected — `PLAYER_SWING` stamps arriving at all (without them no white hit can be attributed).

✅ Numbers reaching the screen in the last 15 seconds — the hint names *why* swings are being discarded
(no live stamp, stale stamp, wrong plate, wrong kind) instead of just pointing at the last drop.

✅ Pet target identified — answered comparisons or plain-name fallback matches, with refusal counts.

✅ Blizzard's own text not doubling up — read from the client's own combat-text frame, not from the
addon's CVar write.

✅ No other addon drawing numbers (`PlateSCT`, `ClassicFCT`) — because "I turned it off and they
still show" is usually a second addon.

**Counters** track events received, numbers drawn, misses, duplicates collapsed, secret amounts,
client refusals, and the active/pooled FontString count. Every early return in the combat path
records *why* it dropped a hit — under the threshold, off-target text off, no nameplate for the
unit, target-of-target, a switched-off category, healing off, animation disabled, filters — and the
dashboard shows the last reason and how often it happened. "Events arrive but nothing is drawn"
now has an answer instead of a guess.

## 🕶️ Text shadow

The client's own shadow is a fixed 1 px copy. NameplateSCT draws its own.

| Setting | Range | Default |
| :--- | :--- | :--- |
| Shadow | on / off | **off** |
| Size | 50 – 200 % of the number | 100 % |
| Distance | 0 – 12 px | 1.5 px |
| Angle | 0 – 360° | 315° (down-right) |
| Opacity | 0 – 100 % | 100 % |
| Colour | hex | `000000` |

With the defaults the shadow is the same 1 px black shadow the addon always had — turning it on
changes nothing visually until you move a slider. The shadow is a second text region, so it is
kept in lockstep with the number: it follows the number's size, scale and fade on the same frame,
including the crit / miss / dodge / parry pop. That pop is carried by the number's scale
keyframes (never by a second text-height animation), which is what keeps the two regions
identical instead of drifting a frame or a few pixels apart.

## 🎨 Colours, fonts and icons

🎨 **School colours** — physical, holy, fire, nature, frost, shadow, arcane and the combined
schools, or one colour for everything.

🌕 **White auto-attacks** — melee swings, Auto Shot and wand shots draw white; their crits stay
white too.

🌗 **One ability colour** — everything that is not an auto-attack draws in one colour (yellow by
default), with the school colouring available as an alternative.

💥 **Crit colour on request** — off by default, so a crit keeps the colour of the hit that produced
it. Turn it on for one crit colour across the board.

⚔️ **Misses** — separate miss colours for other units and for you.

🤕 **Your own damage taken** — its own colour and miss colour.

⚕️ **Healing** — a heal colour, an optional heal crit colour, and the heal animations.

🔤 **Fonts** — every font LibSharedMedia provides; unknown names fall back to your client's
default font. Settings text uses the bundled Source Sans 3 (Latin + Cyrillic) and, on
Chinese clients, the bundled WenQuanYi Micro Hei, so every supported language renders completely.
The bundled font is also registered with LibSharedMedia, so it can be picked as the combat
font on any client — including for the localised Miss/Parry/Absorb words.

🏷️ **Icons** — off by default; tick *Show spell icons* to put the spell icon next to the number,
icons only, borderless, scaled, and skinned by Masque if it is installed.

## 🎞️ Animation styles

| Style | Motion |
| :--- | :--- |
| **Vertical Up** | Rises straight up, gathering speed. |
| **Vertical Down** | Falls straight down. |
| **Fountain** | Arcs out and over, then falls back. |
| **Rainfall** | Drifts down from a scatter, with a random start. |
| **Fireworks** | Radiates outward from a configurable radius. |
| **Arc** | Rises and sweeps out to one side, easing to a stop. |
| **Sway** | Rises while drifting out to one side and back to centre. |
| **Wave** | Rises while oscillating through two lateral passes. |
| **Zoom** | Pops in small and zooms to full size while rising. |
| **Bounce** | Bounces in, settles, then rises away. |
| **Drift** | Fades in from below, drifting up. |
| **Shake** | Shakes in place while rising slightly. |
| **Jackpot** | Pops from tiny to full size with a settle. |
| **Classic** | A straight, linear rise, like the classic floating combat text. |
| **ClassicNumbers** | Hits spread into a grid that reflows as more land. |
| **Disabled** | No animation for that hit type. |

Every style uses your **Animation speed** setting for its duration, and the number keeps your
offsets, jitter, alpha, strata, icons and sizing. The Dashboard and the Animations page both
carry a live preview grid looping every style (normal hits, crits, heals and misses in
rotation), and the Animations page's **Travel & Shape** section tunes each style's own travel:
arc sweep, sway and wave widths, fireworks travel and rainfall fall.

## 📍 Where numbers about you are mounted

Numbers about you — damage you take and heals on you — can be mounted in either of two places.

🖥️ **Screen area** — the configured point from screen centre (the Incoming area).

🧍 **Your unit frame** — they rise from your player frame, like the plate text does.

PlateSCT reached the second look by dragging its Incoming area over the frame; here it is a
setting, and the offsets under *On you* still apply in both cases.

## 🚫 Filters

Two lists, one per line.

✨ **Spells** — spell IDs or names. Hide them, or allow only them.

👹 **NPCs** — NPC IDs. Hide them, or allow only them (handy for a boss-only setup).

Both lists are applied on every client; the dashboard's Filters page is the only place to edit
them.

## 🎯 Off-target numbers

"Off-target" is literal: it means **not the unit you currently have targeted** — not "my
target's target". The addon asks the client whether the hit unit is your target, and every unit
that answers "no" is drawn in the off-target style (if the client cannot compare the units, the
number is kept rather than hidden).

A hit that lands on a mob you are not targeting gets its own size, its own opacity, and one
stratum lower so it never covers the target's numbers.

🎭 Give it a completely separate look — **General → Use a separate off-target look**.

🙈 Or switch it off entirely — **General → Show text that is not on your target** — and only ever
see numbers from your current target.

🛡️ Damage *you* take is off by default — **General → Show damage you take** — including when the
client reports it under an alias that points back at you.

The Appearance preview shows both styles side by side, so you can tune them without pulling a mob.

## ❓ FAQ

### Nothing shows up at all

**1.** Is the addon enabled on the character-select screen?

**2.** Does the dashboard show **events received** climbing? If not, your client is not feeding
combat events — check the combat source line.

**3.** Are enemy nameplates enabled? Nameplate mode needs them; screen mode does not.

**4.** Is **Hide Blizzard's own numbers** on? That only affects Blizzard's text, not yours.

### I see numbers twice

Blizzard draws its own nameplate damage text. Turn on **Hide Blizzard's own numbers** (Dashboard
or General) so the two cannot double up.

On the modern clients (`Forever`, `Midnight`) damage and healing text has **no per-category
setting at all** — the client only checks `enableFloatingCombatText`, and the addon turns that
off and then stops the client's combat-text frame from receiving events, so the numbers stop in
the current session rather than after a reload. The per-category switches (avoidance,
block/absorb, DoTs) are turned off too for the classic clients, which do read them.

This client has **no per-category switch below the master**, so the toggle stops *all* of
Blizzard's floating text: damage (pets included), healing, absorbs, misses, gains, auras and
combat-state messages. That is what makes room for the addon's own numbers — including its
healing, which has its own switch, colour and animation, so you do not lose heal text by hiding
Blizzard's.

Turning the setting back off hands your previous values back, and so does turning the addon
itself off. The dashboard check is green only when the client's own frame is actually
unregistered — not because a CVar read "0". If it is still green and numbers remain, the
**No other addon drawing numbers** check names the culprit.

### Numbers are huge / tiny

**Numbers → Font size** sets the base size. The size modifiers (crits, misses, small hits) and the
off-target size multiply it. `Reset page` on Numbers gets you back to the defaults.

### My settings disappeared after switching profile

Settings live in the AceDB **profile**, so each profile has its own. **About → Manage profiles**
switches, copies or resets them.

### Why are some options greyed out?

Options that only the combat log can honour (crit colour, overkill, absorbed amounts, small-hit
scaling, crit animations) are disabled on clients that hide the combat log, and say
*combat log only*. Options whose parent switch is off grey out until it is on.

### Which animation should I pick?

Damage defaults to **Classic**, the straight, calm float of the old floating combat text,
and healing defaults to **Vertical Up**. **Fountain**, **Arc**, **Sway** and **Wave** add
motion if you want more than the rise.

## 🧪 Quality

🧪 **856 offline checks** drive real events through the combat path: event source, secret values,
de-duplication, misses, thresholds, off-target styling, the shadow, the preview, the settings
audit and the window itself.

🔒 **Every setting is proved wired** — each control declares the saved key it owns, and the suite
checks that every key has a control, that each control writes exactly that key, and that the addon
reads every key.

🚫 **No diagnostic suppressions** — iteration uses `lsp_symbols` for navigation and per-file
`lsp_diagnostics` after each Lua edit. The final whole-addon gate is `wowlua_ls check .`, with no
errors or warnings. `luacheck` is not used.

## 💬 Support

💬 **Discord** — questions, setup help and quick answers: <https://discord.gg/xJBnDmv59>

🐞 **Bugs** — if something does not draw, open the dashboard (`/nsct`) first: the checks and
counters usually say why. Include the last drop reason and your client in the report.

## 🗒️ Changelog

Every release, newest first, in [CHANGELOG.md](CHANGELOG.md).

## 📜 License

MIT — see [LICENSE](LICENSE). Bundled Source Sans 3 fonts are under the SIL Open Font License;
the bundled WenQuanYi Micro Hei font is Apache-2.0 (see `Media/Fonts/LICENSE-WenQuanYiMicroHei.txt`).

## 🙏 Credits

Originally based on **Nameplate Scrolling Combat Text** by **mpstark** (CurseForge) /
**justw8** (GitHub). Settings window, restricted-client support and the current maintenance by the
NameplateSCT contributors. Thanks to the Ace3, LibSharedMedia and Masque authors, and to everyone
who reported a bug with a real error log.

💬 **Discord:** <https://discord.gg/xJBnDmv59>

### Attribution and license

📜 **License:** MIT — see [LICENSE](LICENSE). Bundled Source Sans 3 fonts are under the SIL Open
Font License (OFL); the bundled WenQuanYi Micro Hei font is Apache-2.0.

🙏 **Original project (starting reference):** this addon is a derivative of **Nameplate Scrolling
Combat Text**, published on CurseForge by **mpstark** (member: **justw8**), with 3.4M+ downloads:
<https://www.curseforge.com/wow/addons/nameplate-scrolling-combat-text> (issues:
<https://github.com/Justw8/NameplateSCT/issues>). The original is "Proudly open-source under the
MIT License."

❤️ **Please retain this attribution and the CurseForge link when redistributing or forking.**

### What this build adds on top of the original

WoW Forever (Camelot, interface 16001, PTR 16002) and restricted-client support via
`UNIT_COMBAT`, with secret-value handling — amounts passed by identity, no arithmetic,
comparison or caching.

A custom `/nsct` settings window (1200×800, searchable, live counters) over an AceDB profile
schema, with a legacy AceConfig panel kept as fallback.

Player-only attribution for restricted clients (damage, misses, AoE, DoTs, pet targets), per-kind
hit switches, healing with its own colour and animation, and colour applied as a FontString
property instead of inline `|Cff` codes.

Blizzard floating combat text suppression across all `floatingCombatText*` CVars, verified
against the client's own frame rather than our CVar write.

Screen mode (outgoing/incoming areas), personal-anchor mounting to the unit frame, custom text
shadow, off-target styling, spell icons (Masque-skinned), filters and profiles.

Four extra animation styles — Arc, Sway, Wave and Classic — on top of the original set.

A two-gate offline verification suite: `wowlua_ls` for WoW-aware diagnostics and an 856-check
Lua 5.1 runtime harness. `luacheck` is intentionally not used.

## 🛠️ Development

Use `lsp_symbols` to outline a file and locate code, then call `lsp_diagnostics` immediately after
each edited Lua file. That per-file LSP loop is the fast iteration path; do not repeatedly run the
full `wowlua_ls` scan after every small edit. File outlines include local functions that a
workspace-wide symbol query may miss.

Once the code is stable, run the final gates:

```bash
wowlua_ls check .                          # final whole-addon diagnostics
bash Tests/run.sh                          # 856 runtime checks
```

The addon targets Lua 5.1. Every TOC declares its own interface; the client picks the file. Tests
are a plain Lua harness that stubs the client API, so the whole combat path runs without a game
client.
