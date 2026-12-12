# lineage

Track code copied from one repository into others, and report how far each copy has drifted.

The hub's systems are copied into games, not installed as packages, so nothing records where a copy came from. lineage records it in a `lineage.json` in the game, then reports file by file whether the hub has moved on, the game has edited its copy, or both. The full design is in [`docs/design/lineage.md`](../../docs/design/lineage.md).

**Status:** steps 1 to 4 of the build order: `whoami`, `adopt`, `status` and `release` work. `init` comes next.

## Run it

Needs Node 24 or later. From this folder:

```sh
npm ci
node src/cli.ts --help
```

Node runs the TypeScript directly, so there is no build step. Wherever a command takes a repository, give either a local clone (a folder) or a GitHub repository as `owner/name`.

### Record what a game took: `adopt`

For a game that copied systems before it had a record, `adopt` works it out from the hub's history:

```console
$ node src/cli.ts adopt ../../../my-game --source octo-dev/roblox-hub
../../../my-game took 3 units from octo-dev/roblox-hub (as of commit a41c0de):
  core/data     copied at 0.1.0 3c1e9a2  8 files, 2 estimated
  core/format   copied at 0.1.0 3c1e9a2  2 files, all exact
  ui/kit        copied at 0.1.0 3c1e9a2  11 files, 8 estimated
```

"Estimated" files match no commit of the hub, because the game edited them. Add `--write` to save the record as `lineage.json` in the game, then commit it.

### See what moved: `status`

```console
$ node src/cli.ts status ../../../my-game
ui/kit  (copied at 0.1.0, 3c1e9a2)  diverged
  diverged    src/client/UIStyle.lua  (both changed it: merge by hand)
  behind      src/shared/UIManager.lua  (the source changed it: copy it again)
  added       src/client/Gamepad.lua  (new in the source since the copy)
  edited      src/client/Effects.lua  (changed in the copy: worth porting back?)
...
3 units: 1 diverged, 1 configured, 1 current
```

`--all` lists unchanged files too, `--json` prints everything for scripts, `--source <folder>` reads the hub from a local clone, and `--manifest <file>` reads a record that isn't committed yet.

### Record a publish: `release`

After publishing a game from Studio, tag what was published:

```console
$ node src/cli.ts release octo-dev/my-game
octo-dev/my-game: v2.0.0 at 9b2e4f1 (major: Save version changed; 12 commits since v1.4.0)

### Rolling back

Republishing v1.4.0 does **not** undo this release: Save version changed, and older code can't read what this version writes.

- **Save version**: 1 → 2
- **Roblox ids (passes, products, groups)**: added 1832204417
...
This will create the tag v2.0.0 on 9b2e4f1 in octo-dev/my-game and a draft release with these notes. Go ahead? [y/N]
```

The version is major when a watched value marked major changed, minor when new files appeared, and patch otherwise; `--as 1.5.0` picks it yourself. What is watched comes from the game's `lineage.config.json` (the hub's `template/` ships one). `--commit` releases an older commit, and `--dry-run` only shows the plan. For a local clone the result is an annotated tag to push.

### Check the sign-in: `whoami`

```console
$ node src/cli.ts whoami
Signed in to GitHub as octo-dev (Octo Dev)
Token:      GitHub CLI login
Scopes:     repo, workflow
Rate limit: 4990 of 5000 requests left, resets 2027-01-15T08:00:00.000Z
```

### Signing in

lineage looks for a token the same way the GitHub CLI does: `GH_TOKEN`, then `GITHUB_TOKEN`, then the account signed in with `gh auth login`. The token is only sent to GitHub; it is never printed or saved. Set `LINEAGE_DEBUG=1` to see each failed request.

## Develop

```sh
npm run check   # type check, lint, format check and tests, as CI runs them
npm test        # tests only
npm run format  # apply Prettier
```

The tests answer GitHub's API with a small fake (`test/fake-github.ts`) that records every request, and build throwaway git repositories for end-to-end runs (`test/git-fixture.ts`), so they run offline and without a token.

| Path                             | What it holds                                                                                       |
| -------------------------------- | --------------------------------------------------------------------------------------------------- |
| `src/cli.ts`                     | Entry point                                                                                         |
| `src/program.ts`                 | The commands and their wiring; everything outside the process is passed in, so tests can replace it |
| `src/auth.ts`                    | Finding the token                                                                                   |
| `src/github.ts`                  | The GitHub client: Octokit with retries and rate-limit handling                                     |
| `src/commands/`                  | One file per command                                                                                |
| `src/config.ts`                  | `lineage.config.json`: what a unit is and where its files land in a copy                            |
| `src/manifest.ts`                | `lineage.json`: the record of what a copy took, read and written                                    |
| `src/compare.ts`                 | The three-way comparison and the file states                                                        |
| `src/hash.ts`                    | Git's blob hash                                                                                     |
| `src/repository.ts`              | Reading a repository through the GitHub API or from a local clone                                   |
| `src/adopt.ts`                   | Working out a copy point from the source's history                                                  |
| `src/report.ts`                  | The `status` report                                                                                 |
| `src/release.ts`                 | The next version and the release notes                                                              |
| `src/glob.ts`, `src/validate.ts` | Small helpers for globs and hand-written JSON                                                       |
