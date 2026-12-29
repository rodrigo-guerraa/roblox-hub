# Assets and visuals lessons

## Importing safely
- **Reject any third-party model containing a script** (Script, LocalScript, ModuleScript — even disabled). Don't strip scripts; reject the asset. Free models often carry backdoors.
- Insert in Edit into a quarantine folder in ServerStorage (scripts don't run there), scan `GetDescendants()` for `LuaSourceContainer`, then move it into place. An approved exception (e.g. an NPC with dialogue scripts) is reviewed line by line first.
- **Store descriptions lie.** In one hunt 30 of 107 inserts carried scripts, several from listings saying "No scripts", some with hundreds of GUI objects (a typical backdoor shape). `insert_asset`'s `sandboxed` flag is no hint either way: only the scan counts. Keyword-stuffed titles and "Content Deleted" uploaders were the worst.
- Re-uploads of paid art can't be cleared through the uploader; record the licence question in the decisions log before relying on a model.
- Keep templates in ServerStorage and clone what's placed (`world-building.md`).
- Studio-made models live in the place file — save the place and declare their folders in Rojo with `$ignoreUnknownInstances`.

## Meshes and models
- **Tinting depends on how the mesh is textured.** With a `SurfaceAppearance` (most PBR store models), `BasePart.Color` does nothing: tint through `SurfaceAppearance.Color` (writable at runtime), which can darken or warm a model but never brighten it. With a plain `MeshPart.TextureID`, `Color` multiplies the texture: the imported default grey darkens everything, and white shows the texture as painted. `SurfaceAppearance.ColorMap` can only be set in Edit (plugin context).
- Scaled-up store models expose flaws: small loose pieces (crystal shards) invisible at 5 studs float in the air at 50, and some trees ship a ground disc (a "Soil" part) that shows as a brown mound under them. Inspect every model at the size it will be used.
- `generate_texture` re-uploads the mesh without its rig, but the texture still fits the original UVs: take only the texture id and apply it to the rigged mesh.
- Triangle counts of other creators' meshes can't be read (`CreateEditableMeshAsync` is refused); count MeshParts as a stand-in and check frame rate on a real phone.
- `AssetService:CreateMeshPartAsync` works in Edit.
- **An imported mesh can have no usable collision** even with `CollisionFidelity` set to Default: characters walk through it. Drop a test ball on it before trusting it, or give the model its own primitive collider (`world-building.md`).
- **Setting `Model.WorldPivot` drops the PrimaryPart's rotation** in some cases; set `PrimaryPart.PivotOffset = PrimaryPart.CFrame:Inverse() * desiredPivot` explicitly instead.
- Convention that kept code simple: PrimaryPart named `Body`, facing −Z, pivot at the feet; size via `Model:ScaleTo`.
- Terrain snaps to a 4-stud grid (ground surface at y = 2 for a flat fill); thin parts over terrain grass let grass blades poke through — turn the terrain under paths to a grassless material.
- Generate worlds from a builder script (re-runnable, versioned) rather than hand-placing objects other code depends on. Terrain, water, props and placement rules are in `world-building.md`.
- **Blender to MeshParts:** export one object per material (join by material), upload the FBX as a `Model` asset with Open Cloud (see `open-cloud.md`), then `game:GetObjects("rbxassetid://<id>")` in Edit returns a Model of MeshParts named after the Blender objects, each ready for a Roblox `Material` and `Color`. Blender X comes in as Roblox -X (turn the model 180 degrees if the bow matters), Z up becomes Y up, 1 Blender unit = 1 stud.
- **The Glass material hides every see-through part behind it** (parts with `Transparency` > 0 simply vanish behind Glass). For a window, use SmoothPlastic at about 0.94 transparency.
- **NPC avatars:** `Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)` works in Edit and gives Roblox's own rig (no third-party assets) with an `Animate` LocalScript: delete it for an NPC. After `Model:ScaleTo`, set `Humanoid.AutomaticScalingEnabled = false`, or in Play the Humanoid re-applies its scale values and also scales every part you welded on (an 8x captain's cap became 100 studs wide). In Edit, move a rig with `Model:PivotTo`: setting the root's CFrame leaves the welded and jointed parts behind. Roblox's default R15 emotes play on any rig from the client: idle `507766388`, wave `507770239`, cheer `507770677`, point `507770453`, dance `507771019`.
- Give an animated NPC room for its widest emote: a default R15 rig is about 4 x 5.2 x 1.2 studs at scale 1, and the arms swing past that.

## Particles and light
- An `Atmosphere` hazes far parts to the sky colour: at `Density` 0.3, a grid ~200 studs from the camera washed out completely. Keep important 3D details within ~100 studs, or change the atmosphere locally while they're on screen.
- Small, additive particles vanish in daylight and get buried inside avatars. For character effects: emit from an invisible, non-colliding, massless part sized to the character's bounding box (welded to the root), `ShapeStyle = Surface`, `ShapeInOut = Outward`, `LightInfluence = 0`, and use `Brightness` (2–4) on glowing layers; too much makes a white blob.
- A light/white avatar hides white/blue effects — check effects on both light and dark avatars.
- Cosmetics that recolour the world: store each part's original `BaseColor`/`BaseMaterial` as attributes when building, so unequip/reset restores it. Make cosmetics obvious at a glance (a colour change on grass-coloured grass reads as broken).

## Audio
- Use Roblox-licensed library audio (APM Music, Pro Sound Effects), `rbxasset://sounds`, or sounds you made and uploaded under the account or group that owns the game (the hub's `tools/sfx` generates or imports them and logs each licence): private audio from other creators won't play in your game, and public uploads can go private or be removed later. Some catalog audio is "not approved" for use. Test every non-library sound in a live server from a second account before launch.
- Buses: one `SoundGroup` per kind (SFX, ambience, music, UI) under `SoundService`, so volume settings and ducking act on groups.
- Preload sounds (`ContentProvider:PreloadAsync`), or the first play of each comes late.
- **Play the player's own sounds locally on press** and skip the server broadcast's copy for that player; for outcomes (a hit landed), play a quiet press sound at once and the impact only when the server confirms, or misses sound like hits.
- Combat music that loops at volume 0 and fades in, with ambience ducked under it, avoids restart gaps; crossfade day and night loops from `Lighting.ClockTime`.
- AI tools couldn't generate usable sounds: the maintainer picks the audio (offer a few library links to click) and the session wires it in.

## Choosing a look and sounds
- Keep each candidate look as one preset (Lighting, Atmosphere, post effects) and compare screenshots of the same three spots side by side. `Lighting.LightingStyle` can't normally be set by a game script, so it belongs in the place file.
- Judge sounds in the game, where they play. Go through all of them once, mark each Good or Change, then offer about six options for each Change.
