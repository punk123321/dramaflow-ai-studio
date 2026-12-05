# Shorts Studio — Colab backend

The app's **Shorts Studio** tile talks to this server (the Colab part is optional: *Quick Local* mode needs no server).

**Easiest:** it is already inside `tools/dramaflow_dhamma_all_in_one_colab.ipynb` (Cell 5g + the Shorts cell + the Launcher; the 4th URL is the Shorts one). The steps below are only for running it alone.

1. Open Google Colab, Runtime → **T4 GPU**.
2. Upload `server.py` and `colab_runner.py`.
3. Run `!python colab_runner.py`, copy the printed `https://xxxx.trycloudflare.com` address.
4. In the app: Shorts Studio → **Setup GPU** → paste the address → *Save & Test Connection*.

Endpoints: `GET /health`, `POST /find-highlights`, `POST /process-short`, `GET /status/{id}`, `GET /download/{id}`.

Status: this server has **never been run against a real Colab** from this repo (only syntax-checked).
The original v3 notes from the zip are kept in `README_zip.md` (its Flutter dependency list is not used — the app uses
its own HTTP code and Media3 renderer instead of dio / gal / ffmpeg_kit).

Changes from the zip's `server.py`: Whisper is loaded on the first subtitle job (not at start-up) and falls back to CPU (`small`, int8) when there is no GPU; `SHORTS_WHISPER` env picks another size; `/health` says `cuda` or `cpu`. The server has no PIN / token (same as the zip) — keep the address private.
