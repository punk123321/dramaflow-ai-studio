"""Builds tools/dramaflow_dhamma_all_in_one_colab.ipynb: ONE Colab notebook that runs the DramaFlow backend, the AI News Studio
backend AND the user's Dhamma Studio Hub Pro v14 server together (three local servers, three Cloudflare tunnels, three URLs).

The DramaFlow cells come from build_standalone_notebook.py (so they can never drift from the backend code). The Dhamma
files in tools/dhamma_hub/ (index.html, server.py, setup_cell.py) are the user's own, copied unchanged from their notebook.
Only two things are new here: the intro and the launcher cell (no `pkill -f uvicorn` of everything, which would kill the
other server). Run from the repo root:  python3 tools/build_all_in_one_notebook.py   (add --check to only compare)."""
import base64
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_standalone_notebook as std  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
HUB = ROOT / "tools" / "dhamma_hub"
OUT = ROOT / "tools" / "dramaflow_dhamma_all_in_one_colab.ipynb"
NEWS = ROOT / "tools" / "news_backend_colab.py"
SHORTS = ROOT / "tools" / "shorts_studio"
R2R = ROOT / "tools" / "recap_to_recap"
ORIG = ROOT / "tools" / "original_recap"
GATEWAY = ROOT / "tools" / "gateway" / "gateway.py"

INTRO = """# DramaFlow — Backend အားလုံး၊ Notebook တစ်ခုတည်း
DramaFlow backend (Recap · Link ဆွဲ · Creator Studio · Nursery · Colab Render) နဲ့ **AI News Studio backend** (News Video) နဲ့ **Dhamma Studio Hub Pro v14** (Whisper Auto-SRT · Multi-Shorts · Live Preview) နဲ့ **Shorts Studio** (AI Highlight · 9:16 Short) နဲ့ **Recap to Recap** (YouTube → commentary recap MP4) နဲ့ **Original Recap Studio** (ဇာတ်လမ်းပြော recap + Viral Shorts + Thumbnail) ကို Colab တစ်ခုတည်းမှာ တစ်ပြိုင်နက် run တယ်။ Server ခြောက်ခုက သီးခြားစီ (port 8000၊ 8001၊ 7860၊ 8002၊ 8003၊ 8004) ပြေးပြီး **gateway** (port 8080) တစ်ခုက တစ်ခုတည်းသော tunnel ကနေ လမ်းကြောင်းခွဲပေးလို့ **URL တစ်ခုတည်း** ထွက်မယ် — တစ်ခုချင်း ကုဒ်ကို မပြင်ထားဘူး (News ကိုတော့ စာအုပ်ထဲမှာ run လို့ရအောင် အဆုံးက server စတင်တဲ့ အပိုင်းကိုပဲ ဖယ်ထားတယ်)။

**သုံးပုံ**
1. Colab > File > Upload notebook > ဒီဖိုင်ကို ရွေး (GPU runtime ရွေးရင် Whisper / FFmpeg ပိုမြန်တယ်)
2. Cell တွေကို အစီအစဉ်အတိုင်း **တစ်ခုချင်း run** (Cell 1 → … → Cell 5e Dhamma setup → 5f → News cell (…news_main.py) → Cell 5g Shorts setup → Shorts cell (…shorts_server.py) → Cell 5h Recap to Recap setup → Recap to Recap cell (…recap_backend.py) → Cell 5i Original Recap setup → Original Recap cell (…original_recap_backend.py) → Gateway cell (…/gateway.py) → နောက်ဆုံး Launcher cell)
3. Launcher က ထုတ်ပေးတဲ့ `https://….trycloudflare.com#TOKEN` **တစ်ကြောင်းတည်း** ကို DramaFlow app ရဲ့ **Settings → Colab Backend** မှာ ထည့်ပါ။ Recap · Creator Studio · Nursery · News Video · Shorts Studio · Dhamma Studio အားလုံး အဲဒီ address ကိုပဲ သုံးမယ် (တခြားနေရာ ထပ်ထည့်စရာ မလို၊ Settings ထဲက "စစ်ကြည့်မယ်" နဲ့ server လေးခု ✓/✗ ကြည့်လို့ရ)။
4. Colab ရပ်ရင်/ပိတ်ရင် URL ပြောင်းမယ် — Launcher cell ကို ပြန် run ပြီး အသစ်ယူ၊ app Settings မှာ ပြန်ထည့်။ Dhamma မလိုရင် `START_DHAMMA`၊ News မလိုရင် `START_NEWS`၊ Shorts မလိုရင် `START_SHORTS`၊ Recap to Recap မလိုရင် `START_R2R`၊ Original Recap မလိုရင် `START_ORIGINAL` ကို Launcher ထဲမှာ ပိတ်ပါ။

**သတိ:** GPU တစ်ခုတည်းကို အားလုံး မျှသုံးတယ် — Whisper ကို (Dhamma Auto-SRT နဲ့ Shorts စာတန်း) တပြိုင်နက် မ run ပါနဲ့ (memory ပြည့်နိုင်တယ်)။ DramaFlow Studio ဖိုင်တွေက Colab runtime နဲ့အတူ ပျောက်မယ် (Cell 5d နဲ့ Drive သိမ်းလို့ရ)။
**YouTube cookies / upload:** Cell 5b၊ 5c က DramaFlow အတွက်ပဲ (ရွေးချယ်ခွင့်)။
"""

DHAMMA_HEAD = """# Cell 5e: Dhamma Studio Hub Pro v14 — setup (ရွေးချယ်ခွင့်၊ Dhamma မသုံးရင် ကျော်လို့ရ — FFmpeg, မြန်မာဖောင့်, HD ရှုခင်းပုံ ၂၀ မျိုး)
# (ခင်ဗျားရဲ့ မူရင်း "၁။ Setup" cell ကို မပြင်ဘဲ ထည့်ထားတယ်)
"""


def files_cell():
    idx = base64.b64encode((HUB / "index.html").read_bytes()).decode()
    srv = base64.b64encode((HUB / "server.py").read_bytes()).decode()
    return f'''# Cell 5f: Dhamma Studio Hub Pro v14 — page + server ဖိုင် ရေးထည့် (ခင်ဗျားရဲ့ မူရင်း index.html / server.py၊ မပြင်ဘူး)
import base64
from pathlib import Path

APP_DIR = Path("/content/dhamma_pro")
APP_DIR.mkdir(parents=True, exist_ok=True)
(APP_DIR / "index.html").write_bytes(base64.b64decode("{idx}"))
(APP_DIR / "server.py").write_bytes(base64.b64decode("{srv}"))
print("Dhamma Studio Hub ဖိုင်တွေ ရေးပြီး:", [p.name for p in APP_DIR.iterdir() if p.is_file()])'''


def write_cell(path, src):
    """A cell that makes the folder and writes the file. (`%%writefile` fails with FileNotFoundError when the folder is not there,
    and nothing else creates these folders, so the folder is made here, in the same cell.) The file is written byte for byte:
    the quoted heredoc does no expansion."""
    assert "\nPYEOF" not in src and not src.startswith("PYEOF"), "source contains the heredoc end marker"
    folder = path.rsplit("/", 1)[0]
    return f"%%bash\nmkdir -p {folder}\ncat > {path} <<'PYEOF'\n" + src.rstrip("\n") + "\nPYEOF\necho \"written: " + path + "\""


def news_cell():
    """The AI News Studio backend as a module: the file as it is, minus the cell-style launcher at the end (the Launcher cell
    starts it on port 8001), and its token can come from the Launcher (NEWS_TOKEN) so the printed address is right."""
    src = NEWS.read_text(encoding="utf-8")
    cut = src.index("def _serve():")
    src = src[:cut].rstrip("\n") + "\n"
    old = "TOKEN = secrets.token_urlsafe(16)"
    assert old in src, "news token line changed"
    src = src.replace(old, 'TOKEN = __import__("os").environ.get("NEWS_TOKEN") or secrets.token_urlsafe(16)', 1)
    return write_cell("/content/news_backend/news_main.py", src)


def gateway_cell():
    """The one-address gateway (tools/gateway/gateway.py, standard library only): the Launcher runs it on port 8080 behind the ONE tunnel."""
    return write_cell("/content/gateway/gateway.py", GATEWAY.read_text(encoding="utf-8"))


def shorts_setup_cell():
    return '''# Cell 5g: Shorts Studio — package တပ်ဆင် (ရွေးချယ်ခွင့်၊ Shorts မသုံးရင် ကျော်လို့ရ)
# (opencv ကို မဖျက်ဘူး၊ ရှိပြီးသား FFmpeg / cloudflared / မြန်မာဖောင့်ကို Cell 1 က တပ်ပြီးသား)
!pip -q install --upgrade yt-dlp faster-whisper opencv-python-headless deep-translator numpy nvidia-cublas-cu12 nvidia-cudnn-cu12
print("Shorts Studio packages ready")'''


def shorts_cell():
    """The Shorts Studio server (tools/shorts_studio/server.py) written as shorts_server.py (its own name, so it does not clash with
    Dhamma's server.py); the Launcher starts it on port 8002."""
    return write_cell("/content/shorts_studio/shorts_server.py", (SHORTS / "server.py").read_text(encoding="utf-8"))


def r2r_setup_cell():
    return '''# Cell 5h: Recap to Recap — package တပ်ဆင် (ရွေးချယ်ခွင့်၊ မသုံးရင် ကျော်လို့ရ)
# (FFmpeg / မြန်မာဖောင့်ကို Cell 1 က တပ်ပြီးသား)
!pip -q install --upgrade yt-dlp edge-tts google-genai faster-whisper nest_asyncio pydantic
print("Recap to Recap packages ready")'''


def r2r_cell():
    """The user's own Recap to Recap server (tools/recap_to_recap/recap_backend.py, copied unchanged) written as recap_backend.py;
    the Launcher starts it on port 8003 (the gateway's /r2r prefix)."""
    return write_cell("/content/recap_to_recap/recap_backend.py", (R2R / "recap_backend.py").read_text(encoding="utf-8"))


def orig_setup_cell():
    return '''# Cell 5i: Original Recap Studio — package + Nara Mini v1 တပ်ဆင် (ရွေးချယ်ခွင့်၊ မသုံးရင် ကျော်လို့ရ)
# (FFmpeg / မြန်မာဖောင့်ကို Cell 1 က တပ်ပြီးသား)
!apt-get install -y -qq espeak-ng > /dev/null 2>&1
!pip -q install --upgrade yt-dlp edge-tts google-genai faster-whisper nest_asyncio pydantic huggingface_hub onnxruntime soundfile
# Nara Mini v1 (မရရင် Edge-TTS နဲ့ အစားထိုးပြီး ဆက်သွားမယ်)
# `git clone` က model ဖိုင်တွေကို Git-LFS pointer (၁၃၃ byte) အဖြစ်ပဲ ယူတတ်လို့ huggingface_hub နဲ့ အစစ်ကို ဆွဲတယ်
import os, sys, subprocess, textwrap
from pathlib import Path
NARA = Path("/content/nara-mini-v1")
try:
    from huggingface_hub import snapshot_download
    snapshot_download(repo_id="YeeNyunn/nara-mini-v1", local_dir=str(NARA),
                      allow_patterns=["*.py", "*.json", "*.txt", "*.tsv", "LICENSE", "NOTICE", "SHA256SUMS", "frontend/*", "onnx/*"])
    if (NARA / "requirements.txt").exists():
        subprocess.run([sys.executable, "-m", "pip", "-q", "install", "-r", str(NARA / "requirements.txt")], check=False)
    small = [f.name for f in NARA.glob("onnx/*/*.onnx") if f.stat().st_size < 100_000]
    if small:
        print("⚠ Nara model ဖိုင်တချို့ pointer ပဲ ရှိနေတယ် (Edge-TTS နဲ့ အစားထိုးမယ်):", small[:3])
except Exception as e:
    print("⚠ Nara Mini ဆွဲလို့ မရဘူး — Edge-TTS နဲ့ ဆက်သွားမယ်:", e)

# Original Recap server က `synthesize.py --speaker "Ko Banyar" ...` လို့ ခေါ်တယ်၊ Nara ရဲ့ တကယ့် CLI က `--voice ko-banyar`။
# server ဖိုင်ကို မပြင်ဘဲ ကြားခံ (wrapper) လေးနဲ့ ဆက်ပေးတယ် — မူရင်းကို synthesize_orig.py ဆိုပြီး ထားတယ်။
real, orig = NARA / "synthesize.py", NARA / "synthesize_orig.py"
if real.exists() and not orig.exists():
    real.rename(orig)
if orig.exists():
    real.write_text(textwrap.dedent("""\\
        import runpy, sys
        from pathlib import Path
        VOICES = {"ko banyar": "ko-banyar", "htet myat": "htet-myat", "shoon": "shoon", "thazin": "thazin"}
        argv, out, i = sys.argv[1:], [], 0
        while i < len(argv):
            if argv[i] == "--speaker" and i + 1 < len(argv):
                v = argv[i + 1].strip().lower()
                out += ["--voice", VOICES.get(v, v.replace(" ", "-"))]
                i += 2
            else:
                out.append(argv[i])
                i += 1
        target = str(Path(__file__).with_name("synthesize_orig.py"))
        sys.argv = [target] + out
        runpy.run_path(target, run_name="__main__")
    """), encoding="utf-8")
print("Original Recap Studio packages ready · Nara Mini:", "OK" if orig.exists() else "မရ (Edge-TTS သုံးမယ်)")'''


def orig_cell():
    """The user's own Original Recap Studio server (tools/original_recap/original_recap_backend.py, copied unchanged) written as
    original_recap_backend.py; the Launcher starts it on port 8004 (the gateway's /orig prefix)."""
    return write_cell("/content/original_recap/original_recap_backend.py", (ORIG / "original_recap_backend.py").read_text(encoding="utf-8"))


LAUNCHER = '''# Cell 6: DramaFlow + Dhamma + News + Shorts + Recap to Recap + Original Recap — server ခြောက်ခု၊ URL တစ်ခုတည်း (gateway) (ဒီ cell က ဆက်လည်ပတ်နေရမယ် — မရပ်ပါနဲ့)
import os, re, secrets, subprocess, threading, time
from pathlib import Path

START_DHAMMA = True  # @param {type:"boolean"}
ACCESS_PIN = ""  # @param {type:"string"}
START_NEWS = True  # @param {type:"boolean"}
START_SHORTS = True  # @param {type:"boolean"}
START_R2R = True  # @param {type:"boolean"}
START_ORIGINAL = True  # @param {type:"boolean"}
GEMINI_API_KEY = ""  # @param {type:"string"} (ရွေးချယ်ခွင့် — မထည့်ရင် app Settings ထဲက key ကို app က ပို့ပေးတယ်)

# ဒီ cell ကို ပြန် run ရင် အရင် server / tunnel တွေကိုပဲ ရပ် (တခြား process ကို မထိဘူး)
for pat in ("uvicorn main:app", "uvicorn server:app", "uvicorn news_main:app", "uvicorn shorts_server:app", "uvicorn recap_backend:app", "uvicorn original_recap_backend:app", "gateway.py", "cloudflared tunnel"):
    subprocess.run(["pkill", "-f", pat], stderr=subprocess.DEVNULL)
time.sleep(1)
DHAMMA_URL_FILE = Path("/tmp/dhamma_url.txt")  # the DramaFlow server hands this address to the app (GET /dhamma/url)
DHAMMA_URL_FILE.unlink(missing_ok=True)


def open_tunnel(port):
    proc = subprocess.Popen(["cloudflared", "tunnel", "--url", f"http://localhost:{port}", "--no-autoupdate"],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    url = None
    for line in proc.stdout:
        m = re.search(r"https://[a-zA-Z0-9-]+\\.trycloudflare\\.com", line)
        if m:
            url = m.group(0)
            break
    threading.Thread(target=lambda: [None for _ in proc.stdout], daemon=True).start()  # keep the tunnel's pipe drained
    return proc, url


# 1) DramaFlow backend (port 8000)
TOKEN = secrets.token_urlsafe(18)
df_server = subprocess.Popen(
    ["uvicorn", "main:app", "--host", "127.0.0.1", "--port", "8000", "--log-level", "warning"],
    cwd="/content/dramaflow_backend", env=dict(os.environ, APP_TOKEN=TOKEN),
)
time.sleep(4)
if df_server.poll() is not None:
    raise SystemExit("DramaFlow server မတက်ဘူး — အပေါ်က error ကို ကြည့်ပါ (Cell 1 run ပြီးလား)")

# 2) Dhamma Studio Hub (port 7860), only when asked and when Cell 5e / 5f were run
dh_server = None
dhamma_dir = Path("/content/dhamma_pro")
if START_DHAMMA:
    if not (dhamma_dir / "server.py").exists():
        print("⚠️ Dhamma ဖိုင် မရှိသေးဘူး — Cell 5e နဲ့ 5f ကို အရင် run ပါ။ DramaFlow ကိုပဲ စတင်မယ်။")
    else:
        denv = dict(os.environ)
        if ACCESS_PIN.strip():
            denv["DHAMMA_ACCESS_PIN"] = ACCESS_PIN.strip()
        else:
            denv.pop("DHAMMA_ACCESS_PIN", None)
        dh_server = subprocess.Popen(
            ["uvicorn", "server:app", "--host", "127.0.0.1", "--port", "7860", "--app-dir", str(dhamma_dir)],
            stdout=open("/tmp/dhamma_server.log", "w"), stderr=subprocess.STDOUT, env=denv,
        )
        time.sleep(3)
        if dh_server.poll() is not None:
            print("⚠️ Dhamma server မတက်ဘူး — /tmp/dhamma_server.log ထဲက နောက်ဆုံးစာတန်းတွေ:")
            print(Path("/tmp/dhamma_server.log").read_text(errors="replace")[-1500:])
            dh_server = None

# 3) AI News Studio backend (port 8001), only when asked and when the News cell was run
nw_server = None
NEWS_TOKEN = TOKEN  # one token for the DramaFlow and the News server, so the app needs only one
news_dir = Path("/content/news_backend")
if START_NEWS:
    if not (news_dir / "news_main.py").exists():
        print("⚠️ News ဖိုင် မရှိသေးဘူး — News cell (…/news_main.py`) ကို အရင် run ပါ။ News မပါဘဲ စတင်မယ်။")
    else:
        nw_server = subprocess.Popen(
            ["uvicorn", "news_main:app", "--host", "127.0.0.1", "--port", "8001", "--app-dir", str(news_dir), "--log-level", "warning"],
            stdout=open("/tmp/news_server.log", "w"), stderr=subprocess.STDOUT, env=dict(os.environ, NEWS_TOKEN=NEWS_TOKEN),
        )
        time.sleep(3)
        if nw_server.poll() is not None:
            print("⚠️ News server မတက်ဘူး — /tmp/news_server.log ထဲက နောက်ဆုံးစာတန်းတွေ:")
            print(Path("/tmp/news_server.log").read_text(errors="replace")[-1500:])
            nw_server = None

# 4) Shorts Studio (port 8002), only when asked and when Cell 5g and the Shorts cell were run
sh_server = None
shorts_dir = Path("/content/shorts_studio")
if START_SHORTS:
    if not (shorts_dir / "shorts_server.py").exists():
        print("⚠️ Shorts ဖိုင် မရှိသေးဘူး — Cell 5g နဲ့ Shorts cell (…/shorts_server.py`) ကို အရင် run ပါ။ Shorts မပါဘဲ စတင်မယ်။")
    else:
        import glob
        libs = set()
        for pattern in ["/usr/local/lib/python*/dist-packages/nvidia/*/lib", "/usr/local/cuda*/lib64", "/usr/lib/x86_64-linux-gnu"]:
            libs.update(p for p in glob.glob(pattern) if os.path.isdir(p))
        senv = dict(os.environ, LD_LIBRARY_PATH=":".join(sorted(libs)) + ":" + os.environ.get("LD_LIBRARY_PATH", ""))
        sh_server = subprocess.Popen(
            ["uvicorn", "shorts_server:app", "--host", "127.0.0.1", "--port", "8002", "--app-dir", str(shorts_dir), "--log-level", "warning"],
            stdout=open("/tmp/shorts_server.log", "w"), stderr=subprocess.STDOUT, env=senv,
        )
        time.sleep(4)
        if sh_server.poll() is not None:
            print("⚠️ Shorts server မတက်ဘူး — /tmp/shorts_server.log ထဲက နောက်ဆုံးစာတန်းတွေ:")
            print(Path("/tmp/shorts_server.log").read_text(errors="replace")[-1500:])
            sh_server = None

# 5) Recap to Recap (port 8003), only when asked and when Cell 5h and the Recap to Recap cell were run
r2_server = None
r2r_dir = Path("/content/recap_to_recap")
if START_R2R:
    if not (r2r_dir / "recap_backend.py").exists():
        print("⚠️ Recap to Recap ဖိုင် မရှိသေးဘူး — Cell 5h နဲ့ Recap to Recap cell (…/recap_backend.py) ကို အရင် run ပါ။ ၎င်းမပါဘဲ စတင်မယ်။")
    else:
        r2r_dir.mkdir(parents=True, exist_ok=True)
        r2_server = subprocess.Popen(
            ["uvicorn", "recap_backend:app", "--host", "127.0.0.1", "--port", "8003", "--app-dir", str(r2r_dir), "--log-level", "warning"],
            cwd=str(r2r_dir), stdout=open("/tmp/r2r_server.log", "w"), stderr=subprocess.STDOUT, env=dict(os.environ),
        )
        time.sleep(4)
        if r2_server.poll() is not None:
            print("⚠️ Recap to Recap server မတက်ဘူး — /tmp/r2r_server.log ထဲက နောက်ဆုံးစာတန်းတွေ:")
            print(Path("/tmp/r2r_server.log").read_text(errors="replace")[-1500:])
            r2_server = None

# 5b) Original Recap Studio (port 8004), only when asked and when Cell 5i and the Original Recap cell were run
or_server = None
or_dir = Path("/content/original_recap")
if START_ORIGINAL:
    if not (or_dir / "original_recap_backend.py").exists():
        print("⚠️ Original Recap ဖိုင် မရှိသေးဘူး — Cell 5i နဲ့ Original Recap cell (…/original_recap_backend.py) ကို အရင် run ပါ။ ၎င်းမပါဘဲ စတင်မယ်။")
    else:
        or_env = dict(os.environ)
        if GEMINI_API_KEY.strip():
            or_env["GEMINI_API_KEY"] = GEMINI_API_KEY.strip()
        or_server = subprocess.Popen(
            ["uvicorn", "original_recap_backend:app", "--host", "127.0.0.1", "--port", "8004", "--app-dir", str(or_dir), "--log-level", "warning"],
            cwd=str(or_dir), stdout=open("/tmp/original_server.log", "w"), stderr=subprocess.STDOUT, env=or_env,
        )
        time.sleep(4)
        if or_server.poll() is not None:
            print("⚠️ Original Recap server မတက်ဘူး — /tmp/original_server.log ထဲက နောက်ဆုံးစာတန်းတွေ:")
            print(Path("/tmp/original_server.log").read_text(errors="replace")[-1500:])
            or_server = None

# 6) ONE public address: the gateway (port 8080) sends /news -> News, /shorts -> Shorts, /r2r -> Recap to Recap, /orig -> Original Recap, / /api /assets -> Dhamma, the rest -> DramaFlow
gw_file = Path("/content/gateway/gateway.py")
if not gw_file.exists():
    raise SystemExit("Gateway ဖိုင် မရှိသေးဘူး — Gateway cell (…/gateway.py) ကို အရင် run ပါ")
gw_server = subprocess.Popen(["python3", str(gw_file), "8080"], stdout=open("/tmp/gateway.log", "w"), stderr=subprocess.STDOUT)
time.sleep(1)
print("Public URL ခဏစောင့်ပါ ...")
tunnel, url = open_tunnel(8080)
if url and dh_server:
    DHAMMA_URL_FILE.write_text(url, encoding="utf-8")  # the app asks /dhamma/url: same address (the gateway sends it to Dhamma)

print("\\n" + "=" * 70)
print("DramaFlow app → Settings → Colab Backend ကွက်မှာ ဒီတစ်ကြောင်းတည်းကို ကူးထည့်ပါ (တခြားနေရာ ဘာမှ ထပ်ထည့်စရာ မလို):")
print(f"{url}#{TOKEN}" if url else "(URL မရဘူး — cell ကို ပြန် run ပါ)")
print()
print("လက်ရှိ ပြေးနေတဲ့ server တွေ:")
print("  • DramaFlow (Recap · Creator Studio · Nursery · Render): ✓")
print("  • News Video:", "✓" if nw_server else "— (မစတင်ဘူး)")
print("  • Shorts Studio:", "✓" if sh_server else "— (မစတင်ဘူး)")
print("  • Recap to Recap:", "✓" if r2_server else "— (မစတင်ဘူး)")
print("  • Original Recap Studio:", "✓" if or_server else "— (မစတင်ဘူး)")
print("  • Dhamma Studio Hub:", "✓" + (" (PIN ကို page ထဲမှာ ထည့်ရမယ်)" if ACCESS_PIN.strip() else "") if dh_server else "— (မစတင်ဘူး)")
print("=" * 70)

# keep the cell (and the servers + tunnels) alive; say so if one dies
while True:
    time.sleep(60)
    if df_server.poll() is not None:
        print("⚠️ DramaFlow server ရပ်သွားပြီ — cell ကို ပြန် run ပါ")
        break
    if gw_server.poll() is not None:
        print("⚠️ Gateway ရပ်သွားပြီ — /tmp/gateway.log ကို ကြည့်ပါ၊ cell ကို ပြန် run ပါ")
        break
    if nw_server is not None and nw_server.poll() is not None:
        print("⚠️ News server ရပ်သွားပြီ — /tmp/news_server.log ကို ကြည့်ပါ")
        nw_server = None
    if sh_server is not None and sh_server.poll() is not None:
        print("⚠️ Shorts server ရပ်သွားပြီ — /tmp/shorts_server.log ကို ကြည့်ပါ")
        sh_server = None
    if r2_server is not None and r2_server.poll() is not None:
        print("⚠️ Recap to Recap server ရပ်သွားပြီ — /tmp/r2r_server.log ကို ကြည့်ပါ")
        r2_server = None
    if or_server is not None and or_server.poll() is not None:
        print("⚠️ Original Recap server ရပ်သွားပြီ — /tmp/original_server.log ကို ကြည့်ပါ")
        or_server = None
    if dh_server is not None and dh_server.poll() is not None:
        print("⚠️ Dhamma server ရပ်သွားပြီ — /tmp/dhamma_server.log ကို ကြည့်ပါ")
        dh_server = None'''


def build():
    base = std.build()
    cells = base["cells"]
    kinds = [("".join(c["source"]), c["cell_type"]) for c in cells]
    out = []
    for text, kind in kinds:
        if kind == "markdown":
            text = INTRO.rstrip("\n")
        if text.startswith("# Cell 6:"):
            out.append(("code", DHAMMA_HEAD + (HUB / "setup_cell.py").read_text(encoding="utf-8")))
            out.append(("code", files_cell()))
            out.append(("code", news_cell()))
            out.append(("code", shorts_setup_cell()))
            out.append(("code", shorts_cell()))
            out.append(("code", r2r_setup_cell()))
            out.append(("code", r2r_cell()))
            out.append(("code", orig_setup_cell()))
            out.append(("code", orig_cell()))
            out.append(("code", gateway_cell()))
            text = LAUNCHER
        out.append((kind, text))
    res = []
    for kind, text in out:
        c = {"cell_type": kind, "metadata": {}, "source": std.src(text)}
        if kind == "code":
            c.update(execution_count=None, outputs=[])
        res.append(c)
    base["cells"] = res
    return base


def render():
    return json.dumps(build(), ensure_ascii=False, indent=1) + "\n"


if __name__ == "__main__":
    if "--check" in sys.argv:
        same = OUT.exists() and OUT.read_text(encoding="utf-8") == render()
        print("same" if same else "DIFFERENT")
        sys.exit(0 if same else 1)
    OUT.write_text(render(), encoding="utf-8")
    print("written;", len(build()["cells"]), "cells")
