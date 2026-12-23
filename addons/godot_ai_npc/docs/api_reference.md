# API 說明

在編輯器按 F1 搜尋類別名稱，也看得到每個欄位的說明。

## AINPC（自動載入）

### 設定

| 函式 | 說明 |
|---|---|
| `setup(config: LLMConfig, personas: Array[NPCPersona])` | 第一次對話前呼叫一次 |
| `register_persona(persona) -> bool` | 之後再加入 NPC。`npc_id` 重複或不合格回傳 `false` |
| `set_config(config)` | 換模型，遊戲中途也可以。會清空快取 |
| `debug_logging: bool` | 印出請求、用量和被拒絕的動作。不會印出 key 或對話 |

### 對話

| 函式 | 說明 |
|---|---|
| `chat(npc_id, player_text) -> Dictionary` | 搭配 `await`，回傳下面的結果 |
| `chat_stream(npc_id, player_text) -> AINPCChatStream` | 逐字回傳 |
| `cancel(npc_id)` | 打斷正在進行的回覆 |
| `is_busy(npc_id) -> bool` | 是否正在回覆 |
| `get_line(npc_id, kind := "greeting") -> String` | 不問模型，直接拿一句準備好的台詞。`kind`：`greeting`、`idle`、`farewell`、`error` |

結果：

| 欄位 | 說明 |
|---|---|
| `ok: bool` | 有沒有台詞可以顯示。只有取消時是 `false` |
| `reply: String` | 台詞 |
| `actions: Array` | 已經執行的動作 |
| `rejected_actions: Array` | 被擋下的動作，每項是 `{ action, reason }` |
| `affinity: int`、`affinity_level: String` | 執行後的好感度和等級 |
| `source: String` | `llm`、`cache` 或 `fallback`；取消時是空字串 |
| `error: String` | 失敗原因，見下表。沒有失敗是空字串 |
| `usage: Dictionary` | 伺服器回報的 token 用量，沒有就是空的 |

| `error` | 意思 |
|---|---|
| `not_configured` | 沒有呼叫 `setup()`，或 `LLMConfig` 不正確 |
| `unknown_npc` | 沒有這個 NPC |
| `empty_input` | 玩家沒有說話 |
| `busy` | 這個 NPC 還在回覆，或同時進行的請求太多 |
| `missing_api_key` | 環境變數沒有設定 |
| `connection_failed` | 連不上，或中途斷線。最常見是本機模型沒啟動 |
| `timeout` | 太久沒有回應 |
| `http_4xx` | key 或模型名稱有誤 |
| `rate_limited`、`http_5xx` | 重試後仍然失敗 |
| `invalid_response` | 回應看不懂，或沒有台詞 |
| `cancelled` | 被取消 |

失敗時不寫入記憶、不執行動作、不改好感度。

### 好感度與記憶

| 函式 | 說明 |
|---|---|
| `get_affinity(npc_id) -> int` | 0 到 100 |
| `adjust_affinity(npc_id, delta, reason := "") -> int` | 遊戲事件用，沒有 ±10 的限制。回傳新的值 |
| `add_fact(npc_id, text)` | 讓 NPC 知道遊戲裡發生的事，最多 120 字 |
| `get_memory(npc_id) -> Dictionary` | 記憶的副本 |
| `clear_memory(npc_id)` | 忘記一切，好感度回到初始值，並刪除檔案 |
| `summarize_memory(npc_id) -> bool` | 立刻把對話整理成長期摘要，會用掉一次請求。平常會自動進行 |

| 等級 | 好感度 |
|---|---|
| `stranger` 陌生 | 0–19 |
| `acquaintance` 認識 | 20–39 |
| `friendly` 友善 | 40–59 |
| `trusted` 信任 | 60–79 |
| `close` 摯友 | 80–100 |

### 自訂動作

```gdscript
AINPC.register_action(
	"play_music",
	func(action: Dictionary) -> bool: return action.get("song") in ["lullaby", "march"],
	func(action: Dictionary) -> void: $Music.play_song(action.song),
	'{"type": "play_music", "song": "lullaby 或 march"}：玩家想聽音樂')
```

- 第二個參數檢查模型寫的內容。數字會是 `float`，也可能是任何型別，不要直接相信。
- 第三個參數執行動作；回傳 `false` 表示拒絕。
- 第四個參數是給模型看的說明。
- 名稱只能用英文小寫、數字和底線，不能和現有的重複。
- 人設的 `allowed_actions` 有填的話，也要加上新動作的名稱。

### 訊號

| 訊號 | 時機 |
|---|---|
| `dialogue_started(npc_id)`、`dialogue_finished(npc_id, result)` | 每次對話的開始和結束 |
| `action_executed(npc_id, action)` | 動作通過檢查並執行。任務、物品、商店由遊戲在這裡處理 |
| `action_rejected(npc_id, action, reason)` | 除錯用。原因：`unknown_type`、`not_allowed`、`invalid_parameters`、`too_many`、`duplicate`、`refused_by_handler` |
| `affinity_changed(npc_id, old_value, new_value)` | 好感度改變 |
| `affinity_level_changed(npc_id, old_level, new_level)` | 等級改變 |
| `fallback_used(npc_id, reason)` | 用了準備好的台詞 |

## 內建動作

| 動作 | 參數 | 誰執行 |
|---|---|---|
| `adjust_affinity` | `delta`：-10 到 10，不能是 0 | 套件 |
| `remember_fact` | `text`：1 到 120 字 | 套件 |
| `set_flag` | `key`、`value`（布林、數字、200 字內的文字） | 套件，存在記憶的 `flags` |
| `start_quest` | `quest_id` | 遊戲 |
| `complete_quest_step` | `quest_id`、`step_id` | 遊戲 |
| `give_item`、`take_item` | `item_id`、`count`：1 到 99 | 遊戲 |
| `open_shop` | `shop_id` | 遊戲 |

代號只能用英文小寫、數字和底線，最長 64 字。每則回覆最多 4 個動作；`adjust_affinity` 和同一個 `start_quest` 只算第一個。

## AINPCChatStream

| 成員 | 說明 |
|---|---|
| `token_received(token)` | 新的文字，接在後面顯示 |
| `finished(result)` | 結束。`result.reply` 是最後的台詞，請以它為準 |
| `cancel()` | 打斷 |
| `is_finished() -> bool`、`result` | 目前狀態 |

動作在整段回覆結束後才執行。

## NPCPersona

| 欄位 | 說明 |
|---|---|
| `npc_id` | 唯一，建立後不要改，記憶檔用它命名 |
| `display_name`、`role`、`personality`、`speech_style`、`background` | 角色設定 |
| `knowledge` | 誰問都會說的事 |
| `secrets` | 有條件才說，條件寫在文字裡，**由模型判斷** |
| `locked_secrets` | 好感度門檻 → 內容。**沒到門檻不會送給模型** |
| `forbidden_topics` | 不談的話題 |
| `initial_affinity` | 初始好感度 |
| `allowed_actions` | 可以用的動作，空白是全部 |
| `action_notes` | 什麼時候用哪個代號 |
| `greeting_lines`、`idle_lines`、`farewell_lines`、`error_lines` | 準備好的台詞，至少填 `error_lines` |

## LLMConfig

| 欄位 | 預設 | 說明 |
|---|---|---|
| `base_url` | `http://127.0.0.1:11434/v1` | 到 `/v1` 為止。`http://` 只適合這台電腦上的模型；連到其他電腦時，key 和對話不會加密，會出現警告 |
| `model` | `qwen2.5:7b` | 模型名稱 |
| `api_key_env` | 空白 | 存放 key 的環境變數**名稱** |
| `temperature`、`max_tokens` | 0.7、400 | 每次回覆的設定 |
| `timeout_sec` | 30 | 等第一個字的秒數。本機模型要算進載入時間 |
| `stream_idle_timeout_sec` | 15 | 中途沒有新內容的秒數 |
| `max_retries` | 2 | 連線失敗、429、5xx 的重試次數 |
| `stream_usage` | 開 | 要求串流回報用量；伺服器不接受時關掉 |
| `extra_headers` | 空白 | 額外的 HTTP 標頭，不要放 key |

## 進階設定

`AINPC.dialogue` 是 `AINPCDialogueManager`：

| 屬性 | 預設 | 說明 |
|---|---|---|
| `short_term_turns` | 12 | 保留原文的對話輪數 |
| `summary_batch_turns` | 6 | 多累積幾輪才整理一次摘要 |
| `max_player_input_chars` | 500 | 玩家輸入上限 |
| `max_concurrent_requests` | 2 | 同時進行的請求 |
| `memory.directory` | `user://godot_ai_npc/memory` | 記憶資料夾。要分存檔欄位的話，在 `setup()` 之前改 |
| `cache.enabled` | 關 | 快取相同問題的回覆 |
| `cache.ttl_sec`、`cache.max_entries` | 600、128 | 快取時間和數量 |

快取命中時好感度不會再增加；含有給物品、接任務等動作的回覆不會進快取。

不想用自動載入的話，自己建立 `AINPCDialogueManager` 並加進場景樹，設定 `config`、呼叫 `register_persona()`，就能用同樣的 `chat()` 和 `chat_stream()`。
