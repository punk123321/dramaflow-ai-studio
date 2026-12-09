# Project checklist

Legend: Code written = source exists. Verified = actually run.

CI result (GitHub Actions run 42444881217, 2026-11-08): `flutter pub get`, `flutter analyze` (no errors), `flutter test` (5 unit tests) and `flutter build apk --release` all passed. The APK has NOT been installed or run on a phone yet, so every on-device item below is still unverified.

## Phase 1 - setup, design, home, navigation, database, projects

| Item | Code written | Verified |
| --- | --- | --- |
| Project setup, package name | yes | no |
| Design system and theme | yes | no |
| Home dashboard | yes | no |
| Bottom navigation | yes | no |
| Local SQLite database | yes | no |
| Create project | yes | no |
| Rename project | yes | no |
| Duplicate project | yes | no |
| Delete project (never deletes video files) | yes | no |
| Resume unfinished project after restart | yes | no |
| Workflow stages, Guided and Free mode | yes | no |
| Unit tests (progress logic, map round trip, date text) | yes | yes, passed in CI |
| Compiles and builds a release APK | yes | yes, passed in CI |

## Phase 2 - Drama Library, video import, video index

CI result (run 42557490319, 2026-11-09): analyze has no errors, 29 unit and database tests passed, release APK built (51.6 MB). The native Kotlin picker compiled. None of it has been run on a phone yet.

| Item | Code written | Verified |
| --- | --- | --- |
| Database upgrade 1 to 2 keeps old projects | yes | yes, test passed in CI |
| Segment maths (split, time parse, validation, overlap) | yes | yes, tests passed in CI |
| Segment index saved in one transaction, removed with the project | yes | yes, tests passed in CI |
| Drama and episode storage, delete unlinks projects | yes | yes, tests passed in CI |
| Drama Library screen: add, edit, delete, search, status filter | yes | no |
| Episodes: add, mark completed, delete, duplicate number blocked | yes | no |
| Pick a video from Gallery or File Manager (no copy, no permission) | yes | no, needs a phone |
| Duration, resolution, file size, thumbnail | yes | no, needs a phone |
| Segment presets 5, 10, 15, 20 min and custom length | yes | no |
| Edit, add, delete a segment with custom start and end | yes | no |
| Index survives closing the app | yes | database part tested; full app restart not tested |
| Home tiles Video Index and Drama Library open the real screens | yes | no |
| New project can link to a drama | yes | no |

Known limits of Phase 2:

- Video formats depend on the phone. MP4 is expected to work. MOV and MKV work only if Android can read them; if not, the app shows an error instead of guessing.
- Drama poster picture is not built. The card shows the first letter of the title.
- Episodes are marked completed by hand. They do not follow a project automatically.
- Video Index lives inside workflow step 1. There is no separate Video Index screen yet.
- The picked video is kept as a link. If the file is moved or deleted, a later phase must show a clear "file missing" message (not built yet).

## Phase 3 - Gemini handoff (written, awaiting CI and phone test)

| Item | Automated test | Phone test |
|---|---|---|
| SRT parse/write, BOM, CRLF, dot ms, missing numbers | yes (CI) | - |
| Chunking never loses or splits an entry | yes (CI) | - |
| Merge keeps source numbers and timestamps even if Gemini changes them | yes (CI) | - |
| Reply cleanup (code fences, chatter) and chunk report | yes (CI) | - |
| 10 prompt templates | content tested | quality with real Gemini: not tested |
| DB v3 tables, v2 to v3 upgrade, delete/copy with project | yes (CI) | - |
| Share to Gemini app (package com.google.android.apps.bard), chooser fallback | no | needs phone |
| Import SRT file, save final SRT file | no | needs phone |
| Burmese text round trip through Gemini | text round trip tested | needs phone |

Known limits: results are checked by number and time, not by translation quality. Share is refused above 200,000 characters.

## Phase 4 - Subtitle Studio (written, awaiting CI and phone test)

Scope: edit line by line, split, merge, delete, shift time, fix overlaps, problem finder, terminology list, preview, undo, export. VTT/TXT import and a video-synced preview are NOT built yet.

| Item | Automated test | Phone test |
|---|---|---|
| merge / split / delete / shift / overlap fix keep numbering and valid times | yes (CI) | - |
| time field parsing | yes (CI) | - |
| problem finder (fast, short, empty, overlap, long line) | yes (CI) | - |
| terminology list apply | yes (CI) | - |
| Studio screen, edit sheet, preview, undo, persistence after restart | no | needs phone |
| Burmese text in list and preview | no | needs phone |

## Phase 5 - Audio: TTS, microphone, audio import (written, awaiting CI and phone test)

Honest scope:
- TTS uses the phone's own Android text-to-speech engine. Whether it has a Burmese voice depends on the phone; the app checks and says so. No internet, no API.
- Microphone recording and importing an audio file (from any other app) are the other two ways to get narration audio.
- Output is WAV (TTS) and M4A/AAC (microphone). MP3 encoding is NOT built.
- Speech-to-text (audio to subtitles) is NOT built: Android has no offline file transcription without an extra model or an API.
- The script is split into chunks at sentence ends so long scripts work.

| Item | Automated test | Phone test |
|---|---|---|
| Script splitting (no lost text, limits, Burmese sentence ends) | yes (CI) | - |
| audio_clips table, ordering, delete with project, v3 to v4 | yes (CI) | - |
| Burmese voice present on the phone | no | needs phone |
| TTS to WAV, playback, long script | no | needs phone |
| Microphone record, permission prompt, playback | no | needs phone |
| Import audio, export saved file | no | needs phone |

## Phase 6 - Studio Editor (written, awaiting CI and phone test)

What it is: an edit DESCRIPTION saved in the database (video pieces, narration, music, subtitle options). It never changes the original video. The new MP4 is made in Phase 7.

Built: pieces from Video Index, add/trim/split/move/delete, narration from Stage 3 in sequence with volume and start time, background music with volume and loop, subtitle remap to the edit timeline with offset, original-sound volume, checks (errors and warnings), preview of a piece or all pieces with subtitle overlay.

Not built (honest): preview does NOT play narration or music together with the video, only the video and subtitles; no drag-on-timeline UI, only lists and time fields; no sound waveform; no transitions or effects.

| Item | Automated test | Phone test |
|---|---|---|
| trim/split/move/remove, positions, subtitle remap across cuts, save/load, checks | yes (CI) | - |
| Editor screen, lists, dialogs, sliders | no | needs phone |
| Video preview from the picked file, subtitle overlay, play all | no | needs phone |
| Music import, voice from Stage 3 | no | needs phone |

## Added after Phase 6: Recap narration inside the TTS stage

Stage 3 (TTS) now has "Gemini ကို Recap narration ရေးခိုင်း": a TTS-friendly narration prompt (spoken Burmese, no symbols, numbers in words), a target length in minutes split across chunks by dialogue time, copy/share to the Gemini app, paste the reply back, then "Recap ရလဒ်ကယူ" fills the script. Prompt text is tested; how well Gemini follows the length target needs the phone.

## Phase 7 - Render Center, MP4 export, Gallery, export history (written, awaiting CI and phone test)

Library choice: AndroidX Media3 Transformer 1.8.0 (maintained by Google, Android native, Apache 2.0). No FFmpeg, so no extra licence questions. It is added to the generated Android project by native/patch_gradle.py in CI.

Built: pieces cut from the original and joined, narration (with gaps and overlap lanes) and background music mixed with volumes, optional original sound, subtitles burned in (remapped to the edit timeline), 720p or 1080p, 24/25/30 fps, progress, safe cancel, free-space check, size estimate, writes NAME.part.mp4 and renames only when finished (an interrupted render leaves no fake video), keeps the screen on while rendering, export history, save to Gallery (Movies/DramaFlow, Android 10+) or as a file (any Android), delete.

Honest limits:
- Nothing here has been run on a phone. Media3 compiles in CI but real rendering, audio mixing, gaps and Burmese subtitle shaping are NOT verified.
- The render needs the app open. There is no background service yet, so if Android kills the app the render stops (the unfinished file is removed on the next start).
- The output is as long as the video pieces; narration or music longer than the video is cut.
- Subtitle look is fixed (white text on a dark band at the bottom). Font and style options are not built.
- Speed depends on the phone. A long video can take longer than its own length.

| Item | Automated test | Phone test |
|---|---|---|
| Size estimate, voice lanes, job JSON, blockers, file name | yes (CI) | - |
| exports table, history order, delete with project | yes (CI) | - |
| Media3 build, render of a 30 second test, audio mixing, subtitles, cancel, low storage | no | needs phone |
| Save to Gallery, save as file | no | needs phone |

## Next: Phase 7b - look options (asked by the user)

- Subtitle style: font size, text color, background on/off, top or bottom position.
- Logo image: pick a picture, choose corner, size, opacity.
- Text badges in the corners, for example "translate by Brutal Knockout": text, corner, size, color.
- Shown in the editor preview and burned into the render.

## Added after Phase 7: subtitle style, own logo, corner text, zoom

Built: subtitle size, colour, dark band on/off, top or bottom; your own logo picture in any corner (size, opacity); your own corner texts (any text, 4 corners, colour, size); slow zoom in or out per video piece (100% to 115%). All saved in the edit description and sent to the renderer.

Decided NOT to build (by design, and in the original spec): removing or covering other people's watermarks or logos, and tricks meant to avoid copyright detection (Content ID). Zoom here is for framing only and does not protect against copyright claims. Phase 8 adds a Fair Use assistant instead.

Needs phone testing: how the corner texts, logo and zoom look in a real render, and whether Burmese corner text shapes correctly. Zoom timing assumes the effect clock starts at zero for each piece; if a later piece zooms from the wrong point, report it.

## Not started

- Phase 5 leftovers: speech-to-text, MP3 encoding
- (done) Phase 8 Fair Use assistant; final phone QA still needed
- Backup and restore, project history
- Burmese UI language switch (the text is Burmese only for now)
- Guided/Free choice is not saved between app launches

## Known limits

- The first CI build found one real error (enum value `index` clashed with Dart's built-in `index`). It was renamed to `videoIndex` and the second build passed.
- Dependency versions and licenses are not verified against pub.dev.
- Module tiles on Home only show a "later phase" message.

## Ideas for later (from the user, not scheduled yet)

- Thumbnail Studio (idea from aifunmyanmar/Audiobook-Studio, no code copied; that repo has no license): title, episode, 6 layouts, frame from the video as background, drawn on a Flutter canvas. Fits next to Phase 7.
- Gemini cover-art prompt through the same share flow as Phase 3.
- Not planned: YouTube audio download (yt-dlp).

## Phase 8 — Copyright & Fair Use assistant

| Item | Automated | Phone-tested |
|---|---|---|
| Measures reuse share, narration share, longest bare stretch (`fair_use.dart`) | yes (fair_use_test) | no |
| Source / rights holder / permission record saved per project | yes (JSON round-trip) | no |
| Self-declared checklist + findings + risk label | yes | no |
| Description text (credits, facts the maker entered only) | yes | no |
| Home tiles FU and RN open their screens | no | no |

Rules of thumb only, not legal advice. No feature hides material from platform
copyright checks, and none will be added.

## Re-check after Phase 8
- Fixed in code: when no subtitle was showing, the renderer drew a small dark box (background colour on a blank space). Now blank = no styling. Needs a phone check.
- Unverified assumption: zoom uses the effect clock modulo the piece length, so it works whether the clock starts at 0 per piece or runs on; a phone test must confirm it zooms smoothly in each piece.

## TE review fixes (branch claude/te-review-fixes)

| Item | Automated | Phone-tested |
|---|---|---|
| Plan v2: real version handling, v1 files load, newer files keep unknown fields/tools/ops | yes | no |
| Operations list with proposed/approved/rejected; only approved+valid ops are runnable | yes | no |
| Per-project storage and project copy include the TE plan | yes (db test) | no |
| Tool status badges (planned vs works in Studio Editor) | yes (model) | no |
| Unsaved-changes prompt on leaving the TE screen | no | no |
| Branch CI artifact name differs from main | CI only | n/a |

TE itself still renders nothing: operations are records. No AI is connected.

## TE-2: Crop & Reframe (branch claude/te-2-crop-reframe)

| Item | Automated | Phone-tested |
|---|---|---|
| Approved Crop & Reframe operations compile into video pieces (split, fold tiny leftovers, later wins) | yes (te_compile_test) | no |
| Render job carries the crop; saved timeline is not changed | yes | no |
| Native crop (Media3 MatrixTransformation, kept area centred on cx,cy) | compiles on CI | no |
| Render screen lists TE operations that are applied or left out, with the reason | no | no |

Other TE tools are still records only. Crop is a still frame crop; picture
quality drops at high zoom because the video is enlarged, not re-shot.

## TE-3: Freeze Frame (branch claude/te-3-freeze-frame)

| Item | Automated | Phone-tested |
|---|---|---|
| Approved Freeze Frame ops insert a held still at render time (split, edge handling, hold 0.5-30 s) | yes (te_compile_test) | no |
| Held frames keep the piece's crop; stored timeline is not changed | yes | no |
| Original subtitles pause during a hold; later ones shift by the hold | yes | no |
| Render screen shows where each hold lands on the edit time | no | no |
| Native: frame taken with MediaMetadataRetriever, held as an image item (Media3) | compiles on CI | no |

Known limits: narration is NOT shifted by a hold (the user adjusts it), the
frame is taken on the main thread (a few frames are fine, many may stall), and
how Media3 mixes an image item into a sequence that has original audio is
unverified on a phone.

## TE-4: Motion Graphics, text label and arrow (branch claude/te-4-motion-graphics)

| Item | Automated | Phone-tested |
|---|---|---|
| Approved label/arrow ops become timed overlays on the OUTPUT time (follows cuts, reorder, held frames) | yes (te_compile_test) | no |
| Bad text/position/size are reported, not silently dropped | yes | no |
| Render job carries overlays; stored timeline unchanged | yes | no |
| Native: timed text and arrow overlays (Media3 TextOverlay / BitmapOverlay) | compiles on CI | no |

Not built: shapes other than an arrow, animation (fade/move), infographics.
The arrow is drawn around its centre, not its tip. A label spans one line.

## TE-5: Sound Design, one sound effect at a moment (branch claude/te-5-sound-design)

| Item | Automated | Phone-tested |
|---|---|---|
| Approved sound ops become effects on the OUTPUT time (follows cuts and held frames) | yes (te_compile_test) | no |
| Effects join the existing narration lanes in the render job (no new native code) | yes | no |
| Bad file/volume, time outside the video, past the end: reported | yes | no |
| Pick a file, volume slider in the TE dialog | no | no |

Not built: ducking (lowering music under narration), fades, trimming a long
effect, an effects library. Only use sounds you may use; the app cannot check.

## TE-6: Gemini suggestions by copy/paste (branch claude/te-6-ai-proposals)

| Item | Automated | Phone-tested |
|---|---|---|
| Prompt built from subtitles, duration, enabled tools and the user's instructions | yes (te_ai_test) | no |
| Reply read from a code fence or bare JSON; every suggestion checked | yes | no |
| Suggestions always enter as proposed/AI; compile only after the user approves | yes | no |
| Bad suggestions listed with a reason; at most 30 taken | yes | no |
| Copy prompt / paste reply buttons in the TE screen | no | no |

No API key and no network call. Gemini's own quality is not tested here.

## TE-7: Smart Cut and picture overlay (branch claude/te-7-smart-cut-pip)

| Item | Automated | Phone-tested |
|---|---|---|
| Approved Smart Cut ops remove source ranges from the render (other ops follow the cut) | yes (te_compile_test) | no |
| "Find gaps" suggests cuts from subtitle gaps (rule-based, proposed only) | yes (te_suggest_test) | no |
| Gemini prompt/reply understands smartCut | yes (te_ai_test) | no |
| Picture-in-Picture: a PICTURE as a timed overlay (position, width) | yes (model) | no |
| Native image overlay (Media3 BitmapOverlay) | compiles on CI | no |

NOT built: second-video picture-in-picture, Split Screen (needs multi-input
compositing in Media3, unverified), audio-based silence detection. A subtitle
gap is only a guess that nothing is said there, so cuts stay proposals.

## TE-8: Pre-render file check (branch claude/te-8-preflight)
The Render screen now refuses to start when a picture or sound file used by an approved TE operation is gone (app files only; `content://` links cannot be checked in advance). Automated: yes. Phone-tested: no.

## Still not built (TE)
Split Screen and second-video picture-in-picture need Media3 multi-input compositing. Without a phone to test on, writing them blind would only add code that may not work, so they wait for the phone results of the existing tools.

## Phone result (user, 2026-11-12)
- A render with TE operations (including Freeze Frame) now produces an MP4 on the phone (APK from claude/te-8-preflight). Earlier "Asset loader error" is gone in that build.
- Not yet confirmed one by one: Crop framing, Freeze look and timing, label/arrow, picture overlay, sound effect, Smart Cut timing, Burmese text shaping.
- Cause of the earlier error is not proven. The build that works has the JPEG type set on the freeze picture and an input-file check before rendering.

## TE-9: Brightness & Contrast (branch claude/te-9-brightness)
| Item | Automated | Phone-tested |
|---|---|---|
| Approved look ops set brightness/contrast on video pieces (and held frames) for a time range | yes | no |
| Native: Media3 Brightness and Contrast effects | compiles on CI | no |

Mirror/flip is NOT built: its purpose here would be to get past platform
copyright checks, and it also reverses any text in the video.

## TE-10: Split Screen, EXPERIMENTAL (branch claude/te-10-split-screen)
| Item | Automated | Phone-tested |
|---|---|---|
| Approved split ops become output-time windows (second picture = another moment of the SAME video) | yes (te_compile_test) | no |
| Render job carries the windows | yes | no |
| Native: second video sequence + Media3 VideoCompositorSettings (both pictures at half size) | compiles on CI | no |

Written from the Media3 documentation without a phone to test on. Unknown until
tested: which input index is which, whether the half-size pictures are
positioned as intended, whether a gap in the second sequence stays invisible.
Not built: a second video FILE, more than two panels. If a render fails or looks
wrong with a split operation, remove that operation; other tools are unaffected.

## TE-11: Ratio, fill modes, platform presets, sample render, upload text, thumbnail (branch claude/te-11-ratio-presets)
| Item | Automated | Phone-tested |
|---|---|---|
| Output size from ratio (original, 16:9, 9:16, 1:1, 4:5), always even numbers | yes (publish_text_test) | no |
| Platform presets (Shorts, TikTok/Reels, YouTube, Feed, 1:1) set ratio, size, fps, fill | yes | no |
| Fill: black bars and crop (Media3 Presentation layouts) | compiles on CI | no |
| Fill: blur background (second blurred copy of the same video under the real picture), EXPERIMENTAL | compiles on CI | no |
| Blur falls back to black bars when a freeze frame or split is in the edit | yes | no |
| Sample render: first 8 s, not saved to history, does not mark the Render stage done | yes (pieces, narration, windows) | no |
| Upload text by Gemini copy/paste: parse + checks + credit lines from the Fair Use record | yes | no |
| Thumbnail: one frame of the original + text, saved to Pictures/DramaFlow (Android 10+) | compiles on CI | no |
| Thumbnail from the user's own designed picture (optional text), saved to Pictures/DramaFlow; original file untouched | compiles on CI | no |

Blur background was written from the Media3 docs without a phone. Unknown until
tested: which compositor input is drawn on top, and whether the real picture is
sized as intended. If it looks wrong, use black bars or crop; they do not use the compositor.
Platform presets are common settings, not a check against any platform's current rules.
Not built, on purpose: covering other people's watermarks, flip/mirror, voice cloning, link downloading.

## Phone result (user, 2026-11-12, APK from claude/te-11-ratio-presets)
- Confirmed OK by the user: 8-second sample render, Split Screen, blur background, 9:16 with black bars, crop.
- Not tested yet: Brightness/Contrast, Thumbnail (frame, own picture, Gemini text).
- Problem found: with 9:16 (TikTok/Shorts/Reels) text ran outside the picture. Fix: subtitles, labels and corner text are now wrapped to the picture width in the renderer (native/RenderEngine.kt wrapText). Phone-tested: no.

## TE-12: polish (branch claude/te-12-polish)
| Item | Automated | Phone-tested |
|---|---|---|
| Subtitle presets (5 looks) in the Editor | yes (limits, matching) | no |
| Subtitle fade in/out (250 ms, 5 steps) | JSON + compiles on CI | no |
| Warning in Render when the original video can no longer be opened | compiles on CI | no |
| Warning when narration, music or logo files are gone | yes | no |
| Backup of all projects to one JSON file; restore adds them as NEW projects, nothing overwritten | yes (parse, round trip, damaged input) | no |

Backup does NOT contain videos, audio, pictures or finished MP4s.
Not built: audio-based silence detection (cannot be tested without a phone, so it was left out rather than guessed).

## TE-13: optional Gemini API narration (same branch)
| Item | Automated | Phone-tested |
|---|---|---|
| Key, model and voice saved locally; works with no key (phone TTS, Mic, files unchanged) | yes (settings round trip) | no |
| Request body for both model families, reply reading (base64 PCM/WAV), WAV header, error text without the key | yes (gemini_tts_test) | no |
| Network call (dart:io HttpClient), INTERNET permission added to the manifest patch | compiles on CI | no |
| Audio saved to the app's audio folder and used as a normal narration clip | compiles on CI | no |

NOT verified: the real Gemini reply. The request shape for the newer "interactions" endpoint
was taken from the public docs and could not be called from the build machine. If the first
call fails, the app shows Google's error text; send it and the request is adjusted.
The key is plain text in the app's private database and is not in backups. Chunk text is sent to Google.

## TE-14: Gemini draws the thumbnail (same branch)
| Item | Automated | Phone-tested |
|---|---|---|
| Request (picture + aspect ratio), reply reading, settings with a separate picture model | yes (gemini_tts_test) | no |
| Publish screen: prompt, shape, "Gemini နဲ့ ဆွဲမယ်"; the result goes through the same own-picture path (add text, save to Pictures/DramaFlow) | compiles on CI | no |

Not verified against the real API (same as TE-13). Default picture model is gemini-3.1-flash-image
(from Google's Firebase documentation; the REST shape is the standard generateContent one).
The prompt text is sent to Google. No copyright guarantee for generated pictures; the default
prompt asks for original characters, no real people, no logos, no text.

## TE-15: fast lane for people who already have a Burmese SRT (same branch)
| Item | Automated | Phone-tested |
|---|---|---|
| Home tile "အမြန်လမ်း": pick video, bring in SRT (file or clipboard), choose original sound on/off, then Render and Save on one screen | compiles on CI | no |
| Whole video becomes one piece (the user's own cuts are kept if they exist); subtitles are burned in | compiles on CI | no |
| "ဒီအဆင့် မလိုဘူး၊ ကျော်မယ်" on the Gemini, TTS and Editor stages in the guided workflow (marks the stage done) | compiles on CI | no |

The fast lane does not make the video index, narration or edit. A skipped stage is only marked done.

## TE-16: cut video and SRT into parts at subtitle lines (same branch)
| Item | Automated | Phone-tested |
|---|---|---|
| Parts built from break lines; each part ends exactly where the next starts, at a line start; no picture lost | yes (srt_split_test) | no |
| Auto split every N lines / every M minutes (never mid-line); manual ✂ per line | yes | no |
| SRT of each part counts from 0:00, text unchanged, a line crossing the cut is shortened; overlap warning | yes | no |
| Save each part's SRT (file dialog per part) | compiles on CI | no |
| One MP4 per part, rendered one after another, optionally saved to Gallery each time | compiles on CI | no |

Parts are made from the original video only: no narration, no TE operations. Style, logo and corner text come from the Editor settings.

## TE-17: output file size control (same branch)
| Item | Automated | Phone-tested |
|---|---|---|
| Quality menu (Auto, 1 to 8 Mbps) and 480p in Render and in the SRT split screen | yes (bitrate and estimate tests) | no |
| Auto sets the video bitrate close to the original file's (never above the normal value for the size) | yes | no |
| Real file size matches the estimate | no | no |

Reason: the fixed 4 or 8 Mbps made a 1 GB original into about 6 GB. The size shown before rendering is an estimate; the encoder can differ.

TE-16 addition: every part has its own "MP4" button (renders just that part, then saves it to Gallery if the switch is on) next to "SRT". Phone-tested: no.

Fix (user report 2026-11-13): wrapped subtitle lines were left-aligned inside their box, so the text did not look centred. Subtitles and Motion labels are now centred line by line; corner text is aligned to its own side. Phone-tested: no.

## TE-18 — Background render + pause (te-12)

| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Foreground service + progress notification keeps render alive with screen off | Yes (CI green, 4c5832e) | **No** |
| Notification permission asked on Android 13+ | Yes (CI green, 4c5832e) | **No** |
| SRT split: "ခဏရပ်/ဆက်လုပ်" before the next part (multi-part runs) | Yes (CI green, 4c5832e) | **No** |

Limit: Media3 Transformer cannot pause mid-file. Pause waits until the current part ends; a single file can only be cancelled. Some phones' battery savers can still stop background work.

## Phone result (user, 2026-11-13, te-12 APK)
- Works: items 1-5 (centering/9:16 wrap, Brightness, thumbnail, presets/fade, Backup file saved) and items 7-9 (fast lane, SRT/video parts with per-part MP4, Auto quality file size).
- Restore did not work: the file picker probably hid the .json file (MIME filter lacked application/json). Fix: picker now accepts all types, import limit raised to 50 MB. Not phone-tested yet.
- Item 6 (Gemini API): request reached Google and the reply was read (403: free tier not available, billing needed). Result of picture/voice drawing itself is NOT confirmed. Chat route (copy/paste) needs no key. Error text now explains billing.
- Phone-confirmed (user, 2026-11-13): Restore works after the picker fix; pause/resume between parts works; render keeps going with the screen off (TE-18).

## TE-19: fit video to narration (te-12)
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| "ဗီဒီယိုကို အသံအတိုင်း ညှိ": piece N gets the length of voice N, voice starts at its piece; undo button | Yes (CI green, 4c5832e) | **No** |
Rules: pairs by order; piece end moves in the original video (the file is never changed); video too short is reported; extra voices/pieces are reported. Preview still does not play narration with the video.

## TE-20: Video Recap, Gemini watches the video (te-12)
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Home tile "Video Recap": per-part prompt (5 parts per prompt), Gemini open/copy, reply split by "=== PART n ===", save as narration script (one part = one voice) | Yes (CI green, 4c5832e) | **No** |
Limits: the app does NOT send the video; the user attaches it in the Gemini app. Whether Gemini can watch the video (length/size limits) and how good the script is are NOT checked. Parts come from Video Index, or 1-minute parts if none (then saved as the Video Index).

## TE-21: News (RSS) reader inside DramaFlow (te-12)
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Home tile "သတင်း (RSS)": loads the user's RSS/Atom feeds, newest first, category chips, pull to refresh, cached for offline | Yes (CI green, 4c5832e) | **No** |
| Tap a story: new layer slides in (title, source, age, snippet, "မူရင်းမှာ ဖတ်" opens the browser) | Yes (CI green, 4c5832e) | **No** |
| Recap script from a story: Gemini prompt (headline + snippet + user-pasted text), reply paste, "Project ဖန်တီး + script သိမ်း" | Yes (CI green, 4c5832e) | **No** |
| Feed manager: add/switch off/delete, suggestions restore | Yes (CI green, 4c5832e) | **No** |
Rules: only headline, link, time and a ~220 character snippet are kept; no article copy, no pictures, no video from news sites. Feed links in the suggested list were NOT checked (the build session could not reach them): the user must try them on the phone. Parser is tested on sample RSS/Atom text only, not on live feeds. News data is app-wide and not part of Backup.

## TE-22: Scene Recap (scene finding + contact sheet for Gemini)
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Home tile "Scene Recap": scenes found from colour changes between sampled frames (range, step 1/2/4 s, max scenes), long still scenes split at 45 s, "ပေါင်း" removes a wrong cut | Yes (CI green, 4c5832e) | **No** |
| Contact sheet (one numbered tile per scene, 12 per sheet) saved to Pictures/DramaFlow and shared to Gemini with the prompt; prompt includes the SRT lines of each scene | Yes (CI green, 4c5832e) | **No** |
| Reply "=== PART n ===" read per scene, saved as the narration script (one scene = one voice) and the scenes saved as the Video Index | Yes (CI green, 4c5832e) | **No** |
Unproven: how fast scene finding is on a long video on the phone; how well colour differences find real cuts (fades, fast action); whether the Gemini app accepts the shared picture with text; token savings (the per-token figures are from memory, not checked). Gemini cannot hear the audio in this mode, so an SRT gives much better scripts. Speech-to-text (Whisper or similar) is NOT built.

## TE-23: UI refresh (indigo/violet theme, big gradient tiles)
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| New theme: deep indigo page gradient, violet accent, rounded buttons/chips/snackbars/bottom bar | Yes (CI green, 4c5832e) | **No** |
| Home: hero banner, six big gradient tiles (Recap Studio, Voice Studio, Subtitle Studio, Video Editor, Render Center, More Tools), "More Tools" sheet holds every other module | Yes (CI green, 4c5832e) | **No** |
Unproven: how it looks on a real phone (no screenshot was taken, there is no local Flutter), tile text fit with Burmese fonts, contrast on the other screens after the colour change. Only the home screen was redesigned; the other screens only pick up the new colours and button/chip shapes. No "Projects" tab, no Translation Studio / Voice Clone screens (voice cloning is deliberately not built).

## Signing key moved out of the repo (before making the repo public)
The old keystore and its password were committed in the repo. A new key is created outside the repo; the workflow reads it from the GitHub secrets `DF_KEYSTORE_BASE64` and `DF_KEY_PASSWORD` and stops with a clear error if they are missing. The old key is still in git history, so it must be treated as public and never used again. **APKs signed with the new key do not install over APKs signed with the old key: back up in the app, uninstall, install, restore.** Compiles on CI: yes (4c5832e; build with the new secrets worked, the APK signature itself was not inspected). Phone-tested: **No**.

## TE-24: UI refresh, all screens
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Every screen except Home sits on the same indigo gradient (shared `DfScaffold`), transparent app bar with bold title | Yes (CI green, run 44228633814) | **No** |
| Home: "Project အသစ်" is a wide gradient button under the tiles (the floating button covered the resume card); duplicate "ဆက်လုပ်ရန်" title removed | Yes (CI green, run 44228633814) | **No** |
| Settings tab is a real screen: optional Gemini key + model (save / remove), Backup / Restore link, short About | Yes (CI green, run 44228633814) | **No** |
Unproven: how each inner screen looks on the phone (only Home has been seen in a screenshot). The inner screens keep their old layouts; only the background, app bar, buttons and chips changed. No Language/Theme switch (nothing to switch yet). No Projects tab. Voice Clone is deliberately not built.

## TE-25: inner screens restyled (Render Center, Subtitle Studio, Workflow)
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Render Center: "ထုတ်ဖို့ အဆင်သင့်လား" checklist (video readable, pieces, voices, subtitles), progress ring with % and a time-left guess (elapsed ÷ percent, a guess only), gradient "MP4 ထုတ်မယ်" button | Yes (CI green, run 44260535793) | **No** |
| Subtitle Studio: rounded list cards, bigger preview, bottom bar "အချိန်ရွှေ့ / ပြင် / SRT သိမ်း" (the same actions as the menu) | Yes (CI green, run 44260535793) | **No** |
| Workflow: project header and step cards in the new card style | Yes (CI green, run 44260535793) | **No** |
Unproven: how they look on the phone. Not done yet: Voice Studio tabs, Video Editor tool row, "Projects" tab, Translation Studio screen. The progress steps in the mockup ("Preparing / Applying subtitles / Rendering") are NOT shown because the render engine does not report such steps; only the percent is real.

## TE-26: less clutter
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Long explanation paragraphs (Render, Video Recap, Scene Recap, Quick, SRT split) shrink to one "ℹ ရှင်းလင်းချက်" line, tap to read | Yes (CI green, run 44264606257) | **No** |
| Render: resolution / fps / quality moved into a collapsed "အဆင့်မြင့် setting" (its summary line shows the current values); "ဖုန်းမှာ ကျန်နေရာ" row removed (the low-space warning stays) | Yes (CI green, run 44264606257) | **No** |
| Subtitle Studio: only empty / bad-time / overlapping lines count as problems; "hard to read fast / long line" are only counted, not flagged on each line | Yes (CI green, run 44264606257) | **No** |
Unproven: how it looks on the phone. The rule thresholds (17 characters per second, 42 per line) did not change.

## TE-27: Video Editor + TE are one editor
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| One screen (Home "Video Editor" tile and Workflow Stage 4): preview, effect list, pieces, narration, subtitles; the separate "Transformative Editor" tile and its Mode selector are gone (the stored mode is kept) | Yes (CI green, run 44309080019) | **No** |
| Preview shows the first frame at once, scrubber with effect markers (green = approved, orange = proposed), play/pause | Yes (same run) | **No** |
| Effects drawn on the preview at the playhead: crop/zoom, brightness/contrast, text/arrow/picture; badges for cut, freeze, split, sound. Proposed (AI) effects are shown too, slightly faded, so a suggestion can be judged before approving. It is an **approximation**; the render makes the real result | Yes (same run) | **No** |
| Text/arrow/picture can be dragged on the preview (position saved on release) | Yes (same run) | **No** |
| Effect list: tap = jump to its start, approve / reject / edit (same dialog, pre-filled) / delete, "add at playhead", "approve all pending", find quiet stretches, Gemini copy-paste (collapsed) | Yes (same run) | **No** |
| TE plan saves at once on every change (no save button) | Yes (same run) | **No** |
| Pure helper `te_preview.dart` (which effects are active at a time, crop, look matrix, badges) | Yes, 9 tests (same run) | n/a |
Unproven: how the preview overlays line up with the render on a real video; the dragging gesture inside a scrolling page; the marker bar alignment with the slider (approximate). Smart cut is only dimmed in the preview, playback does not skip it. Split screen and Sound are shown as badges only. APK: artifact `dramaflow-apk-branch-119`. Not merged to main. APK artifact `dramaflow-apk-branch-191`.

## TE-28: edit effects directly on the preview
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Tap an effect (list, timeline block or overlay on the picture) to select it; its values are edited right under the preview with sliders (no dialog): zoom, brightness/contrast, freeze seconds, text, size, angle, colour; "start/end ← here" sets the time from the playhead | Yes (CI green, run 44311061814) | **No** |
| Crop/zoom by pinch (zoom) and drag (move) on the preview itself, only while the playhead is inside that effect | Yes (same run) | **No** |
| Unproven: pinch/drag inside a scrolling page may fight with the page scroll |  |  |

## TE-29: timeline-editor layout
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Transport row: undo / redo (effect list only, 50 steps), play/pause, time `mm:ss.t / total` | Yes (CI green, run 44431045192) | **No** |
| Bottom tool row: Text, Arrow, Zoom, Filter, Freeze, Cut add an effect at the playhead in one tap; Picture and Sound open the detail dialog | Yes (same run) | **No** |
| Multi-track timeline on the original video's time: ruler (tap/drag to move the playhead), Video track (kept pieces), subtitle track, one coloured block per effect (overlapping effects on separate rows), zoom in/out, follows the playhead while playing | Yes (same run) | **No** |
| `assignLanes` helper | Yes, 2 tests (same run) | n/a |
NOT built: Border (frame around the video), gradient text box with corner resize handles, Canvas (aspect ratio / background), AI Hook, Voice track in the timeline (narration lives on the edit time, not the original time), dragging block edges to trim, full-screen preview. Border and gradient text need changes in the render engine (native/RenderEngine.kt), which cannot be tested here. APK: `dramaflow-apk-branch-122`. Not merged to main. APK artifact `dramaflow-apk-branch-191`.

## TE-30: more effects (all under Motion Graphics)
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Box and Circle: an outline to point at something; drag to move, corner dot to resize (width and height) | Yes (CI green, run 44433026494; Kotlin compiled) | **No** |
| Spot: the whole picture is dimmed except one window (oval or rounded rectangle); centre button moves it, corner dot resizes | Yes (same run) | **No** |
| Border: a frame around the whole video, rainbow or one colour, thickness slider; added for the whole video by default | Yes (same run) | **No** |
| Label with a colourful (violet to pink, gold edge) background, as an option on the text effect | Yes (same run) | **No** |
| Filter presets (dark mood, bright, high contrast, soft) set brightness/contrast only | Yes (same run) | **No** |
| Tool row: Box, Circle, Spot, Border added; the detail dialog keeps the values of these effects (they are edited with the sliders under the preview) | Yes (same run) | **No** |
| Parameter checks (`motionFromParams`) for the new kinds | Yes, 5 tests (same run) | n/a |
Unproven: the render drawing (native/RenderEngine.kt) of all of these, how closely the preview matches it, and Burmese text on the colourful label background (drawn with StaticLayout). The AI (Gemini) prompt still only suggests label and arrow. NOT built: fade in/out, speed change (slow/fast), transitions between pieces, saturation / black-and-white / warm-cool filters (the render only has brightness and contrast), Canvas (aspect/background), blur or mosaic boxes (deliberately not built: they could be used to hide someone else's watermark). Not merged to main. APK artifact `dramaflow-apk-branch-191`.

## TE-31: more effects (Motion Graphics kinds)
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Fade in / Fade out / Flash (dip, white or colour), length slider | Yes (CI green, run 44441551934; Kotlin compiled) | **No** |
| Vignette (dark edges), Tint (warm / cool / sepia / red / green colour wash), Cinema bars, Shade (dark gradient from top or bottom edge for readable text) | Yes (same run) | **No** |
| Box / Circle can be filled like a marker | Yes (same run) | **No** |
| Sticker: tap an emoji, it is added as a big label without background | Yes (same run) | **No** |
| Tool row is longer (scrolls sideways): Text, Arrow, Box, Circle, Spot, Border, Sticker, Zoom, Filter, Freeze, Cut, Fade in/out, Flash, Tint, Vignette, Bars, Shade, Picture, Sound | Yes (same run) | **No** |
| Parameter checks + `fadeAlpha` | Yes, 2 more tests (same run) | n/a |
Unproven: the render drawing of all these (native/RenderEngine.kt: fade uses a changing alpha per frame, the others are full-size pictures, sharing one empty picture when hidden), memory use with many of them on a long 1080p video, emoji drawing in the render text, and the preview showing subtitles above a fade (the render covers them). Whole-video effects (Border, Vignette, Tint, Bars, Shade) are added for the whole video; trim with the start/end buttons. NOT built: black-and-white / saturation (the render has no saturation control), speed change, transitions between pieces, blur / mosaic (not built on purpose: it can hide someone else's watermark), mirror/flip, pitch change. Not merged to main. APK artifact: `dramaflow-apk-branch-126`.

## TE-32: Speed change
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Speed effect (0.25x to 4x, pitch kept) on a time range: tool row "Speed", presets 0.25 / 0.5 / 0.75 / 1.5 / 2 / 3 / 4, slider; detail dialog too | Yes (CI green, run 44476310269; Kotlin compiled after one fix: Media3 1.8 has no `setSpeed`, so `SpeedChangeEffect` + `SpeedChangingAudioProcessor` are used) | **No** |
| Compile: the range splits the pieces, the middle gets the speed; output length, overlay/sound/split times and subtitles follow the speed (`VideoPiece.speed`, never saved in the saved timeline) | Yes, 6 tests (same run) | n/a |
| Preview plays at that speed while the playhead is inside the range, badge shows the speed | Yes (same run) | **No** |
Unproven (all of it on a phone): the render result (picture and sound staying in sync at other speeds, the blurred background copy matching the length, very slow 0.25x on long ranges), the preview speed switching. Narration is placed on the OUTPUT time: after adding a Speed effect, re-check where the voices sit ("fit video to voices" is not redone automatically). Not merged to main. APK artifact `dramaflow-apk-branch-130`.

## TE-33: Subtitle Studio as a hub (Quick lane, SRT edit/check, SRT split)
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Subtitle Studio has three tabs along the bottom (icons): edit / check, Quick lane (SRT you already have to an MP4), split video + SRT into parts | Yes (CI green, run 44523463164; analyze, tests and Kotlin build passed) | **No** |
| Home: the separate "Quick lane" and "SRT split" tiles are removed; the Subtitle Studio tile opens the hub | Yes (CI green, run 44523463164; analyze, tests and Kotlin build passed) | **No** |
| Less text: icon buttons (video/SRT pick, undo, shift, save, per-part SRT/MP4), count + warning chip instead of sentences, short hints | Yes (CI green, run 44523463164; analyze, tests and Kotlin build passed) | **No** |
| Behaviour kept: all functions of the three old screens still exist; the editor reloads the SRT when you come back to its tab, the split tab reloads after the SRT was changed | Yes (CI green, run 44523463164; analyze, tests and Kotlin build passed) | **No** |
Unproven (phone): that all three tabs work inside one screen (render panel and long split runs keep running when switching tabs because the tabs stay alive), icons being understandable without text (tooltips on long-press), the editor reloading correctly after the quick lane brings in a new SRT. Not merged to main. APK artifact `dramaflow-apk-branch-191`.
Review fix for TE-33 (found when re-reading the code, not on a phone): undo in the editor tab did not tell the other tabs the SRT had changed, and the quick lane tab kept showing the old SRT count after edits in the editor tab. Now both tabs read the SRT again when opened after a change (without being rebuilt, so a running split export is not stopped), and undo steps are dropped when the quick lane replaced the SRT. Still **not** phone-tested.

## TE-34: Blur and Mirror / Flip (taken from PR #6 and rebuilt on the current editor)
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Blur (Gaussian, strength 0.5–50) and Mirror / Flip (left-right and/or top-bottom) as TE operations on a time range; tool row "Blur" and "Flip", presets and sliders under the preview, detail dialog, timeline blocks | Yes (CI green, run 44579032309; analyze, tests, Kotlin build passed) | **No** |
| Compile: only approved, valid operations set `blur` / `flipH` / `flipV` on the pieces; they combine with crop, speed and freeze frame (a freeze keeps them); never saved in the plain timeline | Yes (CI green, run 44579032309; analyze, tests, Kotlin build passed) | n/a |
| Preview: the video is blurred (strength scaled down, an estimate) and mirrored while the playhead is inside the effect; subtitles and labels are NOT mirrored | Yes (CI green, run 44579032309; analyze, tests, Kotlin build passed) | **No** |
| Render (native): `GaussianBlur` and `ScaleAndRotateTransformation` (scale -1) on video pieces and on freeze stills; overlays and subtitles are added afterwards so they stay readable | Yes (CI green, run 44579032309; analyze, tests, Kotlin build passed) | **No** |
Taken from PR #6: the compile/JSON design (keys `bl`, `fh`, `fv`), Kotlin effects and the parameter checks. NOT taken: the "global border template" (40 frames) in that PR: it had a Kotlin compile error (`sy` is not defined, so its CI failed) and the current Border effect already covers a frame; and its old Editing-stage UI, which this editor replaced. PR #6 stays open, nothing was merged from it by Git, so it can be closed.
Not offered to the AI (Gemini) proposals: the AI can only propose cut, crop, freeze, label and arrow. Both effects are described as creative tools only; Mirror / Flip must not be used to get around a platform's copyright check, and the app does not claim it helps with that. Unproven on a phone: the render result of both effects (blur strength in pixels versus the preview estimate, a flip together with crop/zoom, a flip on a blurred-background layout), memory use. Not merged to main. APK artifact `dramaflow-apk-branch-195`.

## TE-35: Blur box (rectangle blur, to censor part of the picture)
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| "Censor" in the tool row: a rectangle you drag and resize (corner dot) on the preview, strength slider under it; time range set like any effect; up to 3 at once | Yes (CI green, run 44650568363) | **No** |
| Preview: the rectangle really blurs what is behind it (strength scaled down, an estimate) | Yes (CI green, run 44650568363) | **No** |
| Render (native): a second picture of the same video is made with the SAME effects as the piece (speed, filter, zoom, flip), cut down to the rectangle (`Crop`), blurred (`GaussianBlur`), and drawn over its place only while the box is on (`CensorCompositor`, like the split screen). Works with cuts, speed changes and freeze frames | Yes (CI green, run 44650568363) | **No** |
| Fail-safe: if the box cannot be made (outside the picture, at the same time as Split Screen / blurred background, half of a slow-zoom piece) the render stops with an error and nothing is exported uncensored. Split Screen is dropped (with a note) when a box is used; the blurred background becomes black bars | Yes (CI green, run 44650568363) | n/a |
Meant for censoring sensitive parts of your own video; the editor says it must not be used to cover someone else's watermark or logo. Unproven on a phone (all of it): that the overlay lands exactly on the preview rectangle (scale / anchor meaning in Media3 1.8), blur strength in the render versus the preview estimate, three decoders at once on a long 1080p video (memory, time), freeze frames inside a box. CHECK THE EXPORT BY EYE before publishing anything. Not merged to main. APK artifact `dramaflow-apk-branch-197`.

## TE-36: Video Index: download all segments at once
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Under the segment list: one "download all" button makes an MP4 of every segment, one after another, and puts each in the Gallery (file name `<project>_segNN_<time>`); a download icon on each row does just that one; progress bar, pause (after the current segment) and stop | Yes (CI green, run 44651575811) | **No** |
| Options: original sound on/off, 480p / 720p / 1080p (quality follows the source file size) | Yes (CI green, run 44651575811) | **No** |
Picture and sound of the original only, no subtitles, original ratio. It re-encodes (the same render as the Render stage), so a 10-minute segment takes a while; the original file is never changed. Unproven on a phone: the whole run with many segments (time, heat, storage), keep-alive when the screen turns off, the Gallery save on each Android version, stopping in the middle. Not merged to main. APK artifact `dramaflow-apk-branch-198`.

## TE-37: ready-made Frame templates
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Tool row "Frame" opens a gallery with small pictures of 12 designs (Classic, Double, Gold, Neon, Film strip, Polaroid, Viewfinder, Cinema, Rounded, Dotted, Vintage, Rainbow glow) plus the old plain / rainbow border; tap one to put it on the whole video | Yes (CI green, run 44684055369) | **No** |
| Under the preview, a design strip switches the design of a selected frame; thickness slider; colour swatches for the designs that take a colour | Yes (CI green, run 44684055369) | **No** |
| One drawing list (short-side units) is made in Dart and drawn by BOTH the preview and the render (Kotlin canvas), so they look alike; the list is made for the real output size when the render job is built | Yes (CI green, run 44684055369) | **No** |
Unproven on a phone: how each design looks in the real render (glow blur, dotted line with round caps, the film-strip holes, gold / rainbow gradient), thin lines on a low-resolution output, and that the frame overlay does not hide subtitles badly (subtitles are drawn on top). The designs that cover the edges (Film, Polaroid, Cinema, Vintage) hide a strip of the picture; they do not shrink it. Frames are drawn by the app only; no pictures or fonts from other places are used. Not merged to main. APK artifact `dramaflow-apk-branch-199`.

## TE-38: "Aurora glass" look + Video Index download options
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| New theme: indigo base with soft violet / cyan / pink glows behind every page, glass cards (light veil + bright edge + shadow), themed dialogs, sheets, sliders, switches, menus | Yes (CI green, run 44685765147) | **No** |
| New bottom bar: the chosen tab grows into a violet pill with its name; press-shrink on buttons, tiles and chips; tiles fade in one after another | Yes (CI green, run 44685765147) | **No** |
| Home re-laid out: header with logo, "continue" glass card (or a start card), Studio tiles 01–05 with icon chips, Tools as chips (the old "More Tools" sheet is gone), glass project rows | Yes (CI green, run 44685765147) | **No** |
| Video Index segment download now also has output ratio and video quality (Mbps), like the SRT split screen | Yes (CI green, run 44685765147) | **No** |
Unproven on a phone: how the glows, glass blur and nav pill look and perform on a real device (the blurred hero card is the only heavy part), text contrast, and the animation smoothness. Only Home and the shared widgets were redesigned by hand; other screens get the new look through the theme and shared cards, so some may still look plain. Phone test found a bug in this APK (201): the bottom bar grew to the whole screen height and hid every page. Fixed (fixed bar height), CI green run 44723159162, APK `dramaflow-apk-branch-203`; the fix is not yet phone-tested. Not merged to main.

## TE-39: Studio pages opened straight from Home
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Video Index, Recap Studio, TTS / MP3 and Render Center now open as their own full page (like Subtitle Studio) instead of jumping to the Workflow tab; the page shows the same panel as the Workflow tab, the project header, and a "stage done" switch | Yes (CI green, run 44727168604) | **No** |
| Home Studio grid now has 6 tiles: Video Index, Recap Studio, Scene Studio, TTS / MP3, Subtitle Studio, Video Editor; Render Center is the wide tile; step numbers removed | Yes (CI green, run 44727168604) | **No** |
The Workflow tab still exists and shows all stages in order. Scene Studio is the old Scene Recap screen, only renamed and moved up to the grid. Unproven on a phone: that every panel behaves the same on its own page as inside the Workflow tab. Not merged to main. APK artifact `dramaflow-apk-branch-205`.

## TE-40: colour strength / B&W, drag the edges of an effect, fullscreen preview
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Filter effect has a colour-strength slider (−100% = black and white, +100% = twice as colourful) and chips "B&W", "အရောင်ထင်", "အရောင်မှိန်"; the preview shows it, and the render applies it with Media3's saturation adjustment | Yes (CI green, run 44730339071) | **No** |
| Timeline: the selected effect shows two white grips on its edges; drag to make it shorter or longer (min 0.2 s, stays inside the video); the change is saved when the finger lifts | Yes (CI green, run 44730339071) | **No** |
| A fullscreen button on the preview opens the video in landscape with play / pause, seek and the filter, crop, blur and flip applied (texts, overlays and subtitles are not drawn there) | Yes (CI green, run 44730339071) | **No** |
Old saved timelines load as before (the look was two numbers, it is now two or three). Unproven on a phone: that the saturation in the render matches the preview (the preview uses a colour matrix, the render uses Media3's saturation; they can differ a little), grip dragging next to the horizontal scroll of the timeline, and the fullscreen rotation coming back to normal. Not built on purpose: transitions, Canvas and a voice track in the timeline (changes the render path, better after the phone tests), Speech-to-Text (needs a paid service or a large model). Not merged to main; branch `claude/te-40-upgrades`. APK artifact `dramaflow-apk-branch-208`.

## TE-41: AI Hook, optional AssemblyAI speech-to-SRT, glass look on the other screens
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| New Gemini prompt "အစ ဆွဲဆောင်စာ (Hook)": 5 opening lines of 3 to 5 seconds, facts from the text only, no ending spoilers (copy/paste like the other prompts) | Yes (CI green, run 44768403494) | **No** |
| Settings: optional AssemblyAI key and language code (stored on the phone, not in backup). Subtitle Studio: new icon "အသံကနေ SRT ထုတ်" cuts the sound out of the video (Kotlin MediaExtractor + MediaMuxer to .m4a, no re-encode; copies the whole video if the sound is not AAC), uploads it, waits, downloads the SRT, and replaces the Studio text only after asking (undo brings the old text back) | Yes (CI green, run 44768403494) | **No** |
| Glass style on Workflow step cards, Library, drama pages, Settings, effect list, timeline, Fair Use, cards in the editor; Subtitle Studio bottom bar uses the same nav pill | Yes (CI green, run 44768403494) | **No** |
| Widget tests for the nav bar (it stays a bar at the bottom, the page keeps its space), tabs, buttons, Reveal / Glass / Pressable; tests for the AssemblyAI request and reply handling | Yes (CI green, run 44768403494) | n/a |
Unproven: everything that talks to AssemblyAI. The request was written from AssemblyAI's own docs (upload, create transcript with language_code, poll, /srt?chars_per_caption=28) but has never been run with a real key; the language code "zh" / "my" is not confirmed by the docs (the field in Settings can be edited; the error text from the service is shown); Mandarin accuracy on drama audio, Burmese accuracy (docs list it as "fair"), upload time and data use, whether the sound cut-out works for every phone video (AAC only; otherwise the whole video is copied to the cache and uploaded), and whether the free credit is still given. Not merged to main; branch `claude/te-40-upgrades`. APK artifact `dramaflow-apk-branch-211`.

## TE-42: News Video (own Colab backend) 
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| `tools/news_backend_colab.py` (backend v2): jobs with progress (POST /jobs, GET /jobs/<id>, download), access token, keys not stored, per-scene start/end seconds, ffmpeg errors reported, same encode settings for every clip, strict grounding really sent, real length measured. Only syntax-checked (py_compile); never run | n/a (Python, not built by CI) | **No** |
| Home > Tools > "News Video" screen: paste "URL#TOKEN" from Colab, Pexels key (optional), Gemini key from Settings, topic, 3 to 5 minutes, 9:16 / 16:9, voice, sources, strict grounding, 4 master prompts (editable); progress; result with scenes; save MP4 to Gallery, save SRT (made from scene timing), copy script | Yes (CI green, run 44847621657) | **No** |
| Tests for the connect line, settings, request limits, job reply, SRT from scenes | Yes (same run) | n/a |
Unproven: the backend has never run (not in Colab, not with real keys); Edge TTS Burmese voices, Gemini with Google Search grounding (may need billing or have a free quota; not checked), Pexels downloads, the Cloudflare tunnel, Colab terms for serving a tunnel, ffmpeg concat of the clips, and the app screen on a phone. The video has no burned-in subtitles, ticker or logo (the backend has no Burmese font); the SRT is for the app's own render. News content is made by AI: facts are not verified. APK artifact `dramaflow-apk-branch-213`.

## TE-43: Video Editor page like a phone video editor
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Video Editor page: preview (max about a third of the screen), play bar (undo, redo, previous / play / next, fullscreen) and the tool row stay on top; the timeline, effect editor, effect list and the rest scroll underneath. The workflow's Stage 4 still scrolls as one page | Yes (CI green, run 44848369562) | **No** |
| "Export Video" button on the editor's top bar opens the Render page | Yes (CI green, run 44848369562) | **No** |
| Previous / next jump to the previous / next effect start (or the ends of the video) | Yes (CI green, run 44848369562) | **No** |
Unproven on a phone: the proportions on small screens (the scrolling part may be short when an effect is selected), keyboard covering the editor fields, and portrait videos (preview is capped by height). Not merged to main. APK artifact `dramaflow-apk-branch-214`.

## TE-44: Automatic Video Recap / Scene Recap (own backend) + more stock sources for News Video
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| `tools/dramaflow_backend/` (FastAPI, for Altare / Colab / any Python host): POST /recap/jobs, GET /recap/jobs/<id>, GET .../audio/<n>.wav; asks Gemini per group, reads "=== PART n ===", Edge TTS Burmese voice per part (24 kHz mono WAV); token via APP_TOKEN; keys not stored and hidden in errors. The pure part (`recap_core.py`) has 8 unit tests that pass locally (`python3 -m unittest`); `main.py` is only py_compile-checked, never run with Gemini / Edge TTS / on Altare | n/a (Python, not built by CI) | **No** |
| Scene Recap > "Auto": makes the contact sheets, sends them with the prompts to the backend, saves the returned parts like pasted answers; "Script အဖြစ် သိမ်း" then "အသံကို project ထဲ သိမ်း" stores the WAVs as stage-3 audio (only when script chunks and parts match one-to-one) | Yes (CI green, run 44875365857) | **No** |
| Video Recap > "Auto": copies the video to the app cache (new native `copyVideo`), uploads it to the user's own Gemini Files API (resumable), backend asks Gemini for each 5-part batch with a start/end offset of the video | Yes (CI green, run 44875365857) | **No** |
| News Video: background source choice: Wikimedia Commons (no key), Pixabay (video), Unsplash (picture), Pexels; pictures get a slow zoom-in (Ken Burns, ffmpeg zoompan, command tested locally); falls back to Wikimedia when the chosen source finds nothing; older Pexels saves still load | Yes (CI green, run 44875365857) | **No** |
APK artifact `dramaflow-apk-branch-217`. Not merged to main.
Unproven: everything that talks to the network (Gemini video offsets via `video_metadata`, Files API upload of a big video from a phone, Edge TTS Burmese, Pixabay / Unsplash / Wikimedia answers, Altare free app staying on, its URL and body-size limits), the Kotlin `copyVideo` on a phone, matching of chunks to parts on a real script. Video upload uses a lot of data and Gemini free-tier quota; scene mode is far lighter. Wikimedia / Unsplash pictures may need credit.

## TE-45: News Video: about 20 pictures found at once and put in order
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Backend: Gemini gives 2 to 3 search phrases per scene; for each scene the backend finds as many different pictures as its voice length needs (about one per 12 s for 20 pictures in 4 minutes, at most 4 per scene, never the same picture twice), splits the scene time equally and joins them in story order with a slow zoom that alternates in / out. Sources: Wikimedia Commons (no key), Unsplash, Pixabay photos; nothing found: falls back to Wikimedia, then a plain colour. Video sources (Pixabay video, Pexels) still use one clip per scene. Helpers tested locally with ffmpeg (`python3 tools/test_news_helpers.py`: picture count rule; 3 pictures + voice become one 720x1280 scene of the right length; scenes of different kinds join without decode errors). The searches and downloads (Wikimedia, Unsplash, Pixabay) have never run | n/a (Python) | **No** |
| App: "Pixabay (ပုံ)" source; slider for the number of pictures (0 to 40, default 20, 0 = one per scene); the on-screen source, key and count are saved when a video is started; Pixabay pictures reuse the Pixabay key | Yes (CI green, run 44903753550) | **No** |
APK artifact `dramaflow-apk-branch-221`. Not merged to main.
Gemini model default changed to `gemini-3.8-flash` (the old `gemini-2.5-flash` answered 404 NOT_FOUND on the user's account, seen on the phone); the model name is editable in the News Video screen and the Recap Auto card.
Phone result seen: with Google Search on, Gemini answered 429 RESOURCE_EXHAUSTED on the user's free account; a "Google Search" switch (default on) was added to the News Video screen; when off the backend writes without search and warns that facts are unchecked.
Unproven: picture search quality (keywords may find unrelated pictures; the app does not show them before rendering), Wikimedia / Unsplash licences and credit, portrait crop of landscape pictures, Colab speed with many ffmpeg steps (each scene several encodes). Re-run Cell 2 of the notebook to get the new backend.

## TE-46: Stage 3 (Audio): Edge TTS through the user's backend
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Backends (`news_backend_colab.py` and `tools/dramaflow_backend/main.py`): new `POST /tts` (text, voice, rate) answers a 24 kHz mono WAV; token needed; text up to 6000 characters; only syntax-checked, never run (Edge TTS, ffmpeg) | n/a (Python) | **No** |
| Audio panel: "Edge TTS" card (paste the same URL#TOKEN as News Video, voice Thiha / Nilar), per-chunk "Edge TTS" button and "all missing" button; the speed slider is sent as a percentage; the clip is stored like the other TTS clips (label "Edge TTS") | Yes (CI green, run 44908315451) | **No** |
APK artifact `dramaflow-apk-branch-224`. Not merged to main.
Unproven: Edge TTS Burmese voices through the unofficial library (Microsoft may block or change it), Colab tunnel with the request, long chunks (up to 1500 characters per chunk). Text of the chunk goes to the user's backend and from there to Microsoft's voice service.

## TE-47: Video Editor tool tabs
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| The editor's tool row (24 tools in one long strip) is split into 4 tabs like a phone video editor: စာ / ပုံ (Text, Arrow, Box, Circle, Spot, Frame, Sticker), Edit (Zoom, Speed, Flip, Freeze, Cut), Effect (Filter, Blur, Censor, Fade in/out, Flash, Tint, Vignette, Bars, Shade), Layer / အသံ (Picture, Sound). The same tools and actions as before; only the grouping changed. No widget test (the editor needs a video player) | Yes (CI green, run 44980733356) | **No** |
APK artifact `dramaflow-apk-branch-227`. Not merged to main.
Unproven on a phone: the extra row (about 34 px) in the pinned top part on small screens. Not built: a "+" add button and Canvas / Audio tabs (there is no Canvas feature).

## TE-48: Hardening after the first phone results
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Video Recap upload: the video type is found from the file's first bytes (mp4, mov, 3gp, webm, avi, flv, wmv, mpeg) instead of always saying mp4; a refusal by Gemini now says which types work. Unit tests for the detection | Yes (CI green, run 45000512970) | **No** |
| Backends: Edge TTS tried 3 times (it sometimes drops a request); Gemini script call retried on 503 / overloaded (not on 429 quota). Not run (Python, only syntax-checked) | n/a (Python) | **No** |
Unproven: the retry waits in Colab, and MKV (the check cannot tell it from WebM; Gemini may refuse it and the message says so). APK artifact `dramaflow-apk-branch-230`. Branch `claude/te-48-hardening`, not merged.

## TE-49: AssemblyAI inside Video Recap / Scene Recap
| Feature | Compiles on CI | Phone-tested |
|---|---|---|
| Both recap screens: "အသံကနေ စာတန်းထုတ် (AssemblyAI)" button when the project has no subtitles (uses the existing AssemblyAI key and dialog; saved as the project's source subtitles) | not built yet (user asked for no APK for now) | **No** |
| Auto card: switch "စာတန်းမရှိရင် AssemblyAI နဲ့ ထုတ်" (on by default when a key exists): when the project has no subtitles, the video's sound is sent to AssemblyAI first, the SRT is saved and read, then the scenes/parts get their dialogue, then Gemini and Edge TTS run. The consent box names AssemblyAI when it will run | not built yet | **No** |
| Video Recap prompts (manual and Auto) now include each part's subtitle lines (cut to 600 characters) with a warning that speech-recognition text may be wrong; tests added | not built yet | **No** |
Unproven: everything (not even compiled: no Flutter here and no push so no CI). The AssemblyAI request itself has also never run with a real key. Branch `claude/te-48-hardening` plus local commit only.

## TE-50: Recap upgrades (backend + app) — also holds TE-49 (AssemblyAI in the recap screens)
| Feature | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Backend: text cleaned before the voice (emoji, `*`/`#` marks and (stage directions) removed; whole numbers 0–99 spelled in Burmese; times, decimals, years left alone) | Python unit tests pass. Whether Edge TTS reads the result better is **unknown** | n/a (Python) | **No** |
| Backend: voice up to 15% too long for its video part is sped up (ffmpeg atempo, pitch kept); remaining mismatch is a warning. App sends each part's video length (`part_ms`) | Python tests with a stand-in voice and real ffmpeg | Dart part: see CI | **No** |
| Backend: each Gemini request after the first gets the last 300 characters of the story so far, to keep names/events consistent | Python test | n/a | **No**. Whether it makes scripts better is unproven |
| Backend: finished job is kept in a file, so the app can still fetch it after the web process restarted (not after a machine restart) | Python test | n/a | **No** |
| Backend `/selftest` + app **Self-test** button (ffmpeg, Edge TTS, Gemini key/model; Burmese hint for 404/429/key errors) | Python test with stand-ins; Dart parser test | see CI | **No** |
| App: "မရတဲ့ အပိုင်း ပြန်လုပ်" button: asks only the groups that miss parts, reuses the Gemini video upload, merges with parts already saved | Dart helper tests (`missingParts`, `groupsFor`) | see CI | **No** |
Not real: the backend was tested only with stand-ins for fastapi, edge-tts and Gemini (no network, no package installs here). Real FastAPI routing, real Edge TTS and real Gemini replies are untested. The Colab notebook `tools/dramaflow_recap_colab.ipynb` clones branch `claude/te-40-upgrades`, which does NOT contain these backend changes (they are on `claude/te-48-hardening`); until this is merged and the notebook points at the merged branch, Colab runs the old backend and the app's Self-test button will say the backend does not know it. Altare deploys from whichever branch is chosen.

CI (run 45003681194, commit 7a6dbc4, branch `claude/te-48-hardening`): `flutter analyze` 100 infos (same 100 as before: the deprecated `material.dart` import; no warnings or errors), `flutter test` 351 passed, release APK built (artifact `dramaflow-apk-branch-232`). So TE-49 and TE-50 **compile on CI and their tests pass**. Phone-tested: **No**. Not merged into main.

## TE-51: more recap upgrades
| Feature | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Optional "အရန် model" field (Auto card): if the main Gemini model is gone (404) or over quota after 3 tries, the backend asks the second model; saved on the phone | Python tests with stand-in Gemini (404 -> fallback, 429 x3 -> fallback, no fallback -> error) | see CI | **No**. The right second model name is yours to type; I cannot check which names exist |
| Confirmation box says how many minutes of sound go to AssemblyAI (from the project's video length) | Dart helper test | see CI | **No** |
| "ဒီနေ့ ဒီဖုန်းက ပို့ခဲ့တာ (ခန့်မှန်း)" line: Gemini requests (one per group), AssemblyAI minutes, voice parts, stored on the phone, reset each day | Dart tests of the counter | see CI | **No**. It is the app's own estimate, not the service's real quota |
Already covered, not new work: an AssemblyAI result is saved as the project's subtitles and Auto does not run it again when subtitles exist, so a second Auto run does not spend credit twice; language auto-detect (empty code) already exists in Settings.

CI (run 45029307868, commit b9b0ff2): `flutter analyze` 101 infos (one more than before: a `prefer_const_declarations` hint in the new test, fixed afterwards; no warnings/errors), `flutter test` 356 passed, release APK built (artifact `dramaflow-apk-branch-234`). TE-51 compiles on CI and its tests pass. Phone-tested: **No**. Not merged into main.

## TE-52: pick a recap job up again
| Feature | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| The backend job id is kept per project; if the screen/app is closed while the backend works, "နောက်ဆုံး job ကို ပြန်ယူ" fetches the job (finished parts come in at once, a running job is waited for). A job the backend no longer has says so and the button goes away | Nothing automated for the network loop (it is the same polling loop as before, now shared); backend keeps finished jobs 2 h and in a file (tested in Python) | see CI | **No** |
Note: Auto Recap's "ဆက်သွယ်" loop was refactored (start and resume now share one polling function), so the normal Auto run is also affected: re-test it first.
Not done on purpose: a multi-episode queue (it needs each episode's video, subtitles and Gemini upload handled in the background; I cannot make that safe without the phone), and a new backup feature (Backup/Restore already exists; the keys and these usage counters are not in it).

## TE-53: Recap Queue + step bar
| Feature | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| `lib/core/recap_queue.dart`: queue bookkeeping (sequence, a failed episode is recorded with step + reason and the next goes on, cancel, retry unfinished, step done/skipped, copyable log) | 8 unit tests | see CI | **No** |
| `lib/platform/recap_episode_runner.dart`: one episode = subtitles (AssemblyAI only when none) → upload to the user's Gemini → backend job (Gemini + Edge TTS) → save parts (script only if the project has none) → voice into Audio (only for a script it wrote). Same pieces as the Auto card | Not testable here (network, phone channels) | see CI | **No** |
| `lib/ui/recap_queue_screen.dart` + Home > Tools "Recap Queue": pick episodes, settings, per-episode step bar, error with step, log, retry, stop | 3 widget tests for the step bar only | see CI | **No** |
| Auto card: step bar (same widget) and "Log ကူး" button | widget test of the bar | see CI | **No** |
Limits, on purpose: Video Recap only (Scene Recap needs contact sheets made on the phone); the app must stay open and the screen on (no background service); leaving the queue page stops the queue; the queue does not replace an existing script. The Auto card's code was refactored (steps are tracked in `_start/_applyJob/_saveAudio/_resume`), so re-test the normal Auto run first.

CI (run 45032250142, commit c4722ac): `flutter analyze` 104 infos (no warnings/errors; the new ones are lint hints), `flutter test` 367 passed, release APK built (artifact `dramaflow-apk-branch-237`). TE-53 compiles on CI and its tests pass. Phone-tested: **No**. Not merged into main.

## Phone test report from the user (2026-11-23)
The user reported, in one line and without screenshots or logs, that steps 1–6 of the list he was given all worked: (1) backup, (2) install the APK, (3) run the Colab backend and connect, (4) Self-test, (5) Scene Recap Auto on a short video with voice in Audio, (6) the rest of TESTPLAN 7b (AssemblyAI, Video Recap, News Video, retry missing parts, pick a job up again). This is the user's word only: which APK number was installed, what the Self-test showed, how the voice sounded and the time/data used were NOT reported. Treat TE-40…TE-52 as "phone-tested: yes, by the user's report" only for those flows, and still **No** for the Recap Queue (TE-53, APK built after that list) and anything not on that list.

## TE-54: fixes from the user's phone screenshots (2026-11-23)
What the screenshots showed: (1) Queue/Video Recap upload failed with "User location is not supported for the API use" (Gemini refuses the phone's IP; the old text wrongly blamed the video format); the user then turned on a VPN and reports everything works except News Video. (2) News Video said "Not Found" because News Video and Recap shared ONE backend address slot, so the Recap Colab URL was used for News. (3) Self-test showed Gemini 503 "high demand" with a useless "unknown error" hint. Also seen working on the phone: Queue runs, AssemblyAI subtitles (29 lines), per-step error + log + retry, the usage line, Self-test ffmpeg/Edge TTS green.
| Fix | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Upload errors: a location refusal says "use a VPN" (not the format); a quick check before the upload stops at once for place/key problems | Dart tests of the hint functions | yes (run 45057201438) | **No** |
| Separate address slot for the Recap backend (also used by the voice in Audio and the queue); the old shared address is copied once. News Video keeps its own slot | Dart test for the service names; the repo is not unit-tested | yes | **No** |
| Connecting checks the backend's /health name and says "this is the News/Recap backend" when mixed up; 404 text mentions it | Python /health names checked; Dart test | yes | **No** |
| Self-test hint for 503 and for a location refusal on the backend | Python tests | n/a | **No** |
Still open: News Video itself was not tested working. It needs the NEWS Colab notebook (`dramaflow_news_backend`) running and its own URL#TOKEN pasted on the News Video page. The Colab recap notebook was regenerated (re-upload it to get the new hints). CI: run 45057201438, `flutter analyze` 104 infos (no warnings/errors), `flutter test` 372 passed, APK artifact `dramaflow-apk-branch-240`. Not merged into main.

## TE-55: video from a link (YouTube / TikTok / Red Note) + News AI pictures (2026-11-23)
Asked by the user: give a link instead of uploading a video file; News should make its pictures automatically. Branch `claude/te-55-link-ingest`, not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Recap backend `/ingest/jobs`: link -> yt-dlp download (max 720p, size/length limits, private/local addresses refused) -> put into the user's Gemini account from the backend (so no VPN is needed for this upload) -> `file_uri`, mime, length | Python tests (`test_ingest_core`, `test_main_stubbed`) with stand-ins for yt-dlp and Gemini | yes (run 45118749572) | **No** |
| App: link card in Video Recap, link used by Auto and by the Queue (a project with a link and no local video can run); the answer is cached ~40 h so a retry does not download again; no subtitles for a link-only run (Gemini listens to the sound itself) | Dart tests (`source_link_test`) for link reading, cache and answer parsing | yes (run 45118749572) | **No** |
| News Video: AI picture sources (Gemini image, Pollinations) with fallback to Wikimedia stock search | Python + Dart tests of the helpers | yes (run 45118749572) | **No** |
Honest limits: yt-dlp against the real sites was NOT run here (no network). YouTube often blocks Colab's addresses ("sign in to confirm you're not a bot"); TikTok / Red Note short links may need updates of yt-dlp. The backend says so in Burmese when it happens. Downloading is for videos you have the right to use; the original is never changed (a temporary copy on the backend is deleted after the upload). Needs the NEW Recap notebook (`dramaflow_recap_colab_standalone.ipynb`, installs yt-dlp) and the News notebook re-uploaded.
CI: run 45118749572 success, `flutter analyze` 107 infos (no warnings/errors), APK artifact `dramaflow-apk-branch-246`. Not merged into main.

## TE-56: Scene Recap in the queue + the queue keeps going in the background (2026-11-23)
Asked by the user ("နှစ်ခုလုံးလုပ်ထား"). Branch `claude/te-56-queue-scenes` (built on TE-55; merging it brings TE-55 too). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Queue: Video / Scene switch. Scene mode per episode: subtitles -> scene split + contact sheets on the phone -> pictures to the user's backend (Gemini + voice there; no VPN needed) -> save -> audio. A scene plan the user already made is reused; the script and Video Index are written only when the project has neither | Dart tests for scene-plan reading and the step lists / notice text; the runner itself needs a phone and a backend | yes (run 45120451549) | **No** |
| Link-only projects are not offered in Scene mode (frames need the video file) | by reading | yes | **No** |
| Contact sheets made by the queue are not saved to the phone gallery (a new `gallery:false` option in SceneTools.kt) | none (Kotlin) | yes | **No** |
| Background: the queue starts the existing foreground service (notification + wake lock) with its own title and "2/5 · episode · step" and a percent; it stops when the queue ends | notice text tested; the service needs a phone | yes | **No** |
Honest limits: this keeps the app alive, it does not guarantee it. Swiping the app away or a maker's battery saver can still stop it; "retry" then continues with what is left. Android 13+ asks once for the notification permission (without it the queue still runs, only the notification is hidden). CI: `flutter analyze` 107 infos (no warnings/errors), `flutter test` 397 passed, APK artifact `dramaflow-apk-branch-250`.

## TE-57: link — cookies.txt (YouTube bot check) + the link's own subtitles (2026-11-23)
Idea taken from the user's "All In One Download" notebook (only the downloader ideas; its Zoom/Flip/Colour/Pitch editor part was NOT used). Branch `claude/te-56-queue-scenes` (same branch as TE-56). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Backend: an optional cookies.txt that YOU put on the backend machine (Colab: `/content/cookies.txt`, new notebook Cell 5b) is used by yt-dlp from a private copy that is deleted with the job. It never goes through the app. A broken file (JSON, empty, no tabs) stops with a Burmese reason; the bot-check hint says how to add cookies, or that they may be old | Python tests with a yt-dlp stand-in (`test_main_stubbed`, `test_ingest_core`) | n/a (Python) | **No** |
| Backend: the uploader's own subtitles (zh first, then en, my; not machine captions, not danmaku) are asked for as .srt and returned; a subtitle file is never mistaken for the video | same | n/a | **No** |
| App: those subtitles are saved as the project's source subtitles only when the project has none; used at once by Auto and the Queue (a log line says so) | Dart tests of the answer reading | yes (run 45159229875) | **No** |
Honest limits: the real YouTube / Bilibili / TikTok / Red Note were NOT contacted here. Cookies may expire or be refused; a cookie from your main Google account is a risk (use a spare account). Many videos have no uploader subtitles at all (then nothing changes). Needs the NEW Recap notebook.
CI: run 45159229875 success, `flutter analyze` 107 infos (no warnings/errors), `flutter test` 399 passed, APK artifact `dramaflow-apk-branch-252`.

## TE-59: downloads and jobs keep going when the screen turns off (2026-11-24)
Reported by the user: "ဖုန်းပိတ်ရင် download ဆွဲတယ် အခု မဆွဲ". Cause found by reading: only the Recap queue and the render screens started the foreground service; the link download, the Recap job (Auto / resume), the voice download and the News video job + MP4 download did not, so the phone stopped the app's network a few minutes after the screen went dark. Branch `claude/te-59-keepalive` (built on TE-57). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| New `BackgroundWork` (counted begin/update/end) around: link -> backend -> Gemini, Recap Auto run, Recap job resume, voice download, News video job, News MP4 download. Notification shows the stage and percent; it is switched off only when the last job ends | Dart test with a mocked channel (`background_work_test`) | see CI | **No** |
| `RenderService` also holds a Wi-Fi lock (released with the wake lock) so the Wi-Fi radio does not sleep with the screen off | none (Kotlin, needs a phone) | see CI | **No** |
Honest limits: this makes it much more likely, it does not guarantee it. Some phone makers (Xiaomi, Oppo, Huawei ...) still kill background apps unless battery saving is set to "No restrictions" for DramaFlow; swiping the app away stops it. Android 13+ asks once for the notification permission. If the phone loses Wi-Fi/mobile data, the job on the backend still goes on and can be resumed.

## TE-60: Censor (rectangle blur) — switch to hide the border line (2026-11-24)
Asked by the user ("censor ကို ဘေးက border လိုင်းပေါ်နေတာ ဖျောက်ပေးတဲ့ ခလုတ်"). Branch `claude/te-60-censor-border` (built on TE-59). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Censor settings: new switch "ဘောင်လိုင်း ပြ" (default on). Off = no line round the box in the preview unless the box is selected (so it can still be moved). The exported video never had a line (it is only the blur), so the export is unchanged | Dart test (`te_blur_flip_test`): default, off, kept through `withTime`, box still compiled | see CI | **No** |

## TE-61: "make all parts" only makes the parts that are left (2026-11-24)
Asked by the user: after the first part(s) finished and the run stopped, "all" started again from the first one. Branch `claude/te-61-resume-parts` (built on TE-60 -> TE-59 -> TE-57). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Video Index segments and Split-by-subtitle parts: a finished part is remembered on the phone (per project), by its time range + sound setting (+ subtitle count for Split). The big button then says "ကျန်တာ … ထုတ် (3/8)" and makes only the rest; a small "အစကနေ အကုန်ပြန်ထုတ်" button makes all again. Survives stop, error and closing the app. Moving a cut elsewhere does not reset parts whose range did not change | Dart tests for the key, the "what is left" list and the saved-list reading (`part_progress_test`); the screens themselves need a phone | see CI | **No** |
Honest limits: "finished" means the MP4 was made and saved to the Gallery in an earlier run; if you deleted that file from the Gallery, press "အစကနေ အကုန်ပြန်ထုတ်" (the app does not check the Gallery). A part that was cut in the middle is not counted as finished. Includes TE-60 (Censor line switch).

## TE-62: a part counts as done only when it is really in the Gallery (2026-11-24)
Reported by the user: 7 parts exported overnight, in the morning only one was in the Gallery. Cause found by reading: when the Gallery save failed, the part was still marked finished and the run went on; the app's own copy of every part was never deleted after it reached the Gallery, so 7 parts took twice the space and the later ones probably failed (not proven — the phone was not inspected). Also a screen that closed in the middle ended the run silently. Branch `claude/te-62-parts-gallery` (on TE-61). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Video Index segments and Split parts: a part is marked finished (and counted) only after the Gallery really has it; then the app's copy and its history entry are deleted to free space. If the Gallery refuses, the run stops at once with the reason (file stays in the app, can be saved from the Save stage) | Dart tests for the reason texts and the run summary (`part_saver_test`); the flow itself needs a phone | see CI | **No** |
| A one-line summary of the last run is kept per project ("Segment 7 ခုထဲက 1 ခု Gallery ထဲ သိမ်းပြီး၊ #2 မှာ ရပ်သွားတယ်: …") and shown when the screen is opened again, so the next morning shows how far it got and why it stopped | same | see CI | **No** |
| Wording: "download" -> "export" (it is a re-encode, not a download) on the Video Index buttons | none | see CI | **No** |
Honest limits: if the real cause was something else (the phone killing the app), the summary will say "ရပ်သွားတယ်" only when the app got to write it; a killed app writes nothing, but the ✓ marks of the parts already in the Gallery stay and "ကျန်တာ export" continues from there (TE-61).

## TE-58: Creator Studio — download, cut, subtitles, CC, ZIP, YouTube upload (2026-11-24/25)
Asked by the user after the "Creator Media Studio" notebook review ("အကုန်ပါမယ် ဘာမှ မလျော့စေနဲ့"). Branch `claude/te-58-studio` (on TE-62 -> TE-57; merging it brings all of those). Not merged into main.
**Left out on purpose (asked three times, still no):** Zoom / Flip / Colour / Pitch changes and automatic re-upload of changed videos — those exist to get past copyright detection. A test fails if such a filter appears in the backend code. YouTube upload needs a "this is mine / I may upload it" tick, is private by default.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Backend `/studio/*` (library, small .srt/picture upload, jobs, pause/resume/cancel, YouTube login) in `main.py`; logic in `studio_core.py` / `studio_ops.py` | 152 Python tests together (`test_studio_core` 38, `test_studio_ops` 32, `test_main_studio` 10 + the older ones); real ffmpeg for cut (stream copy and re-encode), soft CC and hardsub; stand-ins for yt-dlp, deep-translator, Gemini, Google libraries | n/a (Python) | **No** |
| Download: many links at once (share text accepted), quality best/1080/1080 HEVC/720/480/MP3/subtitles-only, subtitle language, playlist item choice (4-7, 4,6,8), 1/2/4/8/16 lines with aria2c (not for YouTube/TikTok/Red Note/Bilibili, they answer 403), Bilibili link fix, cookies.txt, pause/resume/cancel, live speed + time left | same (yt-dlp stand-in) | n/a | **No** |
| Cut by number or by time ranges (stream copy or re-encode) with the subtitles cut to match; translate SRT to Burmese (free Google Translate or your Gemini key); soft CC and/or hardsub (Padauk, GPU if the runtime has one); ZIP | same | n/a | **No** |
| YouTube: login by pasting the redirect address (client_secret.json and token stay on the Colab), title template {name} {n} {total}, description, tags, category, privacy, made-for-kids, thumbnail, Myanmar CC, several files | stand-in Google libraries only (no real YouTube call) | n/a | **No** |
| App: "Creator Studio" on the home screen — Download / ဖြတ် / စာတန်း / YouTube tabs, Library with tick boxes, "ဖုန်းထဲ ယူ" (video -> Gallery, others -> save dialog, a cut download carries on), ZIP, delete; keeps running with the screen off (TE-59 service) | Dart tests of the reading/requests (`studio_test`); the screen needs a phone | see CI | **No** |
| Notebook: `dramaflow_recap_colab_standalone.ipynb` rebuilt by `tools/build_standalone_notebook.py` (`--check` says "same"); new Cell 5c uploads `client_secret.json`; Cell 1 also installs aria2c + Padauk font + the Google libraries | cells parse; file-by-file comparison | n/a | **No** |
Honest limits: the real YouTube/TikTok/Bilibili sites, the real Google OAuth, aria2c speed and the Cloudflare tunnel with big files were NOT tried here. The tunnel may cut big downloads to the phone (it carries on from where it stopped if the backend allows ranges). Files live on the Colab and vanish with the runtime. YouTube's API gives about 6 uploads a day, and a Google project that is not audited may force uploads to private. Needs the NEW notebook (all cells run again) — `tools/dramaflow_recap_colab.ipynb` (git clone of main) has no Studio until this is merged.

## TE-63: Subtitle Studio opens faster (2026-11-25)
Reported by the user: "Studio editor ထဲကိုဝင်ရင် နည်းနည်း လေးနေတယ်". Assumed to mean the Subtitle Studio screen (not the Video Editor or Creator Studio) - not confirmed. Branch `claude/te-63-studio-speed` (on TE-62; does not contain the Creator Studio branch). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| The subtitle fault check (`findProblems`) ran on every redraw (each keystroke / scroll rebuild). It now runs only when the subtitle list changes (`analyseEntries`, kept until the list is replaced) | Dart tests for the check result (`subtitle_ops_test`); the speed itself is not measured | see CI | **No** |
| Opening / returning to the editor tab read the SRT, parsed it and wrote it back twice. Now the text on screen is remembered, so an unchanged file is not parsed again; a file over 40,000 characters is parsed in a background isolate | none (needs a phone) | see CI | **No** |
Honest limits: these are the causes found by reading the code; no timing was taken on a phone, so how much faster it feels is unknown. If it is still slow, the cause may be another screen (Video Editor / Creator Studio) or the preview video, which this change does not touch.

### TE-63 addendum: Video Editor (the user said this was the screen they meant, 2026-11-25)
Causes found by reading the code (no timing taken on a phone):
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| The timeline built one widget for EVERY subtitle (thousands for a long drama) and rebuilt them on every playhead update. Now only the subtitle blocks within one screen on each side of the visible part are built (`subsInWindow`); scrolling more than half a screen refreshes the window | Dart tests for the window filter (`timeline_window_test`); how it looks and scrolls needs a phone | see CI | **No** |
| The subtitle remap and the timeline check ran on every redraw (playhead moves). Now they run only when the timeline or the subtitles change | none (needs a phone) | see CI | **No** |
| The video preview started loading in the same moment the page was opening. Now it starts 0.35 s after the page is shown, so the page appears first and the preview picture follows | none | see CI | **No** |
| A subtitle file over 40,000 characters is read in the background | none | see CI | **No** |
Honest limits: no timing on a phone, so how much faster it feels is unknown. The preview picture now appears a moment later by design. The effect list, piece rows and voice rows are still all built at once (making them lazy could lose half-typed text when they scroll away, so it was left alone); if it is still slow with a very long piece list, that is the next place to look.

## TE-64: "Gallery ထဲ သိမ်းမယ်" button on the finished Export Video box (2026-11-25)
Reported by the user: after Export Video finished they could not find the video in the Gallery. Cause found by reading: Export Video never saves to the Gallery by itself; the box said to go to the next stage "Save", but the Editor's "Export Video" button opens only the Render panel, so there was no Save stage to go to. The file was still in the app (history), not lost. Branch `claude/te-58-studio` (includes TE-63).
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| The "ပြီးပါပြီ ✓" box now has a "Gallery ထဲ သိမ်းမယ်" button (same saver as the parts export: shows the reason when the Gallery refuses, keeps the app's copy so the Save stage still lists it) | the saver and its reason texts are covered by `part_saver_test`; the button itself needs a phone | see CI | **No** |
Honest limits: a 2-hour 1080p video is a big file; if the phone has little free space the Gallery save can fail and the reason is shown. The app's copy is kept (twice the space) so it can be saved again from Save; delete it there after it is in the Gallery.

## TE-65: find a finished video that is missing from the Save list (2026-11-25)
Reported by the user: Export (2 h, 1080p, 2 Censor boxes) finished, but the Save stage did not list it. Likely cause (not proven; the phone was not inspected): the native side renamed the finished file and sent "done" to the screen, and if the app / screen was not listening at that moment (phone in a bag for a long render) the history row was never written, so the file sits in the app's private folder with no list entry. Branch `claude/te-58-studio`.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| New native call `renderList` (Kotlin) lists every .mp4 in the app's render folder | none (Kotlin compiles only on CI) | see CI | **No** |
| The Save stage shows "App ထဲမှာ တွေ့တဲ့ ဗီဒီယို (မှတ်တမ်းထဲ မပါ)": finished files of this project not in the history, with preview / Gallery save / delete; and a note about unfinished (.part) files | Dart tests for which files count (`orphan_renders_test`) | see CI | **No** |
Honest limits: if the file is not there at all, the render did not finish (the note about unfinished files will say so). An unfinished .part file cannot be played or saved. Starting a new export deletes old unfinished files. The Android "Files" app cannot see the app's private folder, so this list is the only way to reach such a file.

## TE-66: YouTube description helper in the Save stage (2026-11-25)
Asked by the user: have the app write the video description. Branch `claude/te-58-studio`.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Save stage has a "YouTube Description ရေး" card: it builds a Burmese prompt from the project (title, part, channel, notes, the narration text if there is one, and a time-stamped sample of the subtitles spread over the whole length) and opens it in Gemini (same share route as the TE advice; no API key). The answer is pasted back, kept with the project (`yt_description`) and can be copied | Dart tests for the sampling, the clock text and the prompt content (`description_prompt_test`); the card itself needs a phone | see CI | **No** |
Honest limits: the AI reads text only, it does not watch the video; with no subtitles or narration text the description has no story summary. The prompt tells the model not to invent names or events, but the answer must still be checked by the person. No direct API call from the app (that would need the person's Gemini key and a text client; not built). The prompt asks for a "recap / commentary, thanks to the original creators" line; it gives no advice on avoiding copyright checks.

## TE-67: Thumbnail prompt for Chinese xianxia dramas (2026-11-26)
Asked by the user. Branch `claude/te-58-studio`. The APK build of the TE-66 push (run 45636870782) failed only because Maven answered "429 Too Many Requests" while Gradle downloaded the Kotlin plugin (analyze and 441 tests passed); not a code error. The next push builds again.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Save stage has a "Thumbnail Prompt (Xianxia)" card: mood (battle / romance / mystery / revenge-rebirth), optional character look and scene, a switch that leaves the left third empty for the title. Builds an English 16:9 prompt for an image AI and opens it in Gemini or copies it | Dart tests for the prompt content and options (`thumbnail_prompt_test`); the card needs a phone | see CI | **No** |
Honest limits: the prompt asks for an ORIGINAL character, no real actor, no existing show or poster, no logo, and no text in the picture (image AIs cannot write Burmese; add the title afterwards). How good the picture is depends on the image AI; the app does not generate it.

## TE-68: long exports — split into several files with a rest, and pick up a finished file whose "done" message was lost (2026-11-26)
Roadmap step 2 agreed with the user (after the 2 h / 1080p / 2 Censor export got the phone hot and the finished file was missing from the Save list). Branch `claude/te-68-long-export` (on main).
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Export Video (for a video of 20 min or more): "ရှည်တဲ့ video ကို ခွဲထုတ်" card — one file / 20 / 30 / 45 / 60 minutes per file, a rest of 0 / 1 / 2 / 3 / 5 minutes between files, and "start from part N" to continue after a stop. Each file is made, saved to the Gallery (the app's copy removed), then the rest (with a "skip" button and a countdown, the foreground service keeps running); the run stops at the first failure and a one-line summary is kept and shown next time | Dart tests for the ranges, the timeline cut (speed, still frames, voices) and the window cut (`chunk_export_test`); the screen flow needs a phone | see CI | **No** |
| The app writes a note "this render started" before every real render and removes it when the result is recorded. If the app was killed (or the "done" message lost) and the finished file is in the app's folder, the next start puts it into the Save list with the right project, size, length and height | Dart tests for the note, the job length and the file lookup (`orphan_renders_test`) | see CI | **No** |
Honest limits: narration / sound clips that cross a cut are left out of both files (counted in the summary); a Zoom piece cut by a chunk edge restarts its zoom there; Music starts again in every file; effects on the finished video's time (text, shapes, fades, Split Screen) are cut to each file; Blur boxes follow the original video's time so the cut pieces already limit them. The one-file export is unchanged. The rest only lets the phone cool; it cannot be measured here. If the app is killed in the middle of a chunk run, the loop stops (the finished files are in the Gallery; use "start from part N" to continue).

## TE-69: speech to text with Whisper on the Colab backend (2026-11-26)
Roadmap step 3 agreed with the user: an SRT made on the free Colab machine instead of the paid AssemblyAI. Branch `claude/te-68-long-export` (on TE-68). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Backend: Studio op `transcribe` (`studio_ops.op_transcribe`, faster-whisper): reads a video / audio file from the library, writes `<name>_<lang>.srt` (never overwrites; the original is only read), progress by position, cancel, GPU when there is one and the CPU if the GPU cannot start; pure helpers `whisper_lang`, `whisper_model_name`, `segments_to_cues` (no empty cues, at least 0.4 s, no overlaps). Notes report the language, the model, the device and the time, and warn when an automatic language guess is not sure | 23 new Python tests (stand-in model, no network): 175 backend tests pass locally | n/a (Python is not built by CI) | **No** |
| Colab notebook rebuilt with `faster-whisper` in Cell 1 (`tools/build_standalone_notebook.py`) | the builder's `--check` says "same" | n/a | **No** |
| App: Creator Studio > Subtitle tab has a new card "စကားသံကနေ စာတန်းထုတ် (Whisper)" (video, spoken language, model small / medium / large-v3 / base) | Dart test for the request (`studio_test`); the card needs a phone | see CI | **No** |
Honest limits: faster-whisper was NOT run here (no model, no network, no GPU): only a stand-in was tested. Whether it starts on the Colab GPU (CUDA / cuDNN versions), how fast it is on a 2-hour video, and how accurate the Chinese text is are all unknown until it is run on Colab. The first run downloads the model (large-v3 is about 3 GB). Speech-to-text makes mistakes (names, dialects, music over speech); the SRT must be checked in the Subtitle Studio. Only one backend job runs at a time (the existing rule).

## TE-70: write the description with one tap when a Gemini key is set (2026-11-27)
Roadmap step 4 agreed with the user. Branch `claude/te-70-gemini-direct` (on TE-69). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| The Save-stage "YouTube Description ရေး" card: if the person's own Gemini key is saved (the same one used for Stage 3 voices), a "Gemini key နဲ့ တိုက်ရိုက်ရေး" button sends the prompt to Google and puts the answer in the box (kept with the project). Without a key the card works as before (Gemini app, copy / paste). A note says what text is sent to Google | Dart tests for the request body, the answer text and the block reason (`gemini_text_test`); the call itself was never made (no key, no network here) | see CI | **No** |
Honest limits: uses the app's default text model (`defaultTextModel`, the same as the other screens); if that name is wrong for the key the error says to check it. Text only, the video is not sent. The answer can contain mistakes and must be checked. The Thumbnail prompt card still works through the Gemini app (no direct call).

## TE-71: make the video on Colab (GPU) instead of the phone — stage 1 (2026-11-27)
Roadmap step 5 (the user said "ဆက်လုပ်"; earlier they said Colab rendering comes after the APK is complete — I took this as the go). Branch `claude/te-71-colab-render` (on TE-70). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Backend: Studio op `render` (`studio_ops.op_render`) + `render_core.py`: builds ONE ffmpeg command from the same job JSON the phone uses. libx264 or h264_nvenc when the GPU encoder works, aac, progress by position, cancel (partial file removed), never overwrites, the original is only read | 20 new Python tests (`test_render`; 14 pure + 6 real-ffmpeg runs: cut + speed + size + sound, Censor + subtitles, source without audio, refused job leaves no file, cancel, missing job/file, no overwrite); full backend suite 195 pass. A real run made a 6 s 1280x720 30 fps h264+aac file; pixel check: the blur box changes only inside the box and only inside its time window | n/a (Python is not built by CI) | **No** |
| App: Render stage has a "Colab မှာ ထုတ်မယ်" card (pick a library video, run, progress, stop, then "ဖုန်းထဲ (Gallery) ယူမယ်"). The job is the same one the phone would render (`_buildJob`, shared with the phone path). Anything stage 1 cannot do is refused with the reasons (`colabUnsupported`, a Dart mirror of the Python `unsupported`) | Dart tests for the refusal rules, the request and the same-size check (`colab_render_test`); the screen needs a phone | see CI | **No** |
| Notebook: `render_core.py` added; new optional Cell 5d mounts Google Drive and uses `DramaFlow_Studio` there as the Studio library (files survive Colab restarts) | builder `--check` says "same" | n/a | **No** |
Supported in stage 1: cut pieces in time order, speed 0.25–4, flip, whole-picture blur, Censor boxes (up to 6), the ORIGINAL sound (volume), burned-in subtitles, output size, fit = original / bars / crop, fps, bitrate.
NOT supported yet (refused, never silently dropped): Narration / voice lanes, Music, Overlays, Split Screen, Logo, corner text, Crop / Zoom, Zoom in/out, Filter (look), Freeze Frame, Blur-background fit, pieces out of time order or overlapping, more than 6 Censor boxes.
Honest limits: nothing here ran on Colab: nvenc on Colab's ffmpeg, the Burmese font in the subtitle burn (Padauk is installed by Cell 1) and the speed on a 2 h video are unknown. The Censor blur is an approximation of the phone's blur (same box and time window, strength mapped to a Gaussian sigma), not pixel-identical. The video must already be in the backend library as the exact same file as the project's video (the app only compares the size and warns). Only one backend job runs at a time.

## TE-72: Thumbnail prompt — add a sample picture first (2026-11-27)
The user's idea: the thumbnail works better if a sample picture is given to the image AI first. Branch `claude/te-72-thumb-reference` (on TE-71). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Thumbnail card: a switch "နမူနာပုံ ထည့်မယ်" (on by default) adds a "Reference image" line to the prompt (use the attached picture ONLY for composition, colours, lighting, mood; do not copy faces, characters, costumes, logos or text; the character stays ORIGINAL; ignore the line if no image is attached) and shows the 3 steps (open Gemini, tap + and add the sample, send) | Dart test for the line and the unchanged default prompt (`thumbnail_prompt_test`); the card needs a phone | see CI | **No** |
Honest limits: the app shares TEXT only, so the person adds the sample picture inside Gemini by hand (the app does not read or upload the picture). Whether Gemini follows only the look is up to the image AI; a sample that is someone else's thumbnail can still produce a very close copy, so use a sample you own or may use.

## TE-73: Nursery Song — children's song video (prompts + karaoke + picture/clip video on Colab) (2026-11-28)
Asked by the user (an AI nursery-rhyme video; "prompts for video, text, pictures and the song") and the user's own starter "KidsTube Pro Studio" (zip) was merged in. Branch `claude/te-73-nursery` (on TE-72). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| App: Home > "Nursery Song" screen (no project needed). Setup (3 presets, theme, hero + 2 friends from the starter's 16-character library or your own text, language English / Burmese / Chinese, picture style, tempo, video AI tool, 16:9 / 9:16, scene count). Prompts for EVERY tool: ① lyrics (text AI; with a Gemini key it can write them in one tap), ② song (Suno / Udio style text, no artist names), ③ character sheet (image AI), ④ one picture prompt and one image-to-video prompt per scene (the arc from the starter, or one scene per Verse / Chorus of the pasted lyrics), ⑤ title / tags; "copy everything" button; upload checklist (Made for kids, AI disclosure, music licence). Everything is kept on the phone between visits | Dart tests for all prompt builders, the lyric splitter, scene weights, the saved draft (damaged saves are clamped) and the two backend requests (`nursery_test`, `studio_test`); the screen needs a phone | see CI | **No** |
| Backend: Studio op `karaoke` — writes `<song>_karaoke.ass` (each word fills white to yellow as it is sung) and `.srt` into the library, from the pasted lyrics shared over the song by line length (any language), or from Whisper word times; word times add up exactly to the line | `test_nursery` (pure tests + real ffmpeg): lyric / heading cleaning, Burmese is never cut inside a syllable, centiseconds add up, Whisper stand-in segments, ASS / SRT text | n/a (Python) | **No** |
| Backend: Studio op `nursery` — pictures (slow zoom in and out in turn) and short clips (looped if shorter than their scene) shown for their scene times over the finished song, karaoke burned in, song loudness normalised (-14 LUFS), 1280x720 or 720x1280, GPU encoder when it works. One ffmpeg command, progress, cancel (partial file removed), never overwrites, inputs only read | real ffmpeg runs: 3 pictures + a clip make a video as long as the song with the right size and an AAC track; planned times + `.ass` and `.srt` both burn (the picture really changes); 9:16; refused jobs leave no file; cancel leaves no file. Full backend suite 211 pass | n/a (Python) | **No** |
| Upload from the phone: songs and short clips (up to 24 MB, base64) are now accepted beside pictures / subtitles (8 MB). This changes the old rule "videos never travel this way" (its test was updated) | `test_studio_ops` | n/a | **No** |
| Notebook rebuilt with `nursery_core.py`; the app also uses the Drive library cell from TE-71 for big pictures / clips | builder `--check` says "same" | n/a | **No** |
What came from the starter and what changed: the character library, 3 presets, the 9-step scene arc, the SEO text, the karaoke idea and the picture / song render were ported. NOT taken over: its second server (no token check although it has a token setting, CORS open to everyone, uploaded file names used in paths, a SQLite copy of the data) and its brand-named style text ("Pixar & Cocomelon style" was replaced by plain words: the look is described, never "like an existing show"). Its offline lyrics template was dropped because it pasted the whole topic sentence into a verse; lyrics come from a text AI instead.
Honest limits: the app does NOT make the song, the pictures or the animation; those come from the AI tools. Not run on Colab or on a phone: nvenc, the Burmese font in the burn (Padauk, installed by Cell 1), Whisper word times on sung audio (poor for sung Burmese; English / Chinese are better), and the speed of long songs. "Lyrics" karaoke is only a rough timing (by line length), it will not sit exactly on the beat; fix the `.srt` in the Subtitle Studio if needed. The phone's picture picker gives a copy of at most 1024 px width, so use the Drive library for sharper pictures. A clip is picked from the backend library only (no phone picker for video yet). AI-made lyrics, pictures and songs can look like existing ones; nothing here checks that. Whether a channel can earn money from such videos is up to YouTube's rules ("inauthentic / mass-produced content", "made for kids", AI disclosure); the checklist only reminds.

## TE-73 (part 3): the user's v3 notebook merged + Nursery Studio screen redesigned (2026-11-28)
The user sent their latest `KidsTube_AllInOne_PWA_Colab-v3.ipynb` ("take what is needed") and asked for a cleaner 3-tab screen. Branch `claude/te-73-nursery`. Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| From v3 (Dart, `nursery.dart`): 26 characters (10 new; the fire truck "Blaze" was renamed "Ember" because Blaze is an existing show's character), 12-beat scene arc with the "welcome first, goodbye last" pick rule (4–12 scenes), 8 music genres, 15 song ideas (🎲 button), 2 more presets (Rainbow Counting Train, Bedtime Stars Lullaby), 2 more tempos, a 5th video tool, a clay / stop-motion style, a songwriter prompt that asks the text AI for "SUNO STYLE" + "LYRICS" (genre, tempo, animation cues in parentheses), a splitter for the pasted answer (also plain songs), character sheets per hero / friend + group lineup, a negative prompt, a description and 3 thumbnail ideas | Dart tests in `nursery_test.dart` (WIP tests written before; not run locally, no Flutter here) | see CI | **No** |
| NOT taken from v3: its second web server and PWA (our Colab backend and this app already do it), brand names in its style text ("Pixar & Cocomelon", "Peppa / Hey Duggee"), its CPU/GPU "turbo" render (the existing `nursery` op already uses the GPU encoder when it works) | n/a | n/a | n/a |
| Screen: title "Nursery Studio"; 3 tabs (1 Setup, 2 Scenes, 3 Export); grouped rounded cards (16 dp radius, 1 dp border, 16 dp padding) with 14 dp between fields; presets as a sideways chip row; 2-column rows where the text fits; a gradient "next" button; scene cards with a "Scene 01" badge, a time chip, a 16:9 picture box (dashed when empty; shows the picture picked from the phone this session; a library file shows its name only), tonal pill buttons (Image prompt, Video prompt, Phone, Library); Export tab with status rows (song, karaoke, clips `n / N`), a full-width 52 dp "သီချင်း video ထုတ်မယ်" button, upload text card and checklist. The long intro paragraph moved to an (i) dialog. The logic (draft saving, uploads, backend jobs) is unchanged; new buttons: paste-back of the AI answer, split style / lyrics | none (layout only; analyzer + CI) | see CI | **No** |
Honest limits: the layout was written without a phone or an emulator, so spacing / overflow on small screens is unseen; the picture box can only preview a picture picked from the phone in the current session (a library file shows its name, the app does not download it to preview). Times in the scene chips are an estimate (song length shared by lyric-line weights).

## TE-73 (part 4): Nursery Studio rebuilt to mirror the user's own KidsTube page — 5 tabs (2026-11-29)
The user's screenshots showed their KidsTube page (what they see in Colab) and said the part-3 screen was "wrong" (I had designed my own 3-tab screen without looking at their page). They chose "5 tabs like the PWA". Branch `claude/te-73-nursery`. Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Screen: bottom bar **Setup · Scenes · Assets · Render · Saved**. Setup = 1 Episode Preset & Topic (template, topic + 🎲, genre) · 2 Multi-Character Cast (hero, friend 1 / 2, art style, video tool, language, tempo, scenes 4–12, ratio, "Generate Full Production Pack") · 3 AI Master Songwriter Prompt (mode Songwriter or Full Episode JSON, Special Twist, the prompt rebuilds itself, Copy / Gemini / ChatGPT / Claude, optional Gemini-key write) · 4 Paste AI Song / Result Back ("Apply AI Song to Studio"). Scenes = Suno style + Copy & Open Suno + Live Beat Simulator (Play Beat / Stop, now / next line at the tempo's BPM) + editable Lyrics + Visual Storyboard (scene cards: time, picture box, line, prompts, Img / Video / Flow / Remix / Phone / Library). Assets = character sheets, 3 thumbnail concepts, SEO (titles, description, tags), Export Bible (.TXT), Export Draft (.SRT), upload checklist. Render = Step 1 karaoke (song, Proportional or Whisper, Whisper model tiny / base / small) · Step 2 final MP4 (speed Turbo / Balanced / Quality, 720p / 1080p, Ken Burns, -14 LUFS, Fade in/out, linked subtitle, render, save to Gallery). Saved = saved episodes (open, delete; saved on every Pack / AI import, or with Save) | layout only (analyzer + CI) | see CI | **No** |
| Dart core (`nursery.dart`): `buildMasterPrompt` (both modes, brand-free), `parseEpisodeJson` (code fences / chatter tolerated; lyrics, scenes with times, SEO), `remixScene`, `karaokeLines`, `beatMs`, `planSceneTimes`, `renderWeights`, `buildDraftSrt`, `buildBible`, saved-episode list helpers, new draft fields (mode, twist, scene plan, SEO, render options) with clamped decoding | `nursery_studio_test.dart` (new) + `studio_test.dart`; written without a local Flutter, so only CI shows they pass | see CI | **No** |
| Backend `nursery` op: new options `video_res` (720p / 1080p), `speed_mode` (turbo / balanced / quality = encoder effort), `ken_burns` (off = still pictures), `loudnorm`, `fades` (picture + sound in / out); `karaoke` op takes `whisper_model` | `test_nursery`: command checks for every option + a real 1080p / still / fade / no-loudnorm encode; full backend suite 212 pass | n/a (Python) | **No** |
What is different from the PWA, on purpose or because a phone is not a browser: the app keeps its own saved list on the phone (the PWA uses SQLite on Colab); the PWA's one "upload clips + audio" box is replaced by picking a picture / clip per scene (Scenes tab) and the song (Render tab); "Flow" copies the video prompt and opens Google Flow; the PWA's server-side "Generate Pack" engine is the app's own built-in engine (no server). Remix without a note picks one of 6 looks; it does not ask an AI.
Honest limits: nothing was run on a phone, so the layout (small screens), the beat simulator (it uses the phone's click sound + a vibration tick, not the PWA's tones; silent phones give only the vibration), the .TXT / .SRT export (Android "save as" dialog) and the new render options on a real Colab GPU are unverified. Imported "Full Episode JSON" depends on the text AI following the format; if it does not, the answer is treated as a plain song. A new Pack replaces remixes. The 720p/1080p, speed and fade options are encoder settings, not a promise of speed.

## TE-74: Dhamma Studio Hub — the user's Colab web app inside the app (2026-11-29)
The user sent their own "Dhamma Studio Hub Pro v14" Colab notebook (a FastAPI page `index.html` + `server.py`, served through a `trycloudflare.com` tunnel) and asked for it as a module of this app with a strict "do not redraw the UI" rule. Branch `claude/te-74-dhamma-hub` (on TE-73). Not merged into main.
| Change | Tested here | Compiles on CI | Phone-tested |
|---|---|---|---|
| Screen `DhammaHubScreen`: the page is shown full screen in a `flutter_inappwebview` WebView (no widget copy of the page). Top bar: server URL box, one-tap "Clipboard paste and open", save and open, reload; the address is kept on the phone (the existing document store). https only; a host that is not `*.trycloudflare.com` asks once; links to other hosts open in the phone's browser, never inside the page that holds the PIN | `dhamma_test.dart`: address cleaning (sentence, missing scheme, `#fragment`, http / ftp / file / user@host refused), tunnel-host check (`evil-trycloudflare.com` is not a tunnel), same-host check | see CI | **No** |
| Home: a wide "Dhamma Studio Hub" tile (gold) under Render; it needs no project | analyzer + CI | see CI | **No** |
| Screen stays awake while the screen is open (`FLAG_KEEP_SCREEN_ON` through the existing media channel, cleared on leaving) — no extra package | n/a (native) | see CI | **No** |
| Back button: `PopScope` sends it to `window.handleMobileBack()` first (the page closes a window or steps 4→3→2→1); only when that returns false (or the page did not load) does the screen close | n/a (needs a phone) | see CI | **No** |
| Files: the page's own `<input type=file>` (single and `multiple`, audio / image / video / font / .srt) is served by the WebView's native chooser | n/a (needs a phone) | see CI | **No** |
| Downloads: `/api/download/*` and any `attachment` (.mp4 / .zip) → Android DownloadManager into the public Downloads folder, the address (with `?pin=`) used unchanged; `data:` (the thumbnail PNG) and `blob:` links are decoded and written to Downloads through MediaStore (Android 10+; older phones get a "save as" dialog). The page's `download=` name is remembered by a tiny script that runs before the page (it draws nothing); the file name is cleaned (no folders / odd characters, extension from the type, never the `?pin=` part) | `dhamma_test.dart`: file-name cleaning (path tricks, control characters, long names, extension rules, no pin in the name) and `data:` decoding (base64, broken padding, percent-encoded, damaged) | see CI | **No** |
What I did NOT touch: the page (`index.html` / `server.py` are not in this repo and are not changed), the DramaFlow Colab backend, the signing, `patch_gradle.py`, `patch_manifest.py` (INTERNET and WAKE_LOCK were already there). The one CI change: a step after `flutter pub get` that edits ONE file of the downloaded plugin (`flutter_inappwebview_android` asks Gradle for the old `proguard-android.txt`, which the current Android Gradle Plugin refuses: CI #283 failed on exactly that); it swaps in `proguard-android-optimize.txt`. If a newer plugin release fixes this, the step can be deleted.
Honest limits: no Flutter / Android here, so nothing was run; CI shows only that it compiles and the Dart tests pass. Unverified on a phone: the file chooser with several files, the DownloadManager save (needs a working tunnel; Cloudflare quick tunnels can drop long transfers), the data / blob save, the Back bridge, keep-awake, and how the page behaves in a WebView (the page uses `navigator.wakeLock` itself, which a WebView may not offer; the native flag covers that). The access PIN lives in the page's `sessionStorage`, so it may be asked again after the app is closed. A new `trycloudflare.com` address appears every time Colab restarts: paste it again (one tap). `flutter_inappwebview` is a new dependency; if CI cannot build it with the current Flutter / Gradle, the fallback is `webview_flutter`.

## TE-73 (part 5): Nursery Studio back to the 3-tab screen (2026-11-29)
The user tried the 5-tab screen (part 4) and prefers the earlier 3-tab one (1 Setup · 2 Scenes · 3 Export), so `lib/ui/nursery_screen.dart` is restored to that version (commit 2a09ab3). Branch `claude/te-73-nursery`. Not merged into main.
What stays from part 4 (it is not shown by the 3-tab screen yet, but it is tested and harmless): the core helpers in `nursery.dart` (`buildMasterPrompt`, `parseEpisodeJson`, `remixScene`, beat / time / export helpers, saved-episode list, the new draft fields, which old saves still read with defaults), the request options in `studio.dart`, and the backend `nursery` options (720p / 1080p, speed, Ken Burns, loudnorm, fades) and `whisper_model`. They can be wired into the 3-tab screen one by one if the user wants any of them (for example Remix, Save episodes, Export .TXT / .SRT, the render options).
Honest limits: same as TE-73 part 3 (the screen was never phone-tested). The part 4 screen is gone from the app; it is in git history (a5d35f1).

## TE-75: One Colab notebook for both backends (2026-11-29)
User asked to combine all backends into one. New `tools/build_all_in_one_notebook.py` → `tools/dramaflow_dhamma_all_in_one_colab.ipynb` (16 cells): every DramaFlow cell (taken from `build_standalone_notebook.build()`, so it cannot drift) + Cell 5e (the user's own Dhamma "Setup" cell, unchanged: ffmpeg, fonts, cloudflared, 20 landscape pictures) + Cell 5f (the user's `index.html` and `server.py`, written unchanged from base64 into `/content/dhamma_pro`) + a new Launcher cell.
| Change | Tested here | Compiles on CI | Phone / Colab-tested |
|---|---|---|---|
| Notebook JSON builds; `--check` says "same"; every code cell parses as Python | yes | n/a | **No** |
| Embedded `index.html` / `server.py` decode byte-identical to `tools/dhamma_hub/*` | yes (md5) | n/a | **No** |
| DramaFlow backend tests (212) still pass; the standalone notebook is unchanged ("same") | yes | n/a | n/a |
| Launcher: DramaFlow uvicorn :8000 with `APP_TOKEN` + its own tunnel; Dhamma uvicorn :7860 (`--app-dir /content/dhamma_pro`, optional `ACCESS_PIN` → `DHAMMA_ACCESS_PIN`) + its own tunnel; prints 2 URLs; Dhamma failure prints the log tail and DramaFlow keeps running; `START_DHAMMA` can switch Dhamma off. It only kills its own earlier processes (`uvicorn main:app`, `uvicorn server:app`, `cloudflared tunnel`), not a blanket `pkill` | **No** — this sandbox has no fastapi / network, so neither server was started | n/a | **No** |
Honest limits: never run on Colab. Two servers share one GPU/RAM (do not run two Whisper jobs at once). Two quick tunnels = two URLs, both change on every restart. DramaFlow URL`#TOKEN` → app Backend box; Dhamma URL → Dhamma Studio Hub box. `tools/dhamma_hub/server.py` still hardcodes `/content/...` paths (fine on Colab). Branch `claude/te-74-dhamma-hub`; not merged into main.

## TE-76: Dhamma address comes from the DramaFlow backend (2026-11-29)
User chose "A": no pasting a second link. The DramaFlow backend gets `GET /dhamma/url` (needs `x-app-token`; returns the Dhamma tunnel address the all-in-one Launcher wrote to `/tmp/dhamma_url.txt`, only if it is a `https://*.trycloudflare.com` address, else `""`). The Dhamma screen asks the backend that is already saved for the other modules (`NewsVideoRepo`, 8 s timeout), uses and saves the address it gets, and falls back to the last saved / pasted one (the paste button stays). Files: `main.py`, `lib/core/dhamma.dart` (`parseDhammaUrlReply`), `lib/platform/dhamma_url_client.dart`, `dhamma_hub_screen.dart`, both notebooks rebuilt.
| Change | Tested here | Compiles on CI | Phone / Colab-tested |
|---|---|---|---|
| `/dhamma/url` (token needed, empty when not running, odd text / non-tunnel / http not passed on) | 4 Python tests; backend total 216 | n/a | **No** |
| `parseDhammaUrlReply` | 3 Dart tests (written here, run only on CI) | see CI | **No** |
| Screen auto-fetch + fallback; Launcher writes the file | n/a | see CI | **No** |
Honest limits: the UI is unchanged (still the WebView). Needs the new notebook (an older Colab backend has no `/dhamma/url` → the screen falls back to the saved / pasted address). The screen waits up to 8 s for the backend before opening. Two tunnels still exist (page uses absolute `/api/...` paths, so it cannot share one address with DramaFlow without changing the user's page). Not merged into main.

## TE-78: Editor v10 (concat effects preview engine) on top of V5 (2026-11-29)
User's `dramaflow_dhamma_ux_obsidian_v10.zip` was built on main, so only what the Editor needs was taken: `lib/core/concat_effect_engine.dart` (new), `lib/ui/editor_panel.dart`, `lib/ui/te_concat_effects.dart`, `lib/ui/te_timeline.dart`, plus `DfColors.lime` in `theme.dart` (the only new theme/widget symbol those files use). `media_cache.dart` and `te_preview_overlay.dart` were identical to V5. NOT taken: the Obsidian restyle (`widgets.dart`, `home_screen.dart`, library/settings/stage/workflow/shell) — v10's `home_screen.dart` has no Nursery Song / Dhamma tiles, so copying it would remove them; and `RenderEngine.kt` (v10 changes one unused variable).
Honest limits: the effects are drawn in the PREVIEW only; the export (native `RenderEngine.kt` / backend) still does not read `effectId` / `transitionId` / `audioFxId`, so effects picked here are not in the exported video. The V5 findings (slider tap not saved, effects bar shown for every op, overlay covering the preview, corner dots not draggable) were not re-checked in v10. Not phone-tested.

## TE-79: Editor clean-up after V5 + v10 (2026-11-30)
User found the editor confusing after several pieces were added (V5, v10, Concat layout). Read of the code: `EditorPanel` shows the Concat full-screen layout when `pinned` (Editor module) and the old list layout otherwise (Workflow Stage 4); v10 already has the "All" effects sheet (Browse / Adjust, search, categories), which an earlier reply of mine wrongly listed as still to add.
Changes (branch `claude/te-79-editor-cleanup`, on top of te-78): the V5 `TeConcatEffectsBar` under the timeline of the OLD list layout is removed (duplicate; the Concat drawer has its own); the effects bar now shows the selected clip's own effect and strength (`concatId`, `intensity`) instead of a fixed "Beat Pulse" / 50%; a plain tap on the strength slider is saved (it was saved only after a drag).
Not changed: Stage 4 still uses the old list layout (unifying it into the Concat layout is a larger change, not asked for yet); effects are still preview-only (export does not read `concatId`); overlay covering the preview, non-draggable corner dots and Box size ≠ real overlay size are untouched. Not phone-tested.

## TE-79 (part 2): duplicate top bar, cut-off bottom bar, stale effect name (2026-11-30)
From the user's phone screenshots of the Editor: two titles and two Export buttons (the old `AppBar` "Editor · name / Export Video" AND the Concat bar "X name 1080P Export"), the bottom toolbar cut off under the system bar, and the Effects tab showing "Classic Chrome" (a Filters pick).
Cause 1+2: I took the editor files from the v10 zip but not its `transformative_editor_screen.dart` (it was in the zip; I left it out because I judged only the restyle files as unrelated). v10's version has no `AppBar`, no side padding, a `SafeArea`, and passes `onExport`. It is now taken. Cause 3: the effects bar kept one "active name" for all tabs; the label now shows a pick only on the tab it belongs to.
Not phone-tested again. Stage 4 (list layout) is unchanged.

## TE-80: Editor — no box on the picture; motion graphics and subtitles by small sliders (2026-11-30)
User: no more big "stage boxes" in the editor; do effects calmly in the timeline; subtitles and motion graphics with small sliders. Branch `claude/te-77-concat-style-editor` (kept on one branch as asked).
- Concat-layout preview: the on-picture box with handles and the rotate knob (`TePreviewOverlay`) is not shown any more. (The old list layout / Stage 4 still has it: not asked for yet.)
- Selecting a motion graphic in the timeline now opens a thin slider strip (`te_mini_slider.dart`): left-right, up-down, size, turn (arrows only), blur strength (blur box only); "စာ၊ အရောင်၊ တခြား ..." opens the full editor (text, colour, approve, delete). The time stays the block in the timeline (drag its edges).
- Text / Captions tabs: subtitle size slider (0.03–0.09, the same range as Stage 4) and bottom / top.
- `lib/core/te_motion_sliders.dart`: which sliders each kind gets and their ranges = the limits `motionFromParams` accepts. Side finding: the old on-picture box could write `size` 0.02, below the export's minimum 0.03, so the export silently dropped that effect; the sliders cannot do that. Test `te_motion_sliders_test.dart` checks every slider's min / middle / max against `motionFromParams`.
Not done: effects (Beat Pulse, filters, transitions...) still preview-only in the export; Stage 4 list layout unchanged; position of subtitles is only top / bottom (the model has no free position). Not phone-tested.

## TE-80 (part 2): Stage 4 too (2026-11-30)
The old list layout (Workflow Stage 4) also loses the box on the picture; a selected motion graphic gets the same thin slider strip above its full editor there. `TePreviewOverlay` is no longer used anywhere (the file stays, unused). Not phone-tested.

## TE-80 (part 3): bigger timeline and bottom bar, like the Concat screenshot (2026-11-30)
User sent a Concat screenshot and asked for "something like this, a bit bigger". Read as: taller timeline tracks and bigger bottom-bar icons, with the timeline getting more room than the picture. Timeline row 28 → 40, ruler 22 → 26, edge handles 24 → 28, block text 11 → 12.5; bottom bar height 64 → 78, icons 22 → 28, labels 10.5 → 12; picture : timeline space 5 : 4 → 4 : 5. If the user meant something else (for example only the timeline, or bigger preview) it needs a reply. Not phone-tested.

## TE-80 (part 4): honest controls in the Concat editor (2026-11-30)
Review of the v10 Concat layout found controls that look real but do nothing in the exported video:
- The "1080P ⌄" chip cycled 1080P / 4K / 720P but nothing read it (the real output size is chosen on the Export screen: 720 or 1080, there is no 4K). Removed.
- The warning triangle next to Add media had no tap: it now lists the checks.
- Aspect, Background (kept only in screen state), Opacity, Animation, Mask (stored as parameters nobody reads), and Effects / Filters / Transitions (`concatId`, preview only) now show an orange line "can be chosen but not in the exported video yet". The tabs stay as the user wanted the layout.
Still open: render support for those tabs (the real work), Opacity slider not tied to the selected effect, stickers / overlay tabs not reviewed. Not phone-tested.

## TE-81 (1/5): Opacity is drawn in the export (2026-11-30)
User: do each missing tab fully, one by one. First: Opacity.
- `MotionItem.opacity` (param `opacity` 0..1 on a motion-graphic op; odd values mean 1, out of range is clamped). Render JSON key `"a"` only when below 1.
- Native `RenderEngine.kt`: `centerSettings(x, y, alpha)` sets `setAlphaScale`; every motion overlay (text, gradient label, arrow, picture, box, circle, frame, spot, vignette, tint, bars, shade) uses it. A fade keeps its own alpha.
- Editor: Opacity tab = a thin slider tied to the SELECTED motion graphic (it was a local value not tied to anything); with nothing or another effect selected it says what to select. Preview draws the same opacity. "not in export yet" note removed for this tab.
- Tests: `te_opacity_test.dart` (4).
Scope: only motion-graphic overlays. Opacity of the video itself and of other effects (colour, blur, crop) is not built. The Colab render path (render_core.py) does not draw motion overlays at all, so it ignores this too. Native Kotlin is compiled by CI only; not run on a phone.

## TE-81 (2/5): Aspect and Background reach the export (2026-11-30)
- New `lib/core/editor_canvas.dart`: `EditorCanvas{ratio, fill}`, saved as project doc `editor_canvas`; decode never throws (damaged data = defaults).
- Aspect tab chips: မူရင်း, 9:16, 16:9, 1:1, 4:5, 3:4. Added `OutRatio.r3x4` (the output size is computed in Dart; native only receives width and height).
- Background tab: the three fills the renderer really has (black bars / crop to fill / blur). The colour swatches were removed: the render has no solid-colour background, so they could only pretend.
- Export page (`RenderPanel._load`) starts from the saved choice; size, frame rate and quality are kept and every setting can still be changed there.
- Both "not in export" notes removed. The editor preview still shows the original shape (it does not draw the target shape).
- Tests: `editor_canvas_test.dart` (6).
Not done: solid colour background (needs a new native compositor). Only the Export page started from the editor reads the choice; the Colab render path does not use it. Not phone-tested.

## TE-81 (3/5): the Concat drawer shows only controls (2026-11-30)
User (with a Mirror/Flip screenshot): clear the text boxes in the middle, keep only the working controls.
- `TeInlineEditor(compact: true)` is used inside the Concat drawer: no title/status line, no explanation text, no Reject/Details/Delete row (Delete is in the bottom bar, close is the drawer's own X). Kept: start/end buttons, sliders, switches, chips, swatches, and one "ခွင့်ပြု" button only while an effect is still waiting for approval.
- Kept on purpose: the one-line reminder under the Blur box (use only on your own video, not to cover someone else's watermark).
- Workflow Stage 4 list layout is unchanged (it still uses the full card).
- Tests: `te_inline_compact_test.dart` (3 widget tests). Not phone-tested.

## TE-81 (4/5): Effects and Filters reach the export (2026-11-30)
User: do each missing tab fully, one by one. Second real wiring: the Effects / Filters tabs (Transitions is next).
- Before: tapping a catalogue item only wrote `concatId`, size/strength into whatever op was selected (or a new tint); the export ignored `concatId` and could draw a plain cyan tint that was not the chosen effect.
- New `lib/core/concat_export_map.dart` (`concatExportPlan`): a catalogue item at strength -100..100 becomes a real operation:
  - all 56 Filters -> colour look (brightness, contrast, colour strength, warm/cool colour cast). Approximations by hand-set numbers, NOT Concat's own grades; 12 of them also have texture (grain, scan lines, dust, glow ...) that is not drawn (`partial`).
  - Mirror -> Mirror/Flip, Gaussian Blur -> Blur, Contrast / Exposure / Saturation / White Balance -> colour look, Vignette -> vignette overlay.
  - Everything else (shake, glitch, grain, glow, transitions, audio effects ... ~60 items) has no export tool: they are marked with an eye icon, kept as a `previewOnly` placeholder, drawn only by the editor's effect preview, and the export SKIPS them and lists them in the render notes.
- Colour cast: `LookAdjust` has red/green/blue (-0.5..0.5); JSON look is `[b,c]`, `[b,c,s]` or `[b,c,s,r,g,bl]`; params `red`,`green`,`blue`; preview matrix scales channels; native `RenderEngine.kt` adds Media3 `RgbAdjustment` (CI-compiled only, never run on a phone).
- Editor: tapping an item reuses the selected op when it is the same tool, otherwise adds a new one at the playhead; the strength slider re-computes the same operation. The generic "not in export" note for these two tabs is replaced by what is and is not exported. Transitions / Animation / Mask notes stay.
- Tests: `concat_export_map_test.dart` (every filter valid at the extremes, mapping, compile into pieces/overlays, preview-only skipped).
Not done: transitions, audio effects, animated effects (shake/zoom pulse/glitch), grain/glow textures, Colab render path (ignores looks with cast / overlays). Not phone-tested.

## TE-81 (5/6): Transitions — six are drawn in the export (2026-11-30)
- Fade to Black, Fade to White, Flash, Film Burn, Light Leak Flash, Light Leak = a dip to a colour and back (the existing Fade overlay, `dir: dip`), centred on the playhead; the strength slider sets the length (0.4 to 2 s). Film Burn / Light Leak get only the colour (no burn or leak texture), marked `partial`.
- The other ~22 transitions (Dissolve, Wipe, Push, Cube, Spin, Zoom ...) need two pictures at once; the export has no cross-shot compositor, so they stay preview-only (eye icon, skipped with a note in the render notes).
- Editor: `_quickAdd(spanMs)` and `_withSpan` keep a transition centred and inside the video when the slider moves.
- Tests: transitions group in `concat_export_map_test.dart`.
Not done: Animation tab (In/Out/Loop presets) and Mask tab (shapes) are still local choices only and keep the orange "not in export" note.

## TE-81 (6/6): Animation tab (In / Out / Loop) is drawn in the export (2026-11-30)
- For text, arrows, pictures and box/circle (motion graphics). Presets: Drop, Rise, Spin, Flip, Swing, Squash. In = the first 0.5 s (or half the effect when it is shorter), Out = the last 0.5 s, Loop = the whole time (about 1 to 2 s per cycle). One animation per effect.
- `lib/core/te_motion_anim.dart` (`animPose`) is the single set of formulas; the editor preview uses it and `RenderEngine.kt` `animFor` repeats the same numbers per frame (time-varying `StaticOverlaySettings`: position offset, scale, rotation, alpha). Render JSON keys `an` (preset) and `ap` (in / out / loop), only when an animation is set.
- The Animation tab now writes `animTab` and `anim` to the SELECTED effect and shows its current choice; with nothing (or a whole-picture look such as tint / vignette / fade) selected it says what to select. The "not in export" note is removed for this tab.
- Tests: `te_motion_anim_test.dart`.
Not verified: the Kotlin copy of the formulas is only compiled by CI; it has never run on a phone, so Preview and the real render could differ in small ways (rotation direction is flipped in Kotlin on purpose). Not animated: whole-picture looks, the video itself, subtitles. Mask tab is still not in the export.

## TE-81 (7/7): Mask tab drawn in the export; review of the other tabs (2026-12-01)
- Review: Text, Stickers, Overlay, Audio, Captions, Edit and Adjust tabs only start real operations (motion graphics, PiP picture, logo, sound effect, subtitle settings, cut / speed / flip / freeze, colour / blur / vignette / tint), so they were already in the export; nothing to change. The wrapper that added the orange "not in export" note is removed because no tab needs it any more.
- Mask = a Spot effect made fully dark outside (`dim` 1) with a window shape. Circle (oval), Box (rounded box), Band (full-width strip), Line (everything below a line), Heart, Star. `None` removes the mask the selected clip has.
- `lib/core/te_mask.dart`: names, parameters per mask, and the heart / star outlines; `RenderEngine.kt` `spotBitmap` samples the same outlines, so the preview and the export show the same shape. Render JSON: `sh` (shape) and `dm` (darkness), only when not the plain spot values (a plain spot is unchanged: 0.59 dark, oval or rounded box).
- Position and width use the same small sliders as a spot; the middle handle drags it in the preview.
- Tests: `te_mask_test.dart`.
Limits: a mask covers a stretch of the timeline as a black-outside window; it is not a feathered edge, and it does not follow the picture (no tracking). Only one shape per effect. The Kotlin copy of the outlines is compiled by CI only, never run on a phone. Colab render path ignores it.

## TE-81 (8/8): Background colour reaches the export (2026-12-01)
User: "just do what is left to do". The colour swatches I removed in (2/5) are back, now real.
- With a shape chosen in Aspect and the bars fill, the Background tab's colour is painted over the bars: `RenderSettings.bgColor`; the job gets `bg` (ARGB) and `bgRect` (where the picture sits, from `fittedRect`) only when the colour is not black; no change for the normal black bars. Blur and crop fills, the original shape, and a blur that falls back to bars never get a colour.
- Native `RenderEngine.kt`: a full-size colour layer with the picture's rectangle cut out (1 px wider so no coloured line shows at the picture's edge), placed below every other overlay.
- The Export page starts from the saved colour like the shape and fill (`EditorCanvas.bgColor`, one of 8 colours).
- The Colab render path does not draw it: `render_core.py` now lists "Background အရောင် (bars)" among the reasons it cannot render the job (like overlays); both notebooks were rebuilt (`--check` says same). 217 backend tests pass locally (216 + the new case inside an existing test).
- Tests: `te_background_test.dart` (`fittedRect`, the job keys, editor choice).
Limits: the editor preview still shows the original shape, so the colour is only seen after exporting. A picture whose crop or zoom changes its shape is not treated differently (zoom keeps the aspect). Kotlin compiled by CI only; not phone-tested.

## TE-82 (1/2): moving effects (camera + light) in the export (2026-12-01)
User: "do those too" (the effects that were still preview only).
- 14 more catalogue effects are drawn: camera (Shake, Beat Shake, Prism Shake, Impact, Zoom Pulse, Zoom Blur, Glitch) and light (Flash, Flicker, Strobe, Beat Pulse, RGB Flash, Bloom Pulse, Light Leak). Prism Shake, Zoom Blur, Glitch, RGB Flash, Bloom Pulse and Light Leak are only a look-alike (no colour split, radial blur, torn colour bands, real bloom or leak shape) and are marked `partial`.
- New `MotionKind.camera` / `MotionKind.light` with param `fx`, strength = `size` (0.03 to 0.95). `lib/core/te_camera.dart` holds the formulas (`cameraPose`, `lightAlpha`, integer `hash01` instead of a random number so every render is the same); the editor preview and `RenderEngine.kt` use the same numbers.
- Native: one time-varying `MatrixTransformation` for all camera items (added before the overlays, so text and subtitles stay still; the picture is always zoomed in a little so no edge shows; no rotation, because a rotation matrix in screen units would shear the picture), and a `LightOverlay` (full-frame colour layer whose alpha follows the formula; works with the Opacity tab).
- Editor: tapping one of these effects adds it at the playhead for 5 s (move / resize it in the timeline), the strength slider and the small strength slider change it; the preview moves and flashes the same way.
- Tests: `te_camera_test.dart`; `concat_export_map_test.dart` updated (shake / glitch / zoom-pulse are no longer preview-only).
Not done: Film Grain, Glow, Halation, Chromatic Aberration, Fisheye, Pixelate, Halftone, Posterize, Sharpen, Kaleidoscope, Split Screen effect, VHS, Chroma Key and the other texture / distort effects; Dissolve / Wipe / Push style transitions; audio effects (next, TE-82 2/2). The Kotlin side is compiled by CI only and has never run on a phone; the preview and the render use the same formulas but the render's timing (output time) was not checked on a real device.

## TE-82 (2/2): Audio FX tab reaches the export (2026-12-01)
User: "do those too".
- 24 of the 25 Audio FX items change the sound of the exported video: Bass, Treble, Bright, Deep, Chipmunk, Sweet, Pitch (-12..+12 semitones from the strength), Robot, Distorted, Echo, Room, Plate, Hall, Cathedral, Stadium, Lo-fi, Radio, Telephone, Megaphone, Underwater, Vinyl, Whisper, Noise Reduction, Enhance Voice. Normalize Loudness is NOT done (it needs a whole-clip measurement first); it stays an eye-icon placeholder.
- They are DramaFlow's own filters (biquad EQ, echo, a small Schroeder reverb, tanh drive, ring modulator, bit crusher, gate, compressor; pitch uses Media3's SonicAudioProcessor so the length is unchanged), not Concat's processing. Vinyl (only a light crackle), Whisper (breath noise on the thinned voice, not a real whisper), Underwater, Noise Reduction (a gate + EQ, no noise profile) and Enhance Voice are marked `partial`.
- Model: `lib/core/audio_fx.dart` (`AudioFx(id, amount)`), `VideoPiece.audioFx` (json `af`), the op is a motion-graphics placeholder with `audioFx` + `amount` params (`isAudioFxOp`; never drawn on the picture). `compileOps` splits pieces at the edges of the op like colour / blur; speed on the same range keeps it. Native: `native/AudioFx.kt` (new file, copied by the workflow), hooked in the piece loop of `RenderEngine.kt` before the original-volume step.
- Editor: the Audio tab now has the Audio FX list under the volume sliders; the note says the effect is only heard in the exported file. The Edit tab shows no motion sliders for such an op.
- Tests: `audio_fx_test.dart`; `concat_export_map_test.dart` updated.
Limits: the editor preview does NOT play the effect (no audio preview), so it can only be checked by exporting and listening. Effects apply to the original sound of the covered video pieces only, not to Voice / Music / Sound FX tracks, and not on frozen frames. Strengths and filter settings are my own guesses, not tuned by ear. Kotlin compiled by CI only; never run on a phone; Colab render path ignores it (the Colab check should list it, not done).

## TE-83: texture / veil / look-alike effects in the export (2026-12-01)
User: "yes, continue" (the effects still left as preview only). 13 more catalogue effects now reach the export; all are look-alikes (`partial`) except Film Grain.
- Texture layers (new `MotionKind.texture`, `fx`: grain, oldfilm, vhs, halftone, flare; strength = `size`): Film Grain (changing noise, 4 pictures cycled about every 80 ms), Old Film (lighter grain + dark corners + two scratches + specks), VHS Tracking (scan lines + a moving noise band), Halftone (a dot pattern laid over the picture), Lens Flare (a fixed bright source and coloured discs in one corner). Native `textureBitmap` / `PatternOverlay` in `RenderEngine.kt` draw them as full-frame bitmaps over the picture. The editor preview draws NOTHING for them (note says so); they appear only in the exported file.
- Light veils (new `fx` of the light kind): Glow, Halation (red-orange), Corona (warm, breathing). A steady wash of light over the picture, not a bloom around the bright parts.
- Blur Frame and Motion Blur = a plain Gaussian blur of the picture (no direction for Motion Blur). Duotone, Color Wheels and Curves = a colour look (desaturate + cast / cast / contrast); not the real two-tone mapping, wheels or curve editor.
- Tests: `te_texture_test.dart`; two existing tests that used Film Grain / Halftone as "not drawn" examples now use Fisheye / Pixelate.
Still preview-only (they need to change the picture's pixels with a shader, which the export does not have): Fisheye, Pixelate, Kaleidoscope, Chromatic Aberration, Chroma Key, Luma Key, Remove Black, Posterize, Sharpen, Split Screen effect, and the ~22 two-shot transitions; Normalize Loudness. The Kotlin side is compiled by CI only; never run on a phone, so grain size / scan line density / flare position are untuned guesses. Full-frame bitmaps (4 per grain effect) use memory: a long video with many texture effects at once may be heavy on a weak phone. Colab render path ignores them (overlays are already refused there).

## Colab: one notebook for everything (2026-12-02)
User: "put everything in one ipynb file for Colab". `tools/dramaflow_dhamma_all_in_one_colab.ipynb` (built by `tools/build_all_in_one_notebook.py`, now 17 cells) runs three servers: DramaFlow backend (8000), Dhamma Studio Hub (7860) and the AI News Studio backend (8001, new: `news_backend_colab.py` is written as `/content/news_backend/news_main.py` without its own launcher tail; its token comes from the Launcher via `NEWS_TOKEN`). The Launcher prints three addresses (`START_DHAMMA`, `START_NEWS` switches). Checked: notebook rebuild is in sync, every code cell parses, `test_news_helpers.py` passes. NOT run in Colab, and the News module was not imported here (fastapi / edge-tts are not installed in this sandbox), so the first Colab run is the real test.

## TE-84: trim a video piece by dragging on the timeline (2026-12-02)
User: "can I tap the video clip on the timeline and shorten / lengthen it by dragging, without typing the numbers?" Before this the "Video" blocks of the timeline were display only (only effects could be tapped and dragged); changing a piece meant typing the start and end in the "edit piece" dialog.
- Tap a "Video N" block: it is selected (white outline) and two lime-green grips appear on its edges, the playhead jumps to its start. Drag the left grip to cut the beginning, or to give back video that was cut; the right grip does the same for the end. It snaps to the playhead, effect edges, subtitle edges and the start / end of the video (not to other pieces' edges). Shown live, saved when the finger lifts. At least 0.2 s stays, and the piece cannot go before 0 or past the end of the original video. Tapping an effect clears the piece selection.
- It uses the existing `trimPiece` (the same function as the numeric dialog), so the original video is never touched; dragging back outward restores the picture and sound.
- Limits: only the left / right edges (no moving a piece, no split-by-drag; Split / reorder are the existing buttons). A piece may be dragged over another piece's range (the same video then plays twice, as with the numeric dialog). Frozen frames cannot be selected. Not tried on a phone: grip size (28 px touch area) and the feel of the drag are untested. Tests: `te_timeline_trim_test.dart` (widget test through the grip keys).

## TE-85: the editor's Cover box shows the thumbnail (2026-12-02)
User: "what sits in the Cover place are frames; it should be the thumbnail picture I made".
- The Cover box (beside "Add media" under the timeline) used to open the border-frames gallery, which is wrong. Now it shows the cover picture (the label "Cover" stays on a dark strip) and a tap picks / changes / removes it. The thumbnail made in Upload & Thumbnail (Publish screen) is saved as the project's cover automatically; a picture can also be picked from the phone (kept as a copy of at most 1024 px wide). Stored per project as `DocKind.cover` (a file path; if the file is gone the box shows nothing).
- The frames gallery is still under the "Frame" tool button and the "Frames" chip.
- Limits: the cover is only SHOWN in the editor for now. It is not put on the first frame of the exported video and not uploaded anywhere. Not tried on a phone.

## TE-86: Border name, fixed preview, drag an effect to another time (2026-12-03)
User (sent twice): "put what showed in the Cover place under Frame and call it Border; effects on the timeline with different times should sit one after another; do not let the preview screen shrink, keep it fixed, only the timeline may shrink / grow".
- "Frame" tool button and the "Frames" chip in the Stickers tab are now **Border**; the gallery sheet has the title "Border". Same list of ready-made borders as before.
- Preview: its height is fixed (34 % of the screen height, at least 170 and at most 340 px) and no longer changes when the bottom panel opens or closes. The timeline takes whatever height is left (it scrolls when short).
- Timeline: tap an effect to select it, then drag its body left / right to move it to another time (the length stays). Its start or end snaps to the edges of other effects, subtitles, the playhead and the video ends, so one effect can be put right behind another; effects that do not overlap already share one row (rows are assigned by time), overlapping ones stack in rows. Dragging a not-selected effect still scrolls the timeline. Saved when the finger lifts (one undo step).
- Limits: moving only along time (no dragging to another row on purpose; the row follows the time). Short screens: the preview + the open bottom panel + the bars leave little for the timeline (it scrolls). Not tried on a phone. Test: `te_timeline_trim_test.dart` (widget test of the move).
- Backend "does not run in Studio": checked, no cause found in the code (216 backend tests pass, `main.py` imports with stubs, notebook in sync, all 12 Studio routes exist); needs the exact red message from the app / Colab output.

## TE-87: Effects / Filters / Audio FX cover the whole video, not drawn on the timeline (2026-12-03)
User: "Audio, effect and filter are applied once from start to end, so do not show them on the timeline; just let me change them and try them in the preview."
- Picking an item in the Effects, Filters or Audio FX tab now makes ONE operation that covers the whole video (0 → end, flag `whole`, group = effect / filter / audio). It is not drawn on the timeline. Picking another item of the same group replaces it; tapping the one that is already on takes it off. Strength slider works as before (the op stays selected). Small chips "တစ်ခုလုံးမှာ: <name> ✕" in the drawer list what is on (tap = adjust, ✕ = remove). Preview-only (👁) effects stay drawn in the preview even after deselecting (the first whole-video one).
- Transitions are unchanged (they sit on a cut at the playhead). Overlay / sticker tools (Border, Tint, Shade ...) are unchanged.
- Export: same plan as before (the op spans 0 → end, so it reaches every video piece). Old projects keep their timed effect blocks (no `whole` flag).
- Limits: one effect per group at a time (Effects: one; Filters: one; Audio FX: one) — to stack two effects use the Overlay tools or older timeline blocks. A whole effect cannot be limited to a part of the video any more from these tabs (change its range by removing it and using the overlay tools). Not tried on a phone. Test: `te_timeline_trim_test.dart` (a whole-video op is not drawn).

## TE-88: Dhamma (Offline) — video made on the phone, step 1 of the native Dhamma module (2026-12-03)
User: "make the Dhamma talks usable offline too", then sent a long spec (native Dhamma Studio Hub with Online + Offline modes). Chosen reading: video made on the phone, no Colab (user picked "make the video on the phone"). Plan in 4 steps; this is step 1. The WebView Hub (Colab page) is not changed except one new button in its top bar.
| Part | Check | Phone-tested |
|---|---|---|
| `lib/core/dhamma_offline.dart`: shapes (16:9 / 9:16 / 1:1, 720 px short side), 5 colour backdrops, card spec, file-name cleaning, size estimate, native job (`buildDhammaJob`: one held picture + the sermon as a voice lane, 10 fps, no subtitles) | `dhamma_offline_test.dart` (written here, run on CI) | **No** |
| `lib/ui/dhamma_card.dart`: one painter for the preview and for the exported picture (colour or photo + dark layer, title that shrinks to fit 4 lines, gold line, speaker, footer, optional safe-zone guide in the preview only); PNG at the shape's size | `dhamma_card_test.dart` | **No** |
| `lib/ui/dhamma_offline_screen.dart`: pick the sermon (existing audio picker), listen, pick colour or photo (+ darkness), title / speaker / footer, shape; "PNG" saves the picture to Downloads; "ဗီဒီယို ထုတ်မယ်" renders with the app's own engine, progress + stop, then "Gallery ထဲ သိမ်း". The draft (texts, shape, backdrop, photo, sermon) is kept on the phone and comes back next time | analyzer + CI | **No** |
| `native/RenderEngine.kt`: new job field `stillImage` — the held picture comes from that PNG instead of a frame of the video, the video probe is skipped for it, PNG type is set. Nothing changes for a normal job (field absent) | compiled only by CI | **No** |
| Home tile "Dhamma (Offline)" and a phone icon in the Hub's top bar | analyzer | **No** |
Honest limits: static picture only (animated / waveform / slideshow are step 4); no subtitles (Whisper needs Colab: step 2); photo is the app's 1024 px copy so a 720p / vertical video is a little soft; a very long sermon (hours) takes the phone a long time and a lot of battery — keep it plugged in; text positions are fixed (dragging is step 4); only 5 colour backdrops (20 themes / 20 layouts are step 4). New packages: none (existing audio picker / player, screen-awake, SQLite document store, render engine).
Next steps: 2 = Online mode (server settings + paste, status badge, chunk upload, Drive, Sayadaw, Whisper, Colab export + history); 3 = queues (Multi-Shorts, pending, profiles, Telegram); 4 = polish.

## TE-89: Dhamma Studio — Online mode (step 2 of the native Dhamma module) (2026-12-04)
User said "continue" after step 1. The screen "Dhamma (Offline)" is now "Dhamma Studio": Offline part unchanged, plus an Online part for the person's own Colab Dhamma server (`tools/dhamma_hub/server.py`).
| Part | Check | Phone-tested |
|---|---|---|
| Top bar badge `🟢 Online (Colab GPU/CPU)` / `🟡 Offline` (asks `GET /api/health`, 6 s; no answer = Offline, never an error) + refresh; tap = server sheet: address box with one-tap clipboard paste, optional PIN (`X-Dhamma-Pin`), "test and save" (health, PIN check). Address is kept in the same place the WebView Hub uses, so one address serves both | `dhamma_online_test.dart` (health reply, badge words) | **No** |
| `lib/core/dhamma_online.dart`: 5 MB upload plan, upload id / kind, 720p / 1080p sizes, `POST /api/export` body (static mode, picture sent as data URL, loudnorm / denoise / silence trim / fade / bell, optional SRT), Whisper body, job reply reader, Drive reply reader, Drive parent folder (never above `/content/drive`), error text | 11 Dart tests (written here, run on CI) | **No** |
| `lib/platform/dhamma_api_client.dart`: health, PIN check, chunk upload (3 tries per piece, cancel between pieces), Drive browse, export start / status / cancel, Whisper start / status, download the finished mp4 to the phone | compiled by CI only; **never run against a real server** | **No** |
| `native/MainActivity.kt` `readUriChunk`: reads one piece of the picked sermon (a `content://` link) so it can be uploaded; the file is only read | compiled by CI only | **No** |
| Screen: Drive browser (pick a sermon already in Google Drive, no upload), Auto-SRT (my / auto / en; the SRT is kept on the server and used by the export), 1080p switch, sound filters, "Colab နဲ့ ထုတ်မယ်": upload (once per sermon) → export → progress + stop → download → Gallery | analyzer + CI | **No** |
Honest limits: nothing here was run against a real Colab server (this sandbox has no network) — the first real run is the test; a Colab that restarts gives a new address (paste again); Auto-SRT / export need the Colab notebook running and, for Drive, Drive mounted; the SRT is burned in by the server's own style (not editable here); no Sayadaw library, Multi-Shorts clip queue, pending queue, profile sync or Telegram yet (step 3); animated / waveform / slideshow modes, 20 themes / 20 layouts, dragging text (step 4). The WebView Hub is unchanged. Not merged into main.

## TE-90: Dhamma Studio looks like Dhamma Studio Hub Pro v14 (native UI, 2026-12-04)
User: "Do NOT change or redesign the UI. Keep the exact dark/gold design, palette (#0c0906 / #16100a / #cf8a27 / #f0b350 / #a63d1a), 4-step layout, sticky live preview, 20x3 carousels and accordion cards of Dhamma Studio Hub Pro v14, and do NOT alter the DramaFlow Home styling — only one matching module tile." My earlier native screen used the DramaFlow theme, which was wrong; this replaces it.
| Part | Check | Phone-tested |
|---|---|---|
| `lib/core/dhamma_v14.dart`: v14 data copied from `tools/dhamma_hub/index.html` — 20 themes (colours + swatch + Burmese name), 20 templates (with their small SVG), 20 backgrounds, text defaults, the whole state with save / load, text drag with centre snap, export-size tiers, size estimate | `dhamma_v14_test.dart` (keys, draft round trip, drag, estimate) | **No** |
| `lib/ui/dhamma_v14_painter.dart`: Dart port of v14 `renderComposition` (1280 × 720 grid scaled by w/1280, h/720): 20 layouts, tint, vignette, soft-blend backdrop, preacher / logo, gold dust / bokeh / rays, stickers, gold title, wrap, glow, stroke, safe-zone and snap guides; the same class draws the preview, the PNG and the video picture; small SVG thumbs for the template cards | `dhamma_v14_test.dart` (all 20 templates → PNG, thumbs paint) | **No** |
| `lib/ui/dhamma_v14_kit.dart` + `dhamma_offline_screen.dart`: brand bar + server pill, Back / "အဆင့် n / 4" / Next, sticky Live Preview (ratio buttons, safe zone, seek, Play, Thumbnail), steps 1–4 with the v14 colours, 20 + 20 + 20 carousels, accordion cards (Blend / Monk / Logo / Effects / Stickers), text drawers, export page | analyzer only | **No** |
| Home: still ONE tile ("Dhamma (Offline)"); Home styling untouched. The phone icon I had put on the old WebView Hub top bar is removed — the old Hub is unchanged | analyzer | **No** |
Honest limits: the 20 cover pictures live on the Colab server (`/assets/bg_*.jpg`), not in the app — Online loads and caches them, Offline shows the v14 dark-brown fallback until you pick your own picture; some buttons still say "not in the app yet" (Video Cover, Multi-Image Slideshow, custom fonts, Intro / Outro, saving a preacher photo to the Drive library, some export modes) — they are in the v14 layout but are step 3 / 4 work; a 9:16 / 1:1 preview is cut down so it cannot fill the whole screen; nothing was run on a phone or against a real Colab server; the exact look versus the web page has not been compared on a device.

## TE-91: Dhamma Studio — the Colab-backed buttons that said "not in the app yet" now work (2026-12-05)
User said "continue". Three buttons of the v14 layout were only placeholders; the Colab server already has their endpoints, so they now call them.
| Part | Check | Phone-tested |
|---|---|---|
| "📂 Export ထုတ်ပြီးသား ဗီဒီယိုများ": list of the videos kept on the server (newest 8 shown; `GET /api/exports`), ⬇ saves one to this phone (Gallery, or the share sheet if Gallery refuses), 🗑 deletes it on the server; Disk figure follows | `dhamma_api_test.dart` (local fake server) | **No** |
| "🧹 ရှင်းမယ်": asks first, then `POST /api/cleanup` (empties uploaded sermons on the server; the app forgets its upload so the next export uploads again; finished videos are not touched) | same | **No** |
| "⬆ ပုံသိမ်းမယ်": sends the chosen preacher photo to `POST /api/sayadaws/save` (Drive library, named by the speaker box), then reloads the library carousel | same (multipart body) | **No** |
Honest limits: tested only against a fake local server, never a real Colab; these three need Online. Still "not in the app yet": Video Cover, Multi-Image Slideshow, custom font upload, Intro / Outro video (they need a video / font file picker that the app does not have yet).

## TE-92: Shorts Studio (from youtube_shorts_studio-v3.zip) (2026-12-05)
User attached the zip and asked to integrate `ShortsStudioScreen` and its services with the exact UI. The screen's layout, colours, texts and widgets are copied as they were; only the plumbing is changed to what the app already has (the zip needed dio, shared_preferences, gal, youtube_explode_dart and ffmpeg_kit — none of them added; ffmpeg_kit is retired).
| Part | Check | Phone-tested |
|---|---|---|
| Home: ONE new tile "Shorts Studio" (code SS); Home styling untouched | analyzer | **No** |
| `lib/ui/shorts_studio_screen.dart`: the zip's screen. Changes only: server address kept in the app database (not shared_preferences), save to Gallery through the app's own channel (share sheet if refused), `withOpacity` → `withAlpha`, a 40-minute limit and 8-misses-in-a-row tolerance on the Colab polling | analyzer + CI | **No** |
| `lib/platform/shorts_api_service.dart`: `/health`, `/find-highlights`, `/process-short`, `/status`, `/download` with dart:io HttpClient; readable errors | `shorts_test.dart` (local fake server) | **No** |
| `lib/core/shorts.dart`: highlight reader, viral title + hashtags (youtube / reels / tiktok, my / en), server address cleaner, Quick Local job (1080×1920, crop or blur, keeps sound, stays inside the video) | `shorts_test.dart` | **No** |
| `lib/platform/local_shorts_service.dart`: Quick Local = the phone's own Media3 renderer; YouTube title / channel for the preview card via YouTube's public oEmbed | compiled by CI only | **No** |
| `tools/shorts_studio/`: the zip's Colab server (`server.py`, `colab_runner.py`) + README | `py_compile` only | **No** |
Honest limits: **Quick Local no longer downloads from YouTube on the phone** (that needed youtube_explode_dart + ffmpeg_kit); it asks for a video already on the phone and cuts the 9:16 Short from it — the pasted link is only used for the title / hashtags. The Colab server (AI highlight, face / action track, Whisper subtitles) was never run against a real Colab; nothing here was run on a phone. The preview card shows no duration (oEmbed has none). Not merged into main.

## TE-95: all backends in one Colab notebook (2026-12-05)
User: "Backend file ပေးပါ အကုန်လုံးအတွက်". `tools/dramaflow_dhamma_all_in_one_colab.ipynb` already ran DramaFlow (8000) + News (8001) + Dhamma Studio Hub (7860); now it also runs **Shorts Studio** (8002, 4th tunnel / URL; Cell 5g installs, a `%%writefile shorts_server.py` cell, `START_SHORTS` switch in the Launcher). Built by `tools/build_all_in_one_notebook.py` (`--check` says same).
| Part | Check | Phone-tested |
|---|---|---|
| `tools/shorts_studio/server.py`: Whisper loads on first subtitle job, CPU fallback, `/health` gpu field | `py_compile` only | **No** |
| Notebook: all code cells parse; the Launcher compiles | syntax only | **No** |
Honest limits: nothing was run on a real Colab (no network here); the Shorts server has no token; Whisper on one GPU for Dhamma and Shorts at once can run out of memory; Dhamma (Offline) and Quick Local Shorts need no backend. Not merged into main.

## TE-96: one Colab address, entered once in Settings (2026-12-05)
User: "Url ကို တခုတည်း ဖြစ်အောင်လုပ်လို့မရဘူးလား" and "API key နဲ့ url တွေကို setting ထဲက တနေရာထဲမှာပဲ ထည့်စရာလိုအောင်လုပ်ပေး".
| Part | Check | Phone-tested |
|---|---|---|
| `tools/gateway/gateway.py` (standard library only): ONE tunnel → port 8080 → `/news/*` News (prefix removed), `/shorts/*` Shorts (prefix removed), `/`, `/api/*`, `/assets/*` Dhamma, everything else DramaFlow; headers / bodies pass through, replies are streamed, a stopped server gives a 502 message | `tools/gateway/test_gateway.py` (3 pytest tests: routing, real round trip through the gateway to fake servers incl. chunked reply and a 3 MB body, 502) — run here, pass | **No** (never run on Colab) |
| Notebook Launcher: starts the 4 servers on local ports + the gateway, opens ONE tunnel, prints ONE `URL#TOKEN`; News uses the same token; the address for `/dhamma/url` is the same one | `build_all_in_one_notebook.py --check` same; all cells + Launcher parse | **No** |
| Settings → "Colab Backend": one box for `URL#TOKEN`; save fills the Recap slot, the News Video slot (`<base>/news`, other News settings kept), the Shorts address (`<base>/shorts`) and the Dhamma address (`<base>`); "စစ်ကြည့်မယ်" asks the four `health` pages and shows ✓ / ✗ per server | `backend_link_test.dart`, `settings_screen_test.dart` (CI) | **No** |
| Settings → stock-footage keys (Pexels / Pixabay / Unsplash) next to the Gemini and AssemblyAI keys, so every API key is in Settings | analyzer + CI | **No** |
| Dhamma Studio Hub asked the News slot for the Dhamma address; now it asks the Recap slot (the News slot now has `/news` in it) | analyzer + CI | **No** |
Honest limits: nothing was run on a real Colab or phone; the other screens that still show their own address / key boxes (Audio step, News Video, Shorts "Setup GPU", Dhamma) are unchanged and read / write the same stored values; `Shorts` has no token; an old setup with separate tunnels still works if its addresses are typed into those boxes. Not merged into main.

## TE-97: Dhamma Hub + Dhamma Offline merged into one entry (2026-12-05)
User: "Dhamma hub နဲ့ Dhamma offline ကိုတခုတည်း ပေါင်းလိုက်လို့မရဘူးလား".
| Part | Check | Phone-tested |
|---|---|---|
| Home → Voice card lists ONE "Dhamma Studio" (the native v14 screen: Offline on the phone, Online with Colab). The old "Dhamma Studio Hub" and "Dhamma (Offline)" rows are gone from Home (module codes DH / DO kept in the file) | `home_screen_test.dart` | **No** |
| In the native screen, the 5 buttons that said "not in the app yet" (Video Cover, Multi-Image Slideshow, font upload, Intro, Outro) now open the full Hub web page of the same server (same saved address) when Online is connected, else say to connect first | analyzer + CI (the screen itself has no widget test) | **No** |
Honest limits: the Hub web page is a separate page — what was set in the native screen is not carried into it; the Hub page is still a WebView of the server, so its own features (Multi-Shorts, profiles, Telegram) are reached only through those five buttons; nothing phone-tested. Not merged into main.

## TE-98: Recap to Recap — standalone Online / Offline module (2026-12-06)
User attached `dramaflow_recap_to_recap_v2.zip`: link or MP4 → commentary scenes → editable → final MP4, all inside one screen (Home → Recap card → "Recap to Recap").
| Part | Check | Phone-tested |
|---|---|---|
| Scene model, `m:ss` / `h:mm:ss` timestamps, Gemini copy-paste prompt, tolerant JSON reader (fences, text around, bad JSON → readable error), draft save/load, scene checks, motion presets | `recap_to_recap_test.dart` | **No** |
| Scene plan → render job of the app's existing Media3 engine (pieces, zoom in/out, narration lanes, own subtitle times, lower-third blur as a censor box, gentle colour look, 16:9 / 9:16 crop, BGM) | `recap_to_recap_test.dart` (job map only; the native render itself is not run on CI) | **No** |
| Online: `/api/recap-to-recap/analyze`, `/render`, `/status/{id}`, `/download/{id}` with `ngrok-skip-browser-warning: true`; polling, server error text, cancel | `recap_to_recap_test.dart` against a fake local HTTP server | **No** (the real Colab server was never run) |
| Offline: phone TTS per scene → job → render events → cleanup of the voice files; failure paths | `recap_to_recap_test.dart` with fake speak / start / events | **No** |
| Offline YouTube download (youtube_explode_dart, ≤1080p picture-only MP4, or a muxed stream with sound up to ~720p when "keep original sound" is on; captions into the notes) | compiles on CI; no test (needs the internet) | **No** — the library API is only checked by the compiler |
| Screen: Online/Offline switch, 16:9 / 9:16 toggle, style chips, language, Auto Hook, polish switches, editable scene cards (edit, times, motion, reorder, delete, add), draft auto-save, render progress, output preview + save | `recap_to_recap_screen_test.dart` (no render / video player in tests) | **No** |
| Home: "Recap to Recap" row inside the Recap card | `home_screen_test.dart` | **No** |
Decisions / honest limits:
- **Mirror Framing is not implemented in the app**: the app sends `framing_mode: "none"` and `mirror_frame: false` on every scene and ignores any mirror value the server returns. `tools/recap_to_recap/recap_backend.py` is the person's own file, kept unchanged (it still contains its flip option; the app never switches it on). Flipping + zoom + colour change on someone else's video mainly helps it slip past reused-content detection; it adds nothing for the viewer. The zoom motions, lower-third blur and colour look are kept as normal polish; the screen carries a short fair-use note.
- Rendering reuses the existing RenderEngine (Media3). A new native handler `renderRecapToRecap` was NOT written: it would only duplicate what the engine already does.
- "Auto BGM Ducking" is a fixed lower music level when narration exists (0.12 vs 0.28), not a live sidechain; BGM can be added in Offline mode only.
- Original sound: a picture-only download has none; a muxed stream (≤720p) keeps it at 18 %. Server mode (Online) renders with the server's own audio chain (edge-tts voices), so the phone's TTS is not used there.
- A scene is made longer when its narration is longer (never past the end of the video); scenes under 0.5 s or past the end are skipped and reported.
- One address: the gateway routes `/r2r/...` -> port 8003 (prefix removed; `test_gateway.py` passes locally), the all-in-one notebook gets Cell 5h + a Recap to Recap cell (the user's `recap_backend.py`, byte-for-byte) + `START_R2R` in the Launcher, `BackendLink.r2rUrl` = base + `/r2r`, and the screen fills its Backend URL from the saved one address (an address ending in `/r2r` follows the newest one; a hand-typed one is kept). The notebook and the server have never been run on a real Colab. The Settings status line still counts four servers (Recap to Recap is not in it).
- Download from YouTube is for the person's own use of videos they may use; nothing here edits or replaces the original file. Not merged into main.

## TE-99: Original Recap Studio — 4-step wizard, Online / Offline (2026-12-07)
User attached `dramaflow_original_recap_flutter_starter.zip` + a spec: Home → Recap card → "Original Recap Studio" (next to "Recap to Recap"). Source & Series Memory → Story & Style → Voice & Mood → Review & Export.
| Part | Check | Phone-tested |
|---|---|---|
| Scene model (speaker, mood, sfx, motion, hook, short_clip), tolerant Gemini JSON reader, 10 personas, Master Prompt (SRT compressed over the whole film, series memory, contact-sheet note), short-clip picker (≤58 s), draft + series library save/load | `original_recap_test.dart` | **No** |
| Online service: `/api/original-recap/analyze`, `/render`, `/status/{id}`, download, with `ngrok-skip-browser-warning: true`; render body (9:16 / 16:9, sidekick only with banter, SFX cleared when off); polling; server error text | `original_recap_test.dart` against a fake local HTTP server | **No** (the real server was never run) |
| Offline render: scenes → job of the existing Media3 RenderEngine (`OfflineRecapRenderer.renderPlanned`), voices per scene (sidekick pitch 1.2, mood → speed), master + vertical short from `short_clip` scenes + thumbnails | compiles on CI; the Recap to Recap renderer tests still run | **No** |
| Contact Sheet: `ContactSheetHelper.kt` on `MethodChannel("com.dramaflow.ai/offline_tools")` → `generateContactSheet` (4x4, timestamped) | Kotlin compiles on CI only; no test | **No** |
| Screen: Online/Offline switch, step bar, Back/Next/Render, Series Memory card (save per series, pick, delete), personas, length, Cold Open, Dual-Voice, paste-JSON dialog, clipboard offer on return, voices per engine, SFX / BGM, scene cards (edit, badge, reorder, delete, add), output options, result tabs | `original_recap_studio_screen_test.dart` | **No** |
| Home: "Original Recap Studio" row inside the Recap card | `home_screen_test.dart` | **No** |
Decisions / honest limits:
- **No mirror / flip** anywhere in the UI, models or requests (tests check the text and the JSON keys).
- Rendering reuses the existing RenderEngine; no second native renderer was written.
- **The Original backend (v2.1.0) was not in the zip.** Field names the app reads from `/status` are assumptions: `output_url | master_url | download_url | video_url`, `shorts_urls | viral_shorts | shorts`, `thumbnail_urls | thumbnails`, `viral_titles`, `thumbnail_texts`; download falls back to `/api/original-recap/download/{job_id}`. They must be checked against the real file.
- The Original server is **not** in the one-address gateway or the notebook yet, and the Settings status line does not count it. The screen's Backend URL is typed by hand.
- Offline limits: Nara Mini / Edge-TTS voices are server engines — offline uses the phone's own TTS; Auto SFX needs sound files the app does not have, so it is off offline; Mood BGM offline is one track the person picks, at a fixed low level; the Contact Sheet is saved with the system "save" (no share sheet) and the person attaches it in the Gemini chat by hand.
- Nothing was compiled or run on a phone; only GitHub Actions compiles and tests it. Not merged into main.

## TE-100: Original Recap server — read, put behind the one address, app matched to it (2026-12-07)
User attached `dramaflow_original_recap_backend_only.zip` (`original_recap_backend.py` v2.1.0 + its Colab notebook), kept byte for byte in `tools/original_recap/`.
| Part | Check | Phone-tested |
|---|---|---|
| Gateway `/orig/...` → port 8004 (prefix removed) | `tools/gateway/test_gateway.py` (3 passed locally) | **No** |
| All-in-one notebook: Cell 5i (packages + Nara Mini, optional) + Original Recap cell + `START_ORIGINAL` / `GEMINI_API_KEY` in the Launcher | `build_all_in_one_notebook.py --check`; the bash cells were run locally and the written file is identical to the source; the Launcher parses. Never run on a real Colab | **No** |
| App: `BackendLink.originalUrl` (`…/orig`), Backend URL follows it, Gemini key from Settings sent as `gemini_api_key`, YouTube link required online, master download falls back to `…/download/{job}_master` | `backend_link_test.dart`, `original_recap_test.dart` (fake server), `original_recap_studio_screen_test.dart` | **No** |
Findings from reading the server (checked against what the app assumed):
- `/status` field names match (`output_url`, `shorts_urls`, `thumbnail_urls` as paths, `error_message`, `status` queued/processing/completed/failed). Titles and thumbnail texts come only from `/analyze`; the app keeps those.
- The server ignores `sfx`, mood BGM and `motion_type`: Auto SFX and Mood BGM are shown off online with a plain note; zoom is offline-only.
- Without a Gemini key the server only splits the subtitles into scenes (no story): the app warns when Settings has no key.
- Online needs a YouTube link: the server cannot take a video from the phone, and subtitles alone raise an error there.
- The server cuts shorts as up to 3 single scenes; the app shows the first one.
- Settings status line still counts four servers (Recap to Recap and Original Recap are not in it). Nothing was run on a real Colab or phone.
## TE-101: Offline Burmese voice — Nara Mini v1 (ONNX) on the phone (2026-12-08)
User: the offline narration failed ("Burmese voice is not installed on this phone") in Recap to Recap and Original Recap Studio. Upgrade it to **Nara Mini v1 (`YeeNyunn/nara-mini-v1`) via `onnxruntime-android`**, downloaded on demand, no weights in the APK.
| Part | Check | Phone-tested |
|---|---|---|
| Burmese text → phoneme ids in **Dart** (`lib/core/nara/nara_frontend.dart`: normalize, syllables, G2P with the 85-word lexicon + 1219 mined rules, number words, `split_speech`, style row by token count) | `nara_frontend_test.dart` compares **every step** with what the real Python frontend produced for 16 sample texts (`test/fixtures/nara_golden.json`, written by `tools/nara/gen_nara_dart.py` from `third_party/nara-mini-v1`) | **No** |
| `NaraMiniModelManager`: files, LFS-pointer / size / voice.json checks, SHA-256 from the repo's `SHA256SUMS` (hashed natively), progress, cancel, error messages, remove | `nara_offline_test.dart` (fake network + temp folder) | **No** (the real download was never run; real file sizes unknown) |
| Routing `OfflineSpeech`: Nara first → phone TTS only if Nara is not downloaded (or fails) → clear "download it" error (`NaraDownloadNeededException`) | `nara_offline_test.dart` | **No** |
| Renderers: R2R (one voice) and Original (main + sidekick, Dual-Voice Banter offline with all four voices); the WAV goes to `<files>/audio/` like system-TTS files, so RenderEngine / `deleteFile` are unchanged | `nara_offline_test.dart` (R2R through a fake engine) | **No** |
| `NaraMiniTtsEngine.kt` on `MethodChannel("com.dramaflow.ai/nara_tts")`: `synthesizeToWav`, `sha256`, `release`; encoder → duration repeat → decoder, 24 kHz mono 16-bit WAV, 2 voices cached | Kotlin compiles on CI only; **no test** | **No** |
| UI: `NaraVoiceCard` (voice pickers, "Download Offline Burmese Voice (Nara Mini v1)", progress, Ready badge, cancel) in Original Step 3 and R2R offline; also shown next to a "no offline voice" error; Settings → About has the Apache-2.0 attribution | `nara_ui_test.dart` | **No** |
Decisions / honest limits:
- **Not phone-tested, never run with the real model.** The ONNX input/output names (`tokens`,`style` → `durations`,`prosody`,`text`; decoder `prosody`,`text`,`style`) come from `synthesize.py`; the user's Colab only had Git-LFS pointer files. The engine falls back to input/output position when a name differs, but a different tensor layout would fail at run time.
- **`synthesizeToWav` takes phoneme tokens, not raw text** (the G2P is in Dart so it can be tested on CI). `text` is passed along for messages only.
- **English words and romanised names are skipped offline** (the original needs misaki + eSpeak). Text with no Burmese gives a clear message.
- The Dart G2P is only as faithful as the golden samples show; unusual words may differ from the Python frontend.
- `speed` scales the predicted durations (÷ speed); the Python reference has no speed option, so this is untested.
- Model size is unknown until download (HEAD gives `x-linked-size`); the APK grows only by the onnxruntime library (about 15–20 MB per ABI, to be read from the CI APK). No resume of a broken download: it restarts.
- Third-party: `third_party/nara-mini-v1` (LICENSE, NOTICE, reference sources, Apache-2.0) — modification notice in `third_party/README.md` and the generated Dart files.
- Not merged into main.

## TE-102: small fixes after TE-100 / TE-101 (2026-12-09)
- **Settings → server status** now checks all six servers behind the one address (added Recap to Recap `/r2r/health` and Original Recap `/orig/health`; it counted four). `backend_link_test.dart` updated. CI-checked only.
- **Online Nara in the all-in-one Colab notebook (Cell 5i):** `git clone` of the Hugging Face repo gives Git-LFS pointer files (133 bytes), and the Original Recap server calls `synthesize.py --speaker "Ko Banyar"` while the real CLI is `--voice ko-banyar` (so it always fell back to Edge-TTS). Cell 5i now downloads with `huggingface_hub.snapshot_download` (checks the .onnx sizes) and puts a small wrapper in front of `synthesize.py` that turns `--speaker` into `--voice` (the original stays as `synthesize_orig.py`). `original_recap_backend.py` is NOT touched. The wrapper was run here against a fake script (argument mapping only). **Never run in Colab, never run with the real model.**
- The stand-alone `tools/original_recap/DramaFlow_Original_Recap_Colab.ipynb` got the same fix in its Cell 1 (only that cell's Nara lines changed; the backend cell still contains `original_recap_backend.py` unchanged). Same limits: wrapper argument mapping run against a fake script only.
- APK size (70.1 MB → 127.3 MB with onnxruntime for all ABIs) is accepted by the user; not changed.
