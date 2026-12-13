"""Make sound effects for a game: generate takes from a prompt, bring in sounds made elsewhere, and catch bad takes.

  python sfx.py generate <name> "<prompt>" [--seconds 1.5] [--takes 4] [--seed 1] [--one-hit]
  python sfx.py generate --batch sounds.txt [--takes 4]       one sound per line: name | prompt | seconds [| one]
  python sfx.py import <file>... --source "<where from>" --licence "<terms>" [--name <name>] [--one-hit]
  python sfx.py check <file or folder>... [--steady name,...]

generate and import write Ogg takes into --out (default assets/sfx/<today>, from the folder you run it in), with a
manifest.tsv and a LICENCES.md row for each one, and print a flag on every take that is likely static or broken.
generate reads sfx.config.json from the current folder, or --config: which generator to run and its licence.
See README.md next to this file.
"""

import argparse
import datetime
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import audio  # noqa: E402
import backends  # noqa: E402

NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_-]*$")


def take_names(name, takes):
    return [f"{name}.ogg" if k == 0 else f"{name}_{k + 1}.ogg" for k in range(takes)]


def flags_for(path, written, asked=None, over_bed=None):
    """Why a take is likely bad, as short upper-case flags. Empty when it looks fine."""
    if written < 0.05:
        return ["SILENT"]
    m = audio.measure_file(path)
    kind, _ = audio.verdict(m)
    flags = []
    if asked is not None and written >= asked - 0.03:
        flags.append("FILLS THE WINDOW")  # a take that never ended inside the asked length: hiss, hum or static
    if kind in ("STEADY", "WHINE?"):
        flags.append(kind)
    if over_bed is not None:
        if over_bed < 20:
            flags.append("NOISE BED")
        if m.get("hits", 0) > 1:
            flags.append("SEVERAL HITS")
    return flags


def finish(x, rate, path, asked=None, one_hit=False):
    """Cut (for one hit), write and judge one take. Returns its flags."""
    over_bed = None
    if one_hit:
        x, over_bed = audio.cut_one_hit(x, rate)
    written = audio.write_take(x, rate, path)
    return flags_for(path, written, asked, over_bed)


class Log:
    """manifest.tsv and LICENCES.md in the output folder: one row per take, appended as each take is written."""

    def __init__(self, folder):
        self.manifest = os.path.join(folder, "manifest.tsv")
        self.licences = os.path.join(folder, "LICENCES.md")
        if not os.path.exists(self.manifest):
            with open(self.manifest, "w", encoding="utf-8", newline="\n") as f:
                f.write("file\tmade\tsource\tlicence\tprompt or origin\tseed\tflags\n")
        if not os.path.exists(self.licences):
            with open(self.licences, "w", encoding="utf-8", newline="\n") as f:
                f.write("# Licences\n\nWhere each sound in this folder came from, and the terms it is under.\n\n")
                f.write("| File | Source | Licence | Prompt or origin |\n| --- | --- | --- | --- |\n")

    def add(self, file, source, licence, origin, seed, flags):
        clean = lambda s: str(s).replace("\t", " ").replace("\n", " ")  # noqa: E731
        cell = lambda s: clean(s).replace("|", "/")  # noqa: E731
        day = datetime.date.today().isoformat()
        with open(self.manifest, "a", encoding="utf-8", newline="\n") as f:
            f.write("\t".join(clean(v) for v in (file, day, source, licence, origin, seed, ", ".join(flags))) + "\n")
        with open(self.licences, "a", encoding="utf-8", newline="\n") as f:
            f.write(f"| `{cell(file)}` | {cell(source)}, {day} | {cell(licence)} | {cell(origin)} |\n")


def report(folder, file, note, flags):
    shown = os.path.join(os.path.relpath(folder), file)
    print(f"wrote {shown}  ({note})" + (f"  {', '.join(flags)}" if flags else ""), flush=True)


def load_config(path):
    path = path or "sfx.config.json"
    if not os.path.exists(path):
        raise SystemExit(f"no {path}: copy one from {os.path.join(HERE, 'examples')} (README.md, Generators)")
    with open(path, encoding="utf-8") as f:
        config = json.load(f)
    if config.get("backend") not in backends.BACKENDS:
        raise SystemExit(f'"backend" in {path} must be one of: {", ".join(backends.BACKENDS)}')
    for key in ("source", "licence"):
        if not config.get(key):
            raise SystemExit(f'{path} needs "{key}": it is written next to every take, so you can show where it came from')
    return config


def read_batch(path):
    jobs = []
    with open(path, encoding="utf-8") as f:
        for number, line in enumerate(f, 1):
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            parts = [p.strip() for p in line.split("|")]
            if len(parts) < 2 or not parts[1]:
                raise SystemExit(f"{path}:{number}: expected name | prompt | seconds [| one]")
            seconds = float(parts[2]) if len(parts) > 2 and parts[2] else None
            jobs.append((parts[0], parts[1], seconds, len(parts) > 3 and parts[3].lower() == "one"))
    return jobs


def output_folder(args):
    folder = args.out or os.path.join("assets", "sfx", datetime.date.today().isoformat())
    os.makedirs(folder, exist_ok=True)
    return folder


def check_names(names):
    for name in names:
        if not NAME.match(name):
            raise SystemExit(f"{name!r}: names use letters, digits, _ and - only")
    repeated = sorted({n for n in names if names.count(n) > 1})
    if repeated:
        raise SystemExit(f"named more than once: {', '.join(repeated)}")


def check_free(folder, files):
    taken = [f for f in files if os.path.exists(os.path.join(folder, f))]
    if taken:
        raise SystemExit(f"already in {folder}: {', '.join(taken)} (pick another name, or another --out)")


def cmd_generate(args):
    if args.batch:
        jobs = read_batch(args.batch)
    elif args.name and args.prompt:
        jobs = [(args.name, args.prompt, None, False)]
    else:
        raise SystemExit("give a name and a prompt, or --batch <file>")
    jobs = [(n, p, s or args.seconds, one or args.one_hit) for n, p, s, one in jobs]
    check_names([name for name, *_ in jobs])
    config = load_config(args.config)
    audio.require_ffmpeg()
    folder = output_folder(args)
    check_free(folder, [f for name, *_ in jobs for f in take_names(name, args.takes)])
    generator = backends.BACKENDS[config["backend"]](config)  # may load a model: checked everything else first
    log = Log(folder)
    for name, prompt, seconds, one in jobs:
        for k, file in enumerate(take_names(name, args.takes)):
            seed = args.seed + k
            x, rate = generator.generate(prompt, seconds, seed)
            flags = finish(x, rate, os.path.join(folder, file), asked=seconds, one_hit=one)
            log.add(file, config["source"], config["licence"], f"prompt: {prompt}", seed, flags)
            report(folder, file, f"{prompt!r}, seed {seed}", flags)


def cmd_import(args):
    audio.require_ffmpeg()
    if args.name and len(args.files) > 1:
        raise SystemExit("--name works with one file; without it each file keeps its own name")
    names = [args.name or re.sub(r"[^A-Za-z0-9_-]+", "_", os.path.splitext(os.path.basename(p))[0]).strip("_-") for p in args.files]
    check_names(names)
    folder = output_folder(args)
    check_free(folder, [f"{n}.ogg" for n in names])
    log = Log(folder)
    for path, name in zip(args.files, names):
        x, rate = audio.read(path)
        file = f"{name}.ogg"
        flags = finish(x, rate, os.path.join(folder, file), one_hit=args.one_hit)
        log.add(file, args.source, args.licence, f"imported from {os.path.basename(path)}", "", flags)
        report(folder, file, f"from {os.path.basename(path)}", flags)


def cmd_check(args):
    audio.require_ffmpeg()
    steady = {s.strip() for s in (args.steady or "").split(",") if s.strip()}
    paths = []
    for p in args.paths:
        if os.path.isdir(p):
            for root, _, files in os.walk(p):
                paths += [os.path.join(root, f) for f in sorted(files) if f.lower().endswith((".ogg", ".mp3", ".wav", ".flac"))]
        else:
            paths.append(p)
    failed = hints = 0
    for p in paths:
        kind, details = audio.verdict(audio.measure_file(p))
        name = os.path.splitext(os.path.basename(p))[0]
        if kind != "OK" and (name in steady or os.path.basename(p) in steady):
            kind = "KEPT"  # named as meant to be steady or bright
        failed += kind in ("SILENT", "STEADY")
        hints += kind in ("WHINE?", "ROUND?")
        if kind != "OK":
            print(f"{kind:7} {p}  ({details})")
    print(f"{len(paths)} files: {failed} SILENT or STEADY, {hints} to listen to (WHINE? or ROUND?)")
    return 1 if failed else 0


def main(argv=None):
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(prog="sfx.py", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    g = sub.add_parser("generate", help="generate takes from a prompt with the generator in sfx.config.json")
    g.add_argument("name", nargs="?")
    g.add_argument("prompt", nargs="?")
    g.add_argument("--batch", help="a file with one sound per line: name | prompt | seconds [| one]")
    g.add_argument("--seconds", type=float, default=1.5, help="length to ask for (default 1.5; 1-2 s gives the fewest static takes)")
    g.add_argument("--takes", type=int, default=4, help="takes per sound, each with the next seed (default 4)")
    g.add_argument("--seed", type=int, default=1)
    g.add_argument("--one-hit", action="store_true", help="keep only the loudest hit: for a click, tick, plop, snap or chime")
    g.add_argument("--out", help="folder for the takes (default assets/sfx/<today>)")
    g.add_argument("--config", help="config file (default sfx.config.json in the current folder)")
    g.set_defaults(run=cmd_generate)

    i = sub.add_parser("import", help="bring in sounds made elsewhere: trim, level, convert to Ogg, log their licence")
    i.add_argument("files", nargs="+")
    i.add_argument("--source", required=True, help='where they came from, e.g. "recorded myself" or a site or tool name')
    i.add_argument("--licence", required=True, help='the terms they are under, e.g. "CC0" or "my own"')
    i.add_argument("--name", help="name for a single file (default: its own file name)")
    i.add_argument("--one-hit", action="store_true", help="keep only the loudest hit")
    i.add_argument("--out", help="folder for the sounds (default assets/sfx/<today>)")
    i.set_defaults(run=cmd_import)

    c = sub.add_parser("check", help="flag silent, steady (static) and whining sounds; exit 1 on SILENT or STEADY")
    c.add_argument("paths", nargs="+")
    c.add_argument("--steady", help="comma-separated names meant to be steady or bright (a hum, an engine, a whistle)")
    c.set_defaults(run=cmd_check)

    args = parser.parse_args(argv)
    if getattr(args, "takes", 1) < 1:
        parser.error("--takes must be 1 or more")
    return args.run(args) or 0


if __name__ == "__main__":
    sys.exit(main())
