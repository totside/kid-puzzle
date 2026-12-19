// 本地預覽 build/web，並把 base path 設成 /kid-puzzle/，與 GitHub Pages
// 線上環境路徑結構一致。
//
// 用 polka mount sirv 在 /kid-puzzle/ 下 — polka 自動 strip prefix、
// sirv 處理 MIME / range / ETag / directory traversal 等。
//
// 啟動：pnpm preview → http://localhost:4173/kid-puzzle/

import polka from "polka";
import sirv from "sirv";

const PORT = 4173;
const BASE = "/kid-puzzle/";

polka()
	.get("/", (_req, res) => {
		// 根路徑直接轉址到 base，避免訪問 / 時看到 404
		res.writeHead(302, { Location: BASE });
		res.end();
	})
	// dev：每次請求都重新讀檔（重建後不用重啟）。etag：改用 Cache-Control: no-cache + ETag
	// （依檔案大小與修改時間），沒變的檔案回 304，經 gateway 從手機預覽時不必每次重新下載
	// 好幾 MB 的 wasm。SW 預覽模式（sw.js?fresh）的網路優先請求也會走瀏覽器 HTTP 快取的條件請求。
	.use(BASE, sirv("build/web", { single: true, dev: true, etag: true }))
	// 只聽本機：要給手機測試時經由 tunnel-gateway 轉發（base 同為 /kid-puzzle/）
	.listen(PORT, "127.0.0.1", () => {
		console.log(`→ http://localhost:${PORT}${BASE}`);
	});
