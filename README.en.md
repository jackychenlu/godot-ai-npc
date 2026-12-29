<div align="center">

<h1>godot-ai-npc 🧑‍🌾</h1>

<p align="center">
  <img src="https://img.shields.io/badge/godot-4.7-478cbf?style=for-the-badge" alt="godot: 4.7">
  <img src="https://img.shields.io/badge/model-any%20OpenAI--compatible%20service-1c2620?style=for-the-badge" alt="model: any OpenAI-compatible service">
  <img src="https://img.shields.io/badge/dependencies-none-2c7a4b?style=for-the-badge" alt="dependencies: none">
  <img src="https://img.shields.io/badge/license-MIT-30363d?style=for-the-badge" alt="license: MIT">
</p>

<h3>English | <a href="README.md">繁體中文</a></h3>

Let the NPCs in your Godot game talk through a large language model:<br>
<b>they remember the player, have an affinity level, and can start quests</b>.

<br>

![The example village: talking to Chen the blacksmith and accepting a quest](docs/village.png)

</div>

Works with Ollama or LM Studio on your own machine, or any OpenAI-compatible service.

> [!NOTE]
> **NPCs answer in Traditional Chinese.** The built-in prompt asks for it, and no setting changes it. For another language, edit the prompt texts in `addons/godot_ai_npc/core/prompt_builder.gd`. The example village and its lines are in Traditional Chinese too.

## Features 🎯

- [x] **The model can only do what you allow**: an action has to be on the whitelist with valid parameters. Even a player who talks the model round won't get 9999 gold
- [x] **Still playable offline**: when the model can't be reached, the NPC says lines you prepared instead of getting stuck
- [x] **Remembers the player**: conversations, facts and affinity are saved as JSON and survive a restart
- [x] **Secrets stay locked**: anything in `locked_secrets` isn't sent to the model until the affinity is high enough
- [x] **Word by word**: supports streaming, and can be interrupted at any time

## Requirements 📦

| You need | What for |
| :-- | :-- |
| Godot 4.7 | Running the addon and the example |
| [Ollama](https://ollama.com), LM Studio or a cloud service | Writing the lines. Your prepared lines are used when it can't be reached |

## Quick start 🚀

With Ollama, first run `ollama pull qwen2.5:7b`.

1. Copy `addons/godot_ai_npc/` into your project's `addons/`.
2. In **Project Settings → Plugins**, enable **Godot AI NPC** and agree to add the `AINPC` autoload.
3. Attach this script to a node in a scene and run it:

```gdscript
extends Node

func _ready() -> void:
	var npc := NPCPersona.new()
	npc.npc_id = &"blacksmith"
	npc.display_name = "Chen"
	npc.role = "the village blacksmith"
	npc.personality = "gruff but warm-hearted"
	npc.error_lines = ["The forge is too loud. What did you say?"]

	AINPC.setup(load("res://addons/godot_ai_npc/presets/ollama.tres"), [npc])
	var result: Dictionary = await AINPC.chat(&"blacksmith", "Hello, my name is Alex")
	print(result.reply)
```

### Try the example first

Open this repo in Godot and run it. The village has three NPCs, a quest, and a secret that someone only shares once they know you well. Move with the arrow keys or WASD, and press E next to a villager.

## How it works 🧭

```mermaid
flowchart TD
    P["What the player says"] --> C["Build the prompt<br>persona, memory, affinity"]
    S["Secrets"] -.->|"only once affinity<br>is high enough"| C
    C --> M{"Model"}
    M -->|"can't be reached"| E["Say a prepared line"]
    M -->|"answers"| R["The line<br>shown word by word"]
    M -->|"wants to act"| W{"On the whitelist?<br>Valid parameters?"}
    W -->|"no"| X["Dropped"]
    W -->|"yes"| G["action_executed<br>handed to your game"]
    G --> V["The game checks again<br>that it makes sense"]
    R --> J["Saved to memory<br>JSON"]
```

## Word-by-word display 💬

```gdscript
var stream := AINPC.chat_stream(&"blacksmith", "Do you have a sword?")
stream.token_received.connect(func(token: String) -> void: label.text += token)
var result: Dictionary = await stream.finished
label.text = result.reply
```

## Letting NPCs trigger things in the game 🎮

Built-in actions: `adjust_affinity`, `start_quest`, `complete_quest_step`, `give_item`, `take_item`, `open_shop`, `set_flag`, `remember_fact`.

```gdscript
npc.action_notes = ["When the player agrees to help, use start_quest with quest_id find_hammer"]
AINPC.action_executed.connect(func(npc_id: StringName, action: Dictionary) -> void:
	if action.type == "start_quest":
		start_quest(action.quest_id))
```

The addon only guarantees that an action is well formed. **Your game has to check again that it makes sense**, for example whether the player really has that hammer. See `example/village/quest_stub.gd` for how to do it.

Add your own actions with `AINPC.register_action()`. See the [API reference](addons/godot_ai_npc/docs/api_reference.md) (Chinese).

## Changing the model 🔁

Change the `LLMConfig` and leave the code alone. There are three presets in `addons/godot_ai_npc/presets/`:

| Preset | What for |
|---|---|
| `ollama.tres` | Ollama on your machine |
| `lm_studio.tres` | LM Studio on your machine |
| `cloud_example.tres` | A cloud service. Fill in its address and model name |

The API key is **only read from an environment variable**, and `api_key_env` holds the variable's name. To release a game that uses a cloud model, set up your own relay server.

Use `https://` when connecting to another computer or the cloud. With `http://`, the key and the conversation are sent in plain text, and the addon prints a warning in the Output panel.

> [!CAUTION]
> Never give players a build that contains your API key. They can get at anything in the environment the game runs in.

## Good to know before you use it ⚠️

- How good the lines are depends on the model. In tests with `qwen2.5:7b` the format was mostly stable, but now and then it mixed in English or Simplified Chinese, or left out an action it should have taken.
- The addon can't guarantee that a player won't talk an NPC out of character. What it can guarantee is that actions stay within the limits.
- A local 7B model on an M4 Mac takes about 2 seconds to start answering. The game and the model compete for the same computer.
- Memory files aren't encrypted, so players can change them. A memory file that can't be read is renamed to `.bak` and kept, and the NPC starts with an empty memory.
- Connecting to a model from a web export hasn't been tested. Browsers require the model server to allow cross-origin requests.

## FAQ 🤔

### ❓ The NPC keeps saying the prepared lines

The model can't be reached. Check that Ollama or LM Studio is running, then check the address and model name in `LLMConfig`.

### ❓ The NPC promised me something, but nothing happened in the game

The model may have left out the action, or its parameters didn't pass the check. Use `action_notes` to spell out when to use which action, and make sure your game is connected to `action_executed`.

### ❓ The NPC's memory of the player is gone

A memory file that can't be read is renamed to `.bak` and kept, and the NPC starts with an empty memory.

## Development 🛠️

```bash
godot --headless --path . --import
godot --headless --path . -s tests/run.gd
```

These documents are in Chinese: [CONTRIBUTING.md](CONTRIBUTING.md) on how to contribute, [tests/README.md](tests/README.md) on the tests, [docs/asset-library-checklist.md](docs/asset-library-checklist.md) on what to prepare for the Asset Library, and [SPEC.md](SPEC.md) for the specification.

## License 📝

[MIT](LICENSE). All the graphics in the example are drawn by code, with no outside assets.
