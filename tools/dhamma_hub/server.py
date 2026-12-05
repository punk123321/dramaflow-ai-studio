import os
import re
import json
import urllib.request
import urllib.parse
import uuid
import time
import math
import wave
import queue
import base64
import shutil
import zipfile
import threading
import subprocess
from pathlib import Path
from typing import Optional, Dict, Any, List

import numpy as np
from PIL import Image, ImageDraw
from fastapi import FastAPI, UploadFile, File, Form, HTTPException, Query, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

APP_DIR = Path("/content/dhamma_pro")
ASSETS_DIR = APP_DIR / "assets"
DATA_DIR = APP_DIR / "data"
CHUNKS_DIR = DATA_DIR / "chunks"
UPLOADS_DIR = DATA_DIR / "uploads"
OUTPUT_DIR = Path("/content/dhamma_output")
SAYADAW_LOCAL_DIR = ASSETS_DIR / "sayadaws"

for d in (APP_DIR, ASSETS_DIR, DATA_DIR, CHUNKS_DIR, UPLOADS_DIR, OUTPUT_DIR, SAYADAW_LOCAL_DIR):
    d.mkdir(parents=True, exist_ok=True)

app = FastAPI(title="Dhamma Studio Hub — Ultimate Studio Backend v14", version="14.0.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
app.mount("/assets", StaticFiles(directory=str(ASSETS_DIR)), name="assets")

ACCESS_PIN = os.environ.get("DHAMMA_ACCESS_PIN", "").strip()

@app.middleware("http")
async def pin_auth_middleware(request: Request, call_next):
    if ACCESS_PIN and request.url.path.startswith("/api/"):
        if request.url.path not in ("/api/auth/status", "/api/auth/verify", "/api/health"):
            pin = request.headers.get("X-Dhamma-Pin") or request.query_params.get("pin") or ""
            if pin != ACCESS_PIN:
                return JSONResponse(status_code=401, content={"detail": "PIN မှားယွင်းနေပါသည် (Unauthorized)"})
    return await call_next(request)

@app.get("/api/auth/status")
def api_auth_status():
    return {"pin_required": bool(ACCESS_PIN)}

class PinVerifyReq(BaseModel):
    pin: str

@app.post("/api/auth/verify")
def api_auth_verify(req: PinVerifyReq):
    if not ACCESS_PIN or req.pin.strip() == ACCESS_PIN:
        return {"ok": True}
    raise HTTPException(401, "PIN မမှန်ပါ")

@app.post("/api/cleanup")
def api_cleanup():
    freed = 0
    for folder in (UPLOADS_DIR, CHUNKS_DIR):
        if folder.exists():
            for item in folder.iterdir():
                try:
                    if item.is_file():
                        freed += item.stat().st_size
                        item.unlink(missing_ok=True)
                    elif item.is_dir():
                        for sub in item.rglob("*"):
                            if sub.is_file():
                                freed += sub.stat().st_size
                        shutil.rmtree(item, ignore_errors=True)
                except Exception:
                    pass
    for tmp_job in Path("/tmp").glob("dhamma_job_*"):
        if tmp_job.is_dir():
            shutil.rmtree(tmp_job, ignore_errors=True)
    return {"ok": True, "freed_mb": round(freed / (1024 * 1024), 1), "disk_free_gb": get_disk_free_gb()}


JOBS: Dict[str, Dict[str, Any]] = {}
ACTIVE_PROCS: Dict[str, subprocess.Popen] = {}
CANCEL_FLAGS: Dict[str, threading.Event] = {}
JOB_QUEUE: "queue.Queue[tuple[str, ExportRequest]]" = queue.Queue()

def ensure_temple_bell_wav() -> Path:
    """Synthesizes a warm, resonant Burmese bronze temple bell (ကြေးစည်သံ) WAV if not present."""
    bell_path = ASSETS_DIR / "temple_bell.wav"
    if bell_path.exists() and bell_path.stat().st_size > 10000:
        return bell_path
    sr = 44100
    dur = 3.5
    t = np.linspace(0, dur, int(sr * dur), endpoint=False)
    # Harmonic overtones of a traditional bronze kyee-zee / temple bell
    sig = (
        0.55 * np.sin(2 * np.pi * 261.63 * t) * np.exp(-1.1 * t) +
        0.28 * np.sin(2 * np.pi * 523.25 * t) * np.exp(-1.6 * t) +
        0.15 * np.sin(2 * np.pi * 784.88 * t) * np.exp(-2.3 * t) +
        0.08 * np.sin(2 * np.pi * 1046.5 * t) * np.exp(-3.1 * t)
    )
    # Gentle attack envelope
    attack = np.minimum(1.0, t / 0.015)
    sig = sig * attack * 0.65
    pcm = np.int16(np.clip(sig, -1.0, 1.0) * 32767)
    with wave.open(str(bell_path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())
    return bell_path

BELL_WAV_PATH = ensure_temple_bell_wav()

def detect_nvenc() -> Optional[str]:
    try:
        out = subprocess.check_output(["ffmpeg", "-hide_banner", "-encoders"], stderr=subprocess.STDOUT, text=True)
        if "h264_nvenc" in out:
            gpu = subprocess.check_output(
                ["nvidia-smi", "--query-gpu=name", "--format=csv,noheader"],
                stderr=subprocess.DEVNULL, text=True
            ).strip().splitlines()[0]
            return gpu
    except Exception:
        pass
    return None

GPU_NAME = detect_nvenc()

def probe_duration(path: str) -> float:
    try:
        out = subprocess.check_output([
            "ffprobe", "-v", "error",
            "-show_entries", "format=duration",
            "-of", "default=noprint_wrappers=1:nokey=1",
            path
        ], text=True).strip()
        return float(out)
    except Exception:
        return 0.0

def save_data_url(data_url: str, dest: Path):
    raw = data_url.split(",", 1)[1] if "," in data_url else data_url
    dest.write_bytes(base64.b64decode(raw))

def hex_to_rgb(hex_col: str):
    h = hex_col.lstrip("#")
    if len(h) == 6:
        return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))
    return (255, 212, 132)

def get_disk_free_gb() -> float:
    usage = shutil.disk_usage(str(OUTPUT_DIR))
    return round(usage.free / (1024 ** 3), 1)

class ExportRequest(BaseModel):
    audio_path: str
    width: int = 1920
    height: int = 1080
    mode: str = "static"  # static | animated | video_cover | slideshow | real_waveform
    video_cover_path: Optional[str] = None
    slideshow_paths: List[str] = []
    slideshow_sec: int = 10
    full_png: str
    bg_png: Optional[str] = None
    overlay_png: Optional[str] = None
    anim: Dict[str, Any] = {}
    normalize_audio: bool = False
    denoise_audio: bool = False
    trim_silence: bool = False
    intro_outro_fade: bool = False
    add_bell: bool = False
    publishing_bundle: bool = False
    save_to_drive: bool = True
    title_slug: str = "Dhamma_Video"
    speaker_name: str = ""
    preview_seconds: Optional[int] = None
    clip_start: Optional[str] = None
    clip_end: Optional[str] = None
    srt_path: Optional[str] = None
    ticker_text: str = ""
    bgm_path: Optional[str] = None
    bgm_volume: float = 0.12
    intro_path: Optional[str] = None
    outro_path: Optional[str] = None
    telegram_bot_token: Optional[str] = None
    telegram_chat_id: Optional[str] = None
    telegram_send_media: bool = True

def run_ffmpeg_with_progress(cmd, total_dur: float, job_id: str, start_pct: int, end_pct: int, stage_label: str):
    JOBS[job_id]["stage"] = stage_label
    cancel_ev = CANCEL_FLAGS[job_id]
    full_cmd = cmd[:-1] + ["-progress", "pipe:1", "-nostats", cmd[-1]]
    proc = subprocess.Popen(full_cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, bufsize=1)
    ACTIVE_PROCS[job_id] = proc
    try:
        for line in proc.stdout:
            if cancel_ev.is_set():
                proc.terminate()
                raise InterruptedError("အသုံးပြုသူမှ Export ကို ရပ်တန့်လိုက်ပါသည်။")
            line = line.strip()
            if line.startswith("out_time_us=") and total_dur > 0:
                try:
                    us = int(line.split("=", 1)[1])
                    sec = us / 1_000_000.0
                    frac = min(1.0, max(0.0, sec / total_dur))
                    pct = int(start_pct + frac * (end_pct - start_pct))
                    JOBS[job_id]["percent"] = pct
                    JOBS[job_id]["detail"] = f"FFmpeg Encoding... {int(sec)}s / {int(total_dur)}s"
                except Exception:
                    pass
        _, err = proc.communicate()
        if cancel_ev.is_set():
            raise InterruptedError("အသုံးပြုသူမှ Export ကို ရပ်တန့်လိုက်ပါသည်။")
        if proc.returncode != 0:
            raise RuntimeError(err[-600:] if err else "FFmpeg exited with error")
    finally:
        ACTIVE_PROCS.pop(job_id, None)

def build_audio_filter_chain(req: ExportRequest, dur: float) -> Optional[str]:
    filters = []
    if req.denoise_audio:
        filters.append("highpass=f=80,afftdn=nf=-25")
    if req.trim_silence:
        filters.append("silenceremove=start_periods=1:start_silence=0.5:start_threshold=-45dB")
    if req.normalize_audio:
        filters.append("dynaudnorm=f=150:g=15")
    if req.intro_outro_fade and dur > 6:
        fade_out_st = max(0.0, dur - 3.0)
        filters.append(f"afade=t=in:st=0:d=2,afade=t=out:st={fade_out_st:.2f}:d=3")
    return ",".join(filters) if filters else None


def parse_time_str(t_str: Optional[str]) -> Optional[float]:
    if not t_str or not t_str.strip():
        return None
    parts = t_str.strip().split(":")
    try:
        if len(parts) == 1:
            return float(parts[0])
        elif len(parts) == 2:
            return int(parts[0]) * 60 + float(parts[1])
        elif len(parts) == 3:
            return int(parts[0]) * 3600 + int(parts[1]) * 60 + float(parts[2])
    except Exception:
        return None
    return None

def escape_ff_path(p: str) -> str:
    return p.replace("\\", "/").replace(":", "\\:").replace("'", "\\'")

def build_post_video_filters(req: ExportRequest, work_dir: Path) -> List[str]:
    vfs = []
    # 1. Scrolling Dhamma Ticker
    if req.ticker_text and req.ticker_text.strip():
        ticker_file = work_dir / "ticker.txt"
        ticker_file.write_text(req.ticker_text.strip() + "   ✦   ", encoding="utf-8")
        font_file = ASSETS_DIR / "fonts" / "NotoSansMyanmar.ttf"
        font_opt = f"fontfile='{escape_ff_path(str(font_file))}':" if font_file.exists() else ""
        bar_h = max(38, int(req.height * 0.055))
        fsize = max(20, int(bar_h * 0.54))
        vfs.append(f"drawbox=x=0:y=ih-{bar_h}:w=iw:h={bar_h}:color=black@0.65:t=fill")
        vfs.append(
            f"drawtext={font_opt}textfile='{escape_ff_path(str(ticker_file))}':"
            f"fontcolor=0xffd484:fontsize={fsize}:y=h-{bar_h}+({bar_h}-text_h)/2:"
            f"x=w-mod(t*95\\,w+tw)"
        )
    # 2. SRT Subtitle Burn-in
    if req.srt_path and os.path.exists(req.srt_path):
        fdir = escape_ff_path(str(ASSETS_DIR / "fonts"))
        spath = escape_ff_path(req.srt_path)
        fsize = 22 if req.width >= 1280 else 16
        style = f"FontName=Noto Sans Myanmar,FontSize={fsize},PrimaryColour=&H00FFFFFF,OutlineColour=&H00000000,BorderStyle=1,Outline=2,Shadow=1,MarginV=48"
        vfs.append(f"subtitles='{spath}':fontsdir='{fdir}':force_style='{style}'")
    return vfs

def stitch_intro_outro(work_dir: Path, main_mp4: Path, req: ExportRequest, job_id: str) -> Path:
    has_intro = bool(req.intro_path and os.path.exists(req.intro_path))
    has_outro = bool(req.outro_path and os.path.exists(req.outro_path))
    if not has_intro and not has_outro:
        return main_mp4

    JOBS[job_id]["stage"] = "🎬 Intro / Outro ဗီဒီယိုများ ဆက်ပေးနေသည်..."
    JOBS[job_id]["percent"] = 95
    vcodec = ["-c:v", "h264_nvenc", "-preset", "p1", "-cq", "23"] if GPU_NAME else ["-c:v", "libx264", "-preset", "ultrafast", "-crf", "23"]

    def has_audio_stream(src_path: str) -> bool:
        try:
            out = subprocess.check_output([
                "ffprobe", "-v", "error", "-select_streams", "a",
                "-show_entries", "stream=index", "-of", "csv=p=0", src_path
            ], text=True).strip()
            return bool(out)
        except Exception:
            return False

    def norm_clip(src_path: str, tag: str) -> Path:
        dst = work_dir / f"norm_{tag}.mp4"
        vf_str = f"scale={req.width}:{req.height}:force_original_aspect_ratio=decrease,pad={req.width}:{req.height}:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=24"
        if has_audio_stream(src_path):
            cmd = [
                "ffmpeg", "-y", "-i", src_path,
                "-vf", vf_str,
                *vcodec, "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-ar", "44100", "-ac", "2", "-b:a", "192k",
                str(dst)
            ]
        else:
            cmd = [
                "ffmpeg", "-y", "-i", src_path,
                "-f", "lavfi", "-i", "anullsrc=channel_layout=stereo:sample_rate=44100",
                "-vf", vf_str,
                "-map", "0:v:0", "-map", "1:a:0", "-shortest",
                *vcodec, "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-ar", "44100", "-ac", "2", "-b:a", "192k",
                str(dst)
            ]
        subprocess.run(cmd, check=True)
        return dst

    parts = []
    if has_intro:
        parts.append(norm_clip(req.intro_path, "intro"))
    # Ensure main_mp4 has matching 24fps / 44.1kHz stereo for seamless concat if needed
    parts.append(main_mp4)
    if has_outro:
        parts.append(norm_clip(req.outro_path, "outro"))

    concat_list = work_dir / "stitch_list.txt"
    concat_list.write_text("".join([f"file '{p}'\n" for p in parts]), encoding="utf-8")
    stitched = work_dir / "stitched_out.mp4"
    subprocess.run([
        "ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(concat_list),
        "-c", "copy", "-movflags", "+faststart", str(stitched)
    ], check=True)
    shutil.move(str(stitched), str(main_mp4))
    return main_mp4

def preprocess_audio_if_needed(work_dir: Path, audio_path: str, req: ExportRequest, dur: float, job_id: str) -> str:
    """Applies clip-cut, denoise, silence-trim, loudnorm, fade, temple-bell, and ambient BGM mix."""
    ss_sec = parse_time_str(req.clip_start)
    to_sec = parse_time_str(req.clip_end)
    has_clip = (ss_sec is not None) or (to_sec is not None)
    has_bgm = bool(req.bgm_path and os.path.exists(req.bgm_path))
    has_bell = bool(req.add_bell and BELL_WAV_PATH.exists())
    eff_dur = dur
    if req.preview_seconds and req.preview_seconds > 0:
        eff_dur = min(eff_dur, float(req.preview_seconds)) if eff_dur > 0 else float(req.preview_seconds)
    elif to_sec is not None:
        clip_len_est = to_sec - (ss_sec or 0.0)
        if clip_len_est > 0.5:
            eff_dur = clip_len_est
    elif ss_sec is not None and ss_sec > 0 and dur > ss_sec:
        eff_dur = dur - ss_sec
    af_chain = build_audio_filter_chain(req, eff_dur)

    if not af_chain and not has_bell and not has_bgm and not has_clip:
        return audio_path

    JOBS[job_id]["stage"] = "🔊 အသံသန့်စင်ခြင်း / Clip ဖြတ်ခြင်း / BGM ရောစပ်နေသည်..."
    JOBS[job_id]["percent"] = 16
    out_audio = work_dir / "processed_audio.m4a"

    in_seek = []
    if ss_sec is not None and ss_sec > 0:
        in_seek += ["-ss", str(ss_sec)]
    t_args = []
    if req.preview_seconds and req.preview_seconds > 0:
        t_args = ["-t", str(int(req.preview_seconds))]
    elif to_sec is not None:
        clip_len = to_sec - (ss_sec or 0.0)
        if clip_len > 0.5:
            t_args = ["-t", str(clip_len)]

    cmd = ["ffmpeg", "-y", *in_seek, "-i", audio_path]
    inputs_idx = 1
    fc_parts = [f"[0:a]{af_chain}[a0]" if af_chain else "[0:a]anull[a0]"]
    mix_labels = ["[a0]"]

    if has_bell:
        cmd += ["-i", str(BELL_WAV_PATH)]
        fc_parts.append(f"[{inputs_idx}:a]volume=0.55[bell]")
        mix_labels.append("[bell]")
        inputs_idx += 1

    if has_bgm:
        cmd += ["-stream_loop", "-1", "-i", req.bgm_path]
        vol = max(0.02, min(0.50, float(req.bgm_volume or 0.12)))
        fc_parts.append(f"[{inputs_idx}:a]volume={vol:.2f}[bgm]")
        mix_labels.append("[bgm]")
        inputs_idx += 1

    if len(mix_labels) > 1:
        fc_parts.append(f"{''.join(mix_labels)}amix=inputs={len(mix_labels)}:duration=first:dropout_transition=2[aout]")
        cmd += ["-filter_complex", ";".join(fc_parts), "-map", "[aout]"]
    elif af_chain:
        cmd += ["-af", af_chain]

    cmd += ["-c:a", "aac", "-ar", "44100", "-ac", "2", "-b:a", "192k", *t_args, str(out_audio)]
    subprocess.run(cmd, check=True)
    return str(out_audio)

def build_animated_loop(work_dir: Path, bg_path: Path, ov_path: Path, w: int, h: int, anim: Dict[str, Any], job_id: str) -> Path:
    fps = 24
    loop_sec = 8
    total_frames = fps * loop_sec
    frames_dir = work_dir / "frames"
    frames_dir.mkdir(exist_ok=True)
    cancel_ev = CANCEL_FLAGS[job_id]

    bg_base = Image.open(bg_path).convert("RGBA").resize((w, h), Image.Resampling.LANCZOS)
    ov_base = Image.open(ov_path).convert("RGBA").resize((w, h), Image.Resampling.LANCZOS)

    use_zoom = bool(anim.get("zoom", False))
    use_eff = bool(anim.get("effects", False))
    eff_type = anim.get("eff_type", "gold")
    eff_cnt = int(anim.get("eff_density", 30))
    use_wave = bool(anim.get("waveform", False))
    glow_rgb = hex_to_rgb(anim.get("glow_hex", "#ffd484"))
    sx, sy = w / 1280.0, h / 720.0

    JOBS[job_id]["stage"] = "Smooth 24 FPS Animation Loop ဖန်တီးနေသည်..."
    for idx in range(total_frames):
        if cancel_ev.is_set():
            raise InterruptedError("အသုံးပြုသူမှ Export ကို ရပ်တန့်လိုက်ပါသည်။")
        if use_zoom:
            z = 1.0 + 0.045 * (0.5 - 0.5 * math.cos(2 * math.pi * idx / total_frames))
            zw, zh = int(w * z), int(h * z)
            bz = bg_base.resize((zw, zh), Image.Resampling.BILINEAR)
            l, top = (zw - w) // 2, (zh - h) // 2
            frame = bz.crop((l, top, l + w, top + h))
        else:
            frame = bg_base.copy()

        frame = Image.alpha_composite(frame, ov_base)

        if use_eff or use_wave:
            fx = Image.new("RGBA", (w, h), (0, 0, 0, 0))
            fd = ImageDraw.Draw(fx)
            if use_eff and eff_type != "rays":
                is_bokeh = (eff_type == "bokeh")
                for i in range(eff_cnt):
                    px = int(((i * 113 + (idx / total_frames) * 1280 * (1 + i % 2)) % 1280) * sx)
                    py = int((720 - ((i * 73 + (idx / total_frames) * 720) % 720)) * sy)
                    rad = max(2, int((6 + (i % 4) * 3 if is_bokeh else 2 + (i % 3) * 1.4) * sx))
                    a = int((65 if is_bokeh else 125) + 70 * math.sin(2 * math.pi * idx / total_frames + i))
                    fd.ellipse([px - rad, py - rad, px + rad, py + rad], fill=(*glow_rgb, max(20, min(230, a))))
            if use_wave:
                for i in range(34):
                    bh = int((10 + abs(math.sin(2 * math.pi * 4 * idx / total_frames + i * 0.55)) * 34) * sy)
                    bx = int((74 + i * 13) * sx)
                    by = int(668 * sy)
                    fd.rounded_rectangle([bx, by - bh, bx + max(4, int(6.5 * sx)), by], radius=3, fill=(*glow_rgb, 215))
            frame = Image.alpha_composite(frame, fx)

        frame.convert("RGB").save(frames_dir / f"f_{idx:04d}.jpg", "JPEG", quality=92)
        if idx % 12 == 0:
            JOBS[job_id]["percent"] = 20 + int(38 * (idx / total_frames))
            JOBS[job_id]["detail"] = f"Rendering loop frame {idx}/{total_frames}"

    loop_mp4 = work_dir / "loop.mp4"
    vcodec = ["-c:v", "h264_nvenc", "-preset", "p1", "-cq", "22"] if GPU_NAME else ["-c:v", "libx264", "-preset", "ultrafast", "-crf", "22"]
    subprocess.run([
        "ffmpeg", "-y", "-framerate", str(fps),
        "-i", str(frames_dir / "f_%04d.jpg"),
        *vcodec, "-pix_fmt", "yuv420p",
        str(loop_mp4)
    ], check=True)
    return loop_mp4

def build_slideshow_loop(work_dir: Path, img_paths: List[str], ov_path: Path, w: int, h: int, sec_per_img: int, job_id: str) -> Path:
    """Builds a looping slideshow MP4 from multiple uploaded cover images + transparent Burmese text overlay."""
    JOBS[job_id]["stage"] = "🖼️ Multi-Image Slideshow ဖန်တီးနေသည်..."
    ov_im = Image.open(ov_path).convert("RGBA").resize((w, h), Image.Resampling.LANCZOS)
    valid_imgs = [p for p in img_paths if os.path.exists(p)]
    if not valid_imgs:
        raise ValueError("Slideshow ပုံများ မတွေ့ပါ")

    concat_txt = work_dir / "slides.txt"
    lines = []
    for idx, p in enumerate(valid_imgs):
        im = Image.open(p).convert("RGBA")
        src_r, dst_r = im.width / im.height, w / h
        if src_r > dst_r:
            nw = int(im.height * dst_r)
            im = im.crop(((im.width - nw) // 2, 0, (im.width + nw) // 2, im.height))
        else:
            nh = int(im.width / dst_r)
            im = im.crop((0, (im.height - nh) // 2, im.width, (im.height + nh) // 2))
        im = im.resize((w, h), Image.Resampling.LANCZOS)
        comp = Image.alpha_composite(im, ov_im).convert("RGB")
        slide_jpg = work_dir / f"slide_{idx:03d}.jpg"
        comp.save(slide_jpg, "JPEG", quality=93)
        lines.append(f"file '{slide_jpg}'\nduration {max(2, int(sec_per_img))}\n")
    # Repeat last frame per FFmpeg concat demuxer requirement
    lines.append(f"file '{work_dir / f'slide_{len(valid_imgs)-1:03d}.jpg'}'\n")
    concat_txt.write_text("".join(lines), encoding="utf-8")

    slide_mp4 = work_dir / "slideshow.mp4"
    vcodec = ["-c:v", "h264_nvenc", "-preset", "p1", "-cq", "23"] if GPU_NAME else ["-c:v", "libx264", "-preset", "ultrafast", "-crf", "23"]
    subprocess.run([
        "ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(concat_txt),
        "-r", "24", *vcodec, "-pix_fmt", "yuv420p",
        str(slide_mp4)
    ], check=True)
    return slide_mp4

def create_publishing_pack(out_path: Path, cover_png_path: Path, req: ExportRequest) -> Optional[Path]:
    """Creates HD Thumbnail JPG + YouTube/Facebook Burmese Metadata TXT + ZIP bundle."""
    base_stem = out_path.stem
    thumb_jpg = OUTPUT_DIR / f"{base_stem}_Thumbnail.jpg"
    meta_txt = OUTPUT_DIR / f"{base_stem}_Metadata.txt"
    bundle_zip = OUTPUT_DIR / f"{base_stem}_PublishPack.zip"

    # Save crisp HD JPEG thumbnail (< 2MB YouTube standard)
    Image.open(cover_png_path).convert("RGB").save(thumb_jpg, "JPEG", quality=92, optimize=True)

    title = req.title_slug.replace("_", " ").strip() or "တရားတော်"
    speaker = req.speaker_name.strip() or "ဆရာတော်ဘုရားကြီး"
    meta_content = f"""📺 YouTube / Facebook Title:
{title} - {speaker} | မြန်မာတရားတော် (Myanmar Dhamma Talk)

📝 Description:
🙏 {title}
ဟောကြားတော်မူသော ဆရာတော် - {speaker}

တရားတော်ကို နာကြားပြီး ကုသိုလ်တရားများ ပွားများနိုင်ကြပါစေ။
ဗီဒီယိုလေးကို နှစ်သက်ပါက Like, Share နှင့် Subscribe ပြုလုပ်ပြီး ဓမ္မဒါန မျှဝေပေးနိုင်ပါသည်။
🙏 သာဓု သာဓု သာဓု 🙏

🏷️ Tags / Hashtags:
#တရားတော် #မြန်မာတရားတော် #Dhamma #MyanmarDhamma #Buddhism #{speaker.replace(' ', '')}
"""
    meta_txt.write_text(meta_content, encoding="utf-8")

    with zipfile.ZipFile(bundle_zip, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.write(out_path, out_path.name)
        zf.write(thumb_jpg, thumb_jpg.name)
        zf.write(meta_txt, meta_txt.name)

    return bundle_zip

def process_single_job(job_id: str, req: ExportRequest):
    work_dir = Path(f"/tmp/dhamma_job_{job_id}")
    work_dir.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    out_path = None
    try:
        if CANCEL_FLAGS[job_id].is_set():
            raise InterruptedError("Cancelled before start")

        JOBS[job_id]["status"] = "running"
        JOBS[job_id]["percent"] = 10
        audio_path = req.audio_path
        if not os.path.exists(audio_path):
            raise FileNotFoundError("အသံဖိုင် ရှာမတွေ့ပါ")

        raw_dur = probe_duration(audio_path)
        is_preview = bool(req.preview_seconds and req.preview_seconds > 0)
        dur = min(raw_dur, float(req.preview_seconds)) if (is_preview and raw_dur > 0) else (float(req.preview_seconds) if is_preview else raw_dur)
        t_args = ["-t", str(int(req.preview_seconds))] if is_preview else []

        # Step A: Optional Audio Preprocessing (Denoise / Silence Trim / Loudnorm / Fade / Temple Bell)
        final_audio = preprocess_audio_if_needed(work_dir, audio_path, req, dur, job_id)
        if final_audio != audio_path:
            dur = probe_duration(final_audio) or dur

        ts = int(time.time())
        clean_slug = re.sub(r"[^\w\-]+", "_", req.title_slug).strip("_") or "Dhamma_Video"
        prefix = f"TEST{int(req.preview_seconds)}s_" if is_preview else ""
        out_name = f"{prefix}{clean_slug}_{req.width}x{req.height}_{ts}.mp4"
        out_path = OUTPUT_DIR / out_name

        has_stitch = bool((not is_preview) and ((req.intro_path and os.path.exists(req.intro_path)) or (req.outro_path and os.path.exists(req.outro_path))))
        a_ext = Path(final_audio).suffix.lower()
        if has_stitch:
            acodec = ["-c:a", "aac", "-ar", "44100", "-ac", "2", "-b:a", "192k"]
        else:
            acodec = ["-c:a", "copy"] if a_ext in (".m4a", ".aac") else ["-c:a", "aac", "-b:a", "192k"]
        vcodec_fast = ["-c:v", "h264_nvenc", "-preset", "p1", "-cq", "23"] if GPU_NAME else ["-c:v", "libx264", "-preset", "ultrafast", "-crf", "23"]

        # Optional video fade + Scrolling Ticker + SRT Subtitle burn-in filters
        extra_vfs = build_post_video_filters(req, work_dir)
        if req.intro_outro_fade and dur > 6:
            fo = max(0.0, dur - 3.0)
            extra_vfs.append(f"fade=t=in:st=0:d=3,fade=t=out:st={fo:.2f}:d=3")
        vfade = ("," + ",".join(extra_vfs)) if extra_vfs else ""

        cover_path = work_dir / "cover.png"
        save_data_url(req.full_png, cover_path)

        # Mode 1: Real Audio-Reactive Waveform (FFmpeg showwaves)
        if req.mode == "real_waveform":
            glow_hex = "0x" + req.anim.get("glow_hex", "#ffd484").lstrip("#")
            wave_h = max(80, int(req.height * 0.14))
            wave_y = req.height - wave_h - int(req.height * 0.03)
            fc = (
                f"[1:a]showwaves=s={req.width}x{wave_h}:mode=cline:rate=24:colors={glow_hex}[sw];"
                f"[0:v][sw]overlay=0:{wave_y}:format=auto{vfade}[v]"
            )
            cmd = [
                "ffmpeg", "-y",
                "-loop", "1", "-framerate", "24", "-i", str(cover_path),
                "-i", final_audio,
                "-filter_complex", fc,
                "-map", "[v]", "-map", "1:a:0",
                *vcodec_fast, "-pix_fmt", "yuv420p",
                *acodec, *t_args, "-shortest", "-movflags", "+faststart",
                str(out_path)
            ]
            run_ffmpeg_with_progress(cmd, dur, job_id, 20, 94, "🎵 Real Audio-Reactive Waveform Render လုပ်နေသည်...")

        # Mode 2: Multi-Image Slideshow Cover
        elif req.mode == "slideshow" and req.slideshow_paths:
            ov_path = work_dir / "overlay.png"
            save_data_url(req.overlay_png or req.full_png, ov_path)
            slide_mp4 = build_slideshow_loop(work_dir, req.slideshow_paths, ov_path, req.width, req.height, req.slideshow_sec, job_id)
            v_args = ["-vf", vfade.lstrip(","), *vcodec_fast, "-pix_fmt", "yuv420p"] if vfade else ["-c:v", "copy"]
            cmd = [
                "ffmpeg", "-y",
                "-stream_loop", "-1", "-i", str(slide_mp4),
                "-i", final_audio,
                "-map", "0:v:0", "-map", "1:a:0",
                *v_args,
                *acodec, *t_args, "-shortest", "-movflags", "+faststart",
                str(out_path)
            ]
            run_ffmpeg_with_progress(cmd, dur, job_id, 45, 94, "🖼️ Slideshow နှင့် တရားတော်အသံ ပေါင်းစည်းနေသည်...")

        # Mode 3: Video Cover Loop
        elif req.mode == "video_cover" and req.video_cover_path and os.path.exists(req.video_cover_path):
            ov_path = work_dir / "overlay.png"
            save_data_url(req.overlay_png or req.full_png, ov_path)
            cmd = [
                "ffmpeg", "-y",
                "-stream_loop", "-1", "-i", req.video_cover_path,
                "-i", str(ov_path),
                "-i", final_audio,
                "-filter_complex", f"[0:v]scale={req.width}:{req.height}:force_original_aspect_ratio=increase,crop={req.width}:{req.height},setsar=1[bg];[bg][1:v]overlay=0:0{vfade}[v]",
                "-map", "[v]", "-map", "2:a:0",
                *vcodec_fast, "-pix_fmt", "yuv420p",
                *acodec, *t_args, "-shortest", "-movflags", "+faststart",
                str(out_path)
            ]
            run_ffmpeg_with_progress(cmd, dur, job_id, 20, 94, "🎞️ Video Cover နှင့် တရားတော်အသံ ပေါင်းစည်းနေသည်...")

        # Mode 4: Smooth 24 FPS Animated Loop
        elif req.mode == "animated" and req.bg_png and req.overlay_png:
            bg_path = work_dir / "bg.jpg"
            ov_path = work_dir / "overlay.png"
            save_data_url(req.bg_png, bg_path)
            save_data_url(req.overlay_png, ov_path)
            loop_mp4 = build_animated_loop(work_dir, bg_path, ov_path, req.width, req.height, req.anim, job_id)
            v_args = ["-vf", vfade.lstrip(","), *vcodec_fast, "-pix_fmt", "yuv420p"] if vfade else ["-c:v", "copy"]
            cmd = [
                "ffmpeg", "-y",
                "-stream_loop", "-1", "-i", str(loop_mp4),
                "-i", final_audio,
                "-map", "0:v:0", "-map", "1:a:0",
                *v_args,
                *acodec, *t_args, "-shortest", "-movflags", "+faststart",
                str(out_path)
            ]
            run_ffmpeg_with_progress(cmd, dur, job_id, 62, 94, "🎬 Animated Loop နှင့် တရားတော်အသံ ပေါင်းစည်းနေသည်...")

        # Mode 5: Turbo Static 1 FPS MP4
        else:
            vcodec_still = ["-c:v", "h264_nvenc", "-preset", "p1", "-cq", "23"] if GPU_NAME else ["-c:v", "libx264", "-tune", "stillimage", "-preset", "ultrafast", "-crf", "23"]
            vf_args = ["-vf", vfade.lstrip(",")] if vfade else []
            fps_in = "24" if (vfade or has_stitch) else "1"
            cmd = [
                "ffmpeg", "-y",
                "-loop", "1", "-framerate", fps_in, "-i", str(cover_path),
                "-i", final_audio,
                *vf_args,
                *vcodec_still, "-pix_fmt", "yuv420p",
                *acodec, *t_args, "-shortest", "-movflags", "+faststart",
                str(out_path)
            ]
            run_ffmpeg_with_progress(cmd, dur, job_id, 20, 94, "⚡ Turbo Mode ဖြင့် MP4 အမြန်ထုတ်နေသည်...")

        if not is_preview:
            stitch_intro_outro(work_dir, out_path, req, job_id)

        bundle_name = None
        if (not is_preview) and req.publishing_bundle:
            JOBS[job_id]["stage"] = "📦 YouTube/FB Publishing Pack (MP4 + Thumbnail + Metadata) စုစည်းနေသည်..."
            JOBS[job_id]["percent"] = 96
            bzip = create_publishing_pack(out_path, cover_path, req)
            if bzip:
                bundle_name = bzip.name

        drive_note = ""
        if (not is_preview) and req.save_to_drive and os.path.exists("/content/drive/MyDrive"):
            JOBS[job_id]["stage"] = "📁 Google Drive ထဲ သိမ်းနေသည်..."
            JOBS[job_id]["percent"] = 98
            ddir = Path("/content/drive/MyDrive/DhammaStudioHub")
            ddir.mkdir(parents=True, exist_ok=True)
            shutil.copy2(out_path, ddir / out_name)
            if bundle_name:
                shutil.copy2(OUTPUT_DIR / bundle_name, ddir / bundle_name)
            drive_note = f" | 📁 Drive: MyDrive/DhammaStudioHub/{out_name}"

        elapsed = round(time.time() - t0, 1)
        size_mb = round(out_path.stat().st_size / (1024 * 1024), 1)
        JOBS[job_id].update({
            "status": "done",
            "percent": 100,
            "stage": f"✅ Export အောင်မြင်ပါပြီ! ({elapsed} စက္ကန့်)",
            "detail": f"ဖိုင်ဆိုဒ်: {size_mb} MB{drive_note}",
            "output_path": str(out_path),
            "filename": out_name,
            "bundle_name": bundle_name,
            "size_mb": size_mb
        })
        if (not is_preview) and req.telegram_bot_token and req.telegram_chat_id:
            tg_caption = (
                f"🛕 <b>Dhamma Export ပြီးဆုံးပါပြီ!</b>\n"
                f"🎬 ဖိုင်: <code>{out_name}</code>\n"
                f"📦 ဆိုဒ်: {size_mb} MB · ⏱ {elapsed}s"
                + (f"\n📁 Drive: MyDrive/DhammaStudioHub/{out_name}" if drive_note else "")
            )
            if req.telegram_send_media:
                tg_thumb = work_dir / "tg_thumb.jpg"
                try:
                    Image.open(cover_path).convert("RGB").save(tg_thumb, "JPEG", quality=90)
                    ok_p, _ = send_telegram_photo(req.telegram_bot_token, req.telegram_chat_id, tg_thumb, tg_caption)
                    if not ok_p:
                        send_telegram_msg(req.telegram_bot_token, req.telegram_chat_id, tg_caption)
                except Exception:
                    send_telegram_msg(req.telegram_bot_token, req.telegram_chat_id, tg_caption)
                if size_mb <= 48.0:
                    send_telegram_video(req.telegram_bot_token, req.telegram_chat_id, out_path, f"🎬 {out_name}")
            else:
                send_telegram_msg(req.telegram_bot_token, req.telegram_chat_id, tg_caption)
    except InterruptedError as ie:
        if out_path and out_path.exists():
            out_path.unlink(missing_ok=True)
        JOBS[job_id].update({"status": "cancelled", "stage": "🛑 Export ရပ်တန့်လိုက်ပါပြီ", "detail": str(ie), "error": str(ie)})
    except Exception as e:
        if out_path and out_path.exists():
            out_path.unlink(missing_ok=True)
        JOBS[job_id].update({"status": "error", "error": str(e), "stage": "❌ Export မအောင်မြင်ပါ", "detail": str(e)})
        if req.telegram_bot_token and req.telegram_chat_id:
            send_telegram_msg(req.telegram_bot_token, req.telegram_chat_id, f"❌ <b>Dhamma Export Error</b>\n{str(e)[:300]}")
    finally:
        shutil.rmtree(work_dir, ignore_errors=True)

def queue_worker_loop():
    while True:
        job_id, req = JOB_QUEUE.get()
        try:
            process_single_job(job_id, req)
        finally:
            JOB_QUEUE.task_done()

threading.Thread(target=queue_worker_loop, daemon=True).start()

@app.get("/", response_class=HTMLResponse)
def serve_ui():
    return HTMLResponse((APP_DIR / "index.html").read_text(encoding="utf-8"))

@app.get("/api/health")
def health():
    return {
        "ok": True, "engine": "FFmpeg", "gpu": GPU_NAME,
        "drive_mounted": os.path.exists("/content/drive/MyDrive"),
        "disk_free_gb": get_disk_free_gb(), "queue_size": JOB_QUEUE.qsize()
    }

@app.post("/api/upload/chunk")
async def upload_chunk(
    upload_id: str = Form(...), chunk_index: int = Form(...), total_chunks: int = Form(...),
    filename: str = Form("audio.mp3"), kind: str = Form("audio"), file: UploadFile = File(...)
):
    safe_name = re.sub(r"[^a-zA-Z0-9._-]", "_", filename or "file.bin")
    session_dir = CHUNKS_DIR / re.sub(r"[^a-zA-Z0-9_-]", "", upload_id)
    session_dir.mkdir(parents=True, exist_ok=True)
    chunk_file = session_dir / f"chunk_{chunk_index:06d}.part"
    with open(chunk_file, "wb") as f:
        while True:
            b = await file.read(1024 * 1024)
            if not b:
                break
            f.write(b)

    assembled_path, duration = None, 0.0
    if chunk_index + 1 >= total_chunks:
        parts = sorted(session_dir.glob("chunk_*.part"))
        if len(parts) == total_chunks:
            final_dest = UPLOADS_DIR / f"{int(time.time())}_{uuid.uuid4().hex[:6]}_{safe_name}"
            with open(final_dest, "wb") as out_f:
                for p in parts:
                    with open(p, "rb") as in_f:
                        shutil.copyfileobj(in_f, out_f, length=1024 * 1024)
            shutil.rmtree(session_dir, ignore_errors=True)
            assembled_path = str(final_dest)
            if kind in ("audio", "video"):
                duration = probe_duration(assembled_path)

    return {"ok": True, "chunk_index": chunk_index, "completed": assembled_path is not None, "path": assembled_path, "duration": duration}

@app.get("/api/probe")
def api_probe(path: str = Query(...)):
    if not os.path.exists(path):
        raise HTTPException(404, "File not found")
    return {"duration": probe_duration(path)}

@app.get("/api/stream")
def api_stream(path: str = Query(...)):
    if not os.path.exists(path):
        raise HTTPException(404, "File not found")
    return FileResponse(path)

@app.get("/api/drive/browse")
def browse_drive(path: str = Query("/content/drive/MyDrive")):
    if not os.path.exists("/content/drive/MyDrive"):
        raise HTTPException(400, "Google Drive မချိတ်ရသေးပါ။ Cell ၁ မှာ MOUNT_GOOGLE_DRIVE ကို ဖွင့်ပြီး Run ပေးပါ။")
    target = Path(path).resolve()
    if not str(target).startswith("/content/drive"):
        raise HTTPException(403, "Invalid path")
    if not target.exists() or not target.is_dir():
        raise HTTPException(404, "Folder not found")
    audio_exts = {".mp3", ".m4a", ".wav", ".ogg", ".aac", ".flac", ".wma"}
    items = []
    for entry in sorted(target.iterdir(), key=lambda p: (not p.is_dir(), p.name.lower())):
        if entry.name.startswith("."):
            continue
        if entry.is_dir():
            items.append({"name": entry.name, "path": str(entry), "is_dir": True, "size_str": ""})
        elif entry.suffix.lower() in audio_exts:
            mb = entry.stat().st_size / (1024 * 1024)
            items.append({"name": entry.name, "path": str(entry), "is_dir": False, "size_str": f"{mb:.1f} MB"})
    return {"path": str(target), "items": items}

@app.post("/api/export")
def start_export(req: ExportRequest):
    job_id = uuid.uuid4().hex[:10]
    CANCEL_FLAGS[job_id] = threading.Event()
    qpos = JOB_QUEUE.qsize()
    JOBS[job_id] = {
        "status": "queued" if qpos > 0 else "running",
        "percent": 5,
        "stage": f"တန်းစီစောင့်ဆိုင်းနေသည် (အမှတ်စဉ် {qpos + 1})..." if qpos > 0 else "FFmpeg စတင်နေသည်...",
        "detail": "Queued in Render Worker",
        "output_path": None, "filename": None, "bundle_name": None, "error": None
    }
    JOB_QUEUE.put((job_id, req))
    return {"job_id": job_id}

@app.post("/api/export/cancel/{job_id}")
def cancel_export(job_id: str):
    if job_id not in JOBS:
        raise HTTPException(404, "Job not found")
    CANCEL_FLAGS[job_id].set()
    proc = ACTIVE_PROCS.get(job_id)
    if proc:
        try:
            proc.terminate()
        except Exception:
            pass
    JOBS[job_id]["status"] = "cancelled"
    JOBS[job_id]["stage"] = "🛑 Export ရပ်တန့်လိုက်ပါပြီ"
    return {"ok": True}

@app.get("/api/export/status/{job_id}")
def export_status(job_id: str):
    if job_id not in JOBS:
        raise HTTPException(404, "Job not found")
    return JOBS[job_id]

@app.get("/api/exports")
def list_exports():
    files = []
    for f in sorted(list(OUTPUT_DIR.glob("*.mp4")) + list(OUTPUT_DIR.glob("*.zip")), key=lambda p: p.stat().st_mtime, reverse=True)[:25]:
        st = f.stat()
        files.append({"filename": f.name, "size_mb": round(st.st_size / (1024 * 1024), 1), "created": int(st.st_mtime)})
    return {"exports": files, "disk_free_gb": get_disk_free_gb()}

@app.delete("/api/exports/{filename}")
def delete_export_file(filename: str):
    target = OUTPUT_DIR / Path(filename).name
    if not target.exists():
        raise HTTPException(404, "File not found")
    target.unlink(missing_ok=True)
    return {"ok": True, "disk_free_gb": get_disk_free_gb()}

@app.get("/api/download/file/{filename}")
def download_by_filename(filename: str):
    safe = Path(filename).name
    target = OUTPUT_DIR / safe
    if not target.exists():
        raise HTTPException(404, "File not found")
    mtype = "application/zip" if safe.endswith(".zip") else "video/mp4"
    return FileResponse(str(target), media_type=mtype, filename=safe)

@app.get("/api/download/{job_id}")
def download_export(job_id: str):
    job = JOBS.get(job_id)
    if not job or not job.get("output_path") or not os.path.exists(job["output_path"]):
        raise HTTPException(404, "Exported video not found")
    return FileResponse(job["output_path"], media_type="video/mp4", filename=job["filename"])

def get_sayadaw_dirs():
    dirs = []
    drive_dir = Path("/content/drive/MyDrive/DhammaStudioHub/Sayadaws")
    if os.path.exists("/content/drive/MyDrive"):
        drive_dir.mkdir(parents=True, exist_ok=True)
        dirs.append(("drive", drive_dir))
    dirs.append(("local", SAYADAW_LOCAL_DIR))
    return dirs

@app.get("/api/sayadaws")
def list_sayadaws():
    img_exts = {".jpg", ".jpeg", ".png", ".webp"}
    seen, items = set(), []
    for src, folder in get_sayadaw_dirs():
        if not folder.exists():
            continue
        for f in sorted(folder.iterdir(), key=lambda p: p.name.lower()):
            if f.is_file() and f.suffix.lower() in img_exts and f.name not in seen:
                seen.add(f.name)
                items.append({"name": f.stem.replace("_", " ").strip(), "filename": f.name, "source": src, "path": str(f)})
    return {"items": items, "drive_mounted": os.path.exists("/content/drive/MyDrive")}

@app.post("/api/sayadaws/save")
async def save_sayadaw(name: str = Form(...), file: UploadFile = File(...)):
    ext = Path(file.filename or "monk.png").suffix.lower()
    if ext not in {".jpg", ".jpeg", ".png", ".webp"}:
        ext = ".png"
    clean_name = re.sub(r'[\\/*?:"<>|]+', "", name.strip()) or f"Sayadaw_{int(time.time())}"
    fname = f"{clean_name}{ext}"
    if os.path.exists("/content/drive/MyDrive"):
        target_dir = Path("/content/drive/MyDrive/DhammaStudioHub/Sayadaws")
        target_dir.mkdir(parents=True, exist_ok=True)
        src = "drive"
    else:
        target_dir, src = SAYADAW_LOCAL_DIR, "local"
    dest = target_dir / fname
    with open(dest, "wb") as out:
        while True:
            chunk = await file.read(1024 * 1024)
            if not chunk:
                break
            out.write(chunk)
    return {"ok": True, "name": clean_name, "filename": fname, "path": str(dest), "source": src}


# ==============================================================================
# TELEGRAM NOTIFICATION & MULTI-CHANNEL PROFILES (v11)
# ==============================================================================
def send_telegram_msg(token: Optional[str], chat_id: Optional[str], text: str) -> tuple[bool, str]:
    if not token or not chat_id:
        return False, "Missing Bot Token or Chat ID"
    token = token.strip()
    chat_id = str(chat_id).strip()
    if not token or not chat_id:
        return False, "Empty Bot Token or Chat ID"
    url = f"https://api.telegram.org/bot{token}/sendMessage"
    payload = urllib.parse.urlencode({"chat_id": chat_id, "text": text, "parse_mode": "HTML"}).encode("utf-8")
    try:
        req = urllib.request.Request(url, data=payload, method="POST")
        with urllib.request.urlopen(req, timeout=10) as resp:
            body = json.loads(resp.read().decode("utf-8", errors="ignore"))
            if body.get("ok"):
                return True, "Sent"
            return False, body.get("description", "Telegram API error")
    except Exception as e:
        return False, str(e)

class TelegramTestRequest(BaseModel):
    bot_token: str
    chat_id: str

@app.post("/api/telegram/test")
def test_telegram(req: TelegramTestRequest):
    ok, msg = send_telegram_msg(
        req.bot_token, req.chat_id,
        "🛕 <b>Dhamma Studio Hub Pro v14</b>\n✅ Telegram အကြောင်းကြားစနစ် ချိတ်ဆက်မှု အောင်မြင်ပါသည်!"
    )
    if not ok:
        raise HTTPException(400, f"Telegram Error: {msg}")
    return {"ok": True, "message": msg}

def get_profiles_file() -> Path:
    if os.path.exists("/content/drive/MyDrive"):
        ddir = Path("/content/drive/MyDrive/DhammaStudioHub")
        ddir.mkdir(parents=True, exist_ok=True)
        return ddir / "channel_profiles.json"
    return DATA_DIR / "channel_profiles.json"

def load_profiles_dict() -> Dict[str, Any]:
    pf = get_profiles_file()
    if pf.exists():
        try:
            data = json.loads(pf.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                return data
        except Exception:
            pass
    return {}

def save_profiles_dict(data: Dict[str, Any]):
    pf = get_profiles_file()
    pf.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")

class ProfileSaveRequest(BaseModel):
    name: str
    config: Dict[str, Any]

@app.get("/api/profiles")
def api_list_profiles():
    return {"profiles": load_profiles_dict(), "drive_synced": os.path.exists("/content/drive/MyDrive")}

@app.post("/api/profiles")
def api_save_profile(req: ProfileSaveRequest):
    clean = req.name.strip()[:40]
    if not clean:
        raise HTTPException(400, "Profile name required")
    data = load_profiles_dict()
    data[clean] = req.config
    save_profiles_dict(data)
    return {"ok": True, "name": clean, "profiles": data}

@app.delete("/api/profiles/{name}")
def api_delete_profile(name: str):
    data = load_profiles_dict()
    if name in data:
        del data[name]
        save_profiles_dict(data)
    return {"ok": True, "profiles": data}


# ==============================================================================
# v14: TELEGRAM DIRECT MEDIA UPLOAD (PHOTO & VIDEO < 48MB) + WHISPER AUTO-SRT
# ==============================================================================
def _send_telegram_multipart(token: str, method: str, fields: Dict[str, str], file_field: str, file_path: Path, mime_type: str) -> tuple[bool, str]:
    boundary = f"----DhammaBoundary{uuid.uuid4().hex}"
    body = bytearray()
    for k, v in fields.items():
        body.extend(f"--{boundary}\r\n".encode("utf-8"))
        body.extend(f'Content-Disposition: form-data; name="{k}"\r\n\r\n'.encode("utf-8"))
        body.extend(f"{v}\r\n".encode("utf-8"))
    body.extend(f"--{boundary}\r\n".encode("utf-8"))
    body.extend(f'Content-Disposition: form-data; name="{file_field}"; filename="{file_path.name}"\r\n'.encode("utf-8"))
    body.extend(f"Content-Type: {mime_type}\r\n\r\n".encode("utf-8"))
    body.extend(file_path.read_bytes())
    body.extend(f"\r\n--{boundary}--\r\n".encode("utf-8"))

    url = f"https://api.telegram.org/bot{token.strip()}/{method}"
    req = urllib.request.Request(
        url, data=bytes(body), method="POST",
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"}
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            res = json.loads(resp.read().decode("utf-8", errors="ignore"))
            if res.get("ok"):
                return True, "Sent"
            return False, res.get("description", "Telegram API error")
    except Exception as e:
        return False, str(e)

def send_telegram_photo(token: Optional[str], chat_id: Optional[str], photo_path: Path, caption: str) -> tuple[bool, str]:
    if not token or not chat_id or not photo_path.exists():
        return False, "Missing params"
    return _send_telegram_multipart(
        token, "sendPhoto",
        {"chat_id": str(chat_id).strip(), "caption": caption[:1000], "parse_mode": "HTML"},
        "photo", photo_path, "image/jpeg"
    )

def send_telegram_video(token: Optional[str], chat_id: Optional[str], video_path: Path, caption: str) -> tuple[bool, str]:
    if not token or not chat_id or not video_path.exists():
        return False, "Missing params"
    size_mb = video_path.stat().st_size / (1024 * 1024)
    if size_mb > 48.0:
        return False, f"File too large for Telegram Bot API ({size_mb:.1f} MB > 48 MB)"
    return _send_telegram_multipart(
        token, "sendVideo",
        {"chat_id": str(chat_id).strip(), "caption": caption[:1000], "parse_mode": "HTML", "supports_streaming": "true"},
        "video", video_path, "video/mp4"
    )

WHISPER_JOBS: Dict[str, Dict[str, Any]] = {}
WHISPER_MODEL_CACHE: Dict[str, Any] = {}

def _fmt_srt_ts(sec: float) -> str:
    ms = int(round((sec - int(sec)) * 1000))
    total = int(sec)
    if ms >= 1000:
        total += 1
        ms -= 1000
    h = total // 3600
    m = (total % 3600) // 60
    s = total % 60
    return f"{h:02d}:{m:02d}:{s:02d},{ms:03d}"

class WhisperRequest(BaseModel):
    audio_path: str
    language: str = "my"
    model_size: str = "small"
    clip_start: Optional[str] = None
    clip_end: Optional[str] = None

def _run_whisper_worker(wid: str, req: WhisperRequest):
    tmp_wav = Path(f"/tmp/whisper_{wid}.wav")
    try:
        WHISPER_JOBS[wid].update({"status": "running", "percent": 12, "stage": "🎙️ အသံဖိုင် ပြင်ဆင်နေသည်..."})
        if not os.path.exists(req.audio_path):
            raise FileNotFoundError("အသံဖိုင် ရှာမတွေ့ပါ")

        ss = parse_time_str(req.clip_start)
        to = parse_time_str(req.clip_end)
        cmd = ["ffmpeg", "-y"]
        if ss is not None and ss > 0:
            cmd += ["-ss", str(ss)]
        cmd += ["-i", req.audio_path]
        if to is not None:
            clen = to - (ss or 0.0)
            if clen > 0.5:
                cmd += ["-t", str(clen)]
        cmd += ["-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", str(tmp_wav)]
        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        WHISPER_JOBS[wid].update({"percent": 28, "stage": f"🧠 Whisper ({req.model_size}) Model ဖွင့်နေသည်..."})
        from faster_whisper import WhisperModel
        mkey = req.model_size if req.model_size in ("tiny", "base", "small", "medium", "large-v3-turbo") else "small"
        if mkey not in WHISPER_MODEL_CACHE:
            device = "cuda" if GPU_NAME else "cpu"
            compute = "float16" if GPU_NAME else "int8"
            WHISPER_MODEL_CACHE[mkey] = WhisperModel(mkey, device=device, compute_type=compute)
        model = WHISPER_MODEL_CACHE[mkey]

        WHISPER_JOBS[wid].update({"percent": 45, "stage": "📝 စာတန်းထိုး (SRT) အလိုအလျောက် ရေးနေသည်..."})
        lang = None if req.language == "auto" else req.language
        segments, info = model.transcribe(str(tmp_wav), language=lang, vad_filter=True)
        total_dur = max(1.0, float(getattr(info, "duration", 0.0) or probe_duration(str(tmp_wav)) or 1.0))

        srt_lines = []
        idx = 1
        for seg in segments:
            txt = seg.text.strip()
            if not txt:
                continue
            srt_lines.append(f"{idx}\n{_fmt_srt_ts(seg.start)} --> {_fmt_srt_ts(seg.end)}\n{txt}\n")
            idx += 1
            pct = min(96, 45 + int(50 * (seg.end / total_dur)))
            WHISPER_JOBS[wid]["percent"] = pct
            WHISPER_JOBS[wid]["detail"] = f"{idx - 1} ကြောင်း ပြီးပြီ ({int(seg.end)}s / {int(total_dur)}s)"

        srt_path = UPLOADS_DIR / f"auto_sub_{int(time.time())}_{wid}.srt"
        srt_path.write_text("\n".join(srt_lines), encoding="utf-8")
        WHISPER_JOBS[wid].update({
            "status": "done", "percent": 100,
            "stage": f"✅ စာတန်းထိုး {idx - 1} ကြောင်း ထုတ်ပြီးပါပြီ!",
            "detail": srt_path.name,
            "srt_path": str(srt_path),
            "filename": srt_path.name,
            "count": idx - 1
        })
    except Exception as e:
        WHISPER_JOBS[wid].update({"status": "error", "stage": "❌ Whisper Error", "detail": str(e), "error": str(e)})
    finally:
        tmp_wav.unlink(missing_ok=True)

@app.post("/api/whisper/transcribe")
def api_whisper_start(req: WhisperRequest):
    wid = uuid.uuid4().hex[:8]
    WHISPER_JOBS[wid] = {"status": "running", "percent": 5, "stage": "⏳ Whisper စတင်နေသည်...", "detail": "", "srt_path": None}
    threading.Thread(target=_run_whisper_worker, args=(wid, req), daemon=True).start()
    return {"whisper_id": wid}

@app.get("/api/whisper/status/{wid}")
def api_whisper_status(wid: str):
    if wid not in WHISPER_JOBS:
        raise HTTPException(404, "Whisper job not found")
    return WHISPER_JOBS[wid]
