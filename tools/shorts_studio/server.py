import os
import uuid
import json
import wave
import subprocess
import numpy as np
import cv2
from fastapi import FastAPI, BackgroundTasks, HTTPException
from fastapi.responses import FileResponse
from pydantic import BaseModel
from faster_whisper import WhisperModel
from deep_translator import GoogleTranslator

app = FastAPI(title="Shorts Studio AI Backend v3")

WORK_DIR = "/content/shorts_jobs"
os.makedirs(WORK_DIR, exist_ok=True)

# Whisper is loaded the first time a job needs subtitles (not at start-up), so the server starts fast and shares the GPU
# politely with the other servers in the all-in-one notebook. GPU if there is one, else CPU (int8, smaller model).
_whisper = None


def get_whisper():
    global _whisper
    if _whisper is None:
        try:
            import ctranslate2
            on_gpu = ctranslate2.get_cuda_device_count() > 0
        except Exception:
            on_gpu = False
        size = os.environ.get("SHORTS_WHISPER") or ("medium" if on_gpu else "small")
        print(f"Loading Whisper '{size}' on {'GPU' if on_gpu else 'CPU'}...")
        _whisper = WhisperModel(size, device="cuda" if on_gpu else "cpu", compute_type="float16" if on_gpu else "int8")
    return _whisper

jobs = {}

class ShortRequest(BaseModel):
    url: str
    start_time: int = 0
    duration: int = 30
    language: str = "en_to_my"    # "en", "my", or "en_to_my"
    framing: str = "action_track" # "action_track", "face_track", or "blur_bg"
    burn_subtitles: bool = True

class HighlightRequest(BaseModel):
    url: str
    clip_duration: int = 30
    max_clips: int = 4
    pre_roll: int = 15

def _fmt_mmss(sec: int) -> str:
    return f"{sec // 60:02d}:{sec % 60:02d}"

def _pick_non_overlapping(candidates, clip_duration: int, max_clips: int, video_dur: int, pre_roll: int):
    candidates.sort(key=lambda x: x["score"], reverse=True)
    selected = []
    for c in candidates:
        start = max(0, int(c["peak_time"]) - pre_roll)
        if video_dur > 0 and start + clip_duration > video_dur:
            start = max(0, video_dur - clip_duration)
        if all(abs(start - s["start_time"]) >= clip_duration for s in selected):
            selected.append({
                "start_time": start,
                "duration": clip_duration,
                "raw_score": c["score"],
                "reason": c["reason"]
            })
        if len(selected) >= max_clips:
            break

    max_s = max((s["raw_score"] for s in selected), default=1.0) or 1.0
    results = []
    for idx, s in enumerate(selected, 1):
        viral_pct = min(99, max(75, int(75 + (s["raw_score"] / max_s) * 24)))
        end_t = s["start_time"] + s["duration"]
        results.append({
            "rank": idx,
            "start_time": s["start_time"],
            "duration": s["duration"],
            "label": f"{_fmt_mmss(s['start_time'])} - {_fmt_mmss(end_t)}",
            "viral_score": viral_pct,
            "reason": s["reason"]
        })
    return results

def format_ass_time(seconds: float) -> str:
    h = int(seconds // 3600)
    m = int((seconds % 3600) // 60)
    s = int(seconds % 60)
    cs = int((seconds - int(seconds)) * 100)
    return f"{h}:{m:02d}:{s:02d}.{cs:02d}"

def fast_download_clip(url: str, start_time: int, duration: int, out_path: str):
    """Direct seek via yt-dlp -g + ffmpeg -c copy (3-8 sec download)"""
    try:
        urls_raw = subprocess.check_output(
            [
                "yt-dlp", "-g", "--no-playlist",
                "-f", "bestvideo[height<=1080][ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best",
                url
            ],
            text=True, stderr=subprocess.DEVNULL, timeout=20
        ).strip().splitlines()

        if len(urls_raw) >= 2:
            cmd = [
                "ffmpeg", "-y",
                "-ss", str(start_time), "-i", urls_raw[0],
                "-ss", str(start_time), "-i", urls_raw[1],
                "-t", str(duration),
                "-c", "copy", "-movflags", "+faststart",
                out_path
            ]
        elif len(urls_raw) == 1:
            cmd = [
                "ffmpeg", "-y",
                "-ss", str(start_time), "-i", urls_raw[0],
                "-t", str(duration),
                "-c", "copy", "-movflags", "+faststart",
                out_path
            ]
        else:
            raise RuntimeError("No stream URLs found")

        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if os.path.exists(out_path) and os.path.getsize(out_path) > 50000:
            return
    except Exception:
        pass

    end_time = start_time + duration
    subprocess.run([
        "yt-dlp",
        "-f", "bestvideo[height<=720][ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best",
        "--download-sections", f"*{start_time}-{end_time}",
        "-N", "4",
        "-o", out_path,
        url
    ], check=True)

def get_face_crop_x(video_path: str, target_w: int, orig_w: int) -> int:
    try:
        face_cascade = cv2.CascadeClassifier(cv2.data.haarcascades + 'haarcascade_frontalface_default.xml')
        cap = cv2.VideoCapture(video_path)
        centers = []
        frame_idx = 0
        while cap.isOpened():
            ret, frame = cap.read()
            if not ret:
                break
            if frame_idx % 15 == 0:
                gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
                faces = face_cascade.detectMultiScale(gray, scaleFactor=1.1, minNeighbors=5, minSize=(40, 40))
                if len(faces) > 0:
                    x, y, w, h = max(faces, key=lambda b: b[2] * b[3])
                    centers.append(x + w / 2)
            frame_idx += 1
        cap.release()
        if centers:
            avg_cx = sum(centers) / len(centers)
            return max(0, min(int(avg_cx - target_w / 2), orig_w - target_w))
    except Exception:
        pass
    return int((orig_w - target_w) / 2)

def render_action_track(raw_vid: str, out_vid: str, ass_file: str, burn_subtitles: bool):
    """Dynamic 9:16 horizontal camera pan tracking main motion (sports/football)"""
    cap = cv2.VideoCapture(raw_vid)
    orig_w = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
    orig_h = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
    fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    target_w = min(orig_w, int(orig_h * 9 / 16))
    target_w -= target_w % 2

    raw_centers = []
    prev_gray = None
    last_cx = orig_w / 2.0
    scale_x = orig_w / 320.0

    while cap.isOpened():
        ret, frame = cap.read()
        if not ret:
            break
        small = cv2.resize(frame, (320, 180))
        gray = cv2.cvtColor(small, cv2.COLOR_BGR2GRAY)
        gray = cv2.GaussianBlur(gray, (5, 5), 0)

        if prev_gray is not None:
            diff = cv2.absdiff(prev_gray, gray)
            roi = diff[27:158, :]
            _, thresh = cv2.threshold(roi, 22, 255, cv2.THRESH_BINARY)
            col_energy = np.sum(thresh, axis=0)
            total_energy = np.sum(col_energy)
            if total_energy > 2000:
                xs = np.arange(320)
                last_cx = float(np.sum(xs * col_energy) / total_energy) * scale_x
        raw_centers.append(last_cx)
        prev_gray = gray
    cap.release()

    win = max(5, int(fps * 1.2))
    kernel = np.ones(win) / win
    padded = np.pad(raw_centers, (win // 2, win - 1 - win // 2), mode='edge')
    smooth_centers = np.convolve(padded, kernel, mode='valid')

    vf_out = "scale=1080:1920"
    if burn_subtitles and os.path.exists(ass_file):
        vf_out = f"{vf_out},ass={ass_file}"

    ffmpeg_cmd = [
        "ffmpeg", "-y",
        "-f", "rawvideo", "-vcodec", "rawvideo",
        "-pix_fmt", "bgr24", "-s", f"{target_w}x{orig_h}", "-r", f"{fps:.3f}",
        "-i", "-",
        "-i", raw_vid,
        "-map", "0:v:0", "-map", "1:a:0?",
        "-vf", vf_out,
        "-c:v", "libx264", "-preset", "ultrafast", "-crf", "23",
        "-c:a", "aac", "-b:a", "128k",
        "-shortest",
        out_vid
    ]
    proc = subprocess.Popen(ffmpeg_cmd, stdin=subprocess.PIPE)

    cap = cv2.VideoCapture(raw_vid)
    idx = 0
    while cap.isOpened():
        ret, frame = cap.read()
        if not ret:
            break
        cx = smooth_centers[min(idx, len(smooth_centers) - 1)]
        crop_x = max(0, min(int(cx - target_w / 2), orig_w - target_w))
        cropped = np.ascontiguousarray(frame[:, crop_x : crop_x + target_w])
        proc.stdin.write(cropped.tobytes())
        idx += 1

    cap.release()
    proc.stdin.close()
    proc.wait()
    if proc.returncode != 0:
        raise RuntimeError("FFmpeg action_track render failed")

def generate_ass_subtitles(audio_video_path: str, ass_path: str, lang_mode: str):
    whisper_lang = "my" if lang_mode == "my" else "en"
    wav_path = audio_video_path + ".wav"
    subprocess.run(["ffmpeg", "-y", "-i", audio_video_path, "-ar", "16000", "-ac", "1", "-f", "wav", wav_path], check=True)
    with wave.open(wav_path, "rb") as wf:
        audio_np = np.frombuffer(wf.readframes(wf.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0
    segments, _ = get_whisper().transcribe(audio_np, language=whisper_lang, vad_filter=True)

    translator = GoogleTranslator(source='en', target='my') if lang_mode == "en_to_my" else None
    font_name = "Noto Sans Myanmar" if lang_mode in ["my", "en_to_my"] else "Arial"

    header = f"""[Script Info]
ScriptType: v4.00+
PlayResX: 1080
PlayResY: 1920

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,{font_name},62,&H00FFFFFF,&H0000FFFF,&H00000000,&H80000000,-1,0,0,0,100,100,0,0,1,4,2,2,60,60,320,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
"""
    with open(ass_path, "w", encoding="utf-8") as f:
        f.write(header)
        for seg in segments:
            text = seg.text.strip()
            if not text:
                continue
            if translator:
                try:
                    text = translator.translate(text)
                except Exception:
                    pass
            f.write(f"Dialogue: 0,{format_ass_time(seg.start)},{format_ass_time(seg.end)},Default,,0,0,0,,{text}\n")

def run_pipeline(job_id: str, req: ShortRequest):
    job_dir = os.path.join(WORK_DIR, job_id)
    os.makedirs(job_dir, exist_ok=True)
    raw_vid = os.path.join(job_dir, "raw.mp4")
    ass_file = os.path.join(job_dir, "subs.ass")
    out_vid = os.path.join(job_dir, "final_short.mp4")

    try:
        jobs[job_id]["status"] = "downloading"
        fast_download_clip(req.url, req.start_time, req.duration, raw_vid)

        if req.burn_subtitles:
            jobs[job_id]["status"] = "transcribing"
            generate_ass_subtitles(raw_vid, ass_file, req.language)

        jobs[job_id]["status"] = "rendering"
        if req.framing == "action_track":
            render_action_track(raw_vid, out_vid, ass_file, req.burn_subtitles)
        else:
            cap = cv2.VideoCapture(raw_vid)
            orig_w = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
            orig_h = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
            cap.release()

            if req.framing == "face_track":
                target_w = min(orig_w, int(orig_h * 9 / 16))
                crop_x = get_face_crop_x(raw_vid, target_w, orig_w)
                vf = f"crop={target_w}:{orig_h}:{crop_x}:0,scale=1080:1920"
            else:
                vf = (
                    "split[original][copy];"
                    "[copy]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,boxblur=20:10[blurred];"
                    "[original]scale=1080:-2[fg];"
                    "[blurred][fg]overlay=(W-w)/2:(H-h)/2"
                )

            if req.burn_subtitles and os.path.exists(ass_file):
                vf = f"{vf},ass={ass_file}"

            subprocess.run([
                "ffmpeg", "-y", "-i", raw_vid,
                "-vf", vf,
                "-c:v", "libx264", "-preset", "ultrafast", "-crf", "23",
                "-c:a", "aac", "-b:a", "128k",
                out_vid
            ], check=True)

        jobs[job_id]["status"] = "completed"
        jobs[job_id]["output_path"] = out_vid
    except Exception as e:
        jobs[job_id]["status"] = "failed"
        jobs[job_id]["error"] = str(e)

@app.get("/health")
def health_check():
    try:
        import ctranslate2
        gpu = "cuda" if ctranslate2.get_cuda_device_count() > 0 else "cpu"
    except Exception:
        gpu = "cpu"
    return {"status": "online", "gpu": gpu}

@app.post("/find-highlights")
def find_highlights(req: HighlightRequest):
    try:
        meta_raw = subprocess.check_output(
            ["yt-dlp", "--dump-json", "--no-playlist", req.url],
            text=True, stderr=subprocess.DEVNULL
        )
        info = json.loads(meta_raw)
        video_dur = int(info.get("duration") or 0)
        heatmap = info.get("heatmap")

        if heatmap and len(heatmap) >= 3:
            candidates = [
                {"peak_time": float(pt.get("start_time", 0)), "score": float(pt.get("value", 0)), "reason": "Most Replayed Peak"}
                for pt in heatmap
            ]
            return {
                "method": "youtube_heatmap",
                "title": info.get("title", ""),
                "video_duration": video_dur,
                "highlights": _pick_non_overlapping(candidates, req.clip_duration, req.max_clips, video_dur, req.pre_roll)
            }

        tmp_dir = os.path.join(WORK_DIR, f"hl_{str(uuid.uuid4())[:6]}")
        os.makedirs(tmp_dir, exist_ok=True)
        aud_raw = os.path.join(tmp_dir, "aud.m4a")
        aud_wav = os.path.join(tmp_dir, "aud.wav")

        subprocess.run(["yt-dlp", "-f", "worstaudio/bestaudio", "--no-playlist", "-o", aud_raw, req.url], check=True)
        subprocess.run(["ffmpeg", "-y", "-i", aud_raw, "-ar", "8000", "-ac", "1", "-f", "wav", aud_wav], check=True)

        with wave.open(aud_wav, "rb") as wf:
            sr = wf.getframerate()
            samples = np.frombuffer(wf.readframes(wf.getnframes()), dtype=np.int16).astype(np.float32)

        sec_count = len(samples) // sr
        candidates = [
            {"peak_time": s, "score": float(np.sqrt(np.mean(samples[s*sr:(s+1)*sr] ** 2))), "reason": "High Audio Energy"}
            for s in range(sec_count)
        ]
        return {
            "method": "audio_energy",
            "title": info.get("title", ""),
            "video_duration": video_dur or sec_count,
            "highlights": _pick_non_overlapping(candidates, req.clip_duration, req.max_clips, video_dur or sec_count, req.pre_roll)
        }
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Highlight detection failed: {str(e)}")

@app.post("/process-short")
def create_short(req: ShortRequest, background_tasks: BackgroundTasks):
    job_id = str(uuid.uuid4())[:8]
    jobs[job_id] = {"status": "queued", "output_path": None, "error": None}
    background_tasks.add_task(run_pipeline, job_id, req)
    return {"job_id": job_id, "status": "queued"}

@app.get("/status/{job_id}")
def get_status(job_id: str):
    if job_id not in jobs:
        raise HTTPException(status_code=404, detail="Job not found")
    return jobs[job_id]

@app.get("/download/{job_id}")
def download_video(job_id: str):
    if job_id not in jobs or jobs[job_id]["status"] != "completed":
        raise HTTPException(status_code=400, detail="Video not ready")
    return FileResponse(jobs[job_id]["output_path"], media_type="video/mp4", filename=f"short_{job_id}.mp4")
