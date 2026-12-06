import os
import re
import json
import uuid
import time
import shutil
import base64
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

app = FastAPI(title="DramaFlow AI - Recap to Recap Backend (Colab Ready)", version="1.2.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

BASE_DIR = Path("./recap_workspace")
SOURCES_DIR = BASE_DIR / "sources"
JOBS_DIR = BASE_DIR / "jobs"
OUTPUTS_DIR = BASE_DIR / "outputs"

for d in [BASE_DIR, SOURCES_DIR, JOBS_DIR, OUTPUTS_DIR]:
    d.mkdir(parents=True, exist_ok=True)

JOBS: Dict[str, Dict[str, Any]] = {}

COMMENTATOR_STYLES = {
    "fight_sports": (
        "You are an energetic combat sports and action commentator. "
        "Deliver punchy, exciting play-by-play analysis, highlight key strikes, turning points, "
        "and build adrenaline with vivid, natural spoken commentary."
    ),
    "movie_drama": (
        "You are an engaging movie and drama recap storyteller. "
        "Focus on emotional tension, character motives, plot twists, and suspenseful pacing "
        "that keeps viewers hooked from scene to scene."
    ),
    "news_analyst": (
        "You are a sharp, authoritative documentary and news analyst. "
        "Break down events clearly, explain cause-and-effect logically, and maintain a crisp, "
        "credible broadcast tone."
    ),
    "hype_shorts": (
        "You are a high-retention viral short-form creator. "
        "Use fast pacing, curiosity gaps, bold reactions, and concise sentences tailored for "
        "YouTube Shorts, Reels, and TikTok."
    ),
    "custom": "Follow the user's custom commentator instructions carefully."
}

DEFAULT_VOICES = {
    "my": "my-MM-NilarNeural",
    "en": "en-US-AndrewNeural",
    "th": "th-TH-PremwadeeNeural",
    "ja": "ja-JP-KeitaNeural",
    "ko": "ko-KR-InJoonNeural",
    "zh": "zh-CN-YunxiNeural",
}


class SceneItem(BaseModel):
    id: int
    source_start: float = Field(..., description="Start time in seconds")
    source_end: float = Field(..., description="End time in seconds")
    commentator_text: str
    motion_type: str = Field(
        default="face_zoom_in",
        description="face_zoom_in | action_zoom_out | punch_zoom | none"
    )
    mirror_frame: bool = True
    is_hook: bool = False
    custom_audio_base64: Optional[str] = None


class AnalyzeRequest(BaseModel):
    youtube_url: str
    target_language: str = "my"
    commentator_style: str = "fight_sports"
    custom_style_prompt: Optional[str] = None
    enable_hook: bool = True
    motion_preset: str = "smart_mix"
    framing_mode: str = "alternate"  # all | none | alternate
    max_scenes: int = 10
    gemini_api_key: Optional[str] = None


class AnalyzeResponse(BaseModel):
    source_id: str
    video_title: str
    duration: float
    target_language: str
    commentator_style: str
    scenes: List[SceneItem]


class RenderRequest(BaseModel):
    source_id: str
    target_language: str = "my"
    voice_name: Optional[str] = None
    speech_rate: str = "+5%"
    burn_subtitles: bool = True
    output_aspect: str = "16:9"  # "16:9" or "9:16"
    use_custom_audio: bool = False

    # Visual Polish & Audio Mastering
    blur_lower_third: bool = True
    enhance_color: bool = True

    # Auto BGM Ducking
    bgm_path: Optional[str] = None
    bgm_base64: Optional[str] = None
    bgm_volume: float = 0.28
    enable_bgm_ducking: bool = True

    scenes: List[SceneItem]


def run_cmd(cmd: List[str]) -> str:
    proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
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


def parse_vtt_or_srt(sub_path: Path) -> List[Dict[str, Any]]:
    text = sub_path.read_text(encoding="utf-8", errors="ignore")
    text = re.sub(r"WEBVTT.*?\n\n", "", text, flags=re.DOTALL)
    text = re.sub(r"<[^>]+>", "", text)

    pattern = re.compile(
        r"(\d{2}:)?(\d{2}):(\d{2})[.,](\d{3})\s*-->\s*(\d{2}:)?(\d{2}):(\d{2})[.,](\d{3}).*?\n(.*?)(?=\n\s*\n|\Z)",
        re.DOTALL
    )
    segments = []
    for match in pattern.finditer(text):
        h1 = int(match.group(1)[:-1]) if match.group(1) else 0
        m1, s1, ms1 = int(match.group(2)), int(match.group(3)), int(match.group(4))
        h2 = int(match.group(5)[:-1]) if match.group(5) else 0
        m2, s2, ms2 = int(match.group(6)), int(match.group(7)), int(match.group(8))

        start = h1 * 3600 + m1 * 60 + s1 + ms1 / 1000.0
        end = h2 * 3600 + m2 * 60 + s2 + ms2 / 1000.0
        line = " ".join(match.group(9).strip().splitlines()).strip()

        if line and end > start:
            if segments and segments[-1]["text"] == line:
                segments[-1]["end"] = end
            else:
                segments.append({"start": round(start, 2), "end": round(end, 2), "text": line})
    return segments


def download_youtube_source(youtube_url: str, source_id: str) -> Dict[str, Any]:
    work_dir = SOURCES_DIR / source_id
    work_dir.mkdir(parents=True, exist_ok=True)
    video_out = work_dir / "source.mp4"

    info_raw = run_cmd(["yt-dlp", "--dump-json", "--no-playlist", youtube_url])
    info = json.loads(info_raw.splitlines()[0])
    title = info.get("title", "Untitled Recap")

    try:
        run_cmd([
            "yt-dlp",
            "-f", "bestvideo[height<=1080][ext=mp4]+bestaudio[ext=m4a]/best[height<=1080][ext=mp4]/best",
            "--merge-output-format", "mp4",
            "--write-subs", "--write-auto-subs",
            "--sub-langs", "en.*,my.*,th.*,ja.*,ko.*,zh.*",
            "--sub-format", "vtt/srt",
            "-o", str(work_dir / "source.%(ext)s"),
            "--no-playlist",
            youtube_url
        ])
    except RuntimeError:
        run_cmd([
            "yt-dlp",
            "-f", "best[ext=mp4]/best",
            "-o", str(work_dir / "source.mp4"),
            "--no-playlist",
            youtube_url
        ])

    if not video_out.exists():
        mp4s = list(work_dir.glob("source*.mp4"))
        if not mp4s:
            raise FileNotFoundError("Failed to download MP4 from YouTube URL.")
        mp4s[0].rename(video_out)

    duration = get_media_duration(video_out)
    sub_files = list(work_dir.glob("source*.vtt")) + list(work_dir.glob("source*.srt"))
    transcript = parse_vtt_or_srt(sub_files[0]) if sub_files else []

    if not transcript:
        try:
            from faster_whisper import WhisperModel
            model = WhisperModel("base", device="auto", compute_type="int8")
            segs, _ = model.transcribe(str(video_out), beam_size=5)
            for s in segs:
                transcript.append({
                    "start": round(s.start, 2),
                    "end": round(s.end, 2),
                    "text": s.text.strip()
                })
        except Exception:
            step = max(6.0, duration / 10.0)
            curr = 0.0
            while curr < duration:
                end_t = min(duration, curr + step)
                transcript.append({
                    "start": round(curr, 2),
                    "end": round(end_t, 2),
                    "text": f"Scene from {round(curr, 1)}s to {round(end_t, 1)}s."
                })
                curr = end_t

    meta = {
        "source_id": source_id,
        "title": title,
        "duration": duration,
        "video_path": str(video_out),
        "transcript": transcript
    }
    (work_dir / "meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    return meta


def generate_commentator_plan(
    transcript: List[Dict[str, Any]],
    duration: float,
    req: AnalyzeRequest
) -> List[SceneItem]:
    api_key = req.gemini_api_key or os.environ.get("GEMINI_API_KEY")
    style_desc = (
        req.custom_style_prompt
        if req.commentator_style == "custom" and req.custom_style_prompt
        else COMMENTATOR_STYLES.get(req.commentator_style, COMMENTATOR_STYLES["fight_sports"])
    )

    lang_label = {
        "my": "Burmese (Unicode, natural spoken commentary style)",
        "en": "English",
        "th": "Thai",
        "ja": "Japanese",
        "ko": "Korean",
        "zh": "Chinese"
    }.get(req.target_language, req.target_language)

    if genai and api_key:
        client = genai.Client(api_key=api_key)
        prompt = f"""
Create a fresh "Recap to Recap" video script from this timestamped transcript.
Total Video Duration: {duration:.2f} seconds.

TARGET LANGUAGE: {lang_label}
COMMENTATOR PERSONA: {style_desc}
ENABLE HOOK: {req.enable_hook}
MAX SCENES: {req.max_scenes}

RULES:
1. Group transcript into {req.max_scenes} or fewer dynamic scenes (each 4 to 14 seconds within 0..{duration:.2f}).
2. Rewrite narration in {lang_label} using the Commentator Persona.
3. If ENABLE HOOK is True, make Scene 1 a punchy HOOK (`is_hook: true`) from a dramatic moment in the video, followed by the recap scenes (`is_hook: false`).
4. Assign `motion_type`: `"face_zoom_in"`, `"action_zoom_out"`, `"punch_zoom"`, or `"none"`.
5. Assign `mirror_frame` boolean according to framing_mode="{req.framing_mode}".

Return ONLY valid JSON:
{{
  "scenes": [
    {{
      "id": 1,
      "source_start": 45.0,
      "source_end": 51.5,
      "commentator_text": "...",
      "motion_type": "punch_zoom",
      "mirror_frame": true,
      "is_hook": true
    }}
  ]
}}

TRANSCRIPT:
{json.dumps(transcript[:120], ensure_ascii=False)}
"""
        response = client.models.generate_content(
            model="gemini-2.5-flash",
            contents=prompt,
            config=types.GenerateContentConfig(
                response_mime_type="application/json",
                temperature=0.7,
            ),
        )
        parsed = json.loads(response.text)
        raw_scenes = parsed.get("scenes", [])
        scenes: List[SceneItem] = []
        for idx, s in enumerate(raw_scenes, start=1):
            st = max(0.0, min(float(s["source_start"]), max(0.0, duration - 0.5)))
            en = max(st + 1.0, min(float(s["source_end"]), duration))
            mirror_val = (
                True if req.framing_mode == "all"
                else False if req.framing_mode == "none"
                else (idx % 2 == 1)
            )
            scenes.append(SceneItem(
                id=idx,
                source_start=round(st, 2),
                source_end=round(en, 2),
                commentator_text=s["commentator_text"].strip(),
                motion_type=s.get("motion_type", "face_zoom_in"),
                mirror_frame=mirror_val,
                is_hook=bool(s.get("is_hook", idx == 1 and req.enable_hook))
            ))
        if scenes:
            return scenes

    chunk_size = max(1, len(transcript) // max(1, req.max_scenes))
    scenes = []
    for i in range(0, len(transcript), chunk_size):
        if len(scenes) >= req.max_scenes:
            break
        group = transcript[i:i + chunk_size]
        st = group[0]["start"]
        en = min(duration, max(st + 2.0, group[-1]["end"]))
        combined_text = " ".join(x["text"] for x in group)
        idx = len(scenes) + 1
        motion = (
            "punch_zoom" if idx == 1 and req.enable_hook
            else ("face_zoom_in" if idx % 2 == 1 else "action_zoom_out")
        )
        mirror_val = (
            True if req.framing_mode == "all"
            else False if req.framing_mode == "none"
            else (idx % 2 == 1)
        )
        scenes.append(SceneItem(
            id=idx,
            source_start=round(st, 2),
            source_end=round(en, 2),
            commentator_text=combined_text,
            motion_type=motion,
            mirror_frame=mirror_val,
            is_hook=(idx == 1 and req.enable_hook)
        ))
    return scenes


async def synthesize_tts(text: str, out_audio: Path, voice: str, rate: str) -> float:
    if edge_tts is None:
        raise RuntimeError("edge-tts is not installed. Run: pip install -U edge-tts")
    communicate = edge_tts.Communicate(text=text, voice=voice, rate=rate)
    if hasattr(communicate, "save"):
        await communicate.save(str(out_audio))
    else:
        communicate.save_sync(str(out_audio))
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
    for entry in sub_entries:
        st = format_ass_time(entry["start"])
        en = format_ass_time(entry["end"])
        clean_txt = entry["text"].replace("\n", "\\N")
        lines.append(f"Dialogue: 0,{st},{en},Default,,0,0,0,,{clean_txt}")
    ass_path.write_text("\n".join(lines), encoding="utf-8")


def build_motion_vf(
    motion_type: str,
    mirror_frame: bool,
    target_w: int,
    target_h: int,
    fps: int,
    clip_frames: int,
    speed_factor: float
) -> str:
    filters = []
    if abs(speed_factor - 1.0) > 0.01:
        filters.append(f"setpts={1.0 / speed_factor:.5f}*PTS")
    if mirror_frame:
        filters.append("hflip")

    filters.append(
        f"scale={int(target_w * 1.06)}:{int(target_h * 1.06)}:force_original_aspect_ratio=increase,"
        f"crop={target_w}:{target_h}"
    )

    frames = max(1, clip_frames)
    if motion_type == "face_zoom_in":
        filters.append(
            f"zoompan=z='min(zoom+0.0012,1.22)':"
            f"x='iw/2-(iw/zoom/2)':"
            f"y='ih*0.38-(ih/zoom*0.38)':"
            f"d={frames}:s={target_w}x{target_h}:fps={fps}"
        )
    elif motion_type == "action_zoom_out":
        filters.append(
            f"zoompan=z='max(1.22-0.0015*on,1.0)':"
            f"x='iw/2-(iw/zoom/2)':"
            f"y='ih/2-(ih/zoom/2)':"
            f"d={frames}:s={target_w}x{target_h}:fps={fps}"
        )
    elif motion_type == "punch_zoom":
        filters.append(
            f"zoompan=z='min(1.08+0.0025*on,1.28)':"
            f"x='iw/2-(iw/zoom/2)':"
            f"y='ih*0.42-(ih/zoom*0.42)':"
            f"d={frames}:s={target_w}x{target_h}:fps={fps}"
        )
    else:
        filters.append(f"fps={fps}")

    filters.append("format=yuv420p")
    return ",".join(filters)


def finalize_master_video(
    merged_mp4: Path,
    final_mp4: Path,
    job_dir: Path,
    req: RenderRequest,
    sub_entries: List[Dict[str, Any]],
    target_w: int,
    target_h: int,
):
    inputs = ["-i", str(merged_mp4)]
    filter_parts = []
    v_label = "0:v"

    if req.enhance_color:
        filter_parts.append(f"[{v_label}]eq=contrast=1.05:saturation=1.08:gamma=1.02[v_graded]")
        v_label = "v_graded"

    if req.blur_lower_third:
        filter_parts.append(
            f"[{v_label}]split[v_base][v_sub];"
            f"[v_sub]crop=iw:ih*0.14:0:ih*0.86,boxblur=14:2[v_blur];"
            f"[v_base][v_blur]overlay=0:H-h[v_masked]"
        )
        v_label = "v_masked"

    if req.burn_subtitles and sub_entries:
        ass_path = job_dir / "subtitles.ass"
        build_ass_subtitle(sub_entries, ass_path, target_w, target_h)
        escaped_ass = str(ass_path.resolve()).replace("\\", "/").replace(":", "\\:")
        filter_parts.append(f"[{v_label}]ass='{escaped_ass}'[v_out]")
        v_label = "v_out"

    bgm_file: Optional[Path] = None
    if req.bgm_base64:
        bgm_file = job_dir / "bgm_input.mp3"
        bgm_file.write_bytes(base64.b64decode(req.bgm_base64))
    elif req.bgm_path and Path(req.bgm_path).exists():
        bgm_file = Path(req.bgm_path)

    if bgm_file and bgm_file.exists():
        inputs.extend(["-stream_loop", "-1", "-i", str(bgm_file)])
        if req.enable_bgm_ducking:
            filter_parts.append(
                f"[0:a]asplit=2[voice_main][voice_sc];"
                f"[1:a]volume={req.bgm_volume:.2f}[bgm_vol];"
                f"[bgm_vol][voice_sc]sidechaincompress=threshold=0.03:ratio=6:attack=30:release=400[bgm_ducked];"
                f"[voice_main][bgm_ducked]amix=inputs=2:duration=first:dropout_transition=2,"
                f"loudnorm=I=-14:TP=-1.5:LRA=11[a_out]"
            )
        else:
            filter_parts.append(
                f"[1:a]volume={req.bgm_volume:.2f}[bgm_vol];"
                f"[0:a][bgm_vol]amix=inputs=2:duration=first:dropout_transition=2,"
                f"loudnorm=I=-14:TP=-1.5:LRA=11[a_out]"
            )
        a_label = "a_out"
    else:
        filter_parts.append("[0:a]loudnorm=I=-14:TP=-1.5:LRA=11[a_out]")
        a_label = "a_out"

    cmd = ["ffmpeg", "-y"] + inputs + [
        "-filter_complex", ";".join(filter_parts),
        "-map", f"[{v_label}]",
        "-map", f"[{a_label}]",
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "21",
        "-c:a", "aac", "-b:a", "192k", "-ar", "44100",
        "-shortest",
        str(final_mp4)
    ]
    run_cmd(cmd)


async def execute_render_job(job_id: str, req: RenderRequest):
    job_dir = JOBS_DIR / job_id
    job_dir.mkdir(parents=True, exist_ok=True)

    try:
        JOBS[job_id]["status"] = "processing"
        JOBS[job_id]["progress"] = 5
        JOBS[job_id]["step"] = "Loading source video..."

        source_video = SOURCES_DIR / req.source_id / "source.mp4"
        if not source_video.exists():
            raise FileNotFoundError(f"Source video not found for source_id={req.source_id}")

        voice = req.voice_name or DEFAULT_VOICES.get(req.target_language, "en-US-AndrewNeural")
        target_w, target_h = (1080, 1920) if req.output_aspect == "9:16" else (1280, 720)
        fps = 30

        segment_files: List[Path] = []
        sub_entries: List[Dict[str, Any]] = []
        timeline_cursor = 0.0
        total_scenes = len(req.scenes)

        for idx, scene in enumerate(req.scenes, start=1):
            JOBS[job_id]["step"] = f"Processing scene {idx}/{total_scenes}..."
            JOBS[job_id]["progress"] = 10 + int((idx - 1) / max(1, total_scenes) * 70)

            raw_clip_dur = max(1.0, scene.source_end - scene.source_start)
            tts_path = job_dir / f"voice_{idx:03d}.mp3"
            seg_out = job_dir / f"seg_{idx:03d}.mp4"

            if req.use_custom_audio and scene.custom_audio_base64:
                tts_path.write_bytes(base64.b64decode(scene.custom_audio_base64))
                voice_dur = get_media_duration(tts_path)
            else:
                voice_dur = await synthesize_tts(scene.commentator_text, tts_path, voice, req.speech_rate)

            target_dur = max(1.2, voice_dur + 0.25)
            speed_factor = max(0.65, min(1.50, raw_clip_dur / target_dur))
            effective_dur = raw_clip_dur / speed_factor
            clip_frames = int(round(effective_dur * fps))

            vf_string = build_motion_vf(
                motion_type=scene.motion_type,
                mirror_frame=scene.mirror_frame,
                target_w=target_w,
                target_h=target_h,
                fps=fps,
                clip_frames=clip_frames,
                speed_factor=speed_factor
            )

            run_cmd([
                "ffmpeg", "-y",
                "-ss", f"{scene.source_start:.3f}",
                "-t", f"{raw_clip_dur:.3f}",
                "-i", str(source_video),
                "-i", str(tts_path),
                "-vf", vf_string,
                "-af", f"apad=whole_dur={effective_dur:.3f}",
                "-map", "0:v:0",
                "-map", "1:a:0",
                "-c:v", "libx264", "-preset", "veryfast", "-crf", "22",
                "-c:a", "aac", "-b:a", "192k", "-ar", "44100",
                "-t", f"{effective_dur:.3f}",
                str(seg_out)
            ])

            segment_files.append(seg_out)
            sub_entries.append({
                "start": timeline_cursor,
                "end": timeline_cursor + effective_dur,
                "text": scene.commentator_text
            })
            timeline_cursor += effective_dur

        JOBS[job_id]["step"] = "Applying visual polish, audio mastering & subtitles..."
        JOBS[job_id]["progress"] = 85

        concat_list = job_dir / "concat.txt"
        concat_list.write_text(
            "\n".join(f"file '{p.resolve()}'" for p in segment_files),
            encoding="utf-8"
        )
        merged_mp4 = job_dir / "merged.mp4"
        run_cmd([
            "ffmpeg", "-y",
            "-f", "concat", "-safe", "0",
            "-i", str(concat_list),
            "-c", "copy",
            str(merged_mp4)
        ])

        final_mp4 = OUTPUTS_DIR / f"{job_id}.mp4"
        finalize_master_video(
            merged_mp4=merged_mp4,
            final_mp4=final_mp4,
            job_dir=job_dir,
            req=req,
            sub_entries=sub_entries,
            target_w=target_w,
            target_h=target_h,
        )

        JOBS[job_id]["status"] = "completed"
        JOBS[job_id]["progress"] = 100
        JOBS[job_id]["step"] = "Done"
        JOBS[job_id]["output_url"] = f"/api/recap-to-recap/download/{job_id}"

    except Exception as exc:
        JOBS[job_id]["status"] = "failed"
        JOBS[job_id]["step"] = "Error"
        JOBS[job_id]["error_message"] = str(exc)


@app.get("/health")
def health_check():
    return {"status": "ok", "service": "DramaFlow Recap-to-Recap Backend"}


@app.post("/api/recap-to-recap/analyze", response_model=AnalyzeResponse)
def analyze_recap(req: AnalyzeRequest):
    source_id = uuid.uuid4().hex[:12]
    try:
        meta = download_youtube_source(req.youtube_url, source_id)
        scenes = generate_commentator_plan(meta["transcript"], meta["duration"], req)
        return AnalyzeResponse(
            source_id=source_id,
            video_title=meta["title"],
            duration=meta["duration"],
            target_language=req.target_language,
            commentator_style=req.commentator_style,
            scenes=scenes
        )
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/recap-to-recap/render")
async def start_render(req: RenderRequest, background_tasks: BackgroundTasks):
    if not req.scenes:
        raise HTTPException(status_code=400, detail="Scenes list cannot be empty.")

    job_id = f"recap_{uuid.uuid4().hex[:10]}"
    JOBS[job_id] = {
        "job_id": job_id,
        "status": "queued",
        "progress": 0,
        "step": "Queued",
        "output_url": None,
        "error_message": None,
        "created_at": time.time()
    }
    background_tasks.add_task(execute_render_job, job_id, req)
    return {"job_id": job_id, "status": "queued"}


@app.get("/api/recap-to-recap/status/{job_id}")
def get_job_status(job_id: str):
    if job_id not in JOBS:
        raise HTTPException(status_code=404, detail="Job ID not found.")
    return JOBS[job_id]


@app.get("/api/recap-to-recap/download/{job_id}")
def download_rendered_video(job_id: str):
    file_path = OUTPUTS_DIR / f"{job_id}.mp4"
    if not file_path.exists():
        raise HTTPException(status_code=404, detail="Rendered video not ready or not found.")
    return FileResponse(
        path=str(file_path),
        media_type="video/mp4",
        filename=f"dramaflow_{job_id}.mp4"
    )
