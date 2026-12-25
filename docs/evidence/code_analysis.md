# PvZ Fusion 4.2 — Binary & Code Reverse-Engineering Analysis

> **Target (STRICTLY READ-ONLY):** `PC_PVZ-Fusion-4.2` (64-bit Windows Unity IL2CPP build: `GameAssembly.dll`, `PlantsVsZombiesRH.exe`, `PlantsVsZombiesRH_Data\il2cpp_data\Metadata\global-metadata.dat`).
> **Scope:** Phase 0 binary & IL2CPP code extraction covering (1) Plant Stats & Fusion Recipes, (2) Adventure Levels 1–5 Wave Timelines, Spawning & Zombies, (3) Animation Timing, Hit-Flash & Grid/Projectile Ratios, plus an explicit `UNVERIFIED / GAP` ledger.
> **Provenance Rule:** Every claim below distinguishes **direct `GameAssembly.dll` / `global-metadata.dat` binary evidence** from **cross-referenced Unity `data.unity3d` ScriptableObject / AnimationClip evidence** extracted read-only by `@re-assets` ([asset_analysis.md](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/asset_analysis.md)).

---

## 0. Tooling Provenance & Raw Evidence Inventory

### 0.1 Official `morluto/rea` (`npx rea-agents@7.2.0`) Results
We first executed `npx rea-agents@7.2.0` (`il2cpp-extract`, `pe-inspect`, `pe-sections`) against `GameAssembly.dll` (`62,642,176` bytes, x64 PE, `ImageBase = 0x180000000`) and `global-metadata.dat` (magic `0xFAB11BAF`, IL2CPP metadata **v31**):
- [rea_il2cpp_evidence.json](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/rea_il2cpp_evidence.json) (`37.1 MB`) & [rea_ghidra_seeds.json](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/rea_ghidra_seeds.json) (`7.1 MB`): decoded **75 images**, **16,265 types**, **117,715 methods** (`105,955` with native code addresses, `11,760` no-body, `0` unknown), **68,530 fields**, **21,811 string literals**, `MetadataRegistration` VA `0x183193240` (`types_field = 0x183193270`).
- [rea_gameassembly_artifact.json](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/rea_gameassembly_artifact.json) & [rea_gameassembly_sections.json](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/rea_gameassembly_sections.json): PE x64 section map (`il2cpp` code section, `.rdata`, `.data`, `.pdata`).

**Why Supplemental Read-Only Scripts Were Required:** `rea-agents@7.2.0` extracts the full IL2CPP v31 type/method/field/string index and native method VAs, but does not emit IL2CPP v31 field byte offsets (`fieldOffsets`), compressed zigzag enum/field default values (`fieldDefaultValues`), jump-table targets, or annotated x64 disassembly. We built read-only Python + GNU `objdump -d -M intel` scripts under `docs/evidence/raw_code/` that consume `rea_il2cpp_evidence.json` + read-only `GameAssembly.dll` + `global-metadata.dat` to decode exact struct layouts, enums, RIP-relative float constants, IL2CPP string literals, and `CALL` symbols.

### 0.2 Supplemental Read-Only Scripts & Raw Dump Index (`docs/evidence/raw_code/`)

| File | Purpose / Key Evidence Contained |
|---|---|
| [il2cpp_toolkit.py](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/il2cpp_toolkit.py) | Read-only PE/`.pdata` parser, IL2CPP v31 `fieldOffsets` & zigzag `fieldDefaultValues` decoder, and annotated `objdump -d -M intel` wrapper (`CALL` symbols, RIP `f32`, IL2CPP string literals). |
| [type_inventory.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/type_inventory.txt), [targeted_types.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/targeted_types.txt), [core_classes_dump.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/core_classes_dump.txt), [schemas_dump.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/schemas_dump.txt) | Full class/field/method RVA tables for `Plant`, `Zombie`, `Bullet`, `Board`, `BoardSpawner`, `GridSystem`, `MixData`, `CreatePlant`, `Mouse`, `Lawnf`, `PlantDataManager`, `ZombieDataManager`, `InitZombieList`. |
| [enums_fixed.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/enums_fixed.txt), [interesting_strings.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/interesting_strings.txt) | Decoded IL2CPP v31 enums (`PlantType`, `ZombieType`, `BulletType`, `ParticleType`, `SceneType`, `LevelType`, `DamageType`, `BulletMoveWay`, `ZombieKind`, `Plant+DieReason`) and key string literals. |
| [disasm_MixData.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_MixData.txt), [extracted_recipes.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/extracted_recipes.txt) | Full disassembly of `MixData` initializers (`FirstMix`, `InitMixData`, `InitTravel`, `SubInit`, `SpecialPlant`, etc.) and parsed table of **970** `AddRecipe` / `AddOrderedRecipe` call-sites (**961** statically resolved constant-argument recipe calls + **7** loop-registered dynamic-argument calls + **2** internal `AddRecipe -> AddOrderedRecipe` helper calls). |
| [disasm_CreatePlant_PlantData.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_CreatePlant_PlantData.txt), [disasm_fusion_and_plants.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_fusion_and_plants.txt), [disasm_more_fusions.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_more_fusions.txt), [summary_fusions_clean.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/summary_fusions_clean.txt) | `CreatePlant` (`CheckMix`, `SetPlant`, `SetPlantAttributes`, `MixEvent`, `MixFail`), `PlantDataManager.Init`, `Mouse.TryRepairPlant`, and runtime behavior of all priority base & fused plants. |
| [disasm_waves_and_zombies.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_waves_and_zombies.txt), [disasm_board_waves.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_board_waves.txt), [disasm_initzombielist.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_initzombielist.txt), [disasm_board_start_sun_health.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_board_start_sun_health.txt), [disasm_zombie_core.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_zombie_core.txt) | `Board` (`Awake`, `.ctor`, `SetUniqueLevel`, `SunUpdate`, `NewZombieUpdate`, `UpdateZombieHealth`), `BoardSpawner.SummonZombies`, `GameLevel.BoardConfig..ctor`, `WaveManager`, `InitZombieList` (`InitZombie`, `AdvantureZombieTypeSpawn`, `PickZombie`, `AddZombieToList`), `Zombie` (`TakeDamage`, `ApplyDamageCore`, `BodyTakeDamage`, `PlayEatSound`, `AttackPlant`, `AttackEffect`, `UpdateSpeed`, `OnAnimatorMove`, `OnFixedUpdate`), and hybrid zombie classes (`PeaShooterZ`, `CherryShooterZ`, `IronPeaZ`, `BucketNutZ`, `CherryNutZ`). |
| [disasm_flash_grid_bullets.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_flash_grid_bullets.txt), [disasm_micro_verify.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_micro_verify.txt), [sun_and_vfx_verify.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/sun_and_vfx_verify.txt) | `Plant.FlashOnce`/`FlashUpdate`, `Zombie.FlashUpdate`, `FlashEffect`, `Core.GameMaterial.SetBrightness`, `Board.SetBoundaries`, `GridSystem`, `Mouse` / `Lawnf` coordinate transforms, `CreateBullet.SetBullet`, `Bullet` (`InitData`, `RightUpdate`, `RollingUpdate`, `Tick`), `CreatePlant.CreatePlantParticle`, `UIMgr.EnterGame`, `MapData_cs.SceneSettings`. |
| [final_code_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/final_code_summary.txt), [final_gaps_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/final_gaps_summary.txt), [last_4_facts_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/last_4_facts_summary.txt), [disasm_remaining_details.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_remaining_details.txt), [disasm_final_gaps.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_final_gaps.txt), [disasm_last_4_facts.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_last_4_facts.txt) | Consolidated summaries & targeted disassemblies resolving `AdvantureZombieTypeSpawn` jump table (Levels 1–20), recipe symmetry counts, `GameConfig..ctor`, `MixEvent`, `Bullet_*` hit handlers, hybrid zombie behaviors, and `data.unity3d` cross-reference tables. |

### 0.3 Code vs. Asset Data Boundary
- **Stored in `data.unity3d` (ScriptableObjects loaded at runtime):** Base numerical stats for every plant (`PlantDataAsset` loaded via `PlantDataManager.Init` at `RVA 0x774D10` from `Resources/Data/Plants`) and every zombie (`ZombieDataAsset` loaded via `ZombieDataManager.LoadData` at `RVA 0x77AC50` from `Resources/Data/Zombies`), plus Unity `AnimationClip` root-motion curves and event timestamps.
- **Hardcoded in `GameAssembly.dll`:** All **961** statically resolved fusion recipe calls (`970` total `AddRecipe`/`AddOrderedRecipe` call-sites in `MixData`), Adventure Levels 1–20 zombie pools (`InitZombieList.AdvantureZombieTypeSpawn`), wave point budgets & difficulty multipliers (`InitZombieList.InitZombie`, `GameConfig..ctor`), wave timers & HP-depletion trigger formulas (`GameLevel.BoardConfig`, `Board`, `BoardSpawner`), starting sun & sky sun timer (`Board..ctor`, `MapData_cs.SceneSettings`), grid dimensions & world coordinate equations (`GameAPP`, `Lawnf`, `Mouse`, `Board.SetBoundaries`), hit-flash decay math (`Plant`, `Zombie`, `FlashEffect`, `Core.GameMaterial`), projectile speeds & movement rules (`Bullet`), and plant/zombie combat abilities.

---

## 1. Goal 1 — Plant Stats Architecture & Fusion Recipe Table

### 1.1 `PlantDataManager+PlantData` Struct Layout (IL2CPP v31)
Verified in [final_gaps_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/final_gaps_summary.txt) (`TYPE [2367]`) and [disasm_CreatePlant_PlantData.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_CreatePlant_PlantData.txt):
- `+0x10`: `PlantType thePlantType` (`int32`)
- `+0x14`: `float attackInterval`
- `+0x18`: `float produceInterval`
- `+0x1C`: `int32 attackDamage`
- `+0x20`: `int32 maxHealth`
- `+0x24`: `float cd` (card seed-packet recharge seconds)
- `+0x28`: `int32 cost` (sun cost)

Runtime `Plant` instance fields ([final_code_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/final_code_summary.txt), `TYPE [1040]`):
- `+0xFC` `thePlantMaxHealth`, `+0x100` `thePlantHealth`, `+0x104` `theShieldHealth`, `+0x108` `attackDamage`, `+0x10C` `thePlantColumn`, `+0x110` `thePlantRow`, `+0x154` `thePlantAttackInterval`, `+0x158` `thePlantProduceInterval`, `+0x15C` `thePlantSpeed`, `+0x160` `brightness`, `+0x1AC` `thePlantType`, `+0x1B4` `firstParent`, `+0x1B8` `secondParent`, `+0x1E8` `thePlantAttackCountDown`, `+0x1EC` `thePlantProduceCountDown`, `+0x1F0` `attributeCountdown`, `+0x204` `lightCountDown` (hit-flash), `+0x208` `flashCountDown` (pulsing glow).

### 1.2 Fusion Recipe Storage, Lookup Order & Symmetry Rules
Verified in [disasm_MixData.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_MixData.txt), [extracted_recipes.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/extracted_recipes.txt), [final_gaps_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/final_gaps_summary.txt) (Section 3), and [sun_and_vfx_verify.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/sun_and_vfx_verify.txt):
- **Total parsed recipe calls across `MixData`:** **970** total `AddRecipe`/`AddOrderedRecipe` call-sites in [extracted_recipes.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/extracted_recipes.txt) = **961** statically resolved constant-argument recipe calls (`138` `MixData.AddRecipe` symmetric calls inserting both `(a, b) -> result` and `(b, a) -> result`; `823` `MixData.AddOrderedRecipe` directed calls, of which **262** are truly asymmetric/one-way, e.g., `WallNut(3) + TallNut(1027) -> TallNut(1027)`, `Pot(27)+X`, `Pumpkin(24)+X`, and order-dependent pairs like `SeaShroom(19)+PotatoMine(4) -> SeaMine_water(1340)` vs. `PotatoMine(4)+SeaShroom(19) -> SeaMine_land(1339)`) + **7** loop-registered item/recipe calls with non-constant registers + **2** internal helper calls inside `MixData.AddRecipe` (`0x1805152a1`, `0x1805152bf`).
- **Exact Runtime Lookup Order (`CreatePlant.CheckMix` `RVA 0x455830` at `VA 0x180455ef8..0x180455f03`):**
  Calls `MixData.TryGetMix(ecx = existingBasePlant.thePlantType, edx = placedCatalystType, r8 = out result, ...)`.
  Therefore, for every `AddOrderedRecipe(A, B, Result)`, **`A` = existing plant on tile** and **`B` = newly placed card/plant**.
- **All 13 Base-5 × Base-5 early recipes (all 10 cross-pairs + 3 self-pairs) are 100% SYMMETRIC** (`MixData.AddRecipe` in `MixData.FirstMix`, `RVA 0x5152D0..0x51AD48`).

### 1.3 Verified Early-Game Fusion Recipe Table (All 13 Base-5×Base-5 + Key Tier-2 / Upgrade Recipes)

| # | Base (`PlantType` ID) | Catalyst (`PlantType` ID) | Result (`PlantType` ID) | Order / Symmetry | `MixData` Method & Exact VA (`GameAssembly.dll`) | Tier (`Lawnf`) |
|---:|---|---|---|---|---|---|
| 1 | `Peashooter (0)` | `SunFlower (1)` | **`PeaSunFlower (1000)`** | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a374` | Tier-1 (`IsSecondPlant`) |
| 2 | `Peashooter (0)` | `CherryBomb (2)` | **`Cherryshooter (1001)`** | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a389` (dup `0x18051a4af`) | Tier-1 (`IsSecondPlant`) |
| 3 | `Peashooter (0)` | `WallNut (3)` | **`PeaNut (1004)`** *(C# `NutShooter`)* | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a3ce` | Tier-1 (`IsSecondPlant`) |
| 4 | `Peashooter (0)` | `PotatoMine (4)` | **`PeaMine (1007)`** | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a413` | Tier-1 (`IsSecondPlant`) |
| 5 | `SunFlower (1)` | `CherryBomb (2)` | **`SunBomb (1002)`** | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a3a1` | Tier-1 (`IsSecondPlant`) |
| 6 | `SunFlower (1)` | `WallNut (3)` | **`SunNut (1006)`** | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a3fe` | Tier-1 (`IsSecondPlant`) |
| 7 | `SunFlower (1)` | `PotatoMine (4)` | **`SunMine (1009)`** | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a50f` | Tier-1 (`IsSecondPlant`) |
| 8 | `CherryBomb (2)` | `WallNut (3)` | **`CherryNut (1003)`** | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a3b9` | Tier-1 (`IsSecondPlant`) |
| 9 | `CherryBomb (2)` | `PotatoMine (4)` | **`CherryMine (1162)`** | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a347` | Tier-1 (`IsSecondPlant`) |
| 10 | `WallNut (3)` | `PotatoMine (4)` | **`PotatoNut (1010)`** | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a527` | Tier-1 (`IsSecondPlant`) |
| 11 | `Peashooter (0)` | `Peashooter (0)` | **`DoubleShooter (1030)`** *(Repeater)* | Self (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a20c` | Tier-1 / Classic |
| 12 | `SunFlower (1)` | `SunFlower (1)` | **`TwinFlower (1033)`** | Self (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a1e5` | Tier-1 / Classic |
| 13 | `WallNut (3)` | `WallNut (3)` | **`BigWallNut (255)`** *(Giant Wall-nut)* | Self (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a1d0` | Tier-1 / Classic |
| 14 | `Cherryshooter (1001)` | `CherryBomb (2)` | **`SuperCherryShooter (1005)`** | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a3e6` | Tier-2 (`IsSuperPlant`) |
| 15 | `Peashooter (0)` | `Cherryshooter (1001)` | **`DoubleCherry (1008)`** *(also `1030+2`)* | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a428`, `0x18051a4c7` | Tier-2 |
| 16 | `Peashooter (0)` | `DoubleCherry (1008)` | **`CherrySplit (1108)`** *(also `1030+1001`)* | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a43d`, `0x18051a46a` | Tier-2 |
| 17 | `Peashooter (0)` | `CherrySplit (1108)` | **`CherryGatling (1017)`** *(also `1030+1008`)* | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a452`, `0x18051a482` | Tier-2 |
| 18 | `Peashooter (0)` | `DoubleShooter (1030)` | **`SplitPea (1090)`** | Symmetric (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a221` | Tier-2 |
| 19 | `DoubleShooter (1030)` | `DoubleShooter (1030)` | **`GatlingPea (1032)`** | Self (`AddRecipe`) | `MixData.FirstMix` @ `0x18051a24b` | Tier-2 |
| 20 | `SunNut (1006)` | `WallNut (3)` | **`SuperSunNut (905)`** | Both orders (`AddOrderedRecipe` pair) | `MixData.InitTravel` @ `0x18051cfce`, `0x18051cfe6` | Ultimate (`IsUltiPlant`) |
| 21 | `WallNut (3)` | `TallNut (1027)` | **`TallNut (1027)`** | **ONE-WAY** (`3` on tile, `1027` placed) | `MixData.InitMixData` @ `0x18051c0ed`; `SpecialPlant` @ `0x18051e685` | Classic / Upgrade |

*(Tier predicate verification from [disasm_remaining_details.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_remaining_details.txt): `Lawnf.IsBasicPlant` `RVA 0x8C72C0` checks static HashSet; `Lawnf.IsSecondPlant` `RVA 0x8C7380` returns `!IsSuperPlant && !IsUltiPlant && !IsBasicPlant`; `Lawnf.IsSuperPlant` `RVA 0x8C7420` tests bitmask `0x200101` at `plantType - 0x3ED [1005]` → explicitly includes `SuperCherryShooter(1005)`; `Lawnf.IsUltiPlant` `RVA 0x8C75A0` matches `900..999` excluding `912, 918` → explicitly includes `SuperSunNut(905)`.)*

### 1.4 Fusion Execution Rules: HP Inheritance, Catalyst Events, VFX & Repair
Verified in [disasm_CreatePlant_PlantData.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_CreatePlant_PlantData.txt), [disasm_final_gaps.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_final_gaps.txt), [disasm_micro_verify.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_micro_verify.txt), and [summary_fusions_clean.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/summary_fusions_clean.txt):
1. **HP Inheritance / Full Heal on Fusion (`CreatePlant.CheckMix` `RVA 0x455830` → `CreatePlant.SetPlant` `RVA 0x45BF60`):**
   - `CheckMix` destroys the existing base plant with `Plant+DieReason.ByMix (2)`, then calls `SetPlant` to instantiate the fused plant fresh from `PlantDataManager`.
   - `SetPlant` sets `thePlantMaxHealth = data.maxHealth` and **`thePlantHealth = thePlantMaxHealth`** (100% **FULL HEAL**, regardless of how damaged the base plant was!). `Plant.OnMix` (`RVA 0x3F79A0`) is an empty no-op stub.
   - `SetPlant` stores parent lineage in `plant.firstParent (+0x1B4)` and `plant.secondParent (+0x1B8)`.
2. **Potato Mine Arm-Timer Inheritance (`CreatePlant.CheckMix` `RVA 0x455830`):**
   - When fusing onto an existing `PotatoMine`, `CheckMix` copies its remaining `attributeCountdown (+0x1F0)` onto the new fused mine, clamping `0.0f` up to `0.5f` so it arms cleanly.
3. **Catalyst Instant-Effect `CreatePlant.MixEvent` (`RVA 0x459470`, [disasm_final_gaps.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_final_gaps.txt)):**
   - **Catalyst `CherryBomb (2)`:** Fires an immediate **`BoardAction.CreateCherryExplode(pos + (0, 0.5), row, ..., damage = 1800 [0x708])`** at `0x1804599ec`! *(Exception checked at `0x18045783c` in `CheckMix`: skipped when the fused result itself is an excluded instant-bomb like `SunBomb (1002)` so it doesn't double-explode before its `Bomb` animation plays.)*
   - **Catalyst `IceShroom (10)`:** Triggers `CreateFreeze(duration = 4.0f)`.
   - **Catalyst `DoomShroom (11)`:** Triggers `SetDoom(damage = 1800, ParticleType.Doom = 25)`.
   - **Catalyst `Jalapeno (16)`:** Triggers `CreateFireLine(damage = 1800)`.
   - **Catalyst `SnowBomb (40)`:** Spawns 12 radial projectiles (`30°` steps) + `ParticleType.IceBallExplode (85)` (`0x18045993b`).
4. **Planting / Fusion Particle (`CreatePlant.SetPlant` `0x18045d605` → `CreatePlant.CreatePlantParticle` `RVA 0x457A70`, [disasm_micro_verify.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_micro_verify.txt)):**
   - Queries `GridSystem.GetBoxType(col, row)` (`RVA 0x478C30`): spawns **`ParticleType.Dirt (1)`** on land (`0x180457b38`), **`ParticleType.WaterSplats (32 / 0x20)`** on water (`0x180457bef`), and **`ParticleType.LavaSplats (134 / 0x86)`** on lava (`0x180457c50`). *(See Section 4 Gap #2 regarding `WhiteBombCloud (172)` / `BombCloud_white (167)`.)*
5. **Defensive Repair Rule (`Mouse.TryToSetPlantByCard` `RVA 0x7A3B60` → `Mouse.TryRepairPlant` `RVA 0x7A28B0`, [summary_fusions_clean.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/summary_fusions_clean.txt)):**
   - `TryRepairPlant` specifically handles **Pumpkins** (`card == Pumpkin (24 / 0x18)` & `TypeMgr.IsPumpkin` `RVA 0x95A700`): restores HP to `thePlantMaxHealth` if `thePlantHealth < (2 * thePlantMaxHealth) / 3`.
   - Placing a `WallNut (3)` onto an existing `WallNut (3)` does **NOT** run `TryRepairPlant` — it resolves as a **fusion** into `BigWallNut (255)` (or `WallNut (3) + TallNut (1027) -> TallNut (1027)`), which triggers full-heal via `SetPlant`.

### 1.5 Priority Plant & Fusion Stats + Verified Binary Combat Mechanics

*(Numeric `cost / cd / maxHealth / attackInterval / produceInterval / attackDamage` cross-referenced from `@re-assets` `decoded_plant_data_assets.json` in `data.unity3d` — verified identically in [final_gaps_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/final_gaps_summary.txt) Section 5. All runtime mechanics, projectiles, timers, crack stages, and AoE radii below are directly disassembled from `GameAssembly.dll`.)*

| Plant (`PlantType` ID) | Cost | CD (s) | Max HP | Atk Int (s) | Prod Int (s) | Dmg | Binary-Verified Runtime Mechanics (`GameAssembly.dll` RVAs) |
|---|---:|---:|---:|---:|---:|---:|---|
| **Peashooter (`0`)** | 100 | 7.5 | 300 | 1.50 | 0 | 20 | `PeaShooter.Shoot1` (`0x64B210`): spawns `Bullet_pea (0)` (`MoveRight = 0`, `6.0 u/s`). |
| **SunFlower (`1`)** | 50 | 7.5 | 300 | 0 | 25.0 | 0 | `Producer.ProducerUpdate` (`0x621280`): initial CD `Random(4.0, 7.0)s` (`0x45AD40`), resets `produceInterval * Random(0.95, 1.05)`, glows via `SunBright()`, `Invoke("ProduceSun", 0.5f)` → spawns 25 sun. |
| **CherryBomb (`2`)** | 150 | 50.0 | 300 | 0 | 0 | 1800 | `CherryBomb.Start` (`0x4EAA60`) plays `"Bomb"`; `CherryBomb.Bomb` (`0x4EA880`) calls `BoardAction.CreateCherryExplode(pos+(0,0.5), dmg=attackDamage=1800)` (3×3 area). |
| **WallNut (`3`)** | 50 | 30.0 | 4000 | 0 | 0 | 0 | `WallNut.ReplaceSprite` (`0x5B2CE0`): 3 visual stages toggled at `HP >= 2/3` (`child 0`), `1/3 <= HP < 2/3` (`child 1`), `HP < 1/3` (`child 2`). |
| **PotatoMine (`4`)** | 25 | 30.0 | 300 | 0 | 0 | 1800 | `PotatoMine.Awake` (`0x5244A0`): arms in **`Random(14.0f, 16.0f)s`** (`+0.8333s` rise anim = 14.8–16.8s); `PotatoUpdate` (`0x524B70`) sets `"rise"` trigger; `Explode` (`0x524560`) spawns `ParticleType.PotaoExplode (8)`, sound `0x2f`, shake `0.15f`. |
| **PeaSunFlower (`1000`)** | 150 | 7.5 | 300 | 1.50 | 25.0 | 30 | `PeaSunFlower.Shoot1` (`0x522E40`): fires **`Bullet_smallSun (8)`** (`Bullet_smallSun.HitZombie` `0x436B10`: on every 3rd hit counter `[+0xb0] == 3` spawns `coinType=13 [0xd]` [5 sun], particle `Splat_sun=84`). Also produces sun via `PeaSunProduceUpdate` (`0x522C40`): resets to `produceInterval + RandomInt(-2, 3)` (`23..27s`), `Invoke("ProduceSun", 0.5f)`. |
| **Cherryshooter (`1001`)** | 250 | 50.0 | 300 | 1.50 | 0 | 40 | `GetBulletType` (`0x3FE170`) → **`Bullet_cherry (1)`**. `Bullet_cherry.HitZombie` (`0xB9E710`): charges `TimeBomb`, particle `GreenCherrySplat (10)`, calls `Bullet.Die` (with Adventure upgrade `(3,2)`, 1/6 chance to trigger `5×` `CreateCherryExplode`). |
| **SunBomb (`1002`)** | 200 | 50.0 | 300 | 0 | 0 | 1800 | `SunBomb.Bomb` (`0x539440`): calls `CreateCherryExplode(pos+(0,0.5), isSunBomb=1, dmg=1800)` (turns killed zombies into sun drops); triggers on `"Bomb"` and `OnCrash`. |
| **CherryNut (`1003`)** | 200 | 50.0 | 4000 | 0 | 0 | 0 *(1800 death)* | Wall-nut 3-stage cracks + `CherryNut.DieEvent` (`0x5133C0`): triggers **`CreateCherryExplode(pos+(0,0.5), dmg=1800 [0x708])`**, shake `0.15f`, sound `0x28`. Bite emits `CherryNutPartical (6)`. |
| **PeaNut (`1004`)** *(C# `NutShooter`)* | 150 | 30.0 | 4000 | 1.50 | 0 | 20 | `NutShooter.Shoot1` (`0x647E00`): fires **`Bullet_nut (2)`** with `BulletMoveWay.PeaNut (10)` (`SetPenetrationTime` `0x42CD00`: **`int.MaxValue`** infinite pierce; `HitZombie` `0x42CBB0` spawns `NutSplat (7)`, never calls `Bullet.Die`; `Bullet.RollingUpdate` `0xB72D50`: drops under gravity at `0.4 * 6.0 = 2.4 u/s = 1.778 cells/s`, rolls at `groundY + 0.2f`). 3-stage cracks `<2/3`, `<1/3` (`0x647B40`). |
| **SuperCherryShooter (`1005`)** | 400 | 50.0 | 300 | 3.00 | 0 | 300 | `SuperCherryShooter.Shoot1` (`0x65C6A0`): fires **`Bullet_superCherry (3)`** (`HitZombie` `0x440BB0`: `CreateCherryExplode` + `BombCherry.Explode` + `Bullet.Die`). Immune to `DamageType.CherryExplode (15)` (`0x65C810`). |
| **SunNut (`1006`)** | 100 | 30.0 | 4000 | 0 | 15.0 | 0 | `SunNut.ReplaceSprite` (`0x539EC0`) & `DieEvent` (`0x539D60`): 3-stage cracks `<2/3` & `<1/3` HP, drops bonus sun at each crack threshold and upon death, plus periodic sun (`15.0s`). |
| **PeaMine (`1007`)** | 125 | 30.0 | 300 | 1.50 *(0.5–1.5)* | 0 | 30 | `PeaMine.AnimShoot` (`0x64A940`): fires **`Bullet_potato (7)`**; `SetInterval` (`0x64AD10`) dynamically scales `attackInterval` from `1.5f` down to `0.5f` as zombie approaches; `DieEvent` (`0x64AB20`) & `BombEffect` (`0x64AAA0`) fire radial burst (`BulletMoveWay.Free=5`) + `AoeDamage.SmallBombPotato(radius=1.0f, dmg=attackDamage*60=1800)`. |
| **SunMine (`1009`)** | 75 | 30.0 | 300 | 0 | 15.0 | 1800 | `SunMine` (`0x5399B0`): inherits `PotatoMine` arming/explode (`1800` dmg) + produces sun every `produceInterval + RandomInt(-2, 3)` (`0.5s` glow), drops 2 sun coins on death. |
| **PotatoNut (`1010`)** | 75 | 30.0 | 4000 | 0 | 0 | 0 *(500/500/1800)* | `PotatoNut.ReplaceSprite` (`0x524F90`) & `Explode` (`0x524DD0`) & `DieEvent` (`0x524DC0`): triggers **`SmallBombPotato(radius=1.0f, dmg=500 [0x1f4])`** at `<2/3` HP and `<1/3` HP, and **`dmg=1800 [0x708]`** on death (`PotaoExplode=8`, shake `0.15f`). `Tick` (`0x5253B0`) speeds up blink flash (`1.0f` vs `5.0f`) as HP approaches `3000/2667/2000/1333/500`. |
| **CherryMine (`1162`)** | 175 | 50.0 | 300 | 0 | 0 | 0 *(1800 + 3×3 mines)* | `CherryMine.ExplodeOnContact` (`0x5413D0`): `SmallBombPotato(radius=1.0f, dmg=1800)`, `PotaoExplode (8)`, shake `0.15f`, **and plants `PotatoMine (4)` on all valid 3×3 surrounding tiles with `AttributeCountdown = 5.0f`s**. |
| **DoubleShooter (`1030`)** | 200 | 7.5 | 300 | 1.50 | 0 | 20 | Classic Repeater (`0+0`): fires 2 peas per `1.50s` cycle. |
| **TwinFlower (`1033`)** | 100 | 7.5 | 300 | 0 | 20.0 | 0 | Classic Twin Sunflower (`1+1`): produces twin sun every `20.0s`. |
| **BigWallNut (`255`)** | 100 | 30.0 | 4000 | 0 | 0 | 600 | Giant Wall-nut (`3+3`): `4000` HP, `600` roll/impact damage. |

*(Supplemental bullet check: `Bullet_potato_explode.HitZombie` `RVA 0x431050` in [summary_fusions_clean.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/summary_fusions_clean.txt) calls `AoeDamage.MidBomb(radius=1.5f, dmg=bullet.damage)` + `ParticleType.PotaoExplode (8)` + `Bullet.Die`.)*

---

## 2. Goal 2 — Adventure Levels 1–5 Waves, Spawning, Escalation & Zombies

### 2.1 Starting Sun & Sky Sun Economy
Verified in [disasm_board_start_sun_health.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_board_start_sun_health.txt), [disasm_micro_verify.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_micro_verify.txt), and [disasm_final_gaps.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_final_gaps.txt):
- **Board Creation (`UIMgr.EnterGame` `RVA 0x95CB00` at `VA 0x18095d049..0x18095d0af`):** Instantiates `new GameObject("Board")` and attaches `Board` via `AddComponent<Board>()` (not a serialized prefab), so **`Board..ctor` (`RVA 0x490E70`)** sets every default field directly:
  - **`theSun (+0x110) = 500` (`0x1F4`)** (`VA 0x18049131c`)
  - **`maxSun (+0x100) = 50000` (`0xC350`)** (`VA 0x1804912f4`, matching `DetailStrings.json`; `maxMoney (+0x104) = 99999 [0x1869F]` at `VA 0x1804912fe`)
  - `theFallingSunCountDown (+0x2A8) = 7.5f` (`0x40F00000`)
  - `timeUntilNextWave (+0x18C) = 15.0f` (`0x41700000`)
- **Adventure Levels 1–5 (Day, `SceneType.Day = 0`, `LevelType.Advanture = 0`):**
  - `MapData_cs.SceneSettings` (`RVA 0x8E6930`) switches on `sceneType - 1` (`0x1808e6aa4..0x1808e6aaa`), skipping `SceneType.Day (0)` completely (Night `SceneType=1` overrides `theSun = 150 [0x96]`; Roof `SceneType=4` overrides `theSun = 300 [0x12C]`).
  - Neither `Board.SetUniqueLevel` (`RVA 0x48B850`, Advanture branch at `0x18048d8ea`) nor `AdvantureManager.OnBoardStart` (`RVA 0x871090`) reduces `theSun` for Classic Adventure Lv 1–5.
  - **Verified Conclusion:** **PvZ Fusion 4.2 Adventure Levels 1–5 start with `500` sun** (intentional PvZ Fusion design vs. vanilla PvZ1's `50` sun, letting players fuse immediately on Wave 1).
- **Sky Sun Cadence (`Board.SunUpdate` `RVA 0x48ED50` at `VA 0x18048f200`):**
  - Drops 1 normal sun (`coinType = 0`, value `25` sun) every **`7.5f` seconds** (`theFallingSunCountDown = 7.5f`), spawning at random column `RandomInt(3, 9)` (cols 3–8).

### 2.2 Wave Counts & Exact Adventure Levels 1–9 Zombie Spawn Pools
1. **Wave Counts (`WaveManager.InitAdvWave` `RVA 0x961520` & `WaveManager.GetNewAdvantureMaxWave` `RVA 0x9614B0`, [disasm_waves_and_zombies.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_waves_and_zombies.txt)):**
   - **Classic Adventure (`LevelType.Advanture = 0`, `advantureZhouMu <= 1`):**
     - **Levels 1–3:** **`10` waves** (1 Flag/Huge wave at Wave 10)
     - **Levels 4–6:** **`20` waves** (2 Flag/Huge waves at Waves 10 & 20)
     - **Levels 7–9:** **`30` waves** (3 Flag/Huge waves at Waves 10, 20 & 30)
     - *(NG+ `advantureZhouMu > 1` adds `+10` waves.)*
   - **New Adventure (`LevelType.NewAdvanture = 8`):** Lv 1–2 = `10` waves, Lv 3–4 = `20` waves, Lv 5–6 = `30` waves, Lv 7–9 = `40` waves.

2. **Exact Adventure Zombie Pools (`InitZombieList.AdvantureZombieTypeSpawn` `RVA 0x8A8650`, jump table `RVA 0x8AAD60`, decoded in [final_code_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/final_code_summary.txt) Section 2):**

| Adv Level | Max Waves (Classic) | Flag Waves | Exact Allowed `ZombieType` Pool (`GameAssembly.dll` VA) | First Appearance / Fusion Hybrid Note |
|---:|---:|---|---|---|
| **Lv 1** | 10 | W10 | `NormalZombie (0)` (`0x1808a86c9`) | Basic only (+ `FlagZombie (1)` on W10) |
| **Lv 2** | 10 | W10 | `NormalZombie (0)`, `ConeZombie (2)` (`0x1808a8725`) | Introduces Conehead |
| **Lv 3** | 10 | W10 | `NormalZombie (0)`, `ConeZombie (2)`, `BucketZombie (4)` (`0x1808a8764`) | Introduces Buckethead |
| **Lv 4** | 20 | W10, W20 | `NormalZombie (0)`, `ConeZombie (2)`, `PolevaulterZombie (3)` (`0x1808a8802`) | Introduces Pole Vaulter (no Bucket) |
| **Lv 5** | 20 | W10, W20 | `NormalZombie (0)`, `ConeZombie (2)`, `BucketZombie (4)`, **`PeaShooterZombie (100)`** (`0x1808a8868`) | **First PvZ Fusion hybrid zombie (`ZombieKind.Plant`)!** |
| **Lv 6** | 20 | W10, W20 | `NormalZombie (0)`, `ConeZombie (2)`, `BucketZombie (4)`, `DollDiamond (21)` (`0x1808a8932`) | Introduces `DollDiamond` (Elite) |
| **Lv 7** | 30 | W10, W20, W30 | `NormalZombie (0)`, `ConeZombie (2)`, `BucketZombie (4)`, `DollDiamond (21)`, **`CherryPaperZombie (104)`** (`0x1808a89fc`) | Fusion Elite Newspaper |
| **Lv 8** | 30 | W10, W20, W30 | **`BucketNutZombie (106)`**, `BucketZombie (4)`, **`IronPeaZombie (108)`**, `DoorZombie (8)` (`0x1808a8af2`) | Heavy Fusion Armored & Shooter Wave |
| **Lv 9** | 30 | W10, W20, W30 | `Normal (0)`, `Cone (2)`, `Polevaulter (3)`, `Bucket (4)`, `DollDiamond (21)`, **`CherryPaper (104)`**, **`BucketNut (106)`**, **`CherryNut (107)`** (`0x1808a8bbf`) | Day Boss / Full Hybrid Roster |

### 2.3 Wave Point Budget, Difficulty Multipliers & Weighted Selection
Verified in [disasm_initzombielist.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_initzombielist.txt), [disasm_last_4_facts.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_last_4_facts.txt), and [last_4_facts_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/last_4_facts_summary.txt) (Section 7):
- **Default Difficulty (`GameConfig..ctor` `RVA 0x88EBF0` at `VA 0x18088ecb9`):** **`difficulty = 2`** (Normal).
- **Difficulty → `InitZombieList.multiplier` (`InitZombieList.InitZombie` `RVA 0x8B5A00`):**
  - `difficulty == 0` → `multiplier = 1`
  - `difficulty == 1` → `multiplier = 3`
  - **`difficulty == 2` (Default) → `multiplier = 5`**
  - `difficulty == 3` → `multiplier = 7`
  - `difficulty >= 4` → `multiplier = 10`
- **Exact Per-Wave Point Budget Formula (`VA 0x1808b6200..0x1808b64d8`, for `wave = 1..theMaxWave`):**
  1. `zombiePoint = wave * multiplier` (scaled by `boardConfig.zombieCountMultiplier` when non-zero; default `1.0`).
  2. Standard Adventure (`!isDifficult`): **`zombiePoint = max(1, zombiePoint / 3)`** (signed integer division `0x55555556` at `0x1808b62cb..0x1808b62dc`). If `isDifficult`: `zombiePoint *= 2`.
  3. **Huge / Flag Wave (`wave % 10 == 0` at `0x1808b6319..0x1808b64d8`):**
     - Guarantees **`FlagZombie (1)`** (`AddZombieToList(1, wave)` at `0x1808b635d`).
     - **Doubles the wave budget (`zombiePoint *= 2` at `0x1808b64cf`)** AFTER the `/3` step!
     - Calls `InitZombieList.UltimateBoss(wave)` (`0x1808b64d8`).
  4. **Concrete Point Budgets (Default `difficulty = 2`, `multiplier = 5`, `!isDifficult`):**
     - Waves 1–9: **`1, 3, 5, 6, 8, 10, 11, 13, 15`** points
     - **Wave 10 (Huge):** `FlagZombie(1)` + **`32` points** (`floor(50/3) = 16`, `×2 = 32`)
     - Waves 11–19: **`18, 20, 21, 23, 25, 26, 28, 30, 31`** points
     - **Wave 20 (Huge):** `FlagZombie(1)` + **`66` points** (`floor(100/3) = 33`, `×2 = 66`)
- **Weighted Selection, Point Cost & Caps (`InitZombieList.PickZombie` `RVA 0x8B7830`, `GetPoint` `RVA 0x8B4DA0`, `AddZombieToList` `RVA 0x8A82D0`):**
  - `PickZombie` sums `ZombieData.summonWeight (+0x2C)` over eligible pool zombies and rolls `Random.Range(0, totalWeight)`.
  - Each spawned zombie deducts `cost = ZombieData.summonLevel (+0x28)` (fallback `1`). If `cost > remaining zombiePoint` in Adventure, falls back to `NormalZombie (0)` (cost `1`).
  - **Per-wave hard zombie count cap (`0x1808a84a7`):** **`50`** (`0x32`) on standard 5×9/6×9 maps (`75` on `isBigMap`, `100` on `SuperDay`/`SuperPool`).
  - **Final wave guarantee:** On `wave == theMaxWave`, guarantees at least one of every non-leader zombie type in `zombieTypeList`.

### 2.4 Dynamic Wave-Advancement Timers & Remaining-HP Trigger Rules
Verified in `GameLevel.BoardConfig..ctor` (`RVA 0xA19BB0`), `Board..ctor` (`RVA 0x490E70`), `Board.NewZombieUpdate` (`RVA 0x4844B0`), `Board.UpdateZombieHealth` (`RVA 0x490280`), and `BoardSpawner.SummonZombies` (`RVA 0x4AADF0`) ([disasm_board_waves.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_board_waves.txt), [disasm_board_start_sun_health.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_board_start_sun_health.txt)):

| Parameter | Field (`Offset`) | Exact Value | Source Method / VA | Runtime Behavior |
|---|---|---:|---|---|
| First Wave Delay | `BoardConfig.firstWaveArrivedTimer (+0x3C)` / `Board.timeUntilNextWave (+0x18C)` | **`15.0f` s** | `BoardConfig..ctor` `0xA19BB0`; `Board..ctor` `0x490E70` | Countdown from board start to Wave 1 spawn. |
| Wave Max Interval | `BoardConfig.waveInterval (+0x38)` | **`30.0f` s** | `BoardConfig..ctor` `0xA19BB0` | `timeUntilNextWave` resets to `30.0f` after each wave spawns. |
| Min Elapsed Hold | `BoardConfig.holdTimer (+0x48)` | **`4.2f` s** | `BoardConfig..ctor` `0xA19BB0`; `NewZombieUpdate` `0x4844B0` | Early HP-depletion advance cannot fire until `holdOnTime >= 4.2f`s after wave spawn. |
| Early-Advance Clamp | `BoardConfig.holdTimer2 (+0x4C)` | **`1.8f` s** | `BoardConfig..ctor` `0xA19BB0`; `NewZombieUpdate` `0x4844B0` | Once `zombieCurrentWaveHealth <= zombieSpawnHealth` (and `holdOnTime >= 4.2s`), `timeUntilNextWave` is clamped to `min(timeUntilNextWave, 1.8f)`. |
| Huge Wave Warning | `BoardConfig.holdTimer3 (+0x50)` / `Board.hugeWaveCountDown (+0x2AC)` | **`5.0f` s** | `BoardConfig..ctor` `0xA19BB0`; `NewZombieUpdate` `0x4844B0` | When `(theWave + 1) % 10 == 0` and timer expires, displays `HugeWavePrefab` (sound `0x23`) and waits **`5.0f`s** before spawning the Huge Wave (+ `FinalWavePrefab` on `theWave == theMaxWave`). |
| Wave HP Weighting | `Board.zombieTotalHealth (+0x16C)` & `zombieCurrentWaveHealth (+0x170)` | **`body + arm1 + 0.2 * arm2`** | `SummonZombies` `0x1804ab608..0x1804ab62d`; `UpdateZombieHealth` `0x490280` | Calls `Zombie.get_CurrentFirstHealth` (`0x74B9E0` = `theHealth + theFirstArmorHealth`) `+ 0.2f * theSecondArmorHealth`. |
| Normal Wave Trigger | `Board.zombieSpawnHealth (+0x174)` | **`totalHP * Random(0.40f, 0.65f)`** | `SummonZombies` `0x1804ab66e..0x1804ab68e` | Advances early once **35%–60%** of wave weighted HP is dealt (leaving 40%–65%). *(In `isEndless` `[+0x260]`, fixed `0.35f`.)* |
| Pre-Huge Wave Trigger | `Board.zombieSpawnHealth (+0x174)` | **`0.0f`** | `SummonZombies` `0x1804ab66c..0x1804ab690` | When `(wave + 1) % 10 == 0` (e.g., Wave 9, 19), must kill 100% of current wave or wait full `30.0f`s. |
| Spawn X & Lane Balance | `CreateZombie.SetZombie` arg `xmm3` | **`X = 9.9f`** | `SummonZombies` `0x1804ab1ec`; `GetRowWithMinSpawns` `0x4AA860` | Spawns zombies at Unity world `X = +9.9f`, balancing lanes via `rowsSpawns` minimum-count tracking (`GetRowWithMinSpawns`). |

### 2.5 Zombie Core Combat, Armor, Speed & Hybrid Abilities
1. **`ZombieDataManager+ZombieData` Struct (`TYPE [2374]`, [final_gaps_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/final_gaps_summary.txt)):**
   `+0x10 theZombieType`, `+0x14 theAttackDamage`, `+0x18 theMaxHealth`, `+0x1C theFirstArmorMaxHealth`, `+0x20 theSecondArmorMaxHealth`, `+0x24 cost`, `+0x28 summonLevel`, `+0x2C summonWeight`, `+0x30 armor`, `+0x34 cd`.
2. **Damage Layer Cascade (`Zombie.ApplyDamageCore` `RVA 0x737DC0`, [disasm_zombie_core.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_zombie_core.txt)):**
   - Damage hits **`theSecondArmorHealth (+0xC8)`** (shield/door/newspaper) first → overflow hits **`theFirstArmorHealth (+0xC0)`** (cone/bucket/nut) → overflow hits **`theHealth (+0xB0)`** (body).
3. **Visual Crack & Limb-Drop Thresholds:**
   - **First Armor Cracks** (`ConeZombie.FirstArmorBroken` `0x6B44D0`, `BucketZombie` `0x6AE730`, `BucketNutZ` `0x6ADB50`, `CherryNutZ` `0x6B3A00`, [disasm_final_gaps.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_final_gaps.txt)): Stage 1 at **`< (2/3) * theFirstArmorMaxHealth`**, Stage 2 at **`< (1/3) * theFirstArmorMaxHealth`**, drops off at `<= 0` (`FirstArmorFall` `0x73F9E0`).
   - **Body Limbs (`Zombie.BodyTakeDamage` `RVA 0x7392C0`):** Arm drops (`loseHand = true`) at **`theHealth < (2/3) * theMaxHealth`** (`< 180` for 270 HP); Head drops (`beforeDying = true`, `LoseHead`) at **`theHealth < (1/3) * theMaxHealth`** (`< 90` for 270 HP).
4. **Bite Pipeline (`Zombie.PlayEatSound` `RVA 0x744A60` → `AttackPlant` `0x7385D0` → `AttackEffect` `0x738470`, [disasm_final_gaps.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_final_gaps.txt)):**
   - Driven by Unity `AnimationEvent` `PlayEatSound` (cross-reference `@re-assets`: `Zombie_attack` clip length `1.35s` with 2 bite events at `0.3333s` and `1.1000s` → baseline **`1.481 bites/s`**, `50 dmg/bite` = **`74.1 DPS`** at `Animator Speed = 1.0`, scaled by `theSpeed`!).
   - `AttackEffect` calls `Plant.FlashOnce` (`0x180738524` → `0.2f`s flash), applies `plant.TakeDamage(theAttackDamage = 50)`, and emits `ParticleType.NutPartical (5)` (or `CherryNutPartical (6)` for `CherryNut=1003`) when `TypeMgr.IsNut` is true.
5. **Root-Motion Speed Pipeline (`CreateZombie.SetZombie` `RVA 0x460C50`, `Zombie.UpdateSpeed` `0x74A7E0`, `OnAnimatorMove` `0x743840`, `MoveXUpdate` `0x743510`, `OnFixedUpdate` `0x743E80`, [disasm_zombie_core.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_zombie_core.txt)):**
   - On spawn: `theOriginSpeed (+0x114) = Random.Range(1.0f, 1.4f) * zombieSpeedMultiplier` (`+0.1f` on Diff 4, `+0.2f` on Diff 5); selects `"walk2"` anim if `theOriginSpeed > 1.2f`, else `"walk"`.
   - `UpdateSpeed` multiplies 10 status speed scalars (`theOriginSpeed * freezeSpeed * coldSpeed * butterSpeed * kelpSpeed * garlicSpeed * uniqueSpeed * holeSpeed * maLiangSpeed * ...`) into `theSpeed (+0x110)` and sets `Animator.SetFloat("Speed", theSpeed)`.
   - `OnAnimatorMove` → `MoveXUpdate` accumulates `Animator.deltaPosition` into `_accumulatedRootMotionDelta (+0x29C)`; `OnFixedUpdate` (`dt = 0.02s`) calls `Rigidbody2D.MovePosition(rb.position + delta)` and resets the accumulator. *(See Section 4 Gap #1: base pixel/unit displacement per animation cycle lives in `data.unity3d` `AnimationClip` curves, not `GameAssembly.dll`.)*
6. **Hybrid Classification Flag (`TypeMgr.GetZombieKind` `RVA 0x959DA0`, `TypeMgr.IsPlantZombie` `RVA 0x95A560`, `ZombieKindRegistry` `RVA 0x961A10`):**
   - `ZombieKind` enum (`TYPE [2991]`): `-1 = None`, `0 = Normal`, **`1 = Plant`** *(hybrid plant-zombies)*, `2 = Ultimate`, `3 = Evolved`. `IsPlantZombie` checks `GetZombieKind(type) == ZombieKind.Plant (1)`.

### 2.6 Early-Level & Hybrid Zombie Stats Table

*(Numeric `hp / arm1 / arm2 / dmg / summonLevel / summonWeight` cross-referenced from `@re-assets` `decoded_zombie_data_assets.json` in `data.unity3d`, confirmed in [final_gaps_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/final_gaps_summary.txt) Section 5. Abilities, bullet types/damages, and armor drop mechanics verified directly from `GameAssembly.dll`.)*

| Zombie (`ZombieType` ID) | First Adv Lv | Body HP | Armor 1 HP | Armor 2 HP | Bite Dmg | Cost (`lvl`) | Weight (`wt`) | Binary-Verified Abilities & Hybrid Behavior (`GameAssembly.dll` RVAs) |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| **NormalZombie (`0`)** | Lv 1 | 270 | 0 | 0 | 50 | 1 | 4000 | Standard walker; arm `<180`, head `<90`. |
| **FlagZombie (`1`)** | Lv 1 (W10) | 270 | 0 | 0 | 50 | 1 | 1000 | Guaranteed leader on every `wave % 10 == 0` (`InitZombie` `0x1808b635d`). |
| **ConeZombie (`2`)** | Lv 2 | 270 | 370 | 0 | 50 | 2 | 4000 | `FirstArmorType.Cone (1)`; cracks `<246` & `<123` (`0x6B44D0`). Total eff. HP = `640`. |
| **BucketZombie (`4`)** | Lv 3 | 270 | 1100 | 0 | 50 | 4 | 3000 | `FirstArmorType.Bucket (2)`; cracks `<733` & `<366` (`0x6AE730`). Total eff. HP = `1370`. |
| **PolevaulterZombie (`3`)** | Lv 4 | 720 | 0 | 0 | 50 | 2 | 2000 | `PolevaulterZombie` (`0x705A30..0x706630`): leaps over first non-tall plant (`StartJump`, `JumpOver`, blocked by `TallNut` → `JumpFail`). |
| **PeaShooterZombie (`100`)** *(C# `PeaShooterZ`)* | **Lv 5** | 270 | 0 | 0 | 50 | 4 | 4000 | **Hybrid (`ZombieKind.Plant`)** `Awake` (`0x702AC0`) initial timer `Random(0.5, 1.5)s`; `AttributeEvent` (`0x702A20`) fires every **`1.5f`s**; `AnimShoot` (`0x702800`) fires **`Bullet_pea (0)`** (`BulletMoveWay.Left = 6`) with **`GetBulletDamage = (int)(theAttackDamage * 0.4f) = 20`** (`0x702B00`). |
| **DollDiamond (`21`)** | Lv 6 | 2000 | 3000 | 0 | 50 | 7 | 1000 | Elite zombie (`Doll` armor, total `5000` HP); splits/spawns nested dolls on death. |
| **CherryPaperZombie (`104`)** | Lv 7 | 1500 | 0 | 200 | 50 | 7 | 1000 | Elite hybrid Newspaper (`SecondArmorType.Paper`); enraged when paper breaks (`200` Armor 2). |
| **BucketNutZombie (`106`)** *(C# `BucketNutZ`)* | Lv 8 | 270 | 2200 | 0 | 50 | 4 | 2000 | Hybrid Elite (`FirstArmorType.BucketNut = 8`, `2×` Bucket HP = `2200`, cracks `<1466` & `<733` `0x6ADB50`); `DropArmor` (`0x6AD9E0`) drops collectible `Items/Bucket`. |
| **IronPeaZombie (`108`)** *(C# `IronPeaZ`)* | Lv 8 | 1350 | 0 | 0 | 50 | 4 | 1000 | Hybrid Elite shooter: `GetBulletType` (`0x3FF300`) → **`Bullet_ironPea (11)`**, `GetBulletDamage` (`0x6D9C90`) = **`4×` PeaShooterZ = `80`**; `LoseHeadEvent` (`0x6D9CB0`) drops `Items/Bucket`. |
| **DoorZombie (`8`)** | Lv 8 | 270 | 0 | 1100 | 50 | 4 | 3500 | `SecondArmorType.Door (1)` (`1100` shield HP; weighted `0.2×` = `220` in wave HP total). |
| **CherryNutZombie (`107`)** *(C# `CherryNutZ`)* | Lv 9 | 270 | 1100 | 0 | 50 | 4 | 1000 | Hybrid Wall-nut zombie (`1100` Armor 1, cracks `<733` & `<366` `0x6B3A00`). |
| **CherryShooterZombie (`101`)** *(C# `CherryShooterZ`)* | *(non-Lv1–9)* | 500 | 0 | 0 | 50 | 4 | 3000 | Hybrid shooter: `GetBulletType` (`0x3FE170`) → **`Bullet_cherry (1)`**, `GetBulletDamage` (`0x6B3BA0`) = **`2×` PeaShooterZ = `40`**. |

---

## 3. Goal 3 — Animation Timing, Hit-Flash & Grid/Projectile Ratios

### 3.1 Hit-Flash Formula, Timers & Shader Uniform
Verified in [disasm_flash_grid_bullets.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_flash_grid_bullets.txt) (`Plant.FlashOnce` `RVA 0x4F0180`, `Plant.FlashUpdate` `RVA 0x4F01A0`, `Plant.SetBrightness` `RVA 0x4F5150`, `Zombie.TakeDamage` `RVA 0x747FD0` @ `0x1807480cd`, `Zombie.FlashUpdate` `RVA 0x73FFC0`, `Zombie.SetBrightness` `RVA 0x7458B0`, `FlashEffect.Main` `RVA 0x3FB1F0`, `FlashEffect.OnFixedUpdate` `RVA 0x3FB200`, `Core.GameMaterial.SetBrightness` `RVA 0xBAA360` & `0xBAA5F0`):
- **Shader Property Name:** **`_Brightness`** (`STR[11581]` at `0x183687690`, applied via shared `UnityEngine.MaterialPropertyBlock` to `Shader Graphs/Brightness` materials).
- **Clamp & Baseline (`Core.GameMaterial.SetBrightness` `0x180baa3cf..0x180baa3e9`):** Clamped to **`[1.0f, 4.0f]`**; resting value = **`1.0f`**.
- **Hit-Flash Trigger & Duration:**
  - **Plants:** `Zombie.AttackEffect` (`0x180738524`) & `PlayEatSound2` (`0x180744a1d`) call `Plant.FlashOnce`, setting `lightCountDown (+0x204) = 0.2f` (`0x3e4ccccd`) unless `alwaysLightUp (+0x219)` is set.
  - **Zombies:** `Zombie.TakeDamage` (`0x1807480cd`) sets `flashTime (+0x220) = 0.2f` (`0x3e4ccccd`).
  - **Generic `FlashEffect.Main`:** sets timer `[+0x10] = 0.2f`.
- **Exact Decay Equation (Identical Across `Plant`, `Zombie`, and `FlashEffect`):**
  - While `0 < t <= 0.2f`: **`_Brightness(t) = 15.0f * t + 1.0f`**
    - At hit (`t = 0.20s`): peaks at **`4.0f`**
    - Linearly decays over **`0.20s`** (`FixedUpdate` `dt = 0.02s` → 10 fixed ticks) back to **`1.0f`** at `t <= 0`.
  - *(For extended flash timers `t > 0.2f`, ramps up via `-30.0f * t + 10.0f`, clamped to `[1.0f, 4.0f]`.)*
- **Separate Plant Glow Pulse (`Plant.flashCountDown (+0x208)` in `Plant.FlashUpdate` `0x1804f02b6..0x1804f0333`):**
  - Used for sunflower/producer/highlight pulsing: `_Brightness(t) = (125 - (int)(sin(t * 4π) * 75)) * 0.02` (oscillates smoothly between `1.0` and `4.0` at `2 Hz`).

### 3.2 Firing Recoil, Shoot & Produce Timing
Verified in `CreatePlant.SetPlantAttributes` (`RVA 0x45AD40`), `Plant.PlantShootUpdate` (`RVA 0x4F24B0`), `Shooter.AnimShoot` (`RVA 0x621480`), and `Producer.ProducerUpdate` (`RVA 0x621280`) ([disasm_CreatePlant_PlantData.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_CreatePlant_PlantData.txt), [disasm_fusion_and_plants.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_fusion_and_plants.txt)):
- **Spawn Jitter (`SetPlantAttributes` `0x45AD40`):**
  - `thePlantSpeed (+0x15C) = Random.Range(0.9f, 1.1f)` (±10% per-plant animation speed variation so plants do not bob in lockstep).
  - Initial `thePlantAttackCountDown (+0x1E8) = attackInterval * Random.Range(0.2f, 0.8f)`.
  - Initial `thePlantProduceCountDown (+0x1EC) = Random.Range(4.0f, 7.0f)` seconds.
- **Shoot Cycle (`Plant.PlantShootUpdate` `0x4F24B0` → `Shooter.AnimShoot` `0x621480`):**
  - When `thePlantAttackCountDown <= 0` and `SearchZombie()` finds a valid target (`x <= plantMaxVisionX = 8.35f`):
    1. Resets `thePlantAttackCountDown = attackInterval * Random.Range(0.95f, 1.05f)` (for `1.50s` shooters → `1.425s..1.575s`).
    2. Fires `Animator.SetTrigger("shoot")`.
    3. The `shoot` AnimationClip invokes **`AnimShoot()`** on the recoil/spit frame, which calls `Shoot1()` to spawn the projectile. *(Cross-reference `@re-assets` [asset_analysis.md](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/asset_analysis.md) Section 4.1: Peashooter `shoot` clip `path_id=5835` is **`1.0000s` raw @ `state_speed = 2.00` → `0.5000s` effective**, with `AnimShoot` at **`0.6667s` raw → `0.3333s` effective** — ~66.7% into the recoil clip; `PeaSunFlower`, `CherryShooter`, `SuperCherryShooter`, `PeaMine`, and `PeaShooterZombie` share this exact `0.500s` / `0.3333s` shoot timing, while `PeaNut/NutShooter` runs at `state_speed = 1.00` with `AnimShoot` at `0.7500s`.)*
- **Produce Cycle (`Producer.ProducerUpdate` `0x621280`):**
  - Resets `thePlantProduceCountDown = produceInterval * Random.Range(0.95f, 1.05f)` (`PeaSunFlower`/`SunMine` override with `produceInterval + RandomInt(-2, 3)`), starts `SunBright()` coroutine, and calls `Invoke("ProduceSun", 0.5f)` (spawns sun `0.50s` after glow begins).

### 3.3 Lawn Grid Geometry, World Coordinates & Boundaries
Verified in `GameAPP` static constants ([final_code_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/final_code_summary.txt) `TYPE [2382]`), `Lawnf` (`RVA 0x8C2870..0x8C62B0`), `GridSystem` (`RVA 0x4796D0..0x479944`), and `Board.SetBoundaries` (`RVA 0x4865C0`) ([disasm_flash_grid_bullets.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_flash_grid_bullets.txt)):

| Metric | Exact Formula / Value (`Unity World Units`) | Binary Citation (`GameAssembly.dll`) |
|---|---|---|
| Grid Dimensions | **5 rows × 9 cols** (Day/Night/Roof); **6 rows × 9 cols** (Pool) | `Board.rowNum (+0x150)`, `Board.columnNum (+0x154)` |
| Cell Width (`const_x` / `GridWidth`) | **`1.35f`** units/col | `GameAPP.const_x = 1.35`, `Lawnf.GetBoxXFromColumn` (`0x8C2870`) |
| Cell Height (5-row `const_y`) | **`1.67f`** units/row | `GameAPP.const_y = 1.67`, `Lawnf.GetBoxYFromRow` (`0x8C2890`) |
| Cell Height (6-row `const_y2`) | **`1.45f`** units/row | `GameAPP.const_y2 = 1.45`, `Lawnf.GetBoxYFromRow` (`0x8C2890`) |
| Tile Aspect Ratio (5-row W:H) | **`1.35 / 1.67 = 0.8084 : 1`** *(matches `data.unity3d` `GridMap` `m_CellSize`)* | Derived from `const_x / const_y` |
| Column Center `X(col)` | **`col * 1.35f - 4.8f`** (`col 0..8` → **`-4.80` to `+6.00`**) | `Lawnf.GetBoxXFromColumn` (`0x8C2870`) |
| Row Center `Y(row)` (5-row) | **`2.3f - row * 1.67f`** (`row 0..4` → **`+2.30` to `-4.38`**) | `Lawnf.GetBoxYFromRow` (`0x8C2890`) |
| Row Center `Y(row)` (6-row) | **`2.3f - row * 1.45f`** (`row 0..5` → **`+2.30` to `-4.95`**) | `Lawnf.GetBoxYFromRow` (`0x8C2890`) |
| Playable 5×9 Outer Grid Bounds | **`X ∈ [-5.475, +6.675]`** (`12.15u`), **`Y ∈ [-5.215, +3.135]`** (`8.35u`) | `GridSystem.get_GridMinX/MaxX/MinY/MaxY` (`0x479740..0x479920`) |
| Screen→Grid Inverse | `col = (int)((x + 5.6f) / 1.35f)`, `row = (int)((3.7f - y) / 1.67f)` | `Lawnf.GetColumnFromX` (`0x8C2BA0`), `GetRowFromY` (`0x8C6290`) |
| Plant Foot Offset (`GetPlantPosition`) | `y = Mouse.GetLandY(x, row) + 0.3f` (`+0.1f` on Pot, `-0.3f` if Pot) | `Lawnf.GetPlantPosition` (`0x8C40D0`) |
| Lawnmower X (`mower_x`) | **`-6.0f`** | `GameAPP.mower_x = -6.0` |
| Plant Max Vision X & Board Max X | `boxX(colNum - 1) + 2.35f` = **`+8.35f`** (for 9 cols) | `Board.SetBoundaries` (`0x18048660a..0x180486665`) |
| Board Vertical Bounds | `boardMaxY = +6.5f`, `boardMinY = boxY(rowNum-1) - 0.6f = -4.98f` (5-row) | `Board.SetBoundaries` (`0x180486617`, `0x18048668e..0x18048669b`) |
| Zombie Kill / Range Bounds | `zombieMaxX = boxX(8) + 4.0f = +10.0f`, `zombieMinX = boardMinX = -10.0f` | `Board.SetBoundaries` (`0x180486621`, `0x1804866c4..0x1804866db`) |
| Zombie Spawn X | **`+9.9f`** *(+2.89 cells past col 8 center; +2.39 cells past right grid edge)* | `BoardSpawner.SummonZombies` (`0x1804ab1ec`) |
| House Lose Boundary | `X ≈ -7.45` *(cross-referenced `@re-assets` Lose collider right edge)* | `data.unity3d` scene prefab (`asset_analysis.md`) |

### 3.4 Projectile Velocities (Units/Sec & Cells/Sec)
Verified in `Bullet.InitData` (`RVA 0xB71630`), `Bullet.RightUpdate` (`RVA 0xB72D30`), `Bullet.RollingUpdate` (`RVA 0xB72D50`), and `Bullet.Tick` (`RVA 0xB73E40`) ([disasm_flash_grid_bullets.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_flash_grid_bullets.txt), [disasm_micro_verify.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/disasm_micro_verify.txt)):

| Projectile / MoveWay | Unity Speed (`u/s`) | Grid Speed (`cells/s`, `÷ 1.35`) | Full 9-Col Transit | Binary Citation & Special Rules |
|---|---:|---:|---:|---|
| **Standard Straight** (`MoveRight=0`, `Left=6`: `Bullet_pea`, `Bullet_cherry`, `Bullet_superCherry`, `Bullet_smallSun`, `Bullet_potato`, `Bullet_ironPea`) | **`6.0f` u/s** | **`4.444` cells/s** (`40/9`) | `2.025 s` | `Bullet.InitData` (`0x180b71770`: `normalSpeed [+0x12C] = 6.0f`, `0x180b71876`: `moveSpeed [+0x124] = 6.0f`); `RightUpdate` (`0xB72D30`). |
| **Rolling Pea-Nut** (`Bullet_nut=2`, `BulletMoveWay.PeaNut=10`) | **`2.4f` u/s** | **`1.778` cells/s** (`16/9`) | `5.063 s` | `Bullet.RollingUpdate` (`0x180b72e7a`: `vx = moveSpeed * 0.4f = 2.4f`), falls via `Physics2D.gravity` until `y <= groundY + 0.2f`, then rolls horizontally; **`int.MaxValue`** pierce (`0x42CD00`). |
| **Homing / Track** (`Track=3`, `SmoothTrack=12`) | **`5.0f` u/s** | **`3.704` cells/s** (`100/27`) | `2.430 s` | `Bullet.InitData` (`0x180b7175a`: `trackSpeed [+0x128] = 5.0f`). |
| **Projectile Lifetime** | — | — | Max **`20.0f` s** (`0.75f` s for `Puff=1`) | `Bullet.Tick` (`0x180b73e92..0x180b73eb2`: destroys via `Bullet.Die`). |

### 3.5 Key `ParticleType` IDs (for Godot VFX Mapping)
Verified in [final_gaps_summary.txt](file:///c:/Users/Adria/Desktop/pvz-remake/docs/evidence/raw_code/final_gaps_summary.txt) (`TYPE [1014]`):
- Planting / Fusion (`CreatePlantParticle`): `Dirt = 1`, `WaterSplats = 32`, `LavaSplats = 134`.
- Combat Splats & Bites: `PeaSplat = 0`, `CherrySplat = 4`, `NutPartical = 5`, `CherryNutPartical = 6`, `NutSplat = 7`, `GreenCherrySplat = 10`, `PotatoSplat = 15`, `IronPeaSplat = 18`, `Splat_sun = 84`.
- Explosions & Misc: `BombCloud = 2`, `SunBombCloud = 3`, `PotaoExplode = 8`, `PotatoRise = 9`, `RandomCloud = 11`, `BombCloudSmall = 14`, `Health = 16`, `Doom = 25`, `IceBallExplode = 85`, `BombCloud_white = 167`, `WhiteBombCloud = 172`.

---

## 4. Explicit `UNVERIFIED / GAP` Ledger

The following items could **NOT** be verified solely from `GameAssembly.dll` / `global-metadata.dat` and are explicitly flagged so downstream architecture (`@architect`) and verification (`@verifier`) do not assume fabricated binary numbers:

1. **UNVERIFIED / GAP — Zombie Base Walk Speed in `units/sec` & `cells/sec`:**
   - **Why:** `GameAssembly.dll` does **not** store a numeric `moveSpeed` constant for zombies. `Zombie.OnAnimatorMove` (`0x743840`) → `MoveXUpdate` (`0x743510`) → `OnFixedUpdate` (`0x743E80`) applies Unity **root motion** (`Animator.deltaPosition`) baked into `AnimationClip` position curves inside `data.unity3d`, scaled at runtime by `theOriginSpeed = Random(1.0f, 1.4f)` and the Animator state's clip speed (`walk`/`walk2`).
   - **Action for `@architect`:** Cross-reference `@re-assets`'s `asset_analysis.md` (or empirical measurement / classic PvZ1 ~`0.18–0.22 cells/s` baseline scaled by `1.0–1.4×` for Normal/Cone/Bucket, ~`0.45 cells/s` pre-jump for Polevaulter) and explicitly document any tuned walk speed in `game_data.json` as derived from root-motion / gameplay calibration rather than a DLL constant.
2. **UNVERIFIED / GAP — Call Sites for `ParticleType.WhiteBombCloud (172)` / `BombCloud_white (167)` / `RandomCloud (11)`:**
   - **Why:** Standard planting and fusion inside `CreatePlant.SetPlant` (`0x45BF60`) invoke `CreatePlant.CreatePlantParticle` (`0x457A70`), which emits terrain particles (`Dirt = 1`, `WaterSplats = 32`, `LavaSplats = 134`). While `ParticleType` defines `WhiteBombCloud (172)`, `BombCloud_white (167)`, and `RandomCloud (11)`, we did not trace every caller across the 105,955 methods to confirm whether a white puff/cloud burst is triggered in a separate UI/event listener (`EventManager.TriggerEvent` / `OnPlantCreate`) or reserved for special/random fusions.
3. **UNVERIFIED / GAP — ScriptableObject Numerical Stat Tables Inside `GameAssembly.dll`:**
   - **Why:** `PlantDataManager` (`RVA 0x774D10`) and `ZombieDataManager` (`RVA 0x77AC50`) load all numeric plant/zombie stat tables dynamically from Unity ScriptableObject assets in `data.unity3d`. All numeric stats in Tables 1.5 and 2.6 are **cross-referenced from `@re-assets`'s `decoded_plant_data_assets.json` and `decoded_zombie_data_assets.json`** (not hardcoded in `GameAssembly.dll`).
4. **UNVERIFIED / GAP — Exact Difficulty Damage-Reduction Curve (`Difficulty 0..6`):**
   - **Why:** `GameConfig..ctor` confirms default `difficulty = 2` (Normal), and `InitZombieList.InitZombie` confirms the wave point multipliers (`1 / 3 / 5 / 7 / 10`), while `CreateZombie.SetZombie` confirms `+0.1f / +0.2f` speed bonuses at Difficulties `4` and `5`. However, per-difficulty zombie damage-resistance modifiers inside `Zombie.GetDamage` (`RVA 0x740830`) were not disassembled in full.
5. **UNVERIFIED / GAP — Exact Pixel/World Hitbox Dimensions for Every Plant & Zombie Prefab:**
   - **Why:** `BoxCollider2D` sizes/offsets are serialized on Unity prefabs inside `data.unity3d` (see `@re-assets`'s `asset_analysis.md`), not constructed in `GameAssembly.dll`.
