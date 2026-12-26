# iPhone (iOS) Readiness & Native PvZ2 Visual Fidelity Audit Report

**Project**: PvZ Fusion Remake (`pvz_fusion_godot/`, Godot 4.3-stable Mobile renderer)  
**Audited Commit**: `551939f` (`main`)  
**Audit Date**: 2026-12-25  
**Resolution Status**: **ALL SPRINTS 1–3 COMPLETE & VERIFIED** (`A1`–`A8`, `B1`–`B7`, plus all 6 follow-up hardening fixes from live Vulkan GPU verification and read-only OpenAI Codex CLI diff review).  
**Automated Test Baseline**: `tools/verify_pvz_fusion.ps1 -BuildWindows` — **14/14 PASS** (0 errors, 0 warnings, 0 leaks; 76 mipmapped painted PNG assets + full iOS icon & launch screen pack verified on Windows Vulkan Forward Mobile).

---

## 1. Executive Summary & Architectural Clarification

### Standalone iOS App vs. "Mod"
- **Important platform fact**: The local `pvz2.apkm` (`com.ea.game.pvz2_na` v13.6.3) is an **Android-only** package (`libPVZ2.so` + `.obb`). On stock (unjailbroken) **iPhone (iOS)**, you cannot inject a runtime mod into EA's encrypted App Store *Plants vs. Zombies 2* binary.
- Therefore, **this Godot 4.3 project (`pvz_fusion_godot/`) IS the correct standalone iOS delivery vehicle**: it exports an `arm64` Xcode project (`ios_demo/PvZ_Fusion_iOS.xcodeproj`) that runs natively at 60 FPS on stock iPhones while faithfully combining PvZ Fusion 4.2 mechanics with PvZ2's visual style, HUD, Plant Food, and game feel.

### Current Readiness Verdict
| Pillar | Score | Verdict |
|---|---|---|
| **Core Gameplay, Data Architecture & Windows Demo** | **9.5 / 10** | Production-grade, strictly typed, 14/14 Godot 4.3 checks passing, standalone Windows `.exe` verified. |
| **iPhone (iOS) Deployment & Real-Device Ergonomics** | **6.0 / 10** | Solid foundation (`canvas_items` + `expand`, `SafeAreaContainer`, Vulkan/Metal-safe shaders, native touch on `SeedPacket` / `PlantFoodTray`), **but 8 concrete iOS export, touch-routing, layout-overlap, and mobile GPU performance issues must be fixed before deploying to a physical iPhone.** |
| **Native PvZ2 Visual & Animation Fidelity (Plants, Zombies, Projectiles, Lawn)** | **7.0 / 10** | The 30 original painted PNG sprites look vibrant and cohesive with clean alpha (zero magenta halo), **but they are currently single static PNGs animated via whole-sprite squash/stretch rather than native PvZ2's multi-part articulated puppet rigs (moving limbs, blinking eyes, jaw chomps, detachable armor/arms/heads, damaged Wall-nut expressions, and painted projectiles).** |

---

## 2. Pillar A — iPhone (iOS) Compatibility & Export Audit

### P0 — Hard Blockers for Physical iPhone / Xcode Deployment

#### A1. Incomplete iOS Export Preset (`pvz_fusion_godot/export_presets.cfg`)
- **Evidence**: `export_presets.cfg:19-36` defines only `app_store_team_id=""`, `bundle_identifier`, `name`, `export_project_only=true`, `short_version`, `version`, and `architectures/arm64=true`.
- **Missing required Xcode / App Store / TestFlight fields**:
  1. **iOS App Icons**: No PNG icons configured (`icons/iphone_120x120`, `icons/iphone_180x180`, `icons/ipad_152x152`, `icons/ipad_167x167`, `icons/app_store_1024x1024`). Xcode archive / TestFlight upload will reject missing required icon sizes.
  2. **Launch Storyboard / Splash Screen**: No `storyboard/*` or `landscape_launch_screens/*` configured — iOS shows a blank black screen or default Godot boot icon during startup.
  3. **Info.plist / Compliance Keys**: Missing `application/export_compliance_uses_encryption` (`ITSAppUsesNonExemptEncryption=false`), explicit landscape-only orientation lock (`UIInterfaceOrientationLandscapeLeft` + `UIInterfaceOrientationLandscapeRight`), and `custom_template/release` / `debug` pointing to Godot 4.3's `ios.zip`.
  4. **Godot 4.3 MoltenVK vs. Godot 4.4 Native Metal**: Godot 4.3 Mobile on iOS translates Vulkan through MoltenVK; upgrading to **Godot 4.4+** (our GDScript is already 4.3/4.4 cross-compatible!) unlocks native Apple Metal rendering with lower overhead and fewer shader-translation hitches on iPhones.

#### A2. Critical iOS Touch-Through Bug on Standard HUD `Button`s (`Shovel`, `Speed`, `Almanac`, `Levels`, Modals)
- **Evidence**: `scripts/gameplay/touch_input_controller.gd:43-51` + `scripts/gameplay/lawn_controller.gd:1974-1990` + `scripts/ui/hud_controller.gd:562-655` + `scripts/gameplay/main_controller.gd:252-268`.
- **Root Cause**: On iOS with `emulate_mouse_from_touch=true`, Godot dispatches native `InputEventScreenTouch(pressed=true, device=0)` **before** the synthesized `InputEventMouseButton`. Standard Godot `Button` nodes (`ShovelButton`, `SpeedButton`, `AlmanacButton`, `LevelsButton`, Victory/Defeat modal buttons) do **not** consume `InputEventScreenTouch` in `_gui_input()`.
- **Real-Device Failure Mode**:
  1. Player selects **Shovel** (or a **Seed Packet**) and taps **Shovel** again to cancel (or taps **2x Speed**).
  2. The unconsumed `InputEventScreenTouch` falls through to `TouchInputController._unhandled_input()` (`touch_input_controller.gd:43-51`), which emits `off_grid_pressed`.
  3. `LawnController._on_touch_off_grid_pressed()` (`lawn_controller.gd:1988-1989`) clears `_shovel_active` / `_selected_seed_id`.
  4. Immediately afterward, the emulated mouse click triggers `ShovelButton.pressed` — **toggling Shovel right back ON** (making Shovel un-cancelable via its button on iPhone, and causing `2x Speed` taps to cancel your selected seed!).
  5. On Victory/Defeat modals (`main_controller.gd:252-268`), `tree.paused` is **not** set to `true`, so tapping modal buttons sitting over the 5×9 lawn also fires `TouchInputController.begin_pointer()` underneath!
- **Fix**:
  - Add a tiny HUD button touch interceptor (or custom `TouchButton` subclass / `HudLayer` `_input()` hit-test over visible interactive `Control`s) that checks `get_viewport().gui_get_hovered_control()` / button rects for `InputEventScreenTouch` so touches landing on HUD buttons NEVER fall through to `TouchInputController`.
  - Pause `tree.paused = true` (or set `_level_ended` touch block in `TouchInputController`) while Victory/Defeat modals are open.

#### A3. Bottom-Right Wave Progress Bar Overlaps Playable Lawn Tiles (Row 4, Cols 7–8)
- **Evidence**: `scripts/ui/hud_controller.gd:11, 710-720` (`WaveProgressPanel` at `X = 1404..1904, Y = 990..1062` on 16:9) vs. `scripts/gameplay/lawn_controller.gd:9-10` (Row 4 spans `Y = 875..1050`; Cols 7–8 span `X = 1354..1638`) — directly visible in `pvz2_overhaul_lawn.png`.
- **Impact on iPhone**: Covers the bottom `60 px` of Row 4 Cols 7 & 8, obscuring plants/zombies/sun orbs on those two tiles and competing with the bottom Home Indicator safe area.
- **Fix**: Compact `WaveProgressPanel` width from `500 px` to `~300 px` and anchor it cleanly in the bottom-right sidewalk/street zone (`X = 1648..1908` on 16:9, or right-anchored inside `SafeAreaRoot` with bottom-margin clearance above the iPhone Home Indicator) OR move it to the upper-right below the utility buttons (`Y = 112..168`, inside the open top sky/fence band!).

#### A4. iOS Backgrounding / Incoming Phone Call Does Not Pause Simulation
- **Evidence**: `scripts/gameplay/main_controller.gd:59-63` saves Almanac state on `NOTIFICATION_APPLICATION_PAUSED`, but does **not** set `tree.paused = true`, reset `Engine.time_scale = 1.0`, or open the pause menu on `NOTIFICATION_APPLICATION_PAUSED` / `NOTIFICATION_APPLICATION_FOCUS_OUT`.
- **Impact**: Swiping Control Center, switching apps, or taking a phone call on iPhone leaves zombies advancing until the OS suspends the process, and can resume at `2x` speed unexpectedly.
- **Fix**: On `NOTIFICATION_APPLICATION_PAUSED` / `NOTIFICATION_APPLICATION_FOCUS_OUT`, save state, reset `Engine.time_scale = 1.0`, pause the tree, and show the pause overlay (unless already in Almanac/LevelSelect/Modal).

---

### P1 — High-Priority iOS Ergonomics, Aspect-Ratio & 60 FPS Performance Issues

#### A5. Backdrop Seam Visible During Intro Camera Pan on 19.5:9 iPhones & Vertical Bars on 4:3 iPads
- **Evidence**: `scripts/visuals/lawn_visuals.gd:16-17` (`BACKDROP_WORLD_ORIGIN = (-240, -60)`, `BACKDROP_WORLD_SIZE = (2600, 1200)` → covers `X = -240..2360`, `Y = -60..1140`) vs. `scripts/gameplay/lawn_controller.gd:26-27` (`CAMERA_PAN_RIGHT_POS = (1260, 540)`).
- **Exact Math**:
  - **iPhone 15/16 Pro (`2556×1179`, `2.168:1`)** under `canvas_items` + `expand`: visible viewport width is `2341.3` logical px. During the intro pan (`camera.x = 1260`), the right screen edge reaches **`X = 1260 + 1170.6 = 2430.6`**, overshooting `modern_day_lawn.png`'s right edge (`2360`) by **`70.6 px`** (revealing the fallback procedural gray strip seam).
  - **iPad (`2048×1536`, `4:3`)**: expanded logical height is `1440` (`Y = -180..+1260`), overshooting `modern_day_lawn.png` (`-60..+1140`) by **`120 px`** on both top and bottom.
- **Fix**: Extend `modern_day_lawn.png` right street by `+240 px` (to `X = 2600`) and top sky / bottom grass border by `±140 px` (or clamp `CAMERA_PAN_RIGHT_POS.x` dynamically from viewport width so the camera never reveals past the painted edge).

#### A6. `BurstVfx` Rebuilds `GPUParticles2D`, `ParticleProcessMaterial`, and CPU Textures on Every Hit (iOS 60 FPS Stutter Risk)
- **Evidence**: `scripts/vfx/burst_vfx.gd:99-160` calls `GPUParticles2D.new()`, `ParticleProcessMaterial.new()`, `_create_radial_particle_texture(32)` (CPU pixel loop + `ImageTexture.create_from_image`), and `_build_color_ramp()` **every single time** a pea hits or a burst spawns.
- **Impact on iPhone**: During a 30-pea Plant Food Gatling barrage or 36-pea `pea_mine` radial death burst on Level 5, allocating dozens of fresh `GPUParticles2D` pipelines and uploading new GPU textures per second can trigger Metal/MoltenVK compilation hitches and frame drops below 60 FPS.
- **Fix**: Cache shared radial `ImageTexture`s and `ParticleProcessMaterial` presets statically by `preset_id`, pre-warm one particle shader pass during `MainController._ready()`, and pool `pea_splat` bursts inside `VfxManager`.

#### A7. Missing Mipmaps on All 30 Painted PNGs (`mipmaps/generate=false`)
- **Evidence**: `assets/art/plants/peashooter.png.import:18-24` and `assets/art/lawn/modern_day_lawn.png.import:18-24` both have `compress/mode=0` and `mipmaps/generate=false`.
- **Impact**: Downscaling `320×320` / `360×360` painted sprites to `~110 px` on the lawn and `~72 px` in Seed Packets / Almanac cards causes outline shimmering and jagged edges without mipmaps.
- **Fix**: Enable `mipmaps/generate=true` on all 30 art `.import` files (and optionally test VRAM ASTC/ETC2 compression on `modern_day_lawn.png` if memory budgets tighten when more worlds/levels are added).

#### A8. Mobile Touch UX Gaps (Button Heights, Almanac Scroll-Touch & Drag Ghost Feedback)
1. **Top-right utility buttons under HIG 44 pt minimum**: `scripts/ui/hud_controller.gd:562-655` sizes `Shovel`, `Speed`, `Almanac`, and `Levels` at **`94 px` tall** (`Vector2(136, 94)`), below the `>= 122` logical px threshold required for 44 pt on 2556×1179 @3x iPhones. Increase height to `116–122 px` (still safely above `Y = 175` row 0!).
2. **Almanac & Level Select `ScrollContainer` touch drag**: `scripts/ui/fusion_almanac_controller.gd:329-356` and `scripts/ui/level_select_controller.gd:194-198` place `Button` rows (`MOUSE_FILTER_STOP`) inside `ScrollContainer` with default `scroll_deadzone = 0`. On iPhone, finger swipes starting on a card button will fail to scroll cleanly. Set `mouse_filter = Control.MOUSE_FILTER_PASS` on scrollable list item buttons and `scroll_deadzone = 16` on all `ScrollContainer`s.
3. **No floating drag icon while crossing porch/mowers**: During a seed or Plant Food drag from the left rail (`X = 200`) to Column 0 (`X = 360`), `lawn_controller.gd:2171-2204` only shows a preview once the lifted pointer enters a grid tile — there is no floating plant/leaf sprite following the player's finger across the `160 px` gap. Add a lightweight `DragGhostSprite` on `HudLayer` tracking `seed_drag_moved` / `plant_food_drag_moved` (with `-72 px` touch lift).
4. **No Audio Mute Toggle / BGM**: `SfxSynthesizer` (`scripts/visuals/sfx_synthesizer.gd`) has no user-facing mute toggle in the Pause/HUD overlay and no looping PvZ2-style upbeat marimba/bass background music track.

---

## 3. Pillar B — Visual Fidelity & Animation Audit (Plants, Zombies & Native PvZ2 Feel)

### What Already Looks Great (Verified on Live Vulkan GPU)
- All **30 original painted PNGs** (`16` plants/fusions, `8` zombies/hybrids, `5` UI/world props, `1` Modern Day backyard) share a cohesive cel-shaded PopCap/PvZ2-inspired painterly style with bold warm outlines, glossy specular highlights, and **zero magenta chroma-key fringe** (`peashooter.png`, `cone_zombie.png`, `peashooter_zombie.png` inspected at high resolution).
- The PvZ2 HUD layout (left-edge vertical seed rail, top-left sun counter, bottom-left 2×2 Plant Food tray, right-to-left zombie-head + red flag wave bar, `"PLANT!"` intro slam banner) immediately reads as PvZ2.

### Specific Visual & Animation Gaps vs. Native PvZ2 Look & Feel

| # | Area | Current Implementation (`file:line`) | Gap vs. Native PvZ2 Quality | Concrete Upgrade Plan |
|---|---|---|---|---|
| **B1** | **Zombie Articulation (Cardboard Standee Walk)** | `zombie_rig.gd:310-329, 577-584` renders each zombie as **1 monolithic `Sprite2D`** rocking left/right and bobbing vertically. | Native PvZ2 zombies are **multi-part PopAnim puppets** with independently swinging back/front arms, stepping legs, bobbing/tilting heads, animated chomping jaws, and waving cloth flags. | Split each zombie into modular painted body parts (`torso`, `back_arm`, `front_arm`, `back_leg`, `front_leg`, `head`, `jaw`, plus separate `cone`, `bucket`, `flag`, `pole` overlays!) and bind them to `ZombieRig`'s **already-existing** `back_leg`, `front_leg`, `back_arm`, `front_arm`, `torso_pivot`, `head_pivot`, `armor_pivot`, and `prop_pivot` hierarchy + `AnimationPlayer` cycles! |
| **B2** | **Zombie Limb Drops Don't Actually Remove Arm/Head!** | `zombie_rig.gd:249-257, 615-632` spawns flying arm/head debris at `<2/3` and `<1/3` HP, **but `_main_sprite` stays completely intact with both arms and head still attached!** | In native PvZ2, the front arm visibly disappears at `<2/3` HP (leaving a stub), and at `<1/3` HP the head pops off while the headless zombie stumbles a couple steps before collapsing. | Automatically solved once B1 splits `front_arm` and `head` into separate `Sprite2D` limbs! Also create dedicated painted **damaged Cone (stages 1/2)**, **dented Bucket (stages 1/2)**, and **chipped Wall-nut / Cherry-Nut zombie head** textures instead of flat vector dent lines (`zombie_rig.gd:586-590`) and flat polygon armor debris (`zombie_rig.gd:594-612`). |
| **B3** | **Plant Articulation, Blinking & Shooting Recoil** | `plant_rig.gd:307-319, 538-545` animates 1 monolithic plant PNG via whole-sprite squash/stretch; when Peashooter shoots, its base leaves lift/deform with its head. | Native PvZ2 plants keep **base leaves anchored on the grass** while the stem bends back, the head puffs/recoils forward on shot release, eyes blink periodically every 3–5s, Sunflower petals pulse brightly on sun drop, and Cherry Bomb's twin heads puff up independently before booming. | Split the 5 base plants + key hybrids into **3–4 painted modular layers** (`base_leaves.png`, `stem.png`, `head.png` + `eyes_blink.png` / `snout_puff.png`) mapped onto `PlantRig`'s existing `base_leaves`, `stem_node`, `head_pivot`, `eyes_node`, and `_snout_node`! Drive idle, blink, shoot, plant-pop, and Plant Food Gatling via `AnimationPlayer` curves. |
| **B4** | **Wall-nut / Defensive Nut Damage Expressions & Buried Landmine Art** | `plant_rig.gd:520-532, 548-575` draws flat procedural polygons for the buried Potato Mine dirt mound and flat dark lines over a **still-smiling** painted Wall-nut at `<2/3` and `<1/3` HP. | Native PvZ2 Wall-nuts have iconic progressive **3-stage painted damage states** (healthy smile → chipped shell & worried eyes → heavily cracked shell & sad/teary eyes), and Potato Mine has a painted dirt mound + peeking eyes before popping up. | Generate painted `damage_stage_1` & `damage_stage_2` sprites (or expressive face + crack overlays) for `wall_nut`, `pea_nut`, `cherry_nut`, `potato_nut`, `sun_nut`, plus painted `buried_mine.png` and painted **riveted metallic Iron Armor** (`iron_armor.png`) to replace the flat polygon helmet in `plant_rig.gd:196-208`! |
| **B5** | **Flat Procedural Projectiles Clash With Painted Characters** | `projectile_visual.gd:30-130` draws all 7 projectiles (`pea`, `small_sun_pea`, `cherry_pea`, `rolling_nut`, `potato_pea`, `super_cherry_bomb`, `zombie_pea`) using basic `draw_circle()` / `draw_colored_polygon()` and calls `queue_redraw()` every frame. | Native PvZ2 projectiles are **glossy painted sprites** with glowing motion trails, specular shine, and crisp splash droplets (and zero per-frame `_draw()` CPU churn). | Generate 1 cohesive painted **Projectiles & Debris Sprite Sheet** (`pea`, `sun_pea`, `cherry_pea`, `rolling_nut`, `potato_pea`, `super_cherry_bomb`, `zombie_pea`, plus `cone_prop`, `bucket_prop`, `iron_helmet_prop`, `buried_mound`), swap `ProjectileVisual` to rotating `Sprite2D` + lightweight trail, and eliminate per-frame `queue_redraw()`. |
| **B6** | **Sprite Resolution & Shadow Grounding** | `assets/art/plants/*.png` are `320×320`, `zombies/*.png` are `360×360` (extracted from `512px` JPEG quadrants, `mipmaps/generate=false`), and shadows are flat uniform dark-green ellipses (`plant_rig.gd:340`). | On 3x Retina iPhones (`2556×1179`), `512px` mipmapped lossless PNG parts with soft feathered radial contact shadows & warm sunlight rim-light look dramatically sharper and better grounded on the grass. | Re-extract modular parts at `512px` (or generate per-character/part sheets at higher resolution) with `mipmaps/generate=true` and replace sharp `Polygon2D` shadows with a soft radial gradient `Sprite2D` shadow texture. |
| **B7** | **Lawn Perspective & Left Porch Composition** | `pvz2_overhaul_lawn.png` shows the left vertical seed rail partially overlapping the painted wooden porch stairs while the 5 red lawnmowers sit on a plain green column between porch and grass. | In PvZ2 Modern Day, lawnmowers sit on clean **flagstone/brick porch pavers** right along the left edge of the grass, and the sky/porch/street extend cleanly past all mobile aspect ratios. | Refine `modern_day_lawn.png` (`3000×1480` covering both 19.5:9 intro pan & 4:3 iPad!) with a crisp flagstone paver strip directly beneath the 5 lawnmowers (`X = 220..355`), deeper subtle grass texture variation, and warm sunlit dappled lighting. |

---

## 4. Prioritized Work Plan (Ready for Next Implementation Sprint)

Execute in **3 focused sprints** (all strictly preserving our 14/14 Godot 4.3 CI baseline and `PC_PVZ-Fusion-4.2/` immutability):

### Sprint 1 — iPhone (iOS) Blockers & Mobile 60 FPS Hardening (Highest Priority)
1. **Fix iOS HUD Button Touch-Through (`A2`)**: Block `InputEventScreenTouch` over interactive HUD `Control`s from reaching `TouchInputController._unhandled_input()`; pause/block lawn input on Victory/Defeat modals; add regression tests in `validate_ui.gd` & `validate_pvz_fusion_gameplay.gd`.
2. **Fix Bottom-Right Wave Bar Overlap & Button Touch Targets (`A3`, `A8`)**: Reposition/compact `WaveProgressPanel` out of Row 4 Cols 7–8; raise top-right utility buttons to `>= 116–122 px`; add `MOUSE_FILTER_PASS` + `scroll_deadzone = 16` on Almanac/LevelSelect `ScrollContainer`s; add floating `DragGhostSprite` across the porch gap.
3. **iOS Lifecycle & Performance (`A4`, `A6`, `A7`)**: Auto-pause + reset `Engine.time_scale = 1.0` on `NOTIFICATION_APPLICATION_PAUSED`/`FOCUS_OUT` in `main_controller.gd`; cache/pool `BurstVfx` particle textures & `ParticleProcessMaterial`s + pre-warm at boot; enable `mipmaps/generate=true` across all `assets/art/**/*.import`; add audio mute toggle to Pause/HUD.
4. **Complete iOS Export Preset & Assets (`A1`)**: Generate original iOS App Icons (`120×120`, `180×180`, `152×152`, `167×167`, `1024×1024`) + landscape launch screen image, wire them + `ITSAppUsesNonExemptEncryption=false` + landscape orientation keys in `export_presets.cfg`.

### Sprint 2 — Painted Projectiles, Props, Nut Damage States & Expanded Lawn (`B4`, `B5`, `B7`)
1. Generate & cleanly extract painted **Projectiles & Props Pack**: 7 glossy projectiles, buried Potato Mine mound, riveted Iron Armor helmet, progressive damaged Cone/Bucket/Wall-nut stages (Stage 1 & Stage 2 expressive faces + cracks), and flying debris sprites.
2. Upgrade `ProjectileVisual` from `_draw()` to `Sprite2D` + lightweight trail (removing per-frame `queue_redraw()`).
3. Upgrade `PlantRig` to swap painted damage stages on defensive nuts and painted buried mound / Iron Armor overlays.
4. Expand `modern_day_lawn.png` to **`3000×1480`** (eliminating the `70.6 px` 19.5:9 intro-pan seam and `120 px` 4:3 iPad bars) with flagstone pavers under the 5 lawnmowers and soft radial contact shadows under all units.

### Sprint 3 — Native PvZ2 Multi-Part Articulated Puppet Rigs (`B1`, `B2`, `B3`, `B6`)
1. **Modular Painted Zombie Puppet Parts**: Create shared articulated painted zombie body parts (`torso`, `back_arm`, `front_arm`, `back_leg`, `front_leg`, `head`, `jaw` + interchangeable `cone`, `bucket`, `flag`, `polevaulter` outfit/pole, and hybrid `peashooter`/`wall_nut`/`cherry_nut` heads) bound directly to `ZombieRig`'s existing bone pivots!
   - Unlocks genuine PvZ2 shamble walk cycles, arm swings, jaw chomps, waving flags, **true arm detachment at `<2/3` HP**, and **true headless stumble at `<1/3` HP**!
2. **Modular Painted Plant Puppet Parts**: Separate `base_leaves`, `stem`, `head`, and `eyes/blink` layers for the 5 base plants + signature fusions (`Sun-Pea`, `Pea-Nut`, `Cherry-Pea`, `Super Cherry Shooter`) driven by `AnimationPlayer` curves (anchored leaves, bending stem, head recoil + snout puff, periodic eye blinks).
3. **Final Verification**: Run `tools/verify_pvz_fusion.ps1 -BuildWindows`, capture live Vulkan GPU animation keyframes (walk stride, chomp, detached arm/head, damaged Wall-nut, painted projectile volley, 19.5:9 iPhone SafeArea preview, and 4:3 iPad preview), inspect every capture visually, and re-export `windows_demo/PvZ_Fusion_Demo.exe` + ready-to-sign macOS Xcode iOS bundle.
