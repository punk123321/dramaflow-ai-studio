# Recap to Recap — Colab backend (online mode)

The **Recap to Recap** tile (Recap card on Home) has two modes. **Offline** needs no server. **Online** talks to this FastAPI server.

1. Open Google Colab (a T4 GPU Runtime is optional).
2. Upload `recap_backend.py` and `colab_runner.py`.
3. Run `!python colab_runner.py` and copy the printed `https://xxxx.trycloudflare.com` address.
4. In the app: Recap to Recap → **Online** → paste it into *Backend URL* (the chip turns *online*).

Endpoints: `GET /health`, `POST /api/recap-to-recap/analyze`, `POST /api/recap-to-recap/render`,
`GET /api/recap-to-recap/status/{job_id}`, `GET /api/recap-to-recap/download/{job_id}`.
The app sends `ngrok-skip-browser-warning: true`, so an ngrok address works too.

## Differences from the zip's `recap_backend.py`
- **No mirroring.** `mirror_frame` / `framing_mode` are still accepted (older apps) but ignored; the server never flips a picture (`hflip` removed).
- The app's Offline mode does not use this server at all: it downloads on the phone and renders with the app's own Media3 renderer.

## Honest status
- Never run against a real Colab from this repo (only syntax-checked with `ast.parse`).
- Downloading YouTube from Colab can be blocked by YouTube at times; `yt-dlp` needs updating (`pip install -U yt-dlp`) when that happens.
- There is no PIN / token on this server — keep the address private.
- Only use videos you have the right to use; add your own commentary (see Copyright & Fair Use in the app).
