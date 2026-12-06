# Run inside Google Colab after uploading recap_backend.py (a T4 GPU Runtime makes the speech-to-text step faster).
# Set GEMINI_API_KEY first if you want the server to write the scenes with Gemini (otherwise the app sends its own key).
import os, subprocess, threading, time, re, requests

subprocess.run("apt-get update -qq && apt-get install -y -qq ffmpeg fonts-noto-core fonts-noto-extra fontconfig", shell=True)
subprocess.run("fc-cache -fv > /dev/null", shell=True)
subprocess.run("pip install -q --upgrade yt-dlp fastapi uvicorn edge-tts google-genai faster-whisper nest_asyncio pydantic", shell=True)
subprocess.run(
    "wget -q https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64 -O /usr/local/bin/cloudflared && chmod +x /usr/local/bin/cloudflared",
    shell=True,
)

subprocess.run("pkill -f uvicorn || true", shell=True)
subprocess.run("pkill -f cloudflared || true", shell=True)
time.sleep(2)

threading.Thread(
    target=lambda: subprocess.run(["uvicorn", "recap_backend:app", "--host", "0.0.0.0", "--port", "8000"]),
    daemon=True,
).start()

print("Waiting for the server...")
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
    text=True,
)
for line in tunnel.stdout:
    match = re.search(r"https://[a-zA-Z0-9-]+\.trycloudflare\.com", line)
    if match:
        url = match.group(0)
        print("\n" + "=" * 55)
        print(f"Backend URL (paste in the app): {url}")
        print(f"DOCS URL: {url}/docs")
        print("=" * 55 + "\n")
        break
