# Recap to Recap — Colab backend (online mode)

The **Recap to Recap** tile (Recap card on Home) has two modes. **Offline** needs no server. **Online** talks to this FastAPI server.

1. Open Google Colab (a T4 GPU Runtime is optional).
2. Upload `recap_backend.py` and `colab_runner.py`.
3. Run `!python colab_runner.py` and copy the printed `https://xxxx.trycloudflare.com` address.
4. In the app: Recap to Recap → **Online** → paste it into *Backend URL* (the chip turns *online*).

**One address (recommended):** `tools/dramaflow_dhamma_all_in_one_colab.ipynb` now runs this server too (Cell 5h + the Recap to Recap cell + the Launcher, port 8003, `START_R2R`). The gateway sends `/r2r/...` to it with the prefix removed, so the app's one saved address (Settings → Colab Backend) is enough: Recap to Recap fills its Backend URL itself (`…/r2r`). Nothing else to paste.

Endpoints: `GET /health`, `POST /api/recap-to-recap/analyze`, `POST /api/recap-to-recap/render`,
`GET /api/recap-to-recap/status/{job_id}`, `GET /api/recap-to-recap/download/{job_id}`.
The app sends `ngrok-skip-browser-warning: true`, so an ngrok address works too.

## About `recap_backend.py`
- It is the file from the zip, **unchanged** (kept as the person's own backend; this repo does not edit it).
- The app never asks for mirroring: it sends `framing_mode: "none"` to `/analyze` and `mirror_frame: false` on every scene to `/render`, and it ignores any `mirror_frame` the server sends back. So even though the server file still has a flip option, the app never turns it on.
- The app's Offline mode does not use this server at all: it downloads on the phone and renders with the app's own Media3 renderer.

## Honest status
- Never run against a real Colab from this repo (only syntax-checked with `ast.parse`).
- Downloading YouTube from Colab can be blocked by YouTube at times; `yt-dlp` needs updating (`pip install -U yt-dlp`) when that happens.
- There is no PIN / token on this server — keep the address private.
- Only use videos you have the right to use; add your own commentary (see Copyright & Fair Use in the app).
