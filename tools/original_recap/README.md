# Original Recap Studio — server (the person's own file, kept unchanged)

`original_recap_backend.py` (v2.1.0) and `DramaFlow_Original_Recap_Colab.ipynb` are the person's files, copied byte for byte.

- All-in-one notebook: Cell 5i installs the packages (+ Nara Mini v1, optional), the next cell writes this file, the Launcher runs it on port 8004; the gateway sends `/orig/...` to it with the prefix removed (`/orig/api/original-recap/...` → `/api/original-recap/...`). The app fills its Backend URL from the one saved address (`…/orig`).
- What the server does (read from the file): `/api/original-recap/analyze` (YouTube link or a file on the server; Gemini 2.5 Flash writes the scenes when a key is given — the app sends the one from Settings; without a key it only splits the subtitles), `/render` (voice per scene with Nara Mini or Edge-TTS, clip speed fitted to the voice, 16:9 / 9:16, subtitles, lower-third blur, colour, -14 LUFS, up to 3 vertical shorts, 3 thumbnails), `/status/{id}`, `/download/{stem}`, `/thumbnail/{stem}`, `/contact-sheet/{id}`.
- What it does NOT do (so the app switches them off online): sound effects (`sfx` is ignored), mood BGM, zoom / motion (`motion_type` is ignored). Its shorts are single scenes (up to 3), not one 60-second cut.
- If Nara Mini is not installed, every voice falls back to the Edge main voice (the sidekick then sounds the same).
