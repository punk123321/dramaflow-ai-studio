import os
import re
import json
import uuid
import time
import shutil
import asyncio
import subprocess
from pathlib import Path
from typing import List, Optional, Dict, Any

import nest_asyncio
from fastapi import FastAPI, HTTPException, BackgroundTasks
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field

nest_asyncio.apply()

try:
    import edge_tts
except ImportError:
    edge_tts = None

try:
    from google import genai
    from google.genai import types
except ImportError:
    genai = None

app = FastAPI(title="DramaFlow AI - Original-to-Recap Studio Backend", version="2.1.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

BASE_DIR = Path("./original_recap_workspace")
SOURCES_DIR = BASE_DIR / "sources"
JOBS_DIR = BASE_DIR / "jobs"
OUTPUTS_DIR = BASE_DIR / "outputs"
NARA_MINI_DIR = Path("/content/nara-mini-v1")

for d in [BASE_DIR, SOURCES_DIR, JOBS_DIR, OUTPUTS_DIR]:
    d.mkdir(parents=True, exist_ok=True)

JOBS: Dict[str, Dict[str, Any]] = {}

# Embedded 10 Master Storytelling Personas (Single-File Ready)
STORYTELLING_PERSONAS: Dict[str, Dict[str, str]] = {
    "comedy_roast": {
        "label": "ဟာသ + ခနဲ့ (Roast)",
        "prompt": (
            "You are a hilarious Burmese movie/drama roast storyteller. "
            "Use natural spoken Burmese (စကားပြောဟန်). Give characters funny, memorable Burmese nicknames "
            "(e.g., အချေမင်းသား, ဦးလေးကြီး, ဗီလိန်မျက်မှန်). Roast silly character decisions, "
            "insert witty punchlines, and keep the pacing fast and entertaining."
        ),
    },
    "teashop_buddy": {
        "label": "လက်ဖက်ရည်ဆိုင် ဘော်ဒါ",
        "prompt": (
            "You are telling a movie story to your close friend at a Myanmar teashop. "
            "Use casual, warm spoken Burmese (e.g., 'ဟေ့ကောင် မင်းသိလား...', 'အဲ့ဒီမှာ ဘာဖြစ်သွားလဲဆိုတော့...'). "
            "Make it feel like a lively, relatable conversation."
        ),
    },
    "gripping_story": {
        "label": "ဆွဲဆောင်မှုရှိ Storytelling",
        "prompt": (
            "You are a master Burmese cinematic storyteller. Start with a strong Cold Open Hook from a peak moment, "
            "then rewind to the beginning. Use curiosity gaps every few scenes ('ဒါပေမဲ့ သူတို့ မသိလိုက်တာက...') "
            "so viewers cannot click away."
        ),
    },
    "xianxia_epic": {
        "label": "သိုင်း / ဖန်တစီ (Epic)",
        "prompt": (
            "You are an epic Burmese Xianxia and Wuxia cultivation narrator. "
            "Build hype around realms, hidden masters, face-slapping revenge moments, and power-ups "
            "with dramatic, vivid Burmese phrasing."
        ),
    },
    "fight_hype": {
        "label": "အက်ရှင် / ပွဲကြေညာ",
        "prompt": (
            "You are a high-energy Burmese combat sports and action commentator. "
            "Deliver punchy play-by-play narration, emphasize heavy hits, counters, and turning points "
            "with adrenaline-pumping rhythm."
        ),
    },
    "suspense_thriller": {
        "label": "သည်းထိတ်ရင်ဖို (Thriller)",
        "prompt": (
            "You are a tense Burmese mystery and thriller narrator. "
            "Highlight hidden clues, psychological tension, betrayals, and shocking plot twists "
            "with a calm, gripping, suspenseful tone."
        ),
    },
    "emotional_drama": {
        "label": "အချစ် / ခံစားချက် (Drama)",
        "prompt": (
            "You are a heartfelt Burmese drama storyteller. "
            "Focus on deep emotions, sacrifices, romance, and bittersweet moments using warm, expressive Burmese."
        ),
    },
    "horror_dark": {
        "label": "သရဲ / ခြောက်ခြားဖွယ်",
        "prompt": (
            "You are a late-night Burmese horror storyteller. "
            "Use eerie pacing, unsettling details, and slow-burn dread to give viewers chills."
        ),
    },
    "genz_viral": {
        "label": "ခေတ်လူငယ် (Shorts/TikTok)",
        "prompt": (
            "You are a fast-paced Gen-Z Burmese viral recap creator. "
            "Use short punchy sentences, modern slang, instant hooks, and zero filler tailored for high retention."
        ),
    },
    "custom": {
        "label": "ကိုယ်ပိုင်စတိုင် (Custom)",
        "prompt": "Follow the user's custom storytelling instructions carefully in natural spoken Burmese.",
    },
}

DEFAULT_VOICES = {
    "edge_main_my": "my-MM-ThihaNeural",
    "edge_sidekick_my": "my-MM-NilarNeural",
    "edge_main_en": "en-US-AndrewNeural",
    "edge_sidekick_en": "en-US-AvaNeural",
    "nara_main": "Ko Banyar",
    "nara_sidekick": "Shoon",
}


class SeriesMemory(BaseModel):
    series_name: str = ""
    episode_number: int = 1
    character_nicknames: Dict[str, str] = Field(default_factory=dict)
    previous_summary: str = ""
    running_jokes: List[str] = Field(default_factory=list)


class OriginalSceneItem(BaseModel):
    id: int
    source_start: float
    source_end: float
    commentator_text: str
    speaker: str = Field(default="main", description="main | sidekick")
    mood: str = Field(default="epic", description="funny | tense | emotional | epic")
    sfx: Optional[str] = Field(default=None, description="record_scratch | vine_boom | dramatic_hit | whoosh | None")
    motion_type: str = Field(default="face_zoom_in", description="face_zoom_in | action_zoom_out | punch_zoom | none")
    is_hook: bool = False
    short_clip: bool = False


class OriginalAnalyzeRequest(BaseModel):
    source_video_path: Optional[str] = None
    youtube_url: Optional[str] = None
    srt_text: Optional[str] = None
    target_language: str = "my"
    style_id: str = "comedy_roast"
    custom_style_prompt: Optional[str] = None
    target_duration_minutes: int = 5
    enable_cold_open_hook: bool = True
    enable_dual_voice_banter: bool = False
    enable_vision_contact_sheet: bool = True
    series_memory: Optional[SeriesMemory] = None
    gemini_api_key: Optional[str] = None


class OriginalAnalyzeResponse(BaseModel):
    source_id: str
    video_title: str
    duration: float
    contact_sheet_url: Optional[str] = None
    viral_titles: List[str] = Field(default_factory=list)
    thumbnail_texts: List[str] = Field(default_factory=list)
    updated_series_memory: Optional[SeriesMemory] = None
    scenes: List[OriginalSceneItem]


class OriginalRenderRequest(BaseModel):
    source_id: str
    target_language: str = "my"
    tts_engine: str = Field(default="nara_mini", description="nara_mini | edge_tts")
    main_voice: Optional[str] = None
    sidekick_voice: Optional[str] = None
    speech_rate: str = "+5%"
    output_aspect: str = "16:9"
    burn_subtitles: bool = True
    blur_lower_third: bool = True
    enhance_color: bool = True
    generate_viral_shorts: bool = True
    generate_thumbnails: bool = True
    scenes: List[OriginalSceneItem]


def run_cmd(cmd: List[str], cwd: Optional[str] = None) -> str:
    proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, cwd=cwd)
    if proc.returncode != 0:
        raise RuntimeError(f"Command failed: {' '.join(cmd)}\nSTDERR: {proc.stderr[-1200:]}")
    return proc.stdout


def get_media_duration(file_path: Path) -> float:
    out = run_cmd([
        "ffprobe", "-v", "error",
        "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1",
        str(file_path)
    ])
    return float(out.strip())


def detect_myanmar_font_name() -> str:
    try:
        out = run_cmd(["fc-list", ":lang=my", "family"])
        for line in out.splitlines():
            fam = line.split(",")[0].strip()
            if fam:
                return fam
    except Exception:
        pass
    return "Noto Sans Myanmar"


def parse_srt_text(raw_text: str) -> List[Dict[str, Any]]:
    text = re.sub(r"WEBVTT.*?\n\n", "", raw_text, flags=re.DOTALL)
    text = re.sub(r"<[^>]+>", "", text)
    pattern = re.compile(
        r"(\d{2}:)?(\d{2}):(\d{2})[.,](\d{3})\s*-->\s*(\d{2}:)?(\d{2}):(\d{2})[.,](\d{3}).*?\n(.*?)(?=\n\s*\n|\Z)",
        re.DOTALL
    )
    segments = []
    for m in pattern.finditer(text):
        h1 = int(m.group(1)[:-1]) if m.group(1) else 0
        m1, s1, ms1 = int(m.group(2)), int(m.group(3)), int(m.group(4))
        h2 = int(m.group(5)[:-1]) if m.group(5) else 0
        m2, s2, ms2 = int(m.group(6)), int(m.group(7)), int(m.group(8))
        st = h1 * 3600 + m1 * 60 + s1 + ms1 / 1000.0
        en = h2 * 3600 + m2 * 60 + s2 + ms2 / 1000.0
        line = " ".join(m.group(9).strip().splitlines()).strip()
        if line and en > st:
            segments.append({"start": round(st, 2), "end": round(en, 2), "text": line})
    return segments


def generate_contact_sheet(video_path: Path, out_jpg: Path, duration: float, cols: int = 4, rows: int = 4) -> Optional[Path]:
    total_frames = cols * rows
    fps_val = max(0.01, total_frames / max(duration, 10.0))
    vf = (
        f"fps={fps_val:.5f},scale=320:180:force_original_aspect_ratio=decrease,"
        f"pad=320:180:(ow-iw)/2:(oh-ih)/2,"
        f"drawtext=text='%{{pts\\:hms}}':x=8:y=8:fontsize=18:fontcolor=white:box=1:boxcolor=black@0.65,"
        f"tile={cols}x{rows}"
    )
    try:
        run_cmd(["ffmpeg", "-y", "-i", str(video_path), "-vf", vf, "-frames:v", "1", str(out_jpg)])
        return out_jpg if out_jpg.exists() else None
    except Exception:
        return None


def prepare_source(req: OriginalAnalyzeRequest, source_id: str) -> Dict[str, Any]:
    work_dir = SOURCES_DIR / source_id
    work_dir.mkdir(parents=True, exist_ok=True)
    video_out = work_dir / "source.mp4"
    title = "Original Video"

    if req.source_video_path and Path(req.source_video_path).exists():
        shutil.copy2(req.source_video_path, video_out)
        title = Path(req.source_video_path).stem
    elif req.youtube_url:
        info_raw = run_cmd(["yt-dlp", "--dump-json", "--no-playlist", req.youtube_url])
        title = json.loads(info_raw.splitlines()[0]).get("title", "Original Video")
        run_cmd([
            "yt-dlp",
            "-f", "bestvideo[height<=1080][ext=mp4]+bestaudio[ext=m4a]/best[height<=1080][ext=mp4]/best",
            "--merge-output-format", "mp4",
            "--write-subs", "--write-auto-subs",
            "--sub-langs", "en.*,my.*,zh.*,ko.*,ja.*,th.*",
            "--sub-format", "vtt/srt",
            "-o", str(work_dir / "source.%(ext)s"),
            "--no-playlist",
            req.youtube_url
        ])
        if not video_out.exists():
            mp4s = list(work_dir.glob("source*.mp4"))
            if not mp4s:
                raise FileNotFoundError("Failed to download MP4.")
            mp4s[0].rename(video_out)
    else:
        raise ValueError("Provide either source_video_path or youtube_url.")

    duration = get_media_duration(video_out)

    transcript = []
    if req.srt_text:
        transcript = parse_srt_text(req.srt_text)
    else:
        sub_files = list(work_dir.glob("source*.vtt")) + list(work_dir.glob("source*.srt"))
        if sub_files:
            transcript = parse_srt_text(sub_files[0].read_text(encoding="utf-8", errors="ignore"))

    if not transcript:
        try:
            from faster_whisper import WhisperModel
            model = WhisperModel("base", device="auto", compute_type="int8")
            segs, _ = model.transcribe(str(video_out), beam_size=5)
            for s in segs:
                transcript.append({"start": round(s.start, 2), "end": round(s.end, 2), "text": s.text.strip()})
        except Exception:
            step = max(10.0, duration / 20.0)
            t = 0.0
            while t < duration:
                transcript.append({"start": round(t, 2), "end": round(min(duration, t + step), 2), "text": f"Scene at {int(t)}s"})
                t += step

    contact_sheet = None
    if req.enable_vision_contact_sheet:
        contact_sheet = generate_contact_sheet(video_out, work_dir / "contact_sheet.jpg", duration)

    meta = {
        "source_id": source_id,
        "title": title,
        "duration": duration,
        "video_path": str(video_out),
        "contact_sheet_path": str(contact_sheet) if contact_sheet else None,
        "transcript": transcript
    }
    (work_dir / "meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    return meta


def generate_storytelling_script(meta: Dict[str, Any], req: OriginalAnalyzeRequest) -> Dict[str, Any]:
    api_key = req.gemini_api_key or os.environ.get("GEMINI_API_KEY")
    persona_prompt = (
        req.custom_style_prompt
        if req.style_id == "custom" and req.custom_style_prompt
        else STORYTELLING_PERSONAS.get(req.style_id, STORYTELLING_PERSONAS["comedy_roast"])["prompt"]
    )
    target_scenes = max(8, min(60, req.target_duration_minutes * 5))
    duration = meta["duration"]
    memory_block = json.dumps(req.series_memory.model_dump(), ensure_ascii=False) if req.series_memory else "None"

    if genai and api_key:
        client = genai.Client(api_key=api_key)
        prompt_text = f"""
You are creating a viral Original-to-Recap video script for DramaFlow AI Studio.
Total Source Duration: {duration:.2f}s.
Target Recap Length: ~{req.target_duration_minutes} minutes (~{target_scenes} scenes).

PERSONA: {persona_prompt}
TARGET LANGUAGE: {req.target_language} (Use natural spoken Burmese if 'my')
COLD OPEN HOOK: {req.enable_cold_open_hook}
DUAL-VOICE BANTER: {req.enable_dual_voice_banter}
SERIES MEMORY / CHARACTER BIBLE: {memory_block}

RULES:
1. Pick the most engaging, funny, or dramatic scenes across 0..{duration:.2f}s. Skip boring filler.
2. If COLD OPEN HOOK is True, Scene 1 MUST be a dramatic/funny peak moment (`is_hook: true`), then Scene 2 starts the story.
3. Mark 2-3 peak/funniest scenes with `"short_clip": true` for 1-Click Viral Shorts Auto-Cut.
4. Assign `mood` (`funny` | `tense` | `emotional` | `epic`) and optional `sfx` (`record_scratch` | `vine_boom` | `dramatic_hit` | `whoosh` | null).
5. Generate 3 clickable `viral_titles` and 3 short `thumbnail_texts` in {req.target_language}.
6. Update `updated_series_memory` with any new character nicknames and a 2-sentence summary.

Return ONLY valid JSON:
{{
  "viral_titles": ["...", "...", "..."],
  "thumbnail_texts": ["...", "...", "..."],
  "updated_series_memory": {{
    "series_name": "...",
    "episode_number": 1,
    "character_nicknames": {{"Original Name": "Funny Nickname"}},
    "previous_summary": "...",
    "running_jokes": ["..."]
  }},
  "scenes": [
    {{
      "id": 1,
      "source_start": 450.0,
      "source_end": 460.0,
      "commentator_text": "...",
      "speaker": "main",
      "mood": "tense",
      "sfx": "dramatic_hit",
      "motion_type": "punch_zoom",
      "is_hook": true,
      "short_clip": true
    }}
  ]
}}

TRANSCRIPT:
{json.dumps(meta["transcript"][:250], ensure_ascii=False)}
"""
        contents: List[Any] = [prompt_text]
        cs_path = meta.get("contact_sheet_path")
        if cs_path and Path(cs_path).exists():
            contents.append(types.Part.from_bytes(data=Path(cs_path).read_bytes(), mime_type="image/jpeg"))

        response = client.models.generate_content(
            model="gemini-2.5-flash",
            contents=contents,
            config=types.GenerateContentConfig(
                response_mime_type="application/json",
                temperature=0.8,
            ),
        )
        return json.loads(response.text)

    transcript = meta["transcript"]
    chunk = max(1, len(transcript) // max(1, target_scenes))
    scenes = []
    for i in range(0, len(transcript), chunk):
        if len(scenes) >= target_scenes:
            break
        grp = transcript[i:i + chunk]
        st = grp[0]["start"]
        en = min(duration, max(st + 3.0, grp[-1]["end"]))
        idx = len(scenes) + 1
        scenes.append({
            "id": idx,
            "source_start": round(st, 2),
            "source_end": round(en, 2),
            "commentator_text": " ".join(x["text"] for x in grp),
            "speaker": "sidekick" if (req.enable_dual_voice_banter and idx % 3 == 0) else "main",
            "mood": "funny" if idx % 2 == 0 else "epic",
            "sfx": "dramatic_hit" if idx == 1 else None,
            "motion_type": "punch_zoom" if idx == 1 else "face_zoom_in",
            "is_hook": idx == 1 and req.enable_cold_open_hook,
            "short_clip": idx <= 2
        })
    return {
        "viral_titles": [meta["title"]],
        "thumbnail_texts": ["MUST WATCH"],
        "updated_series_memory": req.series_memory.model_dump() if req.series_memory else None,
        "scenes": scenes
    }


async def synthesize_voice(text: str, out_audio: Path, engine: str, voice_name: str, rate: str) -> float:
    if engine == "nara_mini":
        nara_script = NARA_MINI_DIR / "synthesize.py"
        if nara_script.exists():
            wav_tmp = out_audio.with_suffix(".wav")
            try:
                run_cmd(
                    ["python", str(nara_script), "--text", text, "--speaker", voice_name, "--output", str(wav_tmp)],
                    cwd=str(NARA_MINI_DIR)
                )
                if wav_tmp.exists():
                    run_cmd(["ffmpeg", "-y", "-i", str(wav_tmp), "-c:a", "libmp3lame", "-b:a", "192k", str(out_audio)])
                    return get_media_duration(out_audio)
            except Exception as e:
                print(f"[Nara Mini fallback -> Edge-TTS] {e}")
        voice_name = DEFAULT_VOICES["edge_main_my"]

    if edge_tts is None:
        raise RuntimeError("edge-tts is not installed.")
    comm = edge_tts.Communicate(text=text, voice=voice_name, rate=rate)
    await comm.save(str(out_audio))
    return get_media_duration(out_audio)


def format_ass_time(seconds: float) -> str:
    h = int(seconds // 3600)
    m = int((seconds % 3600) // 60)
    s = int(seconds % 60)
    cs = int(round((seconds - int(seconds)) * 100))
    return f"{h}:{m:02d}:{s:02d}.{cs:02d}"


def build_ass_subtitle(sub_entries: List[Dict[str, Any]], ass_path: Path, width: int, height: int):
    font_name = detect_myanmar_font_name()
    font_size = 44 if height >= 1080 else 34
    margin_v = 140 if height > width else 55
    header = f"""[Script Info]
ScriptType: v4.00+
PlayResX: {width}
PlayResY: {height}
WrapStyle: 1

[V4+ Styles]
Format: Name, Fontname, Size, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,{font_name},{font_size},&H00FFFFFF,&H0000FFFF,&H00101010,&H80000000,1,0,0,0,100,100,0,0,1,3,1,2,40,40,{margin_v},1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
"""
    lines = [header]
    for e in sub_entries:
        clean_txt = e["text"].replace("\n", "\\N")
        lines.append(f"Dialogue: 0,{format_ass_time(e['start'])},{format_ass_time(e['end'])},Default,,0,0,0,,{clean_txt}")
    ass_path.write_text("\n".join(lines), encoding="utf-8")


async def execute_original_render(job_id: str, req: OriginalRenderRequest):
    job_dir = JOBS_DIR / job_id
    job_dir.mkdir(parents=True, exist_ok=True)
    try:
        JOBS[job_id]["status"] = "processing"
        JOBS[job_id]["progress"] = 5
        JOBS[job_id]["step"] = "Preparing source video..."

        source_video = SOURCES_DIR / req.source_id / "source.mp4"
        if not source_video.exists():
            raise FileNotFoundError(f"Source not found: {req.source_id}")

        target_w, target_h = (1080, 1920) if req.output_aspect == "9:16" else (1280, 720)
        fps = 30
        main_v = req.main_voice or (DEFAULT_VOICES["nara_main"] if req.tts_engine == "nara_mini" else DEFAULT_VOICES["edge_main_my"])
        side_v = req.sidekick_voice or (DEFAULT_VOICES["nara_sidekick"] if req.tts_engine == "nara_mini" else DEFAULT_VOICES["edge_sidekick_my"])

        segment_files: List[Path] = []
        short_candidates: List[Path] = []
        sub_entries: List[Dict[str, Any]] = []
        cursor = 0.0
        total = len(req.scenes)

        for idx, scene in enumerate(req.scenes, start=1):
            JOBS[job_id]["step"] = f"Rendering scene {idx}/{total} ({scene.speaker})..."
            JOBS[job_id]["progress"] = 10 + int((idx - 1) / max(1, total) * 65)

            raw_dur = max(1.0, scene.source_end - scene.source_start)
            tts_path = job_dir / f"voice_{idx:03d}.mp3"
            seg_out = job_dir / f"seg_{idx:03d}.mp4"
            chosen_voice = side_v if scene.speaker == "sidekick" else main_v

            voice_dur = await synthesize_voice(scene.commentator_text, tts_path, req.tts_engine, chosen_voice, req.speech_rate)
            target_dur = max(1.2, voice_dur + 0.25)
            speed_factor = max(0.70, min(1.45, raw_dur / target_dur))
            eff_dur = raw_dur / speed_factor

            vf = f"setpts={1.0 / speed_factor:.5f}*PTS,scale={target_w}:{target_h}:force_original_aspect_ratio=increase,crop={target_w}:{target_h},fps={fps},format=yuv420p"
            run_cmd([
                "ffmpeg", "-y",
                "-ss", f"{scene.source_start:.3f}",
                "-t", f"{raw_dur:.3f}",
                "-i", str(source_video),
                "-i", str(tts_path),
                "-vf", vf,
                "-af", f"apad=whole_dur={eff_dur:.3f}",
                "-map", "0:v:0", "-map", "1:a:0",
                "-c:v", "libx264", "-preset", "veryfast", "-crf", "22",
                "-c:a", "aac", "-b:a", "192k", "-ar", "44100",
                "-t", f"{eff_dur:.3f}",
                str(seg_out)
            ])
            segment_files.append(seg_out)
            if scene.short_clip:
                short_candidates.append(seg_out)
            sub_entries.append({"start": cursor, "end": cursor + eff_dur, "text": scene.commentator_text})
            cursor += eff_dur

        JOBS[job_id]["step"] = "Mastering video, subtitles & -14 LUFS audio..."
        JOBS[job_id]["progress"] = 80

        concat_list = job_dir / "concat.txt"
        concat_list.write_text("\n".join(f"file '{p.resolve()}'" for p in segment_files), encoding="utf-8")
        merged_mp4 = job_dir / "merged.mp4"
        run_cmd(["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(concat_list), "-c", "copy", str(merged_mp4)])

        final_mp4 = OUTPUTS_DIR / f"{job_id}_master.mp4"
        v_filters = []
        v_label = "0:v"
        if req.enhance_color:
            v_filters.append(f"[{v_label}]eq=contrast=1.05:saturation=1.08:gamma=1.02[v_eq]")
            v_label = "v_eq"
        if req.blur_lower_third:
            v_filters.append(
                f"[{v_label}]split[vb][vs];[vs]crop=iw:ih*0.14:0:ih*0.86,boxblur=14:2[vbl];[vb][vbl]overlay=0:H-h[v_mask]"
            )
            v_label = "v_mask"
        if req.burn_subtitles and sub_entries:
            ass_path = job_dir / "subtitles.ass"
            build_ass_subtitle(sub_entries, ass_path, target_w, target_h)
            esc_ass = str(ass_path.resolve()).replace("\\", "/").replace(":", "\\:")
            v_filters.append(f"[{v_label}]ass='{esc_ass}'[v_sub]")
            v_label = "v_sub"

        v_filters.append("[0:a]loudnorm=I=-14:TP=-1.5:LRA=11[a_out]")
        run_cmd([
            "ffmpeg", "-y", "-i", str(merged_mp4),
            "-filter_complex", ";".join(v_filters),
            "-map", f"[{v_label}]", "-map", "[a_out]",
            "-c:v", "libx264", "-preset", "veryfast", "-crf", "21",
            "-c:a", "aac", "-b:a", "192k", "-ar", "44100",
            str(final_mp4)
        ])

        shorts_urls = []
        if req.generate_viral_shorts and short_candidates:
            JOBS[job_id]["step"] = "Auto-cutting 9:16 Viral Shorts..."
            JOBS[job_id]["progress"] = 90
            for s_idx, sc in enumerate(short_candidates[:3], start=1):
                short_out = OUTPUTS_DIR / f"{job_id}_short_{s_idx}.mp4"
                run_cmd([
                    "ffmpeg", "-y", "-i", str(sc),
                    "-vf", "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,format=yuv420p",
                    "-c:v", "libx264", "-preset", "veryfast", "-crf", "22",
                    "-c:a", "aac", "-b:a", "192k",
                    str(short_out)
                ])
                shorts_urls.append(f"/api/original-recap/download/{job_id}_short_{s_idx}")

        thumb_urls = []
        if req.generate_thumbnails and req.scenes:
            JOBS[job_id]["step"] = "Extracting HD Thumbnails..."
            JOBS[job_id]["progress"] = 95
            for t_idx, sc in enumerate(req.scenes[:3], start=1):
                thumb_out = OUTPUTS_DIR / f"{job_id}_thumb_{t_idx}.jpg"
                mid_t = (sc.source_start + sc.source_end) / 2.0
                run_cmd(["ffmpeg", "-y", "-ss", f"{mid_t:.2f}", "-i", str(source_video), "-frames:v", "1", "-q:v", "2", str(thumb_out)])
                thumb_urls.append(f"/api/original-recap/thumbnail/{job_id}_thumb_{t_idx}")

        JOBS[job_id]["status"] = "completed"
        JOBS[job_id]["progress"] = 100
        JOBS[job_id]["step"] = "Done"
        JOBS[job_id]["output_url"] = f"/api/original-recap/download/{job_id}_master"
        JOBS[job_id]["shorts_urls"] = shorts_urls
        JOBS[job_id]["thumbnail_urls"] = thumb_urls

    except Exception as exc:
        JOBS[job_id]["status"] = "failed"
        JOBS[job_id]["step"] = "Error"
        JOBS[job_id]["error_message"] = str(exc)


@app.get("/health")
def health():
    nara_ready = (NARA_MINI_DIR / "synthesize.py").exists()
    return {
        "status": "ok",
        "service": "DramaFlow Original-to-Recap Studio Backend",
        "version": "2.1.0",
        "nara_mini_ready": nara_ready
    }


@app.get("/api/original-recap/personas")
def list_personas():
    return STORYTELLING_PERSONAS


@app.post("/api/original-recap/analyze", response_model=OriginalAnalyzeResponse)
def analyze_original(req: OriginalAnalyzeRequest):
    source_id = uuid.uuid4().hex[:12]
    try:
        meta = prepare_source(req, source_id)
        plan = generate_storytelling_script(meta, req)
        scenes = [OriginalSceneItem(**s) for s in plan.get("scenes", [])]
        mem = SeriesMemory(**plan["updated_series_memory"]) if plan.get("updated_series_memory") else None
        return OriginalAnalyzeResponse(
            source_id=source_id,
            video_title=meta["title"],
            duration=meta["duration"],
            contact_sheet_url=f"/api/original-recap/contact-sheet/{source_id}" if meta.get("contact_sheet_path") else None,
            viral_titles=plan.get("viral_titles", []),
            thumbnail_texts=plan.get("thumbnail_texts", []),
            updated_series_memory=mem,
            scenes=scenes
        )
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/original-recap/render")
async def render_original(req: OriginalRenderRequest, background_tasks: BackgroundTasks):
    if not req.scenes:
        raise HTTPException(status_code=400, detail="Scenes cannot be empty.")
    job_id = f"orig_{uuid.uuid4().hex[:10]}"
    JOBS[job_id] = {
        "job_id": job_id,
        "status": "queued",
        "progress": 0,
        "step": "Queued",
        "output_url": None,
        "shorts_urls": [],
        "thumbnail_urls": [],
        "error_message": None
    }
    background_tasks.add_task(execute_original_render, job_id, req)
    return {"job_id": job_id, "status": "queued"}


@app.get("/api/original-recap/status/{job_id}")
def status_original(job_id: str):
    if job_id not in JOBS:
        raise HTTPException(status_code=404, detail="Job not found.")
    return JOBS[job_id]


@app.get("/api/original-recap/download/{file_stem}")
def download_video(file_stem: str):
    p = OUTPUTS_DIR / f"{file_stem}.mp4"
    if not p.exists():
        raise HTTPException(status_code=404, detail="Video not found.")
    return FileResponse(str(p), media_type="video/mp4", filename=f"dramaflow_{file_stem}.mp4")


@app.get("/api/original-recap/thumbnail/{file_stem}")
def get_thumbnail(file_stem: str):
    p = OUTPUTS_DIR / f"{file_stem}.jpg"
    if not p.exists():
        raise HTTPException(status_code=404, detail="Thumbnail not found.")
    return FileResponse(str(p), media_type="image/jpeg")


@app.get("/api/original-recap/contact-sheet/{source_id}")
def get_contact_sheet(source_id: str):
    p = SOURCES_DIR / source_id / "contact_sheet.jpg"
    if not p.exists():
        raise HTTPException(status_code=404, detail="Contact sheet not found.")
    return FileResponse(str(p), media_type="image/jpeg")
