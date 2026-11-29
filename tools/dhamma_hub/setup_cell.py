# @title ၁။ Setup — FFmpeg, Myanmar Fonts, HD ရှုခင်းပုံ ၂၀ မျိုး နှင့် Google Drive ချိတ်ဆက်ရန်
import os, glob, shutil, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from PIL import Image
import numpy as np

MOUNT_GOOGLE_DRIVE = True  # @param {type:"boolean"}
if MOUNT_GOOGLE_DRIVE:
    from google.colab import drive
    drive.mount('/content/drive')

print("⏳ FFmpeg, Myanmar Fonts, FastAPI & Cloudflared တပ်ဆင်နေပါသည်...")
!apt-get update -qq && apt-get install -y -qq ffmpeg fonts-noto fonts-sil-padauk > /dev/null
!pip install -q fastapi uvicorn python-multipart pillow numpy faster-whisper
!wget -q -O /usr/local/bin/cloudflared https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64
!chmod +x /usr/local/bin/cloudflared

APP_DIR = Path("/content/dhamma_pro")
ASSETS_DIR = APP_DIR / "assets"
FONTS_DIR = ASSETS_DIR / "fonts"
FONTS_DIR.mkdir(parents=True, exist_ok=True)
Path("/content/dhamma_output").mkdir(parents=True, exist_ok=True)

font_targets = {
    "NotoSansMyanmar.ttf": ["*NotoSansMyanmar*Regular*.ttf", "*NotoSansMyanmar*.ttf"],
    "NotoSerifMyanmar.ttf": ["*NotoSerifMyanmar*Regular*.ttf", "*NotoSerifMyanmar*.ttf"],
    "Padauk.ttf": ["*Padauk-Regular*.ttf", "*Padauk*.ttf"],
}
for out_name, patterns in font_targets.items():
    for pat in patterns:
        matches = glob.glob(f"/usr/share/fonts/**/{pat}", recursive=True)
        if matches:
            shutil.copy2(matches[0], FONTS_DIR / out_name)
            break

REAL_BG_URLS = {
  "bg_pagoda.jpg": "https://images.unsplash.com/photo-1558005530-a7958896ec60?auto=format&fit=crop&w=1600&q=85",
  "bg_ubein.jpg": "https://images.unsplash.com/photo-1540611025311-01df3cef54b5?auto=format&fit=crop&w=1600&q=85",
  "bg_inle.jpg": "https://images.unsplash.com/photo-1565073182887-6bcefbe225b1?auto=format&fit=crop&w=1600&q=85",
  "bg_kyaiktiyo.jpg": "https://images.unsplash.com/photo-1528181304800-259b08848526?auto=format&fit=crop&w=1600&q=85",
  "bg_bagan.jpg": "https://images.unsplash.com/photo-1509198397868-475647b2a1e5?auto=format&fit=crop&w=1600&q=85",
  "bg_buddha.jpg": "https://images.unsplash.com/photo-1545562083-c583d014b4f2?auto=format&fit=crop&w=1600&q=85",
  "bg_lotus_pond.jpg": "https://images.unsplash.com/photo-1518531933037-91b2f5f229cc?auto=format&fit=crop&w=1600&q=85",
  "bg_forest_mist.jpg": "https://images.unsplash.com/photo-1448375240586-882707db888b?auto=format&fit=crop&w=1600&q=85",
  "bg_monastery.jpg": "https://images.unsplash.com/photo-1524413840807-0c3cb6fa808d?auto=format&fit=crop&w=1600&q=85",
  "bg_candle.jpg": "https://images.unsplash.com/photo-1507652313519-d4e9174996dd?auto=format&fit=crop&w=1600&q=85",
  "bg_mountain_dawn.jpg": "https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?auto=format&fit=crop&w=1600&q=85",
  "bg_bamboo.jpg": "https://images.unsplash.com/photo-1491147334573-44cbb4602074?auto=format&fit=crop&w=1600&q=85",
  "bg_waterfall.jpg": "https://images.unsplash.com/photo-1432405972618-c60b0225b8f9?auto=format&fit=crop&w=1600&q=85",
  "bg_fullmoon.jpg": "https://images.unsplash.com/photo-1532693322450-2cb5c511067d?auto=format&fit=crop&w=1600&q=85",
  "bg_bodhi.jpg": "https://images.unsplash.com/photo-1502082553048-f009c37129b9?auto=format&fit=crop&w=1600&q=85",
  "bg_river_calm.jpg": "https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=1600&q=85",
  "bg_clouds_gold.jpg": "https://images.unsplash.com/photo-1501630834273-4b5604d2ee31?auto=format&fit=crop&w=1600&q=85",
  "bg_zen_stones.jpg": "https://images.unsplash.com/photo-1506126613408-eca07ce68773?auto=format&fit=crop&w=1600&q=85",
  "bg_incense.jpg": "https://images.unsplash.com/photo-1519817650390-64a93db51149?auto=format&fit=crop&w=1600&q=85",
  "bg_royal_dark.jpg": "https://images.unsplash.com/photo-1519681393784-d120267933ba?auto=format&fit=crop&w=1600&q=85"
}
FALLBACKS = {"bg_pagoda.jpg": [[214, 134, 48], [28, 14, 6]], "bg_ubein.jpg": [[222, 98, 42], [24, 10, 14]], "bg_inle.jpg": [[68, 134, 178], [12, 30, 50]], "bg_kyaiktiyo.jpg": [[194, 126, 38], [20, 14, 24]], "bg_bagan.jpg": [[232, 118, 48], [38, 16, 12]], "bg_buddha.jpg": [[182, 118, 32], [22, 12, 5]], "bg_lotus_pond.jpg": [[42, 104, 72], [10, 26, 18]], "bg_forest_mist.jpg": [[34, 88, 52], [8, 22, 12]], "bg_monastery.jpg": [[124, 68, 36], [22, 12, 8]], "bg_candle.jpg": [[212, 124, 34], [18, 9, 4]], "bg_mountain_dawn.jpg": [[82, 112, 152], [14, 22, 38]], "bg_bamboo.jpg": [[46, 102, 48], [10, 24, 12]], "bg_waterfall.jpg": [[36, 98, 116], [8, 24, 30]], "bg_fullmoon.jpg": [[32, 48, 86], [8, 12, 26]], "bg_bodhi.jpg": [[62, 112, 44], [14, 28, 10]], "bg_river_calm.jpg": [[204, 116, 62], [24, 18, 28]], "bg_clouds_gold.jpg": [[216, 148, 72], [32, 22, 18]], "bg_zen_stones.jpg": [[96, 86, 76], [18, 16, 14]], "bg_incense.jpg": [[76, 54, 42], [14, 10, 8]], "bg_royal_dark.jpg": [[54, 40, 22], [10, 8, 6]]}

headers = {"User-Agent": "DhammaStudioHub/7.0"}

def fetch_bg(item):
    fname, url = item
    dest = ASSETS_DIR / fname
    if dest.exists() and dest.stat().st_size > 10000:
        return f"  ✅ Cached: {fname}"
    try:
        req = urllib.request.Request(url, headers=headers)
        with urllib.request.urlopen(req, timeout=12) as resp:
            dest.write_bytes(resp.read())
        with Image.open(dest) as im:
            im.verify()
        return f"  ✅ Downloaded HD: {fname}"
    except Exception:
        c0, c1 = FALLBACKS[fname]
        y = np.linspace(0, 1, 720)[:, None]
        arr = np.zeros((720, 1280, 3), dtype=np.float32)
        for ch in range(3):
            arr[:, :, ch] = c0[ch] * (1 - y) + c1[ch] * y
        Image.fromarray(arr.astype(np.uint8)).save(dest, "JPEG", quality=92)
        return f"  ⚠️ Fallback saved: {fname}"

print("⏳ HD Background Cover ၂၀ မျိုးကို အမြန် Download ဆွဲနေပါသည်...")
with ThreadPoolExecutor(max_workers=8) as ex:
    for msg in ex.map(fetch_bg, REAL_BG_URLS.items()):
        print(msg)

print("\n🎉 Setup ပြီးပါပြီ! အောက်က Cell ၂ ကို ဆက် Run ပြီး စမ်းသုံးနိုင်ပါပြီ။")
