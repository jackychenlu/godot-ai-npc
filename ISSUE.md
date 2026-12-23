# 實作進度：godot-ai-npc v1.0

依 [SPEC.md](https://github.com/jackychenlu/godot-ai-npc/blob/main/SPEC.md) 的里程碑實作。

- [x] M1 — 對話、動作、備用台詞
- [x] M2 — 記憶、摘要、好感度等級、三個 NPC 的範例
- [x] M3 — 串流、取消、快取
- [x] M4 — 注入測試、API 說明、CI、版本 1.0.0

用真的模型（Ollama 的 `qwen2.5:7b`）測過：接任務、好感度門檻、注入、重開後的記憶、關掉模型的備用台詞、空專案安裝。

還沒驗證或還沒做的：

- LM Studio 和雲端服務沒有實測，只確認請求格式符合 OpenAI 相容介面
- 啟用外掛時的「加入自動載入」對話框沒有在編輯器畫面上點過
- 用真的模型時，範例的操作是用程式觸發的，沒有人實際走一遍
- Asset Library 還沒上架

實作時修正的規格寫在 SPEC 第 0 節。
