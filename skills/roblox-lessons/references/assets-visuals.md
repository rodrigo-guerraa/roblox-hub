# Assets and visuals lessons

## Importing safely
- **Reject any third-party model containing a script** (Script, LocalScript, ModuleScript — even disabled). Don't strip scripts; reject the asset. Free models often carry backdoors.
- Insert in Edit into a quarantine folder in ServerStorage (scripts don't run there), scan `GetDescendants()` for `LuaSourceContainer`, then move it into place. An approved exception (e.g. an NPC with dialogue scripts) is reviewed line by line first.
- Audio: use Roblox-licensed library audio (APM Music, Pro Sound Effects) or `rbxasset://sounds` — private audio from other creators won't play in your game. Some catalog audio is "not approved" for use; test that it actually plays.
- Studio-made models live in the place file — save the place and declare their folders in Rojo with `$ignoreUnknownInstances`.

## Meshes and models
- **Textured MeshParts ignore `BasePart.Color`.** Tint through `SurfaceAppearance.Color` (writable at runtime). `SurfaceAppearance.ColorMap` can only be set in Edit (plugin context).
- `AssetService:CreateMeshPartAsync` works in Edit.
- **Setting `Model.WorldPivot` drops the PrimaryPart's rotation** in some cases; set `PrimaryPart.PivotOffset = PrimaryPart.CFrame:Inverse() * desiredPivot` explicitly instead.
- Convention that kept code simple: PrimaryPart named `Body`, facing −Z, pivot at the feet; size via `Model:ScaleTo`.
- Terrain snaps to a 4-stud grid (ground surface at y = 2 for a flat fill); thin parts over terrain grass let grass blades poke through — turn the terrain under paths to a grassless material.
- Generate worlds from a builder script (re-runnable, versioned) rather than hand-placing objects other code depends on.
- **Blender to MeshParts:** export one object per material (join by material), upload the FBX as a `Model` asset with Open Cloud (see `open-cloud.md`), then `game:GetObjects("rbxassetid://<id>")` in Edit returns a Model of MeshParts named after the Blender objects, each ready for a Roblox `Material` and `Color`. Blender X comes in as Roblox -X (turn the model 180 degrees if the bow matters), Z up becomes Y up, 1 Blender unit = 1 stud.
- **The Glass material hides every see-through part behind it** (parts with `Transparency` > 0 simply vanish behind Glass). For a window, use SmoothPlastic at about 0.94 transparency.
- **NPC avatars:** `Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)` works in Edit and gives Roblox's own rig (no third-party assets) with an `Animate` LocalScript: delete it for an NPC. After `Model:ScaleTo`, set `Humanoid.AutomaticScalingEnabled = false`, or in Play the Humanoid re-applies its scale values and also scales every part you welded on (an 8x captain's cap became 100 studs wide). In Edit, move a rig with `Model:PivotTo`: setting the root's CFrame leaves the welded and jointed parts behind. Roblox's default R15 emotes play on any rig from the client: idle `507766388`, wave `507770239`, cheer `507770677`, point `507770453`, dance `507771019`.
- Give an animated NPC room for its widest emote: a default R15 rig is about 4 x 5.2 x 1.2 studs at scale 1, and the arms swing past that.

## Particles and light
- An `Atmosphere` hazes far parts to the sky colour: at `Density` 0.3, a grid ~200 studs from the camera washed out completely. Keep important 3D details within ~100 studs, or change the atmosphere locally while they're on screen.
- Small, additive particles vanish in daylight and get buried inside avatars. For character effects: emit from an invisible, non-colliding, massless part sized to the character's bounding box (welded to the root), `ShapeStyle = Surface`, `ShapeInOut = Outward`, `LightInfluence = 0`, and use `Brightness` (2–4) on glowing layers; too much makes a white blob.
- A light/white avatar hides white/blue effects — check effects on both light and dark avatars.
- Cosmetics that recolour the world: store each part's original `BaseColor`/`BaseMaterial` as attributes when building, so unequip/reset restores it. Make cosmetics obvious at a glance (a colour change on grass-coloured grass reads as broken).
