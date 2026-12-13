"""Sound generators sfx.py can drive. Each one turns (prompt, seconds, seed) into (samples, rate).

  command       any program you name in the config: it writes an audio file and sfx.py reads it back. Use it for a
                hosted service's API script, another local model, or anything else that takes a prompt.
  stable-audio  a model folder for Stability AI's stable-audio-tools, loaded once and run on this machine.

Add another by writing a class with generate() and listing it in BACKENDS.
"""

import os
import subprocess
import tempfile

import audio


class CommandBackend:
    """Runs config["command"], a list of arguments, once per take. Placeholders: {prompt}, {seconds}, {seed} and {out},
    the file the program must write (WAV unless config["extension"] names another format ffmpeg reads). Arguments go to
    the program as a list, never through a shell."""

    def __init__(self, config):
        command = config.get("command")
        if not isinstance(command, list) or not command or not all(isinstance(a, str) for a in command):
            raise SystemExit('the command backend needs "command": a list of arguments, e.g. ["python", "gen.py", "{prompt}"]')
        if not any("{out}" in a for a in command):
            raise SystemExit('the "command" list needs an {out} placeholder: the file the program writes')
        self.command = command
        self.extension = config.get("extension", ".wav")
        self.timeout = float(config.get("timeout", 600))

    def generate(self, prompt, seconds, seed):
        with tempfile.TemporaryDirectory() as folder:
            out = os.path.join(folder, "take" + self.extension)
            values = {"prompt": prompt, "seconds": f"{seconds:g}", "seed": str(seed), "out": out}
            args = [a.format(**values) for a in self.command]
            result = subprocess.run(args, capture_output=True, text=True, timeout=self.timeout)
            if result.returncode != 0:
                raise RuntimeError(f"{args[0]} exited with {result.returncode}: {result.stderr.strip()[-500:]}")
            if not os.path.exists(out):
                raise RuntimeError(f"{args[0]} finished but wrote nothing to {{out}}")
            return audio.read(out)


class StableAudioBackend:
    """A stable-audio-tools model folder holding model_config.json and model.safetensors (or model.ckpt).
    config: "model" (the folder), and optionally "steps", "cfg_scale", "sampler", "device" and "half"."""

    def __init__(self, config):
        os.environ.setdefault("TQDM_DISABLE", "1")  # the sampler's progress bar would print once per take
        try:
            import torch
            from stable_audio_tools.models.factory import create_model_from_config
            from stable_audio_tools.models.utils import load_ckpt_state_dict
        except ImportError as e:
            raise SystemExit(f"the stable-audio backend needs its packages ({e.name} is missing): see README.md, Setup") from e
        try:
            from stable_audio_tools.inference.generation import generate_diffusion_cond_inpaint as run
        except ImportError:
            from stable_audio_tools.inference.generation import generate_diffusion_cond as run
        import json

        folder = os.path.expandvars(os.path.expanduser(config.get("model", "")))
        weights = next((os.path.join(folder, f) for f in ("model.safetensors", "model.ckpt")
                        if os.path.isfile(os.path.join(folder, f))), None)
        if not folder or weights is None:
            raise SystemExit(f'no model.safetensors or model.ckpt in "model" = {folder!r}: see README.md, Setup')
        with open(os.path.join(folder, "model_config.json"), encoding="utf-8") as f:
            model_config = json.load(f)
        for c in model_config.get("model", {}).get("conditioning", {}).get("configs", []):
            inner = c.get("config", {})
            if "subfolder" in inner and os.path.isdir(os.path.join(folder, inner["subfolder"])):
                # a text encoder shipped inside the model folder: load it from there, not from the internet
                inner["model_path"] = os.path.join(folder, inner.pop("subfolder"))
                inner.pop("repo_id", None)

        print(f"loading {folder} (this can take minutes)...", flush=True)
        model = create_model_from_config(model_config)
        model.load_state_dict(load_ckpt_state_dict(weights))
        device = config.get("device", "auto")
        if device == "auto":
            device = "cuda" if torch.cuda.is_available() else "cpu"
        model = model.to(device).eval()
        if device == "cuda" and config.get("half", True):
            model = model.to(torch.float16)
        self.torch, self.run, self.model, self.device = torch, run, model, device
        self.rate = model_config["sample_rate"]
        self.size = model_config["sample_size"]
        self.steps = int(config.get("steps", 8))
        self.cfg_scale = float(config.get("cfg_scale", 1.0))
        self.sampler = config.get("sampler", "pingpong")

    def generate(self, prompt, seconds, seed):
        with self.torch.inference_mode():
            out = self.run(
                self.model,
                steps=self.steps,
                cfg_scale=self.cfg_scale,
                sampler_type=self.sampler,
                conditioning=[{"prompt": prompt, "seconds_total": seconds}],
                sample_size=self.size,
                seed=seed,
                device=self.device,
            )
        x = out[0].float()
        if not bool(self.torch.isfinite(x).all()) or float(x.abs().max()) < 1e-4:
            raise RuntimeError('silent or NaN take: set "half": false in the config')
        return x[:, : int(seconds * self.rate)].cpu().numpy(), self.rate


BACKENDS = {"command": CommandBackend, "stable-audio": StableAudioBackend}
