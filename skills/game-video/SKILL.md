---
name: game-video
description: Planning, filming and cutting videos of a Roblox game with an AI agent - store trailers and short vertical videos (TikTok, Shorts, Reels). Covers studying references, picking a format, beat sheets, pacing and caption numbers, filming planned shots in Studio through the MCP, cutting in code, sound, checking a cut, Roblox's trailer rules and music licences. Use when making or reviewing a trailer, teaser, meme video or ad for a game, or when a recording from Studio comes out blank, jerky or silent.
---

# Game videos

The tools are the hub's `tools/video` (edit kit) and `template/tools/Film*.lua` (film rig); their README says how to run them. This is the method. Before making a short video, read [`references/short-videos.md`](references/short-videos.md): beat sheets, matching a reference's edit, making a series, text and sound in detail.

**How sure this is:** the filming and cutting advice comes from doing it. The pacing numbers were measured on well-performing videos of other games. Whether short videos made this way bring players is not proven yet.

## 1. Before any shot

1. **Order of work at launch:** check the game's name is free before any art carries it; then the content questionnaire, products, store pictures, trailer. Short videos last, once people can open the game.
2. **Study references by measuring.** One agent per video, all with the same brief: every cut with its time, words on screen, when the surprise lands, what the sound does. Compare the tables, not impressions. Take structure, never footage, sounds, jokes or titles.
3. **Pick one format and one idea:**

| Format | Works when |
| --- | --- |
| Escalating gag | one thing grows or breaks a little more each time |
| Rule against picture | the caption says one thing, the picture does another |
| Narrated pitch | the idea needs a sentence to be understood |
| Dialogue sketch | two characters want opposite things |
| Reaction to play | real play is surprising by itself |

4. **Voice or not** is decided here, since it sets the timing. A voiceless video must make sense muted and still gain from sound.
5. **Write a beat sheet:** for each beat its time, picture, words, sound, and what the viewer now expects. If a beat changes no expectation, cut it.

## 2. Numbers to start from (short vertical)

| What | Range |
| --- | --- |
| Cuts | 0.35 to 0.75 a second, faster after the reveal |
| Reveal | 55 to 65% of the way in, after a moment of near silence |
| First frame | already in the middle of something, readable with no sound |
| Title words | 80 to 130 px high on 1080 x 1920, 16 to 23% from the top |
| Captions | 1 to 3 words at a time |
| Key action | between 13% and 70% of the height; the apps cover the rest |
| Loudness | -14 LUFS, true peak under -1.5 dB, effects 3 to 6 dB over the music |
| End | runs into the first frame, so it loops |

## 3. Store trailer

- One character, one change the viewer can follow: small and weak, growing, the drop, fast cuts of the best moments, one big last shot, the name.
- About 30 s and 24 shots worked as a plan: 12 s of one character growing, 14 s of fast cuts, 5 s for the last shot and the name.
- Cut on the music's beats and put its drop on the change.
- Roblox's rules when I checked (2026-12-28; check again): real gameplay, nothing that looks better than the game itself, no voice-over, music from Roblox's own catalogue, three uploads a month with a rejected one counted. So check everything before the first upload.

## 4. Filming in Studio

- **Studio must be in front and uncovered**, or the world records as blank under a live GUI. Check the first frames of each take.
- `video_capture` records at the size of the view and for at most 30 s: make the view large (F11) and film a few shots per take.
- Set Studio's editor quality level to 21 while filming, and put it back.
- **Film at half speed and a little longer than planned.** A slow PC then drops nothing that matters, and the cut has room to move.
- After a camera jump wait about 2.5 s: shadows, far ground and streamed parts arrive late. Lamps can need 3 s.
- With streaming on, the far side of the map is not there. During Play, `player:AddReplicationFocus(part)` on the server brings a filming spot in.
- A running Play never gets a changed file: stop, sync, play. The server's `require` cache also keeps old modules, so require a clone.
- Copy the save before a take that plays the game, and restore it after.
- Hide the HUD, other characters and every player name.
- **A shot that drops frames at the same moment each time:** play it twice in one take. Planned shots are the same every time, so the second pass fills the gap.
- To frame something huge or far away, print `Camera:WorldToViewportPoint` for its ends and work out the shift instead of guessing.
- **Night:** lamps cast no shadows unless `Lighting.LightingStyle` is Realistic (set it from the server through the MCP, in Play only). Three or four lamps a shot are enough. Film the shot that is far from the others last.
- To film without a turn in the maintainer's Studio, open your own: the `studio-test-window` skill.

## 5. Cutting

1. **Cut with placeholder cards first.** Settle timing, words and sound before filming: it is the cheapest time to find that a joke does not work.
2. Replace cards with shots, and move cuts to where the action really lands.
3. **After any cut moves, recheck every effect's time.** Sounds set to old times are the most common fault.
4. One full-frame flash per video. Keep dust and sparks off the key action: they hide what they celebrate.
5. A character that changes looks between shots reads as a different one. Show the change.

## 6. Sound

- **Use real recordings.** Effects from a generator, and drums built from white noise in code, hiss: it is obvious on headphones. Look at 6 to 16 kHz between the hits. Synthesised blips are for timing drafts.
- Note the source and licence of every file when it arrives.
- Music 11 dB or more under the effects reads as no music.
- The licence must cover **where you post**. Roblox's catalogue music is licensed for use on Roblox; that does not make it usable on other apps. The apps' own libraries often exclude business accounts and use elsewhere.

## 7. Checking a cut

- Look at a frame at every beat (a contact sheet), the frame before and after each cut, and the first and last side by side.
- Ask an agent that has not read the plan what happens in the video. If it cannot say, neither can a viewer.
- Watch once muted and listen once without looking.
- Don't score your own video. A made-up "8/10" says nothing; a beat a fresh viewer misread does.
- Measure loudness on the exported file, not the mix.
- Export three versions: with the game's name, without it, and with effects only, for posting with an app's own music.

## 8. Honest

- Show what the game does. No fake gameplay and no features that are not in it.
- Do not pose as an unconnected player, and never invent player quotes, ratings or player counts.
- Follow each app's rules on labelling promotion and AI-made media.
