# Animation and rigs lessons

Learned on a creature-growth game where every character is an imported skinned mesh animated procedurally in code, with no Animation assets.

## Replication
- **`Bone.Transform` does not replicate** (bones are neither replicated nor saved), and a `Motor6D.Transform` written by a script is not a replication channel either: Roblox replicates playing AnimationTracks, not poses. Animate every character on every client from replicated state only: velocity, `Humanoid` state and attributes the server sets (`Eating`, `Flying`, a `BiteSeq` counter). Never drive gameplay from a pose.
- For the local player's own actions, play the move at once from a local attribute (`LocalBite`) and ignore the server's echo of it, or every action lags by a round trip.
- Skip animating characters more than ~300 studs from the camera; a client animating a dozen rigs plus NPCs is cheap only with that cut.

## Skinned meshes (bones)
- **Imported rigs disagree on bone axes.** Some point each bone along its own length rather than the model's axes, so one pose bends a different way on each rig. Write poses in model space (x left, y up, z forward) and convert per bone with the bone's rest frame.
- Find chains by name pattern (`neck%d*`, `tail%d+`) after stripping trailing `_<n>` suffixes that exporters add; never hard-code a rig's bone list.
- Bones can't be scaled. To stretch legs, a neck or a tail, multiply `Bone.Position` on the clone (the bone moves along its parent and drags the skin with it), then re-measure hip height.
- **Add-ons on a skinned mesh** (horns, armour, saddles) follow the animation when joined to a bone with a `RigidConstraint`: verified at 0.00 studs error on a second client. A weld to the root stays put while the skin moves.
- Imported models carry odd rest poses (a jaw half open, wings spread). Keep a per-model rest offset in config, applied in code, and add one for every new model.

## Jointed-part rigs (Motor6D)
- A rig of rigid parts can share the skinned-mesh animator: build its `Motor6D`s **named like the bones, with frames in the model's axes**, and the same pose code writes `Motor6D.Transform` with no conversion. Set `Transform` every frame (an `Animator` overwrites it each frame if present).
- **A Humanoid forces collisions on any part named `Head`.** Rename a decorative head piece (`Skull`) on a rig where only the root should collide.
- An animator that waits for a part some models lack hangs forever on those models (an egg with no skeleton never rocked). Treat every optional part as optional.

## Procedural walk
- Step rate tied straight to ground speed makes small characters vibrate and fast ones frantic. Scale stride with leg length; above a comfortable cadence let cadence grow only weakly (about `speed^0.3`, capped) so steps get longer instead of faster. Accept a little foot slide on tiny legs.
- On four-legged rigs nothing ahead of the forelegs may turn with the body, or the front feet slide.
- Feed tail and spine bend from a turn signal that builds slowly and fades fast, and ignore instant about-faces, or the bend lingers after a turn and reads as sliding.
- **Feet on slopes:** after the flat-ground pose, cast one ray down under each foot, tilt the hips toward the plane through the feet and bend each leg with a two-bone solve so the foot lands on its ground. Settle the hips to where the feet stand at rest, eased: hips set to the lowest foot of the moment bounced a third of a leg per step on a slope, because a foot is higher at the front of its step than at the back. On a pitched body, look up each foot's ground under where the pitch really puts it; looking under its flat-ground spot left forefeet 12 studs in the air on a steep face.
- A walk can be measured without a picture: per foot bone, on the client, compare its backward speed under the root with the root's speed. Equal means no slide.
