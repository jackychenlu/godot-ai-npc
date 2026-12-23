# Asset Library 上架清單

依據 Godot 官方的 [Submitting to the Asset Library](https://docs.godotengine.org/en/stable/community/asset_library/submitting_to_assetlib.html)。打勾的是已經準備好的。

## repo

- [x] 根目錄有 `LICENSE`，含年份和著作權人
- [x] `.gitignore` 排除 `.godot/`
- [x] `.gitattributes` 讓下載的壓縮檔只有 `addons/`
- [x] 沒有 submodule
- [x] 截圖在 `docs/`，裡面有 `.gdignore`
- [ ] `addons/godot_ai_npc/` 裡也有一份 LICENSE 和說明（官方建議）
- [ ] 用要送出的 commit 下載 ZIP，裝進空專案，啟用外掛，確認可以對話

## 素材

| 項目 | 規格 | 狀態 |
|---|---|---|
| 圖示 | PNG 或 JPG，正方形，至少 128×128 | 只有 `icon.svg`，**要另外輸出 PNG** |
| 預覽圖 | 圖片或 YouTube 影片，最多 3 個 | `docs/village.png`（1152×648） |

連結要用直接網址，開頭是 `https://raw.githubusercontent.com/jackychenlu/godot-ai-npc/`。

## 表單

| 欄位 | 內容 |
|---|---|
| Asset Name | Godot AI NPC |
| Category | Addons 底下最接近的一類，送出時依網站的選項決定 |
| Godot version | 4.7 |
| Version | 和 `plugin.cfg` 的 `version` 相同 |
| Repository host | GitHub |
| Repository URL | `https://github.com/jackychenlu/godot-ai-npc` |
| Issues URL | 留白，使用 GitHub 的 issue |
| Download Commit | 該版本 tag 的完整 commit SHA |
| License | MIT |

說明只能用純文字，而且一定要有英文：

```text
NPCs that talk through any OpenAI-compatible model, such as Ollama or LM Studio on your own computer, or a cloud service.

- Personas, memory, long-term summaries and affinity levels
- Streaming replies that can be interrupted, with prepared lines when the model is unavailable
- NPCs act only through a whitelist of actions that your game checks again

You need a model to talk to; none is included. Do not ship a game that contains your API key.
The documentation is in Traditional Chinese with a short English summary.
```

## 版本對應

| 套件 | Godot | 測過的版本 |
|---|---|---|
| 0.9.x | 4.7 | 4.7.1 |

一個上架項目只能對應一個 Godot 版本。之後要支援別的版本，得另外送一個項目。

## 每次發布

1. 改 `plugin.cfg` 的版本和 CHANGELOG，更新上面的表。
2. 打 tag，CI 通過後取得 commit SHA。
3. 在 Asset Library 更新 Version 和 Download Commit。審核是人工的，可能要幾天。
