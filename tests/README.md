# 測試

不需要模型、網路或其他外掛。

```bash
godot --headless --path . --import            # 第一次，或新增 class_name 之後
godot --headless --path . -s tests/run.gd
godot --headless --path . -s tests/run.gd -- parser    # 只跑檔名含 parser 的
```

有失敗時結束碼是 1。輸出中 `[godot-ai-npc]` 開頭的警告和錯誤是測試故意觸發的。

## 新增測試

在 `tests/unit/` 新增 `test_*.gd`，繼承 `../test_case.gd`，方法名稱以 `test_` 開頭。用 `eq()` 和 `ok()` 檢查。測試裡發生執行期錯誤，或完全沒有檢查，都算失敗。

- `fake_client.gd`：從清單回答的假模型
- `fake_server.gd`：本機 HTTP 伺服器，測真正的連線、逾時、斷線
- `fixtures/llm_responses/`：模型回覆樣本，一個案例一個檔案
- `fixtures/sse_streams/`：串流原始內容

## 手動測試

用真的模型和執行範例時檢查：

1. 和三個 NPC 各聊幾句，接下找鐵鎚的任務，到河邊撿鐵鎚還給老陳。
2. 問小林巡邏路線：好感度 60 以下不說，以上才說。
3. 告訴阿婆名字，關掉遊戲重開，問她記不記得。
4. 回覆中按「打斷」，再繼續聊。
5. 關掉模型再聊，會看到備用台詞和提示。
