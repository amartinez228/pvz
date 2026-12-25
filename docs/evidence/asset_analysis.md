# Phase 0 Unity Asset & Data Reverse-Engineering Analysis — PvZ Fusion 4.2

> **Target (Read-Only):** `PC_PVZ-Fusion-4.2/PlantsVsZombiesRH_Data/` (`data.unity3d`, `resources.resource`, `sharedassets0.resource`, `app.info`, `boot.config`, `RuntimeInitializeOnLoads.json`, `ScriptingAssemblies.json`)  
> **Primary Tooling:** `morluto/rea` (`npx rea-agents` v7.2.0) + read-only Python `UnityPy` 1.25.4 (installed exclusively inside an isolated scratch venv outside the repository)  
> **Raw Evidence Directory:** `docs/evidence/raw_assets/`  
> **Zero-Fabrication Policy:** Every number below is extracted directly from shipped game files with exact tool, serialized file, `path_id`, and saved raw dump citations. All C#-only / runtime-computed values absent from asset files are explicitly flagged as **UNVERIFIED / GAP**.

---

## 1. Tooling Provenance & Container Inventory (`rea` + `UnityPy`)

### 1.1 `morluto/rea` (`rea@7.2.0`) Observations & Boundaries

`npx rea-agents` v7.2.0 (`docs/evidence/raw_assets/rea_capabilities.json`, 231 CLI commands) was run read-only against the target installation and asset containers:

| `rea` Command | Target | Key Verified Findings | Saved Raw Output |
| :--- | :--- | :--- | :--- |
| `rea inspect-desktop-application` | `PC_PVZ-Fusion-4.2/` | 27 entries examined; identified `unity-il2cpp` runtime (`GameAssembly.dll` 62,642,176 B, PE x64 `machine=34404`; `global-metadata.dat` 14,444,160 B, magic `0xfab11baf`, `raw_version=31`; `data.unity3d` 456,324,097 B, UnityFS v8 `2022.3.62f1c1`, `flags=579`). | `raw_assets/rea_desktop_app.json` |
| `rea inspect-artifact` | `PlantsVsZombiesRH_Data/data.unity3d` | Decoded UnityFS v8 container header (`sha256: 1f700ae71a00706e3e715734c59ded7bbb2726d1ee90eb3e4cc90f4b6e35d749`, `blocks_info_compressed=31640`, `uncompressed=88041`, `block_count=8757`, `data_start=31712`) and verified SHA-256 digests, offsets, and sizes for all **11 embedded files**. | `raw_assets/rea_data_unity3d_artifact.json` |
| `rea inspect-byte-entropy --block-size 32768` | `PlantsVsZombiesRH_Data/data.unity3d` | Whole-file entropy **7.757** across 13,926 × 32 KiB blocks (`674` high-entropy runs, consistent with LZ4HC-compressed UnityFS blocks; initial 4 KiB default exceeded 32,768-block budget and was rerun with `--block-size 32768`). | `raw_assets/rea_data_unity3d_entropy.json` |
| `rea inspect-artifact` | `PlantsVsZombiesRH_Data/resources.resource` | 47,130,272 B; rejected as unsupported container while exposing leading magic `46534235` (`FSB5` = FMOD Sound Bank v5 audio archive). | `raw_assets/rea_resources_artifact.json` |

**Explicit `rea` Limitation Reported by Tool:**  
In `rea_data_unity3d_artifact.json`, `rea` reports: `"UnityFS inventory establishes packaged bytes and metadata; serialized objects, textures, meshes and runtime asset behavior were not decoded."`  
To decode Unity serialized objects (`TextAsset`, `MonoBehaviour`, `GameObject`, `Transform`, `Sprite`, `BoxCollider2D`, `Grid`, `Camera`, `AnimatorController`, `AnimationClip`, `Shader`, `Material`, `ParticleSystem`), read-only Python scripts using `UnityPy 1.25.4` (`scan_unity3d.py`, `extract_key_data.py`, `decode_all_data_assets.py`, `extract_grid_and_anims.py`, `extract_priority_deep.py`, `extract_final_details.py`) were executed against `data.unity3d`.

### 1.2 Embedded Files Inside `data.unity3d` (Cross-Verified by `rea` & `UnityPy`)

Sources: `raw_assets/rea_data_unity3d_artifact.json` & `raw_assets/inventory_summary.json`.

| Index | Embedded File | Declared Size (Bytes) | UnityPy Type | Object Count | SHA-256 Prefix (`rea`) |
| :---: | :--- | ---: | :--- | ---: | :--- |
| 0 | `globalgamemanagers` | 12,398,036 | `SerializedFile` | 19 | `07699bdb6789...` |
| 1 | `Resources/unity_builtin_extra` | 382,868 | `SerializedFile` | 43 | `218f6a1a3f62...` |
| 2 | `globalgamemanagers.assets` | 1,035,832 | `SerializedFile` | 4,305 | `c98d40154e03...` |
| 3 | `sharedassets0.assets` | 20,784 | `SerializedFile` | 9 | `571cbe206b38...` |
| 4 | `globalgamemanagers.assets.resS` | 6,793,232 | Binary stream | 0 | `9d9e3d634487...` |
| 5 | `sharedassets0.assets.resS` | 72,768 | Binary stream | 0 | `e9f8a0546f86...` |
| 6 | `level0` (Main / Legacy Scene) | 14,256 | `SerializedFile` | 47 | `1b9c630a30da...` |
| 7 | `sharedassets1.assets` | 12,132 | `SerializedFile` | 6 | `3aa84b7700d6...` |
| 8 | `level1` (`NewPVZ` Scene) | 3,856 | `SerializedFile` | 26 | `e862fc2527c9...` |
| 9 | `resources.assets` | 149,223,824 | `SerializedFile` | 232,040 | `ff4f1e8e31e5...` |
| 10 | `resources.assets.resS` | 977,787,040 | Binary stream | 0 | `eecd27db5879...` |

**Object Totals (`inventory_summary.json`):** `61,716` GameObjects, `47,906` Transforms, `37,173` SpriteRenderers, `21,921` MonoBehaviours, `18,654` Sprites, `4,343` Texture2Ds, `3,660` BoxCollider2Ds, `2,778` AnimationClips, `1,432` ParticleSystems, `884` AnimatorControllers, `323` TextAssets, `134` Materials, `130` Shaders, `6` Grids, `2` Cameras, and `32,784` `ResourceManager` runtime asset paths (`raw_assets/resource_manager_paths.json`).

**Companion Metadata Files (`PlantsVsZombiesRH_Data/`):**
- `app.info`: Company `LanPiaoPiao`, Product `PlantsVsZombiesRH`.
- `boot.config`: `build-guid=47572e0eada34f898e2fbbcb74e126f0`, `hdr-display-enabled=0`, `gc-max-time-slice=3`.
- `ScriptingAssemblies.json`: Confirms URP 2D (`Unity.RenderPipelines.Universal.Runtime.dll`, `Unity.RenderPipelines.Universal.2D.Internal.dll`), `Assembly-CSharp.dll`, `NewPVZ.dll`, `Core.dll`, `Newtonsoft.Json.dll`, `UniTask.DOTween.dll`, `spine-unity.dll`.

---

## 2. Goal 1 — Embedded Data, Almanac Tables & Decoded ScriptableObjects

### 2.1 Embedded TextAssets Catalog (`resources.assets`, 323 Total)

Sources: `raw_assets/text_assets_index.json`, `raw_assets/LawnStrings.json`, `raw_assets/ZombieStrings.json`, `raw_assets/DetailStrings.json`, `raw_assets/PlantEvolutionData.json`, `raw_assets/level1.json`.

| TextAsset Name | `path_id` | `ResourceManager` Path | Size (B) | Contents |
| :--- | :---: | :--- | ---: | :--- |
| `LawnStrings` | `4672` | `lawnstrings` | 777,642 | Official PvZ Fusion 4.2 Plant Almanac JSON (**762 plants**: `seedType`, `name`, `introduce`, `info` with recipes/stats, `cost`). |
| `ZombieStrings` | `4720` | `zombiestrings` | 210,220 | Official PvZ Fusion 4.2 Zombie Almanac JSON (**242 zombies**: `theZombieType`, `name`, `introduce`, `info` with HP/armor/bite/rules). |
| `DetailStrings` | `4690` | `detailstrings` | 29,194 | Official PvZ Fusion gameplay & mechanics manual (fusion, sun drops, HP/toughness, armor classes 1 & 2, 4 tile slots, difficulty 0–6). |
| `PlantEvolutionData` | `4674` | `plantevolutiondata` | 19,055 | Multi-stage evolution/upgrade routes (used in special evolution/god mode; stats differ from standard Adventure). |
| `ShootingAlmanacIndex` | `4686` | `ui/data/shootingalmanacindex` | 173,578 | Almanac index metadata (schema v4). |
| `LevelCreatorHelp` | `4491` | `data/help/levelcreatorhelp` | 120,974 | Custom level editor documentation (wave range 10–100, custom rules). |
| `TalentData` / `Goods` | `4808` / `4804` | `talent/talentdata`, `garden/goods` | 7,902 / 435 | Talent tree & Zen Garden shop tables. |
| `level1` | `4797` | `leveldata/levels/level1` | 128 | `{ "levelType": 11, "levelNumber": 1, "sceneType": 1, "maxWave": 20, "zombiesToAppear": [0] }` — Night (`sceneType: 1`) special level (`levelType: 11`), **NOT** Adventure 1-1 Day. |
| `DrawCards` | `4525` | `leveldata/challenge/drawcards` | 63 | Challenge preset (`Wave: 10, SceneType: Day, allowZombies: [0,2,3,4]`). |
| `level1XXX-*` / `*CustomIZ*` (306 files) | `4489..4811` | `leveldata/explore/...`, IZ | varies | 306 Challenge / Explore / I-Zombie custom JSONs (NO Adventure Levels 1–5 wave JSONs exist as TextAssets). |

### 2.2 Bit-Exact Decoded `PlantDataAsset` & `ZombieDataAsset` ScriptableObjects

Using the serialized C# field layouts verified by `@re-code` from `global-metadata.dat` (board #7), `decode_all_data_assets.py` binary-decoded every ScriptableObject under `Resources/Data/Plants/` and `Resources/Data/Zombies/` in `resources.assets`:
- **`Assembly-CSharp::PlantDataAsset`**: **782 / 782 decoded cleanly (`0` parse errors, `0` unconsumed trailing bytes)** -> `raw_assets/decoded_plant_data_assets.json`.
- **`Assembly-CSharp::ZombieDataAsset`**: **244 / 244 decoded cleanly (`0` parse errors, `0` unconsumed trailing bytes)** -> `raw_assets/decoded_zombie_data_assets.json`.
- **Fusion Recipe Storage:** Confirmed **NO** `MixData` ScriptableObject or JSON recipe table exists inside `data.unity3d` (corroborating `@re-code` #8: all 970 recipes are compiled in `Assembly-CSharp::MixData`), while `LawnStrings.json` explicitly lists the human-readable `融合配方` (fusion recipe) for every fusion plant in the Almanac.

### 2.3 Priority Base-5 Plants & All Base-5 Fusions (10 Tier-1 + 2 Tier-2)

Cross-verified 1:1 between binary `PlantDataAsset` (`raw_assets/decoded_plant_data_assets.json`) and official Almanac `LawnStrings.json` (`path_id=4672`, filtered in `raw_assets/almanac_priority_plants.json`):

| `seedType` | Official Name (CN / EN Type) | `PlantDataAsset` `path_id` | Recipe (`LawnStrings`) | Max HP | Damage | Atk Int (s) | Prod Int (s) | Sun Cost | CD (s) | Categories (`PlantDataAsset`) | Verified Official Mechanics (`LawnStrings.json`) |
| :---: | :--- | :---: | :--- | ---: | ---: | ---: | ---: | ---: | ---: | :--- | :--- |
| **0** | 豌豆射手 (`Peashooter`) | `211729` | Base | 300 | 20 | 1.50 | 0 | 100 | 7.5 | `ClassicPlant` | Fires peas (`20 dmg / 1.5s`). |
| **1** | 向日葵 (`SunFlower`) | `211873` | Base | 300 | 0 | 0 | 25.00 | 50 | 7.5 | `ClassicPlant` | Produces `25 sun / 25s`; first sun after `4–7s`. |
| **2** | 樱桃炸弹 (`CherryBomb`) | `211380` | Base | 300 | 1800 | 0 | 0 | 150 | 50.0 | `ClassicPlant` | Ash explosion `1800 dmg`, `3×3` (`radius 1.5 cells`). |
| **3** | 坚果 (`WallNut`) | `212085` | Base | 4000 | 0 | 0 | 0 | 50 | 30.0 | `WallNutPlants`, `ClassicPlant` | Toughness `4000`; damage states at `<2/3` & `<1/3` HP (`DetailStrings`); blocks zombie cherry splash below Diff 5 (retained on fusion). |
| **4** | 土豆雷 (`PotatoMine`) | `211748` | Base | 300 | 1800 | 0 | 0 | 25 | 30.0 | `PotatoPlants`, `ClassicPlant` | Low plant; arming wait `15–17s` (inherited when used as fusion base!); `1800 dmg` single-lane `radius 0.74 cells`. |
| **1000** | 豌豆向日葵 (`PeaSunFlower`) | `211728` | `向日葵+豌豆射手` | 300 | 30 | 1.50 | 25.00 | 150 | 7.5 | `[]` | Produces `25 sun / 25s`; fires `30 dmg / 1.5s`; every 3rd shot drops `5 sun` on hit. |
| **1001** | 樱桃射手 (`Cherryshooter`) | `211399` | `豌豆射手+樱桃炸弹` | 300 | 40 | 1.50 | 0 | 250 | 50.0 | `[]` | Fires pink cherry bullets (`40 dmg / 1.5s`). |
| **1002** | 阳光炸弹 (`SunBomb`) | `211869` | `向日葵+樱桃炸弹` | 300 | 1800 | 0 | 0 | 200 | 50.0 | `[]` | `1800` ash explosion; grants `+25 sun` per zombie damaged. |
| **1003** | 樱桃坚果 (`CherryNut`) | `211388` | `坚果+樱桃炸弹` | 4000 | 0 | 0 | 0 | 200 | 50.0 | `WallNutPlants` | Immune to cherry explosions; heals `+200 HP` when hit by any cherry blast; triggers Cherry Bomb blast on death. |
| **1004** | 坚果射手 (`PeaNut`) | `211722` | `豌豆射手+坚果` | 4000 | 20 | 1.50 | 0 | 150 | 30.0 | `WallNutPlants` | `4000 HP`; fires rolling nut (`20 dmg / 1.5s`) with infinite pierce (vanishes on uphill roof slope). |
| **1006** | 阳光坚果 (`SunNut`) | `211880` | `坚果+向日葵` | 4000 | 0 | 0 | 15.00 | 100 | 30.0 | `WallNutPlants` | `4000 HP`; produces `25 sun / 15s`; grants `+25 sun` on first crossing `<2/3` & `<1/3` HP; `+50 sun` on death. |
| **1007** | 豌豆土豆雷 (`PeaMine`) | `211721` | `豌豆射手+土豆雷` | 300 | 30 | 1.50 | 0 | 125 | 30.0 | `PotatoPlants` | Low plant; shoots before rising (`30 dmg`, base `1.5s`, scales down to `0.5s` as zombie approaches); refunds `50 sun` on spawn; bursts `36` potato-peas on death. |
| **1009** | 阳光土豆雷 (`SunMine`) | `211879` | `土豆雷+向日葵` | 300 | 1800 | 0 | 15.00 | 75 | 30.0 | `PotatoPlants` | Low plant; produces `25 sun / 15s`; `1800 dmg` mine blast; refunds `25 sun` on spawn; `+50 sun` on death. |
| **1010** | 土豆坚果 (`PotatoNut`) | `211749` | `坚果+土豆雷` | 4000 | 0 | 0 | 0 | 75 | 30.0 | `WallNutPlants`, `PotatoPlants` | Low plant (`4000 HP`); triggers `500 dmg` potato blast on first crossing `<2/3` & `<1/3` HP, and full potato mine blast on death. |
| **1162** | 樱桃土豆雷 (`CherryMine`) | `211387` | `土豆雷+樱桃炸弹` | 300 | 0* | 0 | 0 | 175 | 50.0 | `PotatoPlants` | Low plant; armed immediately (no arming wait); `1800 dmg` (`LawnStrings`); on death/detonation spawns 1 fast Potato Mine (`5s` arming) on every tile in `3×3`. (*`PlantDataAsset.attackDamage=0`, blast damage handled in script.) |
| **1005** | 超级樱桃射手 (`SuperCherryShooter`, Tier-2) | `211890` | `樱桃射手+樱桃炸弹` | 300 | 300 | 3.00 | 0 | 400 | 50.0 | `[]` | Immune to cherry explosions; fires explosive cherry (`300 dmg / 3.0s`, radius 1 cell full splash); reduces Cherry Bomb card CD by `85%` on fusion. |
| **905** | 阳光帝果 (`SuperSunNut`, Tier-2 Travel) | `211915` | `阳光坚果+坚果` | 4000 | 0 | 0 | 0 | 150 | 50.0 | `WallNutPlants` | Travel-mode unlock; caps damage taken to `50` + drops `15 sun`; click costs `500 sun` to full-heal & roll giant `BigSunNut` (`600 dmg / 0.02s`). |

> **Note on Fusion Sun Cost / CD in `PlantDataAsset`:** Fusion plants cannot normally be picked as standard Adventure cards (`LawnStrings.cost == ""`), yet every `PlantDataAsset` encodes a sum-of-parts `cost` and max-component `cd` (used in IZ / Custom / DrawCards modes).

### 2.4 Early & Hybrid Zombies (`ZombieDataAsset` + `ZombieStrings.json`)

Cross-verified 1:1 between `raw_assets/decoded_zombie_data_assets.json` and `raw_assets/almanac_priority_zombies.json`:

| `theZombieType` | Official Name (CN / EN Type) | `ZombieDataAsset` `path_id` | Body HP | Armor 1 HP (Head) | Armor 2 HP (Held) | Bite Dmg (`0.5s` tick) | Summon Level | Summon Weight | Categories | Key Mechanics (`ZombieStrings` & `DetailStrings`) |
| :---: | :--- | :---: | ---: | ---: | ---: | ---: | :---: | ---: | :--- | :--- |
| **0** | 僵尸 (`NormalZombie`) | `212235` | 270 | 0 | 0 | 50 (`100 DPS`) | 1 | 4000 | `[]` | Head-drop critical threshold = `1/3` body HP (`90 HP`); spawn speed randomized `1.0–1.4×` (Diff 4: `1.1–1.5×`; Diff 5: `1.2–1.6×`; IZ: `1.3×`). |
| **1** | 旗帜僵尸 (`FlagZombie`) | `212170` | 270 | 0 | 0 | 50 (`100 DPS`) | 1 | 1000 | `[]` | Leads flag waves; slightly faster than NormalZombie. |
| **2** | 路障僵尸 (`ConeZombie`) | `212131` | 270 | 370 | 0 | 50 (`100 DPS`) | 2 | 4000 | `[]` | Class-1 cone armor (`370 HP`, total `640`). |
| **3** | 撑杆僵尸 (`PolevaulterZombie`) | `212249` | 720 | 0 | 0 | 50 (`100 DPS`) | 2 | 2000 | `NotRandomBungiZombie`, `UselessHypnoZombie` | Runs fast, vaults first non-tall plant, then walks very slowly. |
| **4** | 铁桶僵尸 (`BucketZombie`) | `212119` | 270 | 1100 | 0 | 50 (`100 DPS`) | 4 | 3000 | `[]` | Class-1 metallic bucket (`1100 HP`, total `1370`; Magnet-shroom weak). |
| **5** | 读报僵尸 (`PaperZombie`) | `212240` | 270 | 0 | 200 | 50 (`100 DPS`) | 2 | 1000 | `[]` | Class-2 newspaper (`200 HP`); when lost: move speed `×2.5`, bite speed `×1.5`. |
| **8** | 铁门僵尸 (`DoorZombie`) | `212146` | 270 | 0 | 1100 | 50 (`100 DPS`) | 4 | 3500 | `[]` | Class-2 screen door (`1100 HP`; blocks straight-shot chill & fire splash). |
| **9** | 橄榄球僵尸 (`FootballZombie`) | `212174` | 270 | 1400 | 0 | 50 (`100 DPS`) | 7 | 2000 | `[]` | Class-1 helmet (`1400 HP`, total `1670`); medium-fast. |
| **100** | 豌豆射手僵尸 (`PeaShooterZombie`) | `212241` | 270 | 0 | 0 | 50 (`100 DPS`) | 4 | 4000 | `[]` | **Hybrid:** Shoots peas (`20 dmg / 1.5s`) at plants. |
| **101** | 樱桃射手僵尸 (`CherryShooterZombie`) | `212127` | 500 | 0 | 0 | 50 (`100 DPS`) | 4 | 3000 | `[]` | **Hybrid:** Shoots pink cherry bullets (`40 dmg / 1.5s`). |
| **102** | 超级樱桃射手僵尸 (`SuperCherryShooterZombie`) | `212292` | 720 | 0 | 0 | 50 (`100 DPS`) | 4 | 2000 | `[]` | **Hybrid:** Fires explosive cherry (`1000 dmg` cross splash, `6.0s` interval; blocked from splash by Wall-nut/Pumpkin at Diff ≤ 4). |
| **103** | 坚果僵尸 (`WallNutZombie`) | `212334` | 270 | 1100 | 0 | 50 (`100 DPS`) | 4 | 3000 | `[]` | **Hybrid:** Walking Wall-nut head (`1100 HP` Class-1 armor, total `1370`). |
| **106** | 铁桶坚果僵尸 (`BucketNutZombie`) | `212116` | 270 | 2200 | 0 | 50 (`100 DPS`) | 4 | 2000 | `EliteZombie` | **Hybrid:** `2200 HP` Class-1 armor; dies if Magnet removes bucket; drops bucket on kill. |
| **107** | 樱桃坚果僵尸 (`CherryNutZombie`) | `212124` | 270 | 1100 | 0 | 50 (`100 DPS`) | 4 | 1000 | `[]` | **Hybrid:** `1100 HP` Class-1 armor; halves all cherry explosion damage taken. |

### 2.5 Core Gameplay Rules Verified in `DetailStrings.json` (`path_id=4690`)

- **Day Natural Sky Sun:** Drops `25 sun` every **7.5 seconds**; sun denominations are `5, 15, 25, 50, 75`; max sun cap = `50,000`.
- **4 Tile Occupancy Slots:** `主位` (Main), `罩壳` (Shell/Pumpkin), `载体` (Carrier/Lily Pad/Pot), `飞行` (Flying/Blover fusions). Compact plants (Puff-shroom class) allow up to 3 per tile.
- **Difficulty Modifiers (0–6):** Diff 4: `-30%` damage taken, `+0.1×` speed; Diff 5: `-60%` damage taken, `+0.2×` speed; Diff 6 (Skin Challenge): `+40%` HP over Diff 5, wave 1 arrival reduced from **`15s` -> `3s`**, natural wave interval reduced from **`30s` -> `10s`** (explicitly confirming standard natural wave interval = **`30s`** and wave 1 arrival = **`15s`**!).
- **Tools:** Shovel (`0s` CD), Plant Glove (`10s` CD, unlocked after Adventure Lv 4; `1/3` CD for compact/carrier/flying), Time-Slow (`0.2×` fixed game speed), Fertilizer (unlocked Lv 13, spawns every `70s`, heals `1×` max HP + finishes timers).
- **Armor & Critical Threshold:** Percentage HP checks count Body + Class-1 (head) armor, excluding Class-2 (held) armor. Head-drop critical threshold is `1/3` base body HP (`90 HP` for 270 HP zombies).

---

## 3. Goal 2 — Lawn Grid, Coordinate Ratios, Camera, PPU & Prefab Geometry

### 3.1 Unity Project, Camera & UI Scaling Settings

Sources: `raw_assets/unity_project_settings.json`, `raw_assets/inventory_summary.json`, `raw_assets/scenes_readable.json`, `raw_assets/extra_prefabs_and_canvas.json`.

| Setting / Asset | File & `path_id` | Verified Value |
| :--- | :--- | :--- |
| Default Window Resolution | `globalgamemanagers` `PlayerSettings` | **`1280 × 720`** (16:9 landscape; `bundleVersion: "4.1"`) |
| Physics Fixed Timestep | `globalgamemanagers` `TimeManager` | **`0.02 s`** (50 Hz physics; max timestep `0.333333 s`) |
| Physics2D Gravity | `globalgamemanagers` `Physics2DSettings` | `(0.0, -9.81)`, `QueriesHitTriggers = true` |
| `level0` Main Camera | `level0` `Camera pid=15` (`GO pid=5`) | Orthographic, **`orthographic_size = 5.0`** (visible world height = **`10.0`** units; at 16:9 visible width = **`17.778`** units), `pos = (0, 0, -200)`, `near = 0.3`, `far = 1000.0` |
| `level0` CanvasScaler (both `Canvas` & `CanvasUp`) | `level0` `pid=37`, `pid=47` | `uiScaleMode = ScaleWithScreenSize (1)`, **`referenceResolution = 1920 × 1080`**, `referencePixelsPerUnit = 100.0`, **`screenMatchMode = Expand (1)`**, `matchWidthOrHeight = 1.0` |
| `level1` (`NewPVZ`) Main Camera & CanvasScaler | `level1` `Camera pid=10`, `CanvasScaler pid=26` | Orthographic, **`orthographic_size = 4.5`** (visible height `9.0` units); `referenceResolution = 1920 × 1080`, `Expand`, `matchWidthOrHeight = 0.0` |
| Physics2D Collision Layers | `globalgamemanagers` `TagManager` | `3=Explode`, `4=Water`, `5=UI`, `6=Bullet`, `7=Zombie`, `9=Plant`, `10=TorchWood`, `11=Player`, `12=Ladder`, `13=ZombieBullet`, `14=BilliardBall`, `15=Block`, `16=AirProjectile` |
| Lane Sorting Layers | `globalgamemanagers` `TagManager` | Strictly lane-ordered for lanes `0..11`: `pumpkinbackN -> plantlowN -> plantN -> pumpkinfrontN -> flyN -> zombieN -> bulletN -> particleN` (plus `iceroad`, `fog`, `coin`, `UI`). |

### 3.2 Lawn Background & 5×9 Grid Geometry

Sources: `raw_assets/grid_and_backgrounds.json`, `raw_assets/final_details_verification.json`.

1. **5-Row Day Lawn (`background/prefab/day`, `resources.assets` `GO pid=48921`):**
   - Root `Day` transform: `local_pos = (-10.0, +5.0, 0.0)`, `scale = (1.0, 1.0, 1.0)`.
   - Child `bg` (`pid=48119`): `local_pos = (+12.0, -10.0, 0.0)`, **`scale = (1.7, 1.7, 1.7)`**.
   - Grandchild background sprite `bg` (`pid=51460`, `Sprite bg pid=10295`): **`1400 × 600 px`**, **`PPU = 100.0`** -> `14.0 × 6.0` unscaled -> **`23.80 × 10.20` Unity world units** after `1.7×` parent scale; world center `(+2.0, +0.1)`, spanning `X ∈ [-9.9, +13.9]`, `Y ∈ [-5.0, +5.2]`.
   - **5 Lane Floor Anchors (`floor0..floor4`, `Assembly-CSharp::FloorMgr`):**
     - `floor0` (`pid=75695`): local `(11.25, -2.90)` -> **world Y = `+2.10`**
     - `floor1` (`pid=41370`): local `(11.2816, -4.60)` -> **world Y = `+0.40`**
     - `floor2` (`pid=65043`): local `(11.2816, -6.30)` -> **world Y = `-1.30`**
     - `floor3` (`pid=58705`): local `(11.2816, -8.00)` -> **world Y = `-3.00`**
     - `floor4` (`pid=52595`): local `(11.2816, -9.70)` -> **world Y = `-4.70`**
   - **Exact 5-Row Cell Height:** **`1.70` Unity world units/row** (5 rows span `8.50` world units = `85.0%` of the `10.0`-unit `orthographic_size = 5.0` viewport height).
   - **House Lose Trigger (`checklose`, `pid=76846`, `Assembly-CSharp::GameLose`):** `scale = 1.7`, `BoxCollider2D` offset `(0.5, -2.5)` size `(2.0, 10.0)` -> world center `(-9.15, +0.75)`, size `(3.40, 17.0)`, **right lose edge at world `X = -7.45`**.
2. **6-Row Day Lawn (`background/prefab/day_6`, `GO pid=48909`):**
   - `floor0..floor5` local Y = `-2.61, -4.06, -5.51, -6.96, -8.41, -9.86` -> **exact 6-row cell height = `1.45` Unity world units/row**.
3. **Serialized Unity `Grid` Assets (`grid_and_backgrounds.json`):**
   - `background/prefab/gridmap` (`Grid pid=210044, 210045, 210046`): **`m_CellSize = (1.35, 1.67, 0.0)`**, `m_CellGap = (0, 0, 0)` (cell aspect ratio **`W/H = 0.8084`**, `DrawLayer` half-cell offset `(0.675, 0.835)`).
   - `GardenPrefab` (`Grid pid=210043`): `m_CellSize = (1.43, 1.54, 0.0)`.
   - `NewPVZ/GridXY` material (`pid=51`): default `_GridSize = (10, 5)`, `_ColumnWidth = 1.0`, `_RowWidth = 1.0` (dynamically set by `NewPVZ.GridManager`).
4. **Coordinate Mapping Ratio Summary for Godot 4 (1920×1080 `canvas_items` + `expand`):**
   - At `orthographic_size = 5.0` (10.0 Unity units = 1080 reference pixels -> **`108 px / Unity unit`**):
     - A 5-row lane height of `1.70` Unity units = **`183.6 px`** (85% of 1080p height = `918 px` for 5 lanes, leaving `162 px` top HUD bar).
     - Using `GridMap`'s serialized `W/H = 1.35 / 1.67 = 0.8084` ratio (or cross-verifying exact `Board` column width from `@re-code`), a cell width of ~`1.35–1.37` Unity units = **`~146–148 px`** (`9` columns = `~1314–1332 px` = ~`69%` of 1920px width, leaving clean space on iPhone landscape for left house/mowers + right zombie entry + Dynamic Island safe area!).

### 3.3 Sprite PPU, Prefab Colliders & Projectile Muzzle Offsets

Sources: `raw_assets/deep_plants_anims_colliders.json`, `raw_assets/deep_bullets_colliders.json`, `raw_assets/deep_zombies_anims_colliders.json`, `raw_assets/extra_prefabs_and_canvas.json`, `raw_assets/final_details_verification.json`.

**Universal Sprite PPU:** Every inspected plant, zombie, bullet, background, and sun sprite uses **`m_PixelsToUnits = 100.0`** (only helper `Circle` icon on `Day_6`/`IZDay` root uses `256.0`). World sizing is controlled via prefab root `m_LocalScale`.

| Prefab (`ResourceManager` Path) | Root `path_id` | Root Scale | Physics Layer | World-Scaled Colliders `(center X, Y) / size (W × H)` (Unity Units) | World-Scaled `Shoot` Offset `(X, Y)` |
| :--- | :---: | :---: | :---: | :--- | :---: |
| `plants/peashooter/peashooterprefab` | `41944` | `0.23` | `9` (`Plant`) | Col1 (`138527`): `(-0.025, 0.561)` / **`1.028 × 1.004`**; Col2 (`139698`): `(0.217, 0.715)` / **`0.577 × 1.334`** | **`(+0.368, +0.848)`** (`pid=53442`) |
| `plants/sunflower/sunflowerprefab` | `52176` | `0.33` | `9` (`Plant`) | Col1 (`139831`): `(-0.010, 0.621)` / **`1.028 × 1.074`**; Col2 (`138380`): `(0.289, 0.691)` / **`0.566 × 1.194`** | N/A |
| `plants/wallnut/wallnutprefab` | `56176` | `0.30` | `9` (`Plant`) | Col1 (`141811`): `(0.001, 0.632)` / **`1.054 × 1.222`**; Col2 (`140318`): `(0.208, 0.811)` / **`0.548 × 1.572`** | N/A |
| `plants/potatomine/potatomineprefab` | `50324` | `0.25` | `9` (`Plant`) | Col1 (`140734`): `(-0.001, 0.578)` / **`1.125 × 0.793`**; Col2 (`140270`): `(0.035, 0.443)` / **`0.485 × 0.514`** | N/A |
| `plants/cherrybomb/cherrybombprefab` | `42548` | `0.33` | `9` (`Plant`) | Col1 (`140442`): `(-0.003, 0.604)` / **`1.287 × 1.039`**; Col2 (`139663`): `(0.260, 0.763)` / **`0.757 × 1.372`** | N/A |
| `plants/_mixer/peasunflower/peasunflowerprefab` | `52259` | `0.23` | `9` (`Plant`) | Col1 (`140920`): `(-0.025, 0.691)` / **`1.028 × 1.264`**; Col2 (`139482`): `(0.179, 0.767)` / **`0.512 × 1.361`** | **`(+0.521, +1.148)`** (`pid=61588`) |
| `plants/_mixer/cherryshooter/cherryshooterprefab` | `41953` | `0.23` | `9` (`Plant`) | Col1 (`140234`): `(-0.030, 0.619)` / **`1.089 × 1.120`**; Col2 (`139707`): `(0.116, 0.691)` / **`0.546 × 1.286`** | **`(+0.368, +0.848)`** (`pid=53450`) |
| `plants/_mixer/nutshooter/nutshooterprefab` (`PeaNut`) | `46931` | `0.30` | `9` (`Plant`) | Col1 (`140356`): `(0.019, 0.707)` / **`1.002 × 1.261`**; Col2 (`139715`): `(0.179, 0.750)` / **`0.544 × 1.478`** | **`(+0.480, +0.915)`** (`pid=69339`) |
| `plants/_mixer/supercherryshooter/...` | `53772` | `0.24` | `9` (`Plant`) | Col1 (`139860`): `(-0.005, 0.585)` / **`1.210 × 1.048`**; Col2 (`141871`): `(0.263, 0.692)` / **`0.684 × 1.252`** | **`(+0.457, +0.872)`** (`pid=48271`) |
| `bullet/prefabs/bullet_pea` | `38213` | `1.00` | `6` (`Bullet`) | Box (`140474`, trigger): `(0, 0)` / **`0.400 × 0.400`** | — |
| `bullet/prefabs/bullet_cherry` | `69667` | `0.20` | `6` (`Bullet`) | Box (`138799`, trigger): `(0, -0.005)` / **`0.426 × 0.386`** | — |
| `bullet/prefabs/bullet_pea_bombcherry` | `38217` | `1.00` | `6` (`Bullet`) | Box (`140477`, trigger): `(0, 0)` / **`0.400 × 0.400`** | — |
| `bullet/prefabs/bullet_nut` | `57672` | `0.10` | `6` (`Bullet`) | Box (`139823`, trigger): `(0, 0)` / **`0.358 × 0.417`** | — |
| `bullet/prefabs/bullet_normalsun` | `72188` | `1.50` | `6` (`Bullet`) | Box (`139658`, trigger): `(0, 0)` / **`1.200 × 1.200`** | — |
| `zombies/_prefab/normalzombie` | `82459` | `0.31` | `7` (`Zombie`) | Box (`140102`, trigger): **`(+0.387, +2.223)` / `0.808 × 1.974`** | — |
| `zombies/_prefab/conezombie` | `50742` | `0.31` | `7` (`Zombie`) | Box (`139450`, trigger): **`(+0.385, +2.223)` / `0.841 × 1.974`** | — |
| `zombies/_prefab/bucketzombie` | `66052` | `0.30` | `7` (`Zombie`) | Box (`138612`, trigger): **`(+0.369, +2.151)` / `0.779 × 1.910`** | — |
| `zombies/_prefab/polevaulterzombie` | `55988` | `1.25` | `7` (`Zombie`) | Box (`138679`, trigger): **`(+0.564, +1.004)` / `0.646 × 1.932`** | — |
| `zombies/_prefab/paperzombie` | `79817` | `0.26` | `7` (`Zombie`) | Box (`138688`, trigger): **`(+0.048, +0.990)` / `0.907 × 1.827`** | — |
| `mower/lawn/lawnmowerprefab` | `79695` | `0.30` | — | Box (`140096`, trigger): **`(-0.294, +1.455)` / `1.032 × 2.841`** | — |

> **Architectural Pattern:** Every standard plant carries **two** `BoxCollider2D` triggers on layer `9`: Col1 (~`1.03 × 1.0–1.26` world units, centered on tile) and a narrower, right-shifted Col2 (~`0.55 × 1.2–1.5` world units, shifted `+0.18..+0.29` right toward oncoming zombies). Standard projectiles (`Bullet_pea`, `Bullet_cherry`, `Bullet_nut`, `Bullet_pea_bombCherry`) converge tightly around **`0.36–0.43` world units square** (~`0.28–0.32` cell width).

---

## 4. Goal 3 — Animation Timing Curves, Hit-Flash Shaders & VFX

### 4.1 Exact `AnimationClip` & `AnimatorController` Timings (60 FPS)

Sources: `raw_assets/exact_animations_report.json`, `raw_assets/anims_and_vfx_summary.txt`, `raw_assets/final_details_verification.json`.  
All inspected clips author keyframes at **`m_SampleRate = 60.0 fps`**. **Effective duration** = `raw_duration / state_speed`.

| Entity (`AnimatorController` `path_id`) | Layer & State | State Speed | Clip (`path_id`) | Raw Dur (s) | **Effective Dur (s)** | Loop | Exact `AnimationEvent` Keyframes (`raw -> effective`) |
| :--- | :--- | :---: | :--- | ---: | ---: | :---: | :--- |
| **Peashooter** (`8139`) | L0 `idle` | `1.00` | `idle` (`5834`) | `2.0000` | **`2.0000`** | Yes | — |
| **Peashooter** (`8139`) | L1 `shoot` | **`2.00`** | `shoot` (`5835`) | `1.0000` | **`0.5000`** | No | **`AnimShoot`** @ `0.6667s` -> **`0.3333s`** |
| **SunFlower** (`8280`) | L0 `idle` | `1.00` | `idle` (`6218`) | `2.0000` | **`2.0000`** | Yes | — |
| **WallNut** (`8382`) | L0 `idle` | `1.00` | `idle` (`6504`) | `1.0000` | **`1.0000`** | Yes | — |
| **PotatoMine** (`8169`) | L0 `idle` (buried) | `1.00` | `idle` (`5899`) | `0.0833` | **`0.0833`** | Yes | — |
| **PotatoMine** (`8169`) | L0 `rise` | `1.00` | `rise` (`5901`) | `0.8333` | **`0.8333`** | No | `AnimStartRise` @ `0.000s`, `AnimRiseOver` @ **`0.8333s`** |
| **PotatoMine** (`8169`) | L0 `armed` | `1.00` | `armed` (`5897`) | `2.0000` | **`2.0000`** | Yes | — |
| **PotatoMine** (`8169`) | L0 `mashed` | `1.00` | `mashed` (`5900`) | `1.0000` | **`1.0000`** | No | `AnimMeshed` @ `0.000s` |
| **PotatoMine** (`8169`) | L1 `flash` (antenna) | `1.00` | `flash` (`5898`) | `0.0833` | **`0.0833`** | No | — |
| **CherryBomb** (`8003`) | L0 `idle` | `1.00` | `idle` (`5476`) | `2.5000` | **`2.5000`** | Yes | — |
| **CherryBomb** (`8003`) | L0 `Bomb` (fuse) | `1.00` | `Bomb` (`5461`) | `1.0000` | **`1.0000`** | No | `PlaySoundStart` @ `0.000s`, **`Bomb`** @ **`1.0000s`** |
| **CherryBomb** (`8003`) | L1 `shake` | `1.00` | `shake` (`6637`) | `0.2500` | **`0.2500`** | Yes | — |
| **PeaSunFlower** (`8426`) | L0 `idle` / L1 `shoot` | `1.00` / `2.00` | `6606` / `6607` | `2.0` / `1.0` | **`2.000`** / **`0.500`** | Y / N | **`AnimShoot`** @ `0.6667s` -> **`0.3333s`** |
| **CherryShooter** (`8393`) | L0 `idle` / L1 `shoot` | `1.30` / `2.00` | `6531` / `6532` | `2.0` / `1.0` | **`1.5385`** / **`0.500`** | Y / N | **`AnimShoot`** @ `0.6667s` -> **`0.3333s`** |
| **SuperCherryShooter** (`8439`) | L0 `idle` / L1 `shoot` | `1.40` / `2.00` | `6649` / `6650` | `2.0` / `1.0` | **`1.4286`** / **`0.500`** | Y / N | **`AnimShoot`** @ `0.6667s` -> **`0.3333s`** |
| **PeaNut / NutShooter** (`8420`, `7810`) | L0 `idle` / L1 `shoot` | `1.00` / `1.00` | `6590` / `6591` | `2.0` / `1.0` | **`2.000`** / **`1.000`** | Y / N | **`AnimShoot`** @ **`0.7500s`** |
| **SunBomb** (`8435`) | L0 `Bomb` / L1 `shake` | `1.00` / `1.00` | `6635` / `6637` | `1.0` / `0.25` | **`1.000`** / **`0.250`** | N / Y | `PlaySoundStart` @ `0.0s`, **`Bomb`** @ **`1.000s`** |
| **CherryNut** (`8392`) / **SunNut** (`8438`) | L0 `idle` | `1.00` | `6529` / `6647` | `1.0000` | **`1.0000`** | Yes | — |
| **PeaMine** (`8423`) | `rise` / `armed` / L1 `shoot` | `1.0` / `1.0` / `2.0` | `6602`/`6599`/`6603` | `0.833`/`2.0`/`1.0` | **`0.833`/`2.000`/`0.500`** | N/Y/N | `AnimRiseOver` @ `0.8333s`, **`AnimShoot`** @ **`0.3333s`** |
| **SunMine** (`8437`) | `rise` / `armed` / `mashed` | `1.00` | `6646`/`6642`/`6645` | `0.833`/`2.0`/`1.0` | **`0.833`/`2.000`/`1.000`** | N/Y/N | Same lifecycle events as PotatoMine |
| **PotatoNut** (`8428`) | L0 `idle` / L1 `flash` | `1.00` | `6612` / `6613` | `2.0` / `0.0833` | **`2.000`** / **`0.0833`** | Y / N | — |
| **CherryMine** (`8159`) | L0 `idle` | `1.00` | `idle` (`5855`) | `2.0167` | **`2.0167`** | Yes | — |
| **NormalZombie** (`8571`, also Cone/Bucket) | L0 `idle` | `0.70` | `idle` (`7157`) | `2.0000` | **`2.8571`** | Yes | — |
| **NormalZombie** (`8571`) | L0 `walk` / `walk2` | `0.40` / `0.50` | `7161` / `7162` | `1.9167` | **`4.7917`** / **`3.8333`** | Yes | — |
| **NormalZombie** (`8571`) | L0 `attack` / `attack2` | `1.00` | `attack` (`7155`) | `1.3500` | **`1.3500`** | Yes | **`PlayEatSound`** @ **`0.3333s`** & **`1.1000s`** (2 bites/loop!) |
| **NormalZombie** (`8571`) | L0 `die` | `1.00` | `die` (`7156`) | `1.3333` | **`1.3333`** | No | `PlayFallSound` @ **`1.0000s`**, `DestoryZombie` @ **`1.3333s`** |
| **FlagZombie** (`8573`) | L0 `walk` / L1 `flag` | `1.00` / `1.00` | `7168` / `7166` | `1.9167` / `0.6667` | **`1.9167`** / **`0.6667`** | Yes | `attack` (`7163`, `1.35s`) & `die` (`7165`, `1.3333s`) match NormalZombie |
| **PeaShooterZombie** (`8555`) | L0 `walk` / L1 `shoot` | `0.50` / `2.00` | `7083` / `7082` | `1.9167` / `1.0` | **`3.8333`** / **`0.5000`** | Y / N | **`AnimShoot`** @ `0.6667s` -> **`0.3333s`** |
| **PolevaulterZombie** (`8623`) | `walk` (run) / `jump` / `walk2` | `2.5` / `2.0` / `0.5` | `7425`/`7424`/`7426` | `3.0`/`3.5`/`3.333` | **`1.200`/`1.750`/`6.667`** | Y/N/Y | `JumpFail` @ `1.000s`, `JumpOver` @ **`1.750s`**; `die` eff **`1.2037s`** |
| **PaperZombie** (`8545`) | `walk` / `losePaper` / `walk2` / `attack2` | `0.4`/`1.0`/`1.0`/`3.0` | `7048`/`7047`/`7049`/`7044` | `2.0`/`2.0`/`2.017`/`2.0` | **`5.0`/`2.0`/`2.017`/`0.667`** | Y/N/Y/Y | `AngrySound` @ `1.9167s`; enraged `attack2` 3× faster (`0.6667s`) |
| **Sun Item** (`items/sun/sun`, `7910`) | L0 `Solar` | `0.80` | `Solar` (`5222`) | `16.0000` | **`20.0000`** | Yes | — |

### 4.1.1 Decoded Zombie Root-Motion Base Walk Speeds (`u/s` & `cells/s`)

Sources: `raw_assets/decode_zombie_root_motion.py` -> `raw_assets/zombie_root_motion_speeds.json`.  
All inspected zombie `Animator` components (`NormalZombie pid=142030`, `FlagZombie pid=142031`, `PolevaulterZombie pid=142741`, `PaperZombie pid=142692`, `PeaShooterZombie pid=142901`) set **`m_ApplyRootMotion = true`**, and every zombie walk/run/jump `AnimationClip` bakes horizontal displacement into the root transform `m_LocalPosition.x` `StreamedClip` curve (`path=0, attribute=1`). Because Unity Generic root motion transforms local displacement by the root GameObject's `m_LocalScale` (`0.31` Normal/Cone/Flag/PeaShooterZ/WallNutZ/CherryNutZ; `0.30` Bucket; `0.26` Paper; `1.25` Polevaulter), world base speed (at `animator.speed = 1.0`, prior to runtime `theOriginSpeed ∈ [1.0, 1.4]` randomization) equals `(|Δx_local| × root_scale) / effective_loop_sec`. Dividing by verified column width `const_x = 1.35 u/cell` yields exact `cells/s`:

| Zombie & State | Clip `path_id` | Raw `Δx` (local) | Eff. Loop (s) | Root Scale | **Base Speed (`u/s`)** | **Base Speed (`cells/s`)** | With `1.0–1.4×` Rand (`cells/s`) |
| :--- | :---: | ---: | ---: | :---: | ---: | ---: | :---: |
| **Normal / Cone** `walk` (`spd=0.40`) | `7161` | `-2.62000` | `4.7917` | `0.31` | **`0.16950`** | **`0.12556`** | `0.126 – 0.176` |
| **Normal / Cone** `walk2` (`spd=0.50`) | `7162` | `-2.54839` | `3.8333` | `0.31` | **`0.20609`** | **`0.15266`** | `0.153 – 0.214` |
| **BucketZombie** `walk` / `walk2` | `7161` / `7162` | `-2.620` / `-2.548` | `4.792` / `3.833` | `0.30` | **`0.16403` / `0.19944`** | **`0.12151` / `0.14773`** | `0.122 – 0.207` |
| **PeaShooterZ / WallNutZ / CherryNutZ** `walk2` | `7083`/`7084`/`7062` | `-2.54839` | `3.8333` | `0.31` | **`0.20609`** | **`0.15266`** | `0.153 – 0.214` |
| **FlagZombie** `walk` (`spd=1.00`*) | `7168` | `-2.54839` | `1.9167` | `0.31` | **`0.41217`**\* | **`0.30531`**\* | *Subject to C# `FlagZombie` `animator.speed`* |
| **PaperZombie** `walk` (`spd=0.40`) | `7048` | `-3.24593` | `5.0000` | `0.26` | **`0.16879`** | **`0.12503`** | `0.125 – 0.175` |
| **PaperZombie** `walk2` enraged (`spd=1.00`) | `7049` | `-3.24593` | `2.0167` | `0.26` | **`0.41848`** | **`0.30999`** | `2.48×` walk (matches Almanac `×2.5`) |
| **PolevaulterZombie** `run` (`spd=2.50`) | `7425` | `-0.39360` | `1.2000` | `1.25` | **`0.41000`** | **`0.30370`** | `0.304 – 0.425` |
| **PolevaulterZombie** `walk` post-vault (`spd=0.50`) | `7426` | `-0.57100` | `6.6667` | `1.25` | **`0.10706`** | **`0.07931`** | `0.079 – 0.111` |
| **PolevaulterZombie** `jump` (`spd=2.00`) | `7424` | `-1.82640` | `1.7500` | `1.25` | `1.30457` (`-2.283 u` total) | `0.96635` (**`1.691 cells`** vault) | — |

> **Cross-Species Scale Proof:** `NormalZombie` (`scale=0.31`), `PaperZombie` (`scale=0.26`), and `PolevaulterZombie` (`scale=1.25`) have completely different unscaled raw curves (`0.547`, `0.649`, `0.328 u/s`), yet once multiplied by prefab `root_scale`, Normal (`0.1695 u/s`) and Paper (`0.1688 u/s`) converge to **`0.169 u/s` (`0.125 cells/s`)**, Paper enraged (`0.4185 u/s`) matches Polevaulter run (`0.4100 u/s`) at `~2.48×` normal speed, and Polevaulter vaults `1.691` cells — independently proving Unity's `root_scale`-transformed root motion.

### 4.2 Hit-Flash, Fusion Glow & Custom Shaders / Materials

Sources: `raw_assets/shaders_and_materials_full.json`, `raw_assets/summary_report_dump.txt`.

| Shader Name (`resources.assets` `path_id`) | Key Uniform Properties | Associated Materials (`path_id`, RM Path) | Usage & Evidence |
| :--- | :--- | :--- | :--- |
| **`Shader Graphs/Brightness`** (`4436`) | `_MainTex`, **`_Brightness`** (float, def `1.0`), **`_Transparent`** (float, def `1.0`), `_StencilRef/Comp/Op` | `Brightness` (`pid=4`, `shaders/brightness`), `FlashMaterial` (`pid=97`, `shaders/mt/flashmaterial`), `Default` (`pid=95`, `shaders/mt/default`), `canflash` (`pid=105`, `shaders/mt/canflash`) | **Core Hit-Flash Shader.** Assigned to virtually every plant & zombie `SpriteRenderer` prefab. Cross-verified with `@re-code` #7 (`Core.GameMaterial.SetBrightness`, `Plant.FlashUpdate`, `Zombie.FlashUpdate`). |
| **`Shader Graphs/White`** (`4454`) | `_MainTex`, `_Brightness` (`1.0`), `_Transparent` (`1.0`) | `White` (`pid=22`, `shaders/white`) | Full-white silhouette flash / highlight variant. |
| **`Shader Graphs/Colorful`** (`4437`) | `_MainTex`, `_Brightness` (`1.0`), `_Color` | `Colorful` (`pid=5`), `white` (`pid=107`, `shaders/mt/white`) | Tinted brightness/flash overlay. |
| **`Shader Graphs/Glow`** (`4435`) | Texture2D glow asset | `Glow` (`pid=3`, `shaders/glow/glow`) | Additive/aura glow shader (plus particle material `Glow` `pid=38` using `Particles/Standard Unlit`). |
| **`Shader Graphs/SuperLight`** (`4455`) | `_MainTex`, `_Color` | `SuperLight` (`pid=23`, `pid=89`, `shaders/superlight/superlight`) | High-intensity highlight / fusion / ultimate bloom glow. |
| **`Shader Graphs/MixTex`** (`4439`) | `_Upper`, `_Lower`, `_CrossLength` (`0.1`) | `MixTex` (`pid=7`), `DayAndNight` (`pid=82`) | Dual-texture vertical crossfade blend shader. |
| **`Shader Graphs/Shield`** (`4463`) | `_MainTex`, `_Color`, `_Density`, `_width` (`0.9`) | `Shield` (`31`, `83`), `Shield_dark` (`84`), `Shield_machineNut` (`85`), `Shield_obsidian` (`86`), `Shield_particle` (`87`) | Energy shield aura around shielded/fused Wall-nuts. |
| **`Shader Graphs/FadeDeath`** (`4464`) | `_MainTex`, `_Fade` (`0.0`–`0.4`), `_Scale` (`5.0`–`7.3`), `_Color` | `FadeDeath` (`pid=32`, `pid=96`) | Dissolve death effect. |
| **`Shader Graphs/Frame_iridescent`** (`4445`) / **`Frame_random`** (`4447`) | `_UnscaleTime`, `_Lerp`, `_Speed`, `_Pow` (`3.0`), `_Color`, `_Color2` | `Frame_iridescent` (`13`, `93`), `Frame_random` (`15`, `94`) | Iridescent / animated fusion & high-tier card borders. |
| **`Custom/UI/UIHighlightWithMaskSupport`** (`4469`) | `_HighlightColor`, `_HighlightIntensity` (`2.0`), Stencil mask props | `UIHighlight` (`pid=91`, `shaders/ui/uihighlight`) | UI card / Almanac hover & fusion-eligible highlight (documented in `README` TextAsset `pid=4503`). |
| **`Custom/IceFrozenEffect`** (`4474`) / **`IceDoomEffect`** (`4479`) | `_IceColor`, `_FrostAmount` (`0.5`), `_FrostScale` (`8.0`), `_GlossIntensity` (`0.8`), `_RimIntensity`, `_Brightness` (`1.0`) | `Ice` (`pid=100`), `IceDoom` (`pid=101`) | Frozen status shader with rim & frost sparkle. |
| **`Mobile/Particles/Additive`** (`4467`) | Additive particle blend | `SunEmmit` (`pid=109`), `SunParticle` (`pid=110`) | Sun orb glow & sparkle particles. |
| **`NewPVZ/GridXY`** (`4481`) | `_GrassColorA/B`, `_GridLineColor`, `_HighlightColor`, `_ColumnWidth`, `_RowWidth`, `_GridOrigin`, `_GridSize` | `GridXY` (`pid=51`) | Procedural checkerboard lawn & hover tile highlight shader. |

### 4.3 Particle Systems & VFX Prefabs (Fusion, Explosions, Splats, Planting)

Sources: `raw_assets/exact_vfx_particles_report.json`, `raw_assets/anims_and_vfx_summary.txt`, `raw_assets/final_details_verification.json`.

| Particle Prefab (`ResourceManager` Path) | Root `path_id` | Sub-PS Count | Duration (s) | Lifetime (s) | Start Speed | Start Size | Material(s) | Notes |
| :--- | :---: | :---: | ---: | ---: | ---: | ---: | :--- | :--- |
| `particle/prefabs/bombcloud_white` | `42579` | 3 (`Main`, `Small`, `Text`) | `1.0` (`Text 0.5`) | `1.0` (`0.5`) | `7.0` / `12.0` / `0` | `1.5` / `0.75` / `2.0` | `Sprite-Lit-Default` | White fusion / blast puff cloud + pop text layer. |
| `particle/prefabs/whitebombcloud` | `60172` | 3 (`Main`, `Small`, `Text`) | `1.0` (`Text 0.5`) | `1.0` (`0.5`) | `3.0` / `5.0` / `0` | `0.75` / `0.5` / `2.0` | `Sprite-Lit-Default` | Compact white fusion cloud burst (ideal reference for `vfx_scene` fusion pop!). |
| `particle/prefabs/bombcloud` | `42570` | 3 (`Main`, `Small`, `Text`) | `1.0` (`Text 0.5`) | `1.0` (`0.5`) | `7.0` / `12.0` / `0` | `1.5` / `0.75` / `2.0` | `Sprite-Lit-Default` | Cherry Bomb 3×3 explosion cloud + `"POWIE!"` text pop. |
| `particle/prefabs/sunbombcloud` | `42576` | 3 (`Main`, `Small`, `Text`) | `1.0` (`Text 0.5`) | `1.0` (`0.5`) | `7.0` / `12.0` / `0` | `1.5` / `0.75` / `2.0` | `Sprite-Lit-Default` | Sun-Bomb explosion cloud. |
| `particle/prefabs/bombcloud_sun` | `79471` | 2 | `1.0` | `1.0` | `3.0` / `5.0` | `0.75` / `0.25` | `Sprite-Lit-Default` | Compact solar cloud burst. |
| `particle/prefabs/bombcloud_vision_glow` | `64920` | 1 | `1.0` | `1.0` | `7.0` | `0.60` | `Sprite-Lit-Default` | Glow puff burst. |
| `particle/prefabs/potaoexplode` | `85571` | 7 + Animator `Puxi` (`7936`) | `0.8` (`Puxi 0.417s`) | `0.8` | `15.0` | `1.0` | `Sprite-Lit-Default` | Potato Mine `"SPUDOW!"` multi-debris burst. |
| `particle/prefabs/potatorise` | `67393` | 5 | `1.0` | `1.0` | `0.0` | `0.20` | `Sprite-Lit-Default` | Dirt clods on Potato Mine arming/rising. |
| `particle/prefabs/peasplat` / `cherrysplat` / `splat_sun` / `splat_white` | `40186` / `40170` / `38406` / `40169` | 1 each | **`0.5`** | **`0.5`** | **`5.0`** | **`0.50`** | `Default-ParticleSystem` | Standardized bullet-hit splat burst (`0.5s` one-shot). |
| `particle/prefabs/cherrynutpartical` / `nutpartical` | `39283` / `39284` | 1 | `0.7` | `0.7` | `10.0` | `0.80` | `Sprites-Default` / `Sprite-Lit-Default` | Shell fragments when Wall-nut / Cherry-nut is damaged. |
| `particle/prefabs/dirt` / `dirtsplat` | `69563` / `78467` | 1 | `0.1` / `0.3` | `0.3` | `15.0` / `5.0` | `1.0` / `0.5` | `Sprite-Lit-Default` / `Default-ParticleSystem` | Soil burst on planting. |
| `particle/prefabs/star` / `starsplat` | `40176` / `40168` | 1 | `0.15` / `0.5` | `0.15` / `0.5` | `2.0` / `5.0` | `0.2` / `0.5` | `Default-ParticleSystem` | Sparkle / star impact particles. |
| `particle/prefabs/health` | `87194` | 1 | `0.75` | `0.75` | `2.0` | `0.10` | `Sprite-Lit-Default` | Healing feedback (e.g. Cherry-nut `+200 HP` heal, Fertilizer). |

---

## 5. Explicit UNVERIFIED / GAP Ledger (Asset-Only Scope)

The following runtime parameters are **NOT** serialized in `data.unity3d` assets and must be taken from `@re-code`'s `docs/evidence/code_analysis.md` (IL2CPP binary disassembly) — **never guessed**:

| Item | Status in `data.unity3d` | Where It Lives / Cross-Reference |
| :--- | :--- | :--- |
| **Exact 5×9 Day Lawn Column X Origin & Column Spacing** | **UNVERIFIED / GAP** in `background/prefab/day` (only the 5 row `floor0..floor4` Y anchors at spacing `1.70` are serialized on `Day`; `GridMap` serializes `1.35 × 1.67` for custom terrain). | Computed in C# `Board` / `Mouse` (`GetBoxX`, `GetColumnFromX`) -> cross-reference `code_analysis.md`. |
| **Adventure Levels 1–5 Wave Spawn Timelines & Dynamic Wave Advancement** | **UNVERIFIED / GAP** (no Adventure 1–5 wave JSON TextAssets exist; `DetailStrings.json` only confirms standard Wave 1 arrival `15s` and natural interval `30s`). | Hardcoded in C# `InitZombieList` & `Board` wave manager -> cross-reference `code_analysis.md`. |
| **Fusion HP Inheritance Rules & Recipe Order Symmetry** | **UNVERIFIED / GAP** (`LawnStrings.json` confirms Potato Mine arming-timer inheritance and Wall-nut splash-block retention, NOT the exact HP formula on fusion or A+B vs B+A symmetry). | Hardcoded in C# `MixData` & `CreatePlant` -> cross-reference `code_analysis.md`. |
| **Exact Hit-Flash Duration (s) & Peak `_Brightness` Scalar** | **UNVERIFIED / GAP** (`data.unity3d` proves `Shader Graphs/Brightness` + uniform `_Brightness` default `1.0`, not the runtime peak float or countdown seconds). | Hardcoded in C# `Plant.FlashUpdate` / `Zombie.FlashUpdate` -> cross-reference `code_analysis.md`. |
| **Projectile Velocity (units/sec)** | **UNVERIFIED / GAP** in `data.unity3d` (zombie base walk speeds ARE now bit-exact decoded from root-motion curves in Section 4.1.1; only runtime `FlagZombie` `animator.speed` multiplier and bullet velocities are C#-only). | Hardcoded in C# `Bullet` & `FlagZombie` subclasses -> cross-reference `code_analysis.md` (`6.0 u/s` standard pea, `2.4 u/s` rolling nut). |
| **Exact Fusion Event VFX Prefab Binding** | **UNVERIFIED / GAP** (`data.unity3d` contains `WhiteBombCloud`, `BombCloud_white`, `Splat_white`, `BombCloud_vision_glow`, etc., but C# `CreateParticle` enum maps which prefab plays on fusion). | Hardcoded in C# `CreateParticle` / `CreatePlant` -> cross-reference `code_analysis.md`. |

---

## 6. Saved Raw Evidence Files (`docs/evidence/raw_assets/`)

- `rea_capabilities.json`, `rea_desktop_app.json`, `rea_data_unity3d_artifact.json`, `rea_data_unity3d_entropy.json`, `rea_resources_artifact.json` (`rea@7.2.0` outputs)
- `inventory_summary.json`, `unity_project_settings.json`, `text_assets_index.json`, `resource_manager_paths.json`, `mono_scripts_game.json`
- `LawnStrings.json`, `ZombieStrings.json`, `DetailStrings.json`, `PlantEvolutionData.json`, `ShootingAlmanacIndex.json`, `level1.json`, `DrawCards.json`
- `almanac_priority_plants.json`, `almanac_priority_zombies.json`, `decoded_plant_data_assets.json` (782/782), `decoded_zombie_data_assets.json` (244/244), `scriptable_objects_raw.json`
- `grid_and_backgrounds.json`, `scenes_level0_level1.json`, `scenes_readable.json`, `extra_prefabs_and_canvas.json`
- `deep_plants_anims_colliders.json`, `deep_bullets_colliders.json`, `deep_zombies_anims_colliders.json`, `deep_particles_vfx.json`
- `exact_animations_report.json`, `exact_vfx_particles_report.json`, `anims_and_vfx_summary.txt`, `zombie_root_motion_speeds.json`, `shaders_and_materials_full.json`, `shaders_index.json`, `materials_filtered.json`, `final_details_verification.json`, `summary_report_dump.txt`
- Reproducible read-only extraction scripts: `scan_unity3d.py`, `extract_key_data.py`, `extract_almanac_and_so.py`, `parse_almanac.py`, `decode_all_data_assets.py`, `extract_grid_and_anims.py`, `inspect_grid_summary.py`, `extract_priority_deep.py`, `summarize_all_findings.py`, `extract_anims_and_vfx_exact.py`, `extract_final_details.py`, `extract_zombie_walk_speeds.py`, `decode_zombie_root_motion.py`
