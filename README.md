<div align="center">

<h1>godot-ai-npc 🧑‍🌾</h1>

<p align="center">
  <img src="https://img.shields.io/badge/godot-4.7-478cbf?style=for-the-badge" alt="godot: 4.7">
  <img src="https://img.shields.io/badge/%E6%A8%A1%E5%9E%8B-%E4%BB%BB%E4%BD%95%20OpenAI%20%E7%9B%B8%E5%AE%B9%E6%9C%8D%E5%8B%99-1c2620?style=for-the-badge" alt="模型: 任何 OpenAI 相容服務">
  <img src="https://img.shields.io/badge/%E7%9B%B8%E4%BE%9D%E5%A5%97%E4%BB%B6-%E6%B2%92%E6%9C%89-2c7a4b?style=for-the-badge" alt="相依套件: 沒有">
  <img src="https://img.shields.io/badge/%E6%8E%88%E6%AC%8A-MIT-30363d?style=for-the-badge" alt="授權: MIT">
</p>

讓 Godot 遊戲裡的 NPC 用大型語言模型說話：<br>
<b>記得玩家、有好感度，也能觸發任務</b>。

<br>

![範例村莊：和鐵匠老陳對話並接下任務](docs/village.png)

</div>

可以接本機的 Ollama、LM Studio，或任何 OpenAI 相容的服務。

> **English:** A Godot 4.7 addon for NPCs that talk through any OpenAI-compatible model. They remember the player, have
> an affinity level, and act in the game only through a whitelist of validated actions. When the model is unreachable
> they fall back to prepared lines. Pure GDScript, no dependencies. Prompts and default lines are in Traditional Chinese.

## 功能特色 🎯

- [x] **模型只能做你允許的事**：動作要在白名單內、參數要合格，玩家說服了模型也拿不到 9999 金幣
- [x] **斷線也能玩**：模型連不上時 NPC 會說你準備好的台詞，不會卡住
- [x] **記得玩家**：對話、事實和好感度存成 JSON，重開遊戲還在
- [x] **秘密鎖得住**：寫在 `locked_secrets` 的內容，好感度不到就不會送給模型
- [x] **逐字顯示**：支援串流，隨時可以打斷

## 環境需求 📦

| 需要 | 用途 |
| :-- | :-- |
| Godot 4.7 | 執行外掛和範例 |
| [Ollama](https://ollama.com)、LM Studio 或雲端服務 | 產生台詞。連不上時會用你準備的台詞 |

## 快速開始 🚀

以 Ollama 為例，先執行 `ollama pull qwen2.5:7b`。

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

### 先玩範例

直接用 Godot 開啟這個 repo 執行：村莊裡有三個 NPC、一個任務，以及要混熟才肯說的秘密。用方向鍵或 WASD 移動，靠近村民按 E。

## 運作方式 🧭

```mermaid
flowchart TD
    P["玩家說的話"] --> C["組出提示詞<br>角色、記憶、好感度"]
    S["秘密"] -.->|"好感度夠才放進去"| C
    C --> M{"模型"}
    M -->|"連不上"| E["說準備好的台詞"]
    M -->|"有回應"| R["台詞<br>逐字顯示"]
    M -->|"想做的動作"| W{"在白名單內？<br>參數合格？"}
    W -->|"否"| X["丟掉"]
    W -->|"是"| G["action_executed<br>交給你的遊戲"]
    G --> V["遊戲再檢查一次<br>合不合理"]
    R --> J["存進記憶<br>JSON"]
```

## 逐字顯示 💬

```gdscript
var stream := AINPC.chat_stream(&"blacksmith", "有劍嗎？")
stream.token_received.connect(func(token: String) -> void: label.text += token)
var result: Dictionary = await stream.finished
label.text = result.reply
```

## 讓 NPC 觸發遊戲內容 🎮

內建動作：`adjust_affinity`、`start_quest`、`complete_quest_step`、`give_item`、`take_item`、`open_shop`、`set_flag`、`remember_fact`。

```gdscript
npc.action_notes = ["玩家答應幫忙時用 start_quest，quest_id 是 find_hammer"]
AINPC.action_executed.connect(func(npc_id: StringName, action: Dictionary) -> void:
	if action.type == "start_quest":
		start_quest(action.quest_id))
```

套件只保證動作格式正確。**合不合理要由遊戲再檢查一次**，例如玩家身上到底有沒有那把鐵鎚；做法見 `example/village/quest_stub.gd`。

自訂動作用 `AINPC.register_action()`，見 [API 說明](addons/godot_ai_npc/docs/api_reference.md)。

## 換模型 🔁

改 `LLMConfig` 就好，程式不用動。`addons/godot_ai_npc/presets/` 有三份範本：

| 範本 | 用途 |
|---|---|
| `ollama.tres` | 本機 Ollama |
| `lm_studio.tres` | 本機 LM Studio |
| `cloud_example.tres` | 雲端服務，填入網址和模型名稱 |

API key **只從環境變數讀**，`api_key_env` 填的是變數名稱。**不要把含有你的 key 的遊戲發給玩家**：玩家拿得到執行環境裡的任何東西。要用雲端模型發行遊戲，請架設自己的中繼伺服器。

連到其他電腦或雲端請用 `https://`。用 `http://` 的話，key 和對話會以明文傳送，套件會在輸出面板警告。

> [!CAUTION]
> 不要把含有你的 API key 的遊戲發給玩家。

## 使用前要知道 ⚠️

- 台詞品質取決於模型。用 `qwen2.5:7b` 實測，格式大致穩定，偶爾會混入英文、簡體字，或漏掉該做的動作。
- NPC 會不會被玩家說服跳出角色，套件無法保證；能保證的是動作不會超出範圍。
- 本機 7B 模型在 M4 Mac 上約 2 秒開始出字。遊戲和模型會搶同一台電腦的資源。
- 記憶檔沒有加密，玩家可以修改。讀不懂的記憶檔會改名成 `.bak` 保留，NPC 從空白記憶開始。
- 網頁匯出沒有測過模型連線；瀏覽器會要求模型伺服器允許跨來源請求。

## 常見問題 🤔

### ❓ NPC 一直說準備好的台詞

模型連不上。先確認 Ollama 或 LM Studio 已經啟動，再看 `LLMConfig` 的網址和模型名稱。

### ❓ NPC 答應給東西，遊戲裡卻沒有

模型可能漏掉了動作，或參數沒通過檢查。用 `action_notes` 寫清楚什麼時候該做哪個動作，並確認遊戲有接 `action_executed`。

### ❓ 玩家的記憶不見了

讀不懂的記憶檔會改名成 `.bak` 保留，NPC 從空白記憶開始。

## 開發 🛠️

```bash
godot --headless --path . --import
godot --headless --path . -s tests/run.gd
```

參與開發請看 [CONTRIBUTING.md](CONTRIBUTING.md)，測試說明在 [tests/README.md](tests/README.md)，上架要準備的東西在 [docs/asset-library-checklist.md](docs/asset-library-checklist.md)，規格在 [SPEC.md](SPEC.md)。

## 授權 📝

[MIT](LICENSE)。範例的圖形都是程式畫的，沒有外部素材。
