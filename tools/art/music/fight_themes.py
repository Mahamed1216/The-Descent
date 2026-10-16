"""The fight themes of the deeper biomes, made with ACE-Step 1.5 (decision 0067).

Each biome below the Forgotten Catacombs gets a fight theme of its own, instrumental, in the key
and at the pace written here. The Catacombs keep the game's first fight music.

Run with ACE-Step's own environment, from the repository root:

    tools/acestep/.venv/Scripts/python.exe tools/art/music/fight_themes.py [--only warrens]
        [--seconds 96] [--seed 1601]

It writes art_review/music/<biome>_<seed>.wav for each biome asked for, and prints how long each
took. Locally it runs the music model alone (no language model), on a CUDA GPU if there is one;
the model is fetched into tools/acestep/checkpoints on the first run. On a CPU it needs about
13 GB of free memory and minutes a track.

With --space it asks ACE-Step's own demo on Hugging Face (ACE-Step/Ace-Step-v1.5) instead, which
runs the larger XL model on a GPU and writes FLAC. Its free GPU time for anybody unnamed is a few
minutes a day; signed in, more. The token is read from the HF_TOKEN environment variable, set by
whoever runs it, and never written anywhere by this script.

Then: node tools/art/music/finish_themes.mjs <seed>, to loop, level and place them.

ACE-Step 1.5 is MIT licensed, and asks that AI involvement be disclosed: the game's credits say
which music it made.
"""

import argparse
import os
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
ACESTEP = ROOT / "tools" / "acestep"
OUT = ROOT / "art_review" / "music"

# Every theme is instrumental, dark and driving: music for a fight in torchlight underground.
COMMON = "instrumental, no vocals, dark fantasy video game battle music, loopable, intense, cinematic"

THEMES = {
    "warrens": {
        "caption": "sickly plague horror, dissonant strings, low brass stabs, pounding taiko, "
        "scraping metallic percussion, rats scurrying texture, tense ostinato",
        "bpm": 118,
        "key": "C minor",
    },
    "fortress": {
        "caption": "iron war drums, marching snare, grim brass fanfare, deep male choir chant, "
        "clanging steel, aggressive orchestral siege battle",
        "bpm": 132,
        "key": "D minor",
    },
    "abyss": {
        "caption": "creeping cavern horror, skittering pizzicato strings, eerie high choir, "
        "deep sub drones, cave reverb, frantic tense ostinato",
        "bpm": 112,
        "key": "E minor",
    },
    "crypt": {
        "caption": "epic dragon battle, massive taiko and timpani, roaring low brass, fiery "
        "tremolo strings, full choir, dire and heroic",
        "bpm": 140,
        "key": "B minor",
    },
    "void": {
        "caption": "cosmic horror battle, distorted synth drones, reversed textures, glitching "
        "industrial percussion, dissonant swells, otherworldly and unsettling",
        "bpm": 104,
        "key": "F minor",
    },
    "city": {
        "caption": "ancient ritual battle, bronze gongs and frame drums, duduk and ney flute, "
        "deep choir, stone temple reverb, mysterious and grand",
        "bpm": 124,
        "key": "A minor",
    },
}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--only", action="append", choices=sorted(THEMES), help="one biome")
    parser.add_argument("--seconds", type=float, default=96.0, help="length of each theme")
    parser.add_argument("--seed", type=int, default=1601, help="the seed every theme uses")
    parser.add_argument("--steps", type=int, default=8, help="turbo denoising steps")
    parser.add_argument("--space", action="store_true", help="use ACE-Step's demo on Hugging Face")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    if args.space:
        from_space(args)
        return

    sys.path.insert(0, str(ACESTEP))
    os.chdir(ACESTEP)
    from acestep.handler import AceStepHandler
    from acestep.inference import GenerationConfig, GenerationParams, generate_music
    from acestep.llm_inference import LLMHandler

    began = time.time()
    dit = AceStepHandler()
    status, ok = dit.initialize_service(
        project_root=str(ACESTEP), config_path="acestep-v15-turbo", device="auto"
    )
    print(f"model ready in {time.time() - began:.0f} s: {ok} {status}", flush=True)
    if not ok:
        sys.exit(1)
    # Never initialised: the music model alone, from the caption, pace and key given.
    lm = LLMHandler()

    for name in args.only or sorted(THEMES):
        theme = THEMES[name]
        params = GenerationParams(
            caption=f"{theme['caption']}, {COMMON}",
            lyrics="[Instrumental]",
            instrumental=True,
            bpm=theme["bpm"],
            keyscale=theme["key"],
            timesignature="4",
            duration=args.seconds,
            inference_steps=args.steps,
            shift=3.0,
            seed=args.seed,
            thinking=False,
            use_cot_metas=False,
            use_cot_caption=False,
            use_cot_language=False,
        )
        config = GenerationConfig(
            batch_size=1, use_random_seed=False, seeds=[args.seed], audio_format="wav"
        )
        started = time.time()
        result = generate_music(dit, lm, params, config, save_dir=str(OUT / f"_{name}"))
        took = time.time() - started
        if not result.success:
            print(f"{name}: failed after {took:.0f} s: {result.error}", flush=True)
            continue
        made = Path(result.audios[0]["path"])
        final = OUT / f"{name}_{args.seed}.wav"
        made.replace(final)
        print(f"{name}: {final.name} in {took:.0f} s", flush=True)


def from_space(args) -> None:
    """Each theme from ACE-Step's own demo, the XL model planned by its language model."""
    import shutil

    from gradio_client import Client

    client = Client("ACE-Step/Ace-Step-v1.5", hf_token=os.environ.get("HF_TOKEN"), verbose=False)
    for name in args.only or sorted(THEMES):
        theme = THEMES[name]
        started = time.time()
        # The demo's form, field by field, as its API names them; anything not set is its default.
        made = client.predict(
            selected_model="acestep-v15-xl-turbo",
            generation_mode="custom",
            simple_query_input="",
            simple_vocal_language="unknown",
            param_4=f"{theme['caption']}, {COMMON}",
            param_5="[Instrumental]",
            param_6=theme["bpm"],
            param_7=theme["key"],
            param_8="4",
            param_9="unknown",
            param_10=args.steps,
            param_12=False,
            param_13=str(args.seed),
            param_15=args.seconds,
            param_16=1,
            param_27=3.0,
            param_30="flac",
            param_32=True,
            param_37=False,
            param_38=False,
            api_name="/generation_wrapper",
        )
        took = time.time() - started
        if not made or not made[0]:
            print(f"{name}: nothing made after {took:.0f} s: {made[10] if made else ''}", flush=True)
            continue
        final = OUT / f"{name}_{args.seed}.flac"
        shutil.copy(made[0], final)
        print(f"{name}: {final.name} in {took:.0f} s", flush=True)


if __name__ == "__main__":
    main()
