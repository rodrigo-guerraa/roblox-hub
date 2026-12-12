# lineage — design

Status: in progress. Steps 1 to 4 of the build order are done (see [`tools/lineage/`](../../tools/lineage/)).

**lineage tracks code you copy from one repository into others.** When a project starts from a shared toolkit by copying files instead of installing a package, nothing records where each copy came from. lineage records it, then tells you, file by file, whether the original has moved on, whether the copy was edited, or both. It works through the GitHub API and runs from the command line.

## The problem

This hub's rule is **copy, don't link**: a game copies a system's files and owns them from then on. Games stay independent and can change anything, but the copy is silent. Later there is no answer to:

- Which hub version did this game copy, and which systems?
- The hub fixed a bug in a system. Which games still have the old file?
- A game improved a system. Is that worth bringing back to the hub?
- What went into this game's last publish?

A package manager answers the first three with a lockfile and an update check. lineage gives a copy-based toolkit the same two things, without turning it into packages.

## What it does

| Command | What it does | Writes to GitHub |
| --- | --- | --- |
| `lineage init <name>` | Starts a game from the hub's `template/`, records the hub version, creates a private repository, pushes, and protects `main` | Creates the repository and its settings |
| `lineage adopt` | Gives a game that already exists the same setup, and works out what it copied (below) | Only if the game has no repository yet |
| `lineage status` | Reports every copied file's state against the hub | Nothing |
| `lineage release` | After a publish, tags the commit with the next version and drafts release notes | A tag and a draft release (in a local clone, an annotated tag) |

### What it is not

- **Not a sync tool.** It never copies files in either direction. Updating a copy or porting a change back stays deliberate work, under `CONTRIBUTING.md`.
- **Not a publisher.** Roblox games are published from Studio. `release` records a publish afterwards.
- **Not a registry.** The hub is public, so it never lists the games that use it, and nothing about a game is written to the hub.

## How it works

### The record: `lineage.json`

Each game gets a `lineage.json` at its root, written by `init` and `adopt`, and updated whenever a system is copied in or refreshed. lineage calls each copyable piece a *unit*; in this hub a unit is one system:

```json
{
  "lineage": 1,
  "source": "owner/roblox-hub",
  "units": {
    "core/data": {
      "version": "0.1.0",
      "commit": "bfa8534b461f0fb9924f4a4650095d3ee10bae5f",
      "files": {
        "src/server/DataService.server.lua": {
          "from": "systems/core/data/server/DataService.server.lua",
          "blob": "3f2a9c…"
        }
      }
    }
  }
}
```

`lineage` is the file format's version. `version` is the hub release the unit came from (null if it predates versions); `commit` pins it exactly. `blob` is the git hash of the file as it was copied. A file whose copy point had to be estimated carries `"estimated": true`. Keys are written sorted, so the file's diffs stay small.

### The layout: `lineage.config.json`

The hub says, in a file at its root, what a unit is and where its files land in a game:

```json
{
  "lineage": 1,
  "units": "systems/*/*",
  "map": [
    { "from": "server/", "to": "src/server/" },
    { "from": "client/", "to": "src/client/" },
    { "from": "shared/", "to": "src/shared/" },
    { "from": "tests/", "to": "tests/" }
  ],
  "configured": ["shared/*Config.lua", "shared/DataTemplate.lua", "…"]
}
```

Each folder matching `units` is one unit, named by its `*` parts (`core/data`). `map` moves a unit's folders into the game, longest match first; files no rule covers, such as each system's README, are not copied. `configured` lists the files games are expected to edit. This is the only place lineage learns anything about Roblox or this hub.

### The comparison

With the copy point recorded, each file is compared three ways: as copied, as the hub has it now, and as the game has it now.

| Hub since the copy | Game since the copy | State | What to do |
| --- | --- | --- | --- |
| same | same | `current` | Nothing |
| changed | same | `behind` | Safe to copy the new version in |
| same | changed | `edited` | The game changed it; maybe port it back |
| changed | changed | `diverged` | Both moved; a person merges by hand |
| — | missing | `removed` | The game dropped the file |
| missing | — | `retired` | The hub deleted or moved it |
| new | — | `added` | The hub added a file to the unit after the copy |

When both sides made the same change, the file is `current`.

A plain diff can only say two files differ. The copy point says which side moved, and that is what makes the report actionable.

Settings files are meant to be edited (`systems/CONVENTIONS.md`: each system's `shared/<System>Config.lua`), so a game's edits to them are reported as `configured`, not `edited`. When the hub changes one too, it is `behind` or `diverged` like any other file, because a new setting has to reach the game.

A unit takes the state of its most pressing file, in this order: `diverged`, `behind`, `added`, `retired`, `edited`, `removed`, `configured`, `current`.

lineage compares the content git stores, never files on disk. On Windows, git checks text out with CRLF line endings and stores LF, so hashing a checked-out file would make every file look edited.

### Working out the copy point for older games

Games that copied systems before lineage existed have no record. `adopt` rebuilds one, unit by unit:

1. Apply today's layout to every commit of the hub's history, so each commit says which file would land at which path in a game. A file the hub later moved is still found by where it lands.
2. Score each commit by how many of the unit's files in the game have exactly the same git hash.
3. Pick the best-scoring commit. When several score the same (the files didn't change between them), pick the newest one made before the game first had those files; if the game is older than all of them, the newest.
4. Files that match no commit were edited by the game. They are recorded at the picked commit and marked `estimated`.
5. A unit none of whose files ever matched is not recorded: the game wrote its own, or the hub took the code from the game. `adopt` lists these separately.

`adopt` prints what it found and writes the record only when asked (`--write` into a local clone, or `--out <file>`).

A game isn't always on GitHub yet, so every command reads a repository either through the GitHub API (`owner/name`) or from a local clone (a folder), behind one interface. Both give the same answers.

### Versions

- **The hub** is released with semantic versions (`v0.1.0`, …) and a changelog. `status` reports in versions ("`core/data` is on 0.1.0, the hub is on 0.3.0") and links the changelog entries in between.
- **Games** are released with semantic versions too, as `v1.2.3` tags. `release` finds the last one on the default branch and proposes the next: **major** when a value marked major changed (the save version: older code can't read newer saves, so republishing it doesn't roll back), **minor** when files counted as features appeared, **patch** otherwise. `--as` overrides it. A game's first release is 1.0.0, since it is already out.
- What `release` watches is set in the game's own `lineage.config.json`, which the hub's `template/` ships:

  ```json
  {
    "lineage": 1,
    "release": {
      "watch": [
        { "name": "Save version", "files": "src/shared/DataConfig.lua", "pattern": "DATA_VERSION\\s*=\\s*(\\d+)", "major": true },
        { "name": "Roblox ids (passes, products, groups)", "files": "src/shared/*.lua", "pattern": "\\b(?:id|[A-Z_]*_ID)\\s*=\\s*(\\d+)" }
      ],
      "features": ["src/**"]
    }
  }
  ```

  Each watch reads every match of its pattern in its files at both releases. Without the file nothing is watched and any new file counts as a feature.
- The notes lead with what a rollback needs to know (whether republishing the previous version undoes this one, and each watched value that changed), then the hub systems whose record moved, the new files and the commits, with merge commits shown by their description.
- On GitHub the release is a **draft** beside a new tag: you read it and publish it. A local clone gets an annotated tag holding the notes, for you to push. Either way `release` shows the plan and asks first; `--dry-run` only shows it.

### Access

Everything runs on your machine with your GitHub CLI login (`gh auth token`) or a `GITHUB_TOKEN`. Every command that writes to GitHub lists what it will do and asks first; `--yes` skips the question for scripts.

## Technical choices

- **TypeScript on Node 24**, ES modules, strict mode.
- **Octokit** (`@octokit/rest` with the retry and throttling plugins); GraphQL where it saves many calls, such as history walks.
- **commander** for the command line. No other runtime dependency without a reason.
- **vitest**. The comparison and the copy-point search are pure functions over file trees and histories, tested directly. Commands are tested against recorded API responses, so CI needs no token.
- **eslint, prettier and `tsc --noEmit`** in the hub's CI, as a second job beside the Luau checks.
- **The file layout is configuration, not code.** The hub declares how its folders map into a game in `lineage.config.json`. lineage itself knows nothing about Roblox, which keeps the code clean and leaves npm open later.
- Lives in `tools/lineage/`; nothing outside that folder gets a `package.json` or `node_modules`.

## Build order

Each step ends tested, documented and committed, and is usable on its own.

1. **Foundations.** Package, command-line skeleton, authenticated client, test setup, CI job. Done when `lineage whoami` prints the account and the hub's CI is green with the new job.
2. **The comparison.** `lineage.json` and `lineage.config.json` schemas, the layout mapping, git hashing, the three-way states. Pure code, fully tested; nothing talks to GitHub yet.
3. **`adopt` (record only) and `status`.** Done when both run against real games and every file's state is checked by hand for at least one game. This is the riskiest step: if copy points can't be found reliably, the design changes here, before anything writes to GitHub.
4. **`release`.** Done when it produces a correct draft for one real publish.
5. **`init`, and `adopt` for games without a repository.** Done when a throwaway game goes from nothing to a private, protected repository with green CI, and is deleted afterwards (both with your approval).
6. **Polish.** README with a short recording of `status`, an entry in the reuse catalog, then the GitHub Developer Program registration.

## Decided

- `status` only reports when you run it: no scheduled checks, no issues opened automatically.
- Games and the hub both use semantic versions.
- The hub tags releases, and `lineage.json` records the version as well as the commit.
- Not published to npm for now; the layout lives in configuration so that stays possible.
