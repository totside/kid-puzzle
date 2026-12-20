"""把 art/source/ 的美術原稿（Gemini 產出）轉成 App 用的素材。

用法（專案根目錄）：
	uv run --with pillow --with numpy --with scipy python tools/build_art.py

產出：
- App 圖示：web/icons/*、web/favicon.png、Android mipmap、assets/images/ui/app_icon.png
- 模式圖示：assets/images/ui/mode_*.png（2×2 原稿拆開、去背；有個別重畫的 art/source/mode_*.jpg 時用它）
- 首頁吉祥物：assets/images/ui/mascot_home.png（去背、裁到外框）
- 首頁背景：assets/images/ui/home_bg.webp（1:1，程式端依畫面比例裁切）
- 網頁版載入畫面：web/splash.webp
"""

from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "art" / "source"
UI = ROOT / "assets" / "images" / "ui"


def build_app_icon() -> None:
	icon = Image.open(SRC / "app_icon.jpg").convert("RGB")
	icons = ROOT / "web" / "icons"
	for size in (192, 512):
		resized = icon.resize((size, size), Image.LANCZOS)
		resized.save(icons / f"Icon-{size}.png")
		# 原稿內容集中在中央，maskable 的安全區（中央 80% 圓）裁不到主體
		resized.save(icons / f"Icon-maskable-{size}.png")
	icon.resize((32, 32), Image.LANCZOS).save(ROOT / "web" / "favicon.png")
	icon.resize((512, 512), Image.LANCZOS).save(UI / "app_icon.png")
	res = ROOT / "android" / "app" / "src" / "main" / "res"
	for density, size in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)):
		icon.resize((size, size), Image.LANCZOS).save(res / f"mipmap-{density}" / "ic_launcher.png")


def remove_background(img: Image.Image) -> Image.Image:
	"""白底去背：和畫面邊緣相連的淺色區域視為背景。

	背景裡的淡陰影（米色）轉成半透明的暖棕色，保留柔和的落地陰影；
	物件內部的白色（卡片、雲）被黑框包住、不會和邊緣相連，所以不受影響。
	"""
	rgb = np.asarray(img.convert("RGB")).astype(np.float32)
	lum = rgb @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
	spread = rgb.max(axis=2) - rgb.min(axis=2)
	light = (lum > 200) & (spread < 60)
	labels, _ = ndimage.label(light)
	edge_labels = np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]))
	edge_labels = edge_labels[edge_labels != 0]
	background = np.isin(labels, edge_labels)
	bg_lum = float(np.median(lum[background]))
	alpha = np.full(lum.shape, 255.0, dtype=np.float32)
	# 背景：越接近底色越透明；陰影（比底色暗）保留一點不透明度
	shadow = np.clip((bg_lum - lum) / (bg_lum - 200.0), 0.0, 1.0)
	alpha[background] = shadow[background] * 110.0
	out = rgb.copy()
	out[background] = np.array([120, 90, 60], dtype=np.float32)
	rgba = np.dstack([out, alpha]).clip(0, 255).astype(np.uint8)
	return Image.fromarray(rgba, "RGBA")


def fit_square(img: Image.Image, size: int, margin: float = 0.04) -> Image.Image:
	"""裁到不透明範圍、置中放進正方形。"""
	bbox = img.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()
	img = img.crop(bbox)
	side = int(max(img.size) * (1 + margin * 2))
	canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
	canvas.paste(img, ((side - img.width) // 2, (side - img.height) // 2), img)
	return canvas.resize((size, size), Image.LANCZOS)


def build_mode_icons() -> None:
	sheet = Image.open(SRC / "mode_icons.jpg").convert("RGB")
	w, h = sheet.size
	# 原稿 2×2：左上嵌入拼圖、右上多片拼圖、左下記憶遊戲、右下練習數數
	names = (("mode_inset", 0, 0), ("mode_puzzle", 1, 0), ("mode_memory", 0, 1), ("mode_counting", 1, 1))
	for name, cx, cy in names:
		# 個別重畫過的圖示（art/source/<name>.jpg，單張白底）優先於 2×2 原稿。
		# mode_puzzle：原稿各片的圖案接不起來（地平線落在切線上），2026-12 重畫。
		override = SRC / f"{name}.jpg"
		if override.exists():
			cell = Image.open(override).convert("RGB")
		else:
			cell = sheet.crop((cx * w // 2, cy * h // 2, (cx + 1) * w // 2, (cy + 1) * h // 2))
		fit_square(remove_background(cell), 384).save(UI / f"{name}.png", optimize=True)
	# 選擇題的兩個模式（2026-12 另外畫，單張白底）：聽音找物、看圖選名
	for name in ("mode_listen", "mode_read"):
		cell = Image.open(SRC / f"{name}.jpg").convert("RGB")
		fit_square(remove_background(cell), 384).save(UI / f"{name}.png", optimize=True)


def build_mascot() -> None:
	"""首頁左下角的吉祥物（開心地往右上看著模式卡片）：去背後裁到外框，不補成正方形。"""
	img = remove_background(Image.open(SRC / "mascot_home.jpg").convert("RGB"))
	bbox = img.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()
	img = img.crop(bbox)
	height = 480
	img = img.resize((round(img.width * height / img.height), height), Image.LANCZOS)
	img.save(UI / "mascot_home.png", optimize=True)


def build_backgrounds() -> None:
	Image.open(SRC / "home_bg.jpg").convert("RGB").save(UI / "home_bg.webp", quality=82, method=6)
	Image.open(SRC / "web_splash.jpg").convert("RGB").resize((1024, 1024), Image.LANCZOS).save(
		ROOT / "web" / "splash.webp", quality=85, method=6)


if __name__ == "__main__":
	build_app_icon()
	build_mode_icons()
	build_mascot()
	build_backgrounds()
	print("done")
