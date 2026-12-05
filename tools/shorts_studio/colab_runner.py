# Run inside Google Colab (T4 GPU Runtime) after uploading server.py
import os, glob, subprocess, threading, time, re, requests

subprocess.run("apt-get update -qq && apt-get install -y -qq ffmpeg fonts-noto-core fontconfig", shell=True)
subprocess.run("fc-cache -fv > /dev/null", shell=True)
subprocess.run(
    "pip uninstall -y -q opencv-python opencv-python-headless opencv-contrib-python && "
    "pip install -q --upgrade yt-dlp fastapi uvicorn faster-whisper opencv-python-headless deep-translator pydantic nvidia-cublas-cu12 nvidia-cudnn-cu12",
    shell=True
)
subprocess.run(
    "wget -q https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64 -O /usr/local/bin/cloudflared && chmod +x /usr/local/bin/cloudflared",
    shell=True
)

lib_dirs = set()
for pattern in [
    "/usr/local/lib/python*/dist-packages/nvidia/*/lib",
    "/usr/local/cuda*/lib64",
    "/usr/lib/x86_64-linux-gnu"
]:
    for path in glob.glob(pattern):
        if os.path.isdir(path):
            lib_dirs.add(path)

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = ":".join(lib_dirs) + ":" + env.get("LD_LIBRARY_PATH", "")

subprocess.run("pkill -f uvicorn || true", shell=True)
subprocess.run("pkill -f cloudflared || true", shell=True)
time.sleep(2)

threading.Thread(
    target=lambda: subprocess.run(["uvicorn", "server:app", "--host", "0.0.0.0", "--port", "8000"], env=env),
    daemon=True
).start()

print("Waiting for FastAPI + Whisper GPU...")
while True:
    try:
        r = requests.get("http://localhost:8000/health", timeout=2)
        if r.status_code == 200:
            print("Server Ready:", r.json())
            break
    except Exception:
        pass
    time.sleep(2)

tunnel = subprocess.Popen(
    ["cloudflared", "tunnel", "--url", "http://localhost:8000"],
    stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT,
    text=True
)

for line in tunnel.stdout:
    match = re.search(r"https://[a-zA-Z0-9-]+\.trycloudflare\.com", line)
    if match:
        url = match.group(0)
        print("\n" + "="*55)
        print(f"API URL:  {url}")
        print(f"DOCS URL: {url}/docs")
        print("="*55 + "\n")
        break
