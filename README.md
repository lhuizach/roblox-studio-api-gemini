# Bridj
Bridj is a Roblox Studio plugin powered by Google's Gemini AI that lets you create games by simply describing what you want. Chat naturally to generate production-ready scripts, GUIs, parts, tools, and complete game systems.

## ✨ Features

- **💬 Conversational Interface** — Chat with AI like you would with a developer
- **🗂️ Conversation Management** — Saved chat history organized by date, rename and delete conversations
- **🎨 Beautiful UI** — Clean dark theme with smooth animations and loading screen
- **⚡ Multi-Model Support** — Switch between Gemini 2.5 Pro, Flash, and Flash-Lite (1,000 free requests/day)
- **🔐 Secure** — API keys stored locally with encryption, never shared
- **📊 Smart Quota Management** — Live countdown timers when hitting rate limits, automatic model switching
- **🎮 Complete Game Systems** — Build simulators, obbies, FPS games, tycoons, and round systems

## 🚀 Quick Start

### Installation

1. **Download** `Bridj.lua` from [Releases](https://github.com/lhuizach/roblox-studio-api-gemini/releases)
2. **Place it in your Roblox Plugins folder:**
   - **Windows:** `%localappdata%\Roblox\Plugins\`
   - **Mac:** `~/Documents/Roblox/Plugins/`
3. **Open Roblox Studio**
4. **Click the Bridj button** in the toolbar

### Setup

1. Get a free API key from [Google AI Studio](https://aistudio.google.com)
2. In Bridj, click the **⚙️ Settings** button
3. Paste your API key and click **Save & Close**
4. Start building!

## 💡 What You Can Build

### Core Systems
- **Scripts** — Server, Local, Module, Character scripts in the right locations
- **Parts & Models** — Fully configured with materials, colors, physics
- **GUIs** — ScreenGuis, HUDs, shops, inventory screens
- **Tools** — Weapons, items with damage scripts and activation logic
- **Leaderstats** — Coins, XP, levels with DataStore persistence
- **RemoteEvents** — Client-server communication for shops, abilities, validation

### Advanced Features
- Proximity Prompts & Click Detectors
- Particle effects & lighting systems
- BillboardGuis (floating text above parts)
- Physics constraints (welds, hinges, springs)
- Sound effects & music
- Tween animations
- DataStores with auto-save on server close

### Complete Game Patterns
- **Simulators** — Coin collection, auto-clickers, pets, rebirths
- **Obbies** — Checkpoints, kill bricks, stage counters
- **FPS/Combat** — Weapon tools, health systems, hit validation
- **Tycoons** — Ownership tracking, droppers, button systems
- **Round Systems** — Lobby → Playing → Ended state management

## 📝 Usage Examples

**Simple requests:**
```
You: "create a part that kills players when they touch it"
→ Script in ServerScriptService with Touched event handler

You: "make a gui that shows the player's coins"
→ LocalScript in StarterPlayerScripts with ScreenGui + TextLabel wired to leaderstats

You: "create a sword tool"
→ Tool in StarterPack with handle and damage script
```

**Complex systems:**
```
You: "build a simulator with coins, auto-clickers, and a shop"
→ Complete system: leaderstats, DataStore, HUD, RemoteEvents, server handlers

You: "create an obby with checkpoints"
→ Checkpoint system with spawn saving and stage counter

You: "make a round system for my game"
→ Full round manager with state changes, timers, and map loading
```

**Follow-up naturally:**
```
You: "create a gui"
Bridj: [creates basic ScreenGui]

You: "add a button to it"
Bridj: [adds button to the existing GUI]

You: "make it appear when the player presses E"
Bridj: [adds input detection and toggle logic]
```

## 🎯 Default Placement

Bridj automatically knows where to put things:

| What you ask for | Where it goes |
|------------------|---------------|
| "a script" / server logic | ServerScriptService |
| "a gui" / "hud" | LocalScript in StarterPlayerScripts |
| "leaderstats" / "stats" | Script in ServerScriptService |
| "a part" / "a model" | workspace |
| "a tool" / weapon | StarterPack |
| "save data" / DataStore | Script in ServerScriptService |
| "when player clicks" | ClickDetector + RemoteEvent + handler |

No need to specify — Bridj uses context to make smart decisions.

## 🔧 Tips & Best Practices

- **Be specific about behavior:** "create a part that teleports the player to 0,50,0" is better than "create a teleporter"
- **Build incrementally:** Start simple, then ask to add features
- **Use natural language:** Talk like you're explaining to another developer
- **Switch models if needed:** Flash-Lite is fastest but may need more guidance; Pro is best for complex systems
- **Check quota limits:** Free tier has daily limits — manage with the built-in countdown timers

## 📊 Model Comparison

| Model | Speed | Quality | Free Quota |
|-------|-------|---------|------------|
| **2.5 Pro** | Slower | Highest | 100 requests/day |
| **2.5 Flash** | Fast | High | ~20 requests/day |
| **Flash-Lite** | Fastest | Good | 1,000 requests/day |

Switch models in Settings (⚙️) based on your needs.

## 🛠️ Troubleshooting

**"No API Key" error:**
- Get a free key from [aistudio.google.com](https://aistudio.google.com)
- Click ⚙️ → paste key → Save

**Code appears as text in chat:**
- The AI added markdown formatting — it will still try to execute
- Switch to Flash or Pro for better instruction following

**"HTTP Requests disabled" warning:**
- Go to Game Settings → Security → Enable "Allow HTTP Requests"

**Quota exceeded:**
- Wait for the countdown timer to reset (60 seconds for rate limit, midnight PT for daily)
- Or switch to a different model with available quota

## 🤝 Contributing

Contributions are welcome! Feel free to:
- Report bugs or request features via [Issues](https://github.com/lhuizach/roblox-studio-api-gemini/issues)
- Submit pull requests with improvements
- Share examples of cool things you've built

## 📄 License

MIT License - see [LICENSE](LICENSE) file for details.

## 🙏 Credits

- Built by [lhuizach](https://github.com/lhuizach)
- Powered by [Google Gemini AI](https://ai.google.dev)
- Logo design by lhuizach

## ⚠️ Disclaimer

This plugin requires a Google Gemini API key and makes requests to Google's servers. Your API key is stored locally on your computer and never shared. Review Google's [terms of service](https://ai.google.dev/terms) before use.

---

**Made with ❤️ for the Roblox developer community**
