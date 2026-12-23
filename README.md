# godot-ai-npc

讓 Godot 遊戲裡的 NPC 用大型語言模型說話：記得玩家、有好感度，也能觸發任務。可以接本機的 Ollama、LM Studio，或任何 OpenAI 相容的服務。

> **English:** A Godot 4.7 addon for NPCs that talk through any OpenAI-compatible model. They remember the player, have
> an affinity level, and act in the game only through a whitelist of validated actions. When the model is unreachable
> they fall back to prepared lines. Pure GDScript, no dependencies. Prompts and default lines are in Traditional Chinese.

![範例村莊：和鐵匠老陳對話並接下任務](docs/village.png)

## 特色

- **模型只能做你允許的事**：動作要在白名單內、參數要合格，玩家說服了模型也拿不到 9999 金幣。
- **斷線也能玩**：模型連不上時 NPC 會說你準備好的台詞，不會卡住。
- **記得玩家**：對話、事實和好感度存成 JSON，重開遊戲還在。
- **秘密鎖得住**：好感度不到，內容根本不會送給模型。
- **逐字顯示**：支援串流，隨時可以打斷。

## 快速開始

需要 Godot 4.7，以及一個模型。以 [Ollama](https://ollama.com) 為例，先執行 `ollama pull qwen2.5:7b`。

1. 把 `addons/godot_ai_npc/` 複製到專案的 `addons/`。
2. 在「專案設定 → 外掛」啟用 **Godot AI NPC**，並同意加入自動載入 `AINPC`。
3. 把這段腳本掛在場景的節點上，執行：

```gdscript
extends Node

func _ready() -> void:
	var npc := NPCPersona.new()
	npc.npc_id = &"blacksmith"
	npc.display_name = "老陳"
	npc.role = "村莊的鐵匠"
	npc.personality = "粗獷熱心"
	npc.error_lines = ["爐火太吵了，你剛說什麼？"]

	AINPC.setup(load("res://addons/godot_ai_npc/presets/ollama.tres"), [npc])
	var result: Dictionary = await AINPC.chat(&"blacksmith", "你好，我叫阿哲")
	print(result.reply)
```

想先看完整的範例，直接用 Godot 開啟這個 repo 執行：村莊裡有三個 NPC、一個任務，以及要混熟才肯說的秘密。

## 逐字顯示

```gdscript
var stream := AINPC.chat_stream(&"blacksmith", "有劍嗎？")
stream.token_received.connect(func(token: String) -> void: label.text += token)
var result: Dictionary = await stream.finished
label.text = result.reply
```

## 讓 NPC 觸發遊戲內容

內建動作：`adjust_affinity`、`start_quest`、`complete_quest_step`、`give_item`、`take_item`、`open_shop`、`set_flag`、`remember_fact`。

```gdscript
npc.action_notes = ["玩家答應幫忙時用 start_quest，quest_id 是 find_hammer"]
AINPC.action_executed.connect(func(npc_id: StringName, action: Dictionary) -> void:
	if action.type == "start_quest":
		start_quest(action.quest_id))
```

套件只保證動作格式正確。**合不合理要由遊戲再檢查一次**，例如玩家身上到底有沒有那把鐵鎚；做法見 `example/village/quest_stub.gd`。

自訂動作用 `AINPC.register_action()`，見 [API 說明](addons/godot_ai_npc/docs/api_reference.md)。

## 換模型

改 `LLMConfig` 就好，程式不用動。`addons/godot_ai_npc/presets/` 有三份範本：

| 範本 | 用途 |
|---|---|
| `ollama.tres` | 本機 Ollama |
| `lm_studio.tres` | 本機 LM Studio |
| `cloud_example.tres` | 雲端服務，填入網址和模型名稱 |

API key **只從環境變數讀**，`api_key_env` 填的是變數名稱。**不要把含有你的 key 的遊戲發給玩家**：玩家拿得到執行環境裡的任何東西。要用雲端模型發行遊戲，請架設自己的中繼伺服器。

連到其他電腦或雲端請用 `https://`。用 `http://` 的話，key 和對話會以明文傳送，套件會在輸出面板警告。

## 使用前要知道

- 台詞品質取決於模型。用 `qwen2.5:7b` 實測，格式大致穩定，偶爾會混入英文、簡體字，或漏掉該做的動作。
- NPC 會不會被玩家說服跳出角色，套件無法保證；能保證的是動作不會超出範圍。
- 本機 7B 模型在 M4 Mac 上約 2 秒開始出字。遊戲和模型會搶同一台電腦的資源。
- 記憶檔沒有加密，玩家可以修改。讀不懂的記憶檔會改名成 `.bak` 保留，NPC 從空白記憶開始。
- 網頁匯出沒有測過模型連線；瀏覽器會要求模型伺服器允許跨來源請求。

## 開發

```bash
godot --headless --path . --import
godot --headless --path . -s tests/run.gd
```

參與開發請看 [CONTRIBUTING.md](CONTRIBUTING.md)，測試說明在 [tests/README.md](tests/README.md)，上架要準備的東西在 [docs/asset-library-checklist.md](docs/asset-library-checklist.md)，規格在 [SPEC.md](SPEC.md)。

## 授權

[MIT](LICENSE)。範例的圖形都是程式畫的，沒有外部素材。
