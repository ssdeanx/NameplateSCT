# AGENTS.md

Orientation for any agent or automation session working in this repository.

NameplateSCT — a World of Warcraft addon that draws scrolling combat text on nameplates or a
screen area. Version 1.82. Read `CHANGELOG.md` first: its newest entry is the current state.

## 1. Verification workflow (LSP-first)

During implementation, use the language server as the fast inner loop:

1. Call `lsp_symbols` on the target file to get its outline, then read only the relevant ranges.
   File outlines include local functions; a workspace symbol query may not index locals.
2. After each edited Lua file, call `lsp_diagnostics` on that same file immediately.
3. Fix every reported error or warning, or explicitly investigate it, before moving on. Never
   suppress a diagnostic to make the check quiet.
4. Repeat only for files changed in the task. Do **not** run `wowlua_ls check .` after every small
   edit; the full scan is the final whole-addon gate, not the per-file iteration tool.

### Final offline gates (no game client needed)

| Command | Proves | Expected |
| :--- | :--- | :--- |
| `wowlua_ls check .` | final whole-addon diagnostic pass | `No errors or warnings` (13 files, 50 library files skipped) |
| `bash Tests/run.sh` | runtime behaviour | `814 checks, 0 failed` (plus `Tests/harness/classic_client_test.lua`) |

Run both once the code is stable and before claiming a change works. `luacheck` is
intentionally not part of this addon's verification path. If per-file LSP diagnostics and the
final full check disagree, re-check both and investigate the discrepancy; never assume either
silence or a warning is authoritative without tracing it. A red gate is never "done".

## 2. Using wowlua_ls for the final whole-addon gate

Binary: `/home/sam/wowlua-ls/target/release/wowlua_ls` (built from the v0.36.0 source checkout;
that checkout's `.git` is read-only, so `git fetch` fails — it cannot self-update).

Authoritative model for the rules below: `https://tradeskillmaster.github.io/wowlua-ls/` —
`guide/secrets.html`, `guide/nil-safety.html`, `guide/diagnostics.html`,
`reference/annotations.html`, `reference/configuration.html`, `reference/diagnostics.html`.
Read `guide/secrets.html` before touching any combat/aura/health code.

```bash
wowlua_ls check .                 # diagnostics for the whole addon
wowlua_ls profile .               # parse/analysis timings
wowlua_ls test-query ...          # hover / definition / completion at a position
wowlua_ls evaluate <file>         # tree, types and diagnostics for one file
wowlua_ls -h                      # all subcommands
```

`.wowluarc.json` semantics (verified against the server source):

- `library` — scanned for **types**, diagnostics **suppressed**. `["Libs/"]` covers every
  vendored library, including ones added later.
- `ignore` — skipped entirely. Currently `Tests/` (a lua5.1 harness, not game code),
  `Media/`, `.vscode/`, `.dsh-progress/`, `.git/`.
- `flavors` — `retail`, `classic`, `classic_era`, `forever` are the only valid names (they map
  to the WoW install folders). This addon targets all four. Classic Anniversary (TBC 2.5.6,
  interface 20506) is covered by the `classic` family — its TOC is `NameplateSCT_TBC.toc`
  with `## Interface: 20506` only (never add an older interface number).
- `globals.write` — limited to the `SCHOOL_MASK_*` compatibility shim, the only globals the
  addon writes.
- **Do not set `addonRoot`.** A `"."` value silently breaks resolution of the relative
  `library`/`ignore` patterns, so everything including Ace3 gets linted.

## 3. Non-negotiable rules for this addon

1. **Never disable a diagnostic with a comment.** No `---@diagnostic disable`. If the analyzer
   cannot prove a thing, change the code or the contract until it can. Suppressing a
   `secret-*` finding would ship a runtime error.
2. **Combat source is chosen by client family.** Forever (Camelot, interface 16001; the PTR on
   build 1.60.2 uses 16002, and both numbers are listed in the Forever manifests) and
   Midnight are restricted: `UNIT_COMBAT` is the only permitted number source and
   `COMBAT_LOG_EVENT_UNFILTERED` must never drive damage there. Era/TBC/Wrath/MoP use CLEU.
   The restricted-path filter is `attributionMode`: `auto` (default — Balanced solo/5-man,
   Strict in raids via `effectiveAttributionMode`), `strict`, `balanced`, `all`. Manual modes
   always win over raid state; the group answer is cached 1 s and secret-guarded
   (`IsInRaid`/`GetNumGroupMembers` are legacy globals — fall back to `UnitInRaid`).
3. **Secret contract.** The `UNIT_COMBAT` amount is `SecretValue = true`: pass it to
   `FontString:SetText` by identity. No arithmetic, comparison, concatenation or
   `string.format`. `type(x) == "string"` is not a secrecy test. An amount is never cached —
   only the plain, post-guard answer may be.
4. **Client API shapes are fixed** (verified in `/home/sam/wow-ui-source`, `origin/forever`):
   `issecretvalue(value) -> bool`, `canaccessvalue(value) -> bool`, `UnitIsUnit(u1,u2) -> bool`,
   `UnitIsDead(unit) -> bool`, `UnitGUID(unit) -> WOWGUID (nilable)`. Do not invent extra
   returns on the client APIs; extra returns belong to this addon's own helpers and must be
   annotated.
5. **Classic clients ship the secret predicates too** (`origin/classic`, `classic_era`,
   `classic_anniversary` all document them). They are pass-through: they answer "accessible"
   and "not secret" without caring about taint. Do not write "absent on classic" fallbacks —
   they hide the guard from the analyzer and stop it proving the taint contract. The same
   holds for `C_Spell.GetSpellName` / `C_Spell.GetSpellInfo` (documented identically on
   live/classic/era/anniversary/forever). `IsInRaid` and `GetNumGroupMembers` are legacy
   globals documented on none of them but called by Blizzard UI on all five — always call
   them through `pcall` with the documented `UnitInRaid` fallback, never bare.
6. **Make helpers recognized guards instead of suppressing findings.** A helper that tests a
   secret value gets `@secret-guard <param> is-secret` (or `accessible` / `any-secret`) so the
   analyzer narrows through it; a context guard uses `@secret-clears` / `@secret-restriction-guard`
   / `@secret-satisfies`. That is how `isSecretValue` is annotated. Never a `@diagnostic` comment.
7. **Widget secret aspects.** Passing a secret to a widget setter is legal, but the widget's
   aspect becomes secret and its getters then return secrets — the analyzer does *not* flag
   them. `FontString:GetStringHeight` is `SecretWhenAnchoringSecret`, so after writing a secret
   amount the measured height is secret. Read geometry only under `canaccessvalue` and store a
   plain fallback; never feed a measured value into arithmetic (`powSizing`).
8. **The `defaults` table is the settings schema.** Every leaf must be reachable in
   `Options/Settings.lua`, and every key the render path reads must be declared. The harness
   fails if either direction breaks. Changed defaults need a one-time migration in
   `applyDefaultChanges` recorded on the saved variable (`iconDefaultOff`,
   `whiteDefaultOn`, `autoAttribution`, `classicDamageAnims`) — a profile that saved the old
   default never picks the new one up on its own.
9. **Settings live in `db.profile`.** Never reintroduce `db.global`; profiles and
   `AceDBOptions` only work in the profile namespace.
10. **Hot paths never call restricted APIs per frame per number.** Cache the plain answer with
   a short TTL (see `fontStringTargetState` / `fontStringDeadState`).
11. **Versioning:** bump all seven `NameplateSCT*.toc` files and add a `CHANGELOG.md` entry.
   `NameplateSCT_TBC.toc` stays at `## Interface: 20506` (Classic Anniversary). Spell data
   changes go in `Data/Spells.lua`, never back into the main chunk.

## 4. Open items to check next session

- **Single-target channel school mismatch is untested.** The `channelSchoolMisses` branch in
  `isYourDamageOrMiss` (a non-AoE channel refusing a disjoint-school hit without ending the
  channel) has no harness test: the harness's only harmful, non-AoE spell with a resolved
  school is actually an AoE. Either add a harmful single-target spell with a pinned school to
  the harness stubs, or verify the branch in game with a real channel.
- **School check halves on mismatched hits.** If AoE channels should also refuse disjoint-school
  hits on the same plate (today the AoE channel branch attributes them), that is a separate
  change: it must not drop real ticks, and it needs its own tests before shipping.
- **Verify the PTR interface number.** `16002` is inferred from the version scheme (PTR build
  1.60.2); the PTR source tree carries no literal interface number. Confirm on the PTR's TOC
  error screen if one appears.

## 5. File map
| Path | Responsibility |
| :--- | :--- |
| `NameplateSCT.lua` | DB defaults + migration, both combat paths, display, animation loop, filters, legacy AceConfig menu. Top-level locals live in `ANIM_CONST` / `ATTR_CONST` / `attrState` / `swingCarry` tables (155 slots at 1.82), never as loose file locals. |
| `Data/Spells.lua` | spell families, Forever ranks, school bitmasks (`spells.schoolMaskFor`), the delayed-damage family (`spells.DELAYED_DAMAGE_SPELLS`, projectile casts that keep a late window) and multi-hit AoE set. Loaded after `NameplateSCT.lua` on every client; tables resolve unlisted IDs by spell name, and a name miss is cached forever, so stub names before the first lookup in tests. |
| `Options/Widgets.lua` | brand palette `W.C`, painting, text, switch, slider, cycle row, edit box, `W.MultiLineBox` (ScrollFrame-clipped multiline box), scroll page |
| `Options/Settings.lua` | the `/nsct` window: dashboard + pages, all writing `db.profile` |
| `Tests/harness/unit_combat_test.lua` | Forever stubs; drives real events through the registration table |
| `Tests/harness/classic_client_test.lua` | Classic (unrestricted, CLEU) smoke test: load order, subscriptions, settings pages, spell-data nil safety |
| `Media/` | bundled Source Sans 3 fonts (OFL) and UI textures; the logo (`logo.tga`/`logo.png`, must stay 32-bit type-2 TGA) lives at the repo root |
| `Libs/` | vendored Ace3 + LibSharedMedia + LibEasing; declared as a `library` root |

Data flow: event → normalise per source → threshold/filter → text (secret pass-through where
applicable) → `DisplayText` (resolve plate or screen-area anchor) → `Animate` → `OnUpdate`
(cached target/death state, strata only on change).

## 6. Pitfalls that cost real time here

- `Frame:StopMoving` does **not** exist — it is `StopMovingOrSizing`.
- `AceEvent` has no `RegisterUnitEvent`; register unit-filtered events on a plain frame.
- `UnitIsDead` is `AllowedWhenUntainted` and `UnitIsUnit` is `SecretWhenUnitComparisonRestricted`:
  both can raise, and both were called bare inside `OnUpdate`. `UnitIsUnit` also has a
  precondition (`CanCompareUnitTokens`) and returns nothing when it fails — check
  `C_Secrets.CanCompareUnitTokens` first.
- `GetStringHeight` is `SecretWhenAnchoringSecret`: after `SetText(secret)` the height is
  secret, and comparing or dividing it raises. This is the subtlest Forever crash in the addon.
- A JSON `addonRoot` breaks `.wowluarc.json` relative patterns (see §2).
- The game copy at `.../Interface/AddOns/NameplateSCT` is a **separate copy**, not a link, and
  writing there is outside the workspace sandbox. The addon has also been observed *disabled*
  in `AddOns.txt`, which alone produces the "nothing shows up" symptom.
- `LoadAddOn`/`Settings` APIs do not exist on every client: guard with `pcall` rather than
  assuming the retail `Settings` table.
- **Colour is a FontString property, never an inline `|Cff` code.** A secret amount cannot be
  concatenated, so wrapping it both fails the secret contract and leaves the number white on the
  restricted clients — every colour setting silently did nothing until 1.64. Keep the text plain
  and call `FontString:SetTextColor` with plain numbers resolved before the text is written
  (`GetTextColor` / `GetHealColor`).
- `UNIT_COMBAT` carries `flagText` (`CRITICAL`, `CRUSHING`, `GLANCING`, `ABSORB`, `BLOCK`,
  `RESIST`), which is the same string Blizzard's `CombatFeedback_OnCombatEvent` reads. Crit
  colour, crit sizing and crit animations therefore work on Forever; they are not combat-log-only.
- **The main chunk is on Lua 5.1's 200-local ceiling.** Adding three file-level locals in 1.73
  broke loading with `main function has more than 200 local variables` (the harness reports it at
  its first `dofile`). As of 1.82 the main chunk uses 155 top-level local slots (`luac5.1 -l`
  reports `locals (155)` for the main function): animation fallbacks live in `ANIM_CONST`,
  attribution timing/action constants in `ATTR_CONST`, attribution state in `attrState`, spell
  tables on `NameplateSCT.spells` (`Data/Spells.lua`), and swing state in `swingCarry`. New
  file-level state must be folded into one of those tables; a new loose `local` costs a slot for
  the whole chunk. (The earlier "133 slots" figure was from the 1.79 cleanup intent, not the
  binary's count — trust `luac5.1 -l`.)
- `UNIT_COMBAT` carries no attacker, so attribution on the restricted path is made only from plain
  signals: your casts, your auras, threat, and `C_SwingTimer`'s `PLAYER_SWING`. Two rules in
  `isYourDamageOrMiss` are easy to weaken by accident: a strict white hit is admitted only while a
  `PLAYER_SWING` stamp of the matching kind (`swingType`: melee vs Ranged) is pending — the
  attack-speed beat model runs only for a client that never fired that event — Priority 4b admits
  on-hit procs (Windfury, seals) inside the same stamp's window, and the converted-swing check
  refuses the swing a next-swing ability (`NEXT_SWING_ABILITIES`) consumed. A `UNIT_COMBAT` amount
  is secret, so no rule may test it — a zero is prevented structurally, never compared.
- **Forever AoE attribution is school- and plate-aware (1.79).** `UNIT_COMBAT`'s `schoolMask`
  is plain (not secret): AoE casts/channels store `spells.schoolMaskFor(spellID)` and refuse
  readable non-zero disjoint masks with `bit.band` before spending a charge; `schoolMask == 0`
  (misses) and unreadable masks always pass. Single-hit AoEs (not ground, channel, or in
  `AOE_MULTI_HIT_SPELLS`) admit one hit per plate per cast via `entry.plateHits`. Same-school
  simultaneous hits still cannot be split — `amount` is secret and projectile travel varies.
- **Bare multiline `EditBox`es swallow clicks.** Use `W.MultiLineBox` (native `ScrollFrame` +
  `SetScrollChild`, clipped) for any long-block field (Backup, filters, diagnostics popup).
- **Dashboard geometry is measured, not guessed.** Preview cells are 217px + 10px gaps across
  the 898px content width (4 columns × 4 rows); check rows split label/state widths and use
  one-line verdicts; the footer status field is sized to stop before the client label. If a
  label grows (new mode, longer hint), re-measure against `CONTENT_WIDTH` before shipping.
- Blizzard's floating combat text is **not** gated by the per-category CVars on the modern
  clients. `CombatTextTypeInfo` declares `DAMAGE`, `DAMAGE_CRIT`, `SPELL_DAMAGE` and the `HEAL`
  entries with `show = 1` and **no `cvar`**, so writing `floatingCombatTextCombatDamage_v2`
  changes nothing and reading it back proves nothing. The only switch is
  `enableFloatingCombatText`: `CombatText:OnLoad()` (and the settings callback) calls
  `CombatTextUtil.UpdateEventRegistration(frame, GetCVarBool(master))`, so with "0" the frame is
  not registered for `COMBAT_TEXT_UPDATE` and never draws. The addon writes that CVar **and**
  performs the registration call itself (the CVar only lands on the next load). Verify from the
  client — `CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE")` — never from our own write; a
  dashboard that trusts the write is exactly how 1.64 shipped a green check over numbers that
  kept drawing. Source: `origin/forever`, `Interface/AddOns/Blizzard_CombatText/Shared/`.

## 7. Deployment

```bash
rsync -a --exclude .git --exclude Tests --exclude .vscode \
  /home/sam/NameplateSCT/ \
  "/home/sam/Games/batttlenet2/drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/NameplateSCT/"
```

Then `/reload`, and confirm the addon is enabled. The in-game dashboard (`/nsct`) reports the
active combat source, events received and numbers drawn — use it before theorising.

## 8. Durable memory

Mnemon memory space **NameplateSCT** holds the project documents (architecture reference, the
version update record covering 1.56 → 1.58, the Forever restoration write-up) and the durable
facts, including the wowlua-ls secret model and .wowluarc.json semantics. Recall it
before re-deriving the client-family rules or the settings contract.
