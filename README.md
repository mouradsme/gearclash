<p align="center">
  <img src="docs/images/banner.png" alt="Gearclash: Rivet, Zip and Volta in the arena" width="100%">
</p>

<p align="center"><b>Eight bots. Two minutes. Mind the pits.</b></p>

<p align="center">
  <img alt="Godot: 4.4 or newer" src="https://img.shields.io/badge/Godot-4.4%2B-478cbf?style=for-the-badge&logo=godotengine&logoColor=white">
  <img alt="Players: up to 8" src="https://img.shields.io/badge/Players-up%20to%208-ffb547?style=for-the-badge">
  <img alt="Online: LAN and internet" src="https://img.shields.io/badge/Online-LAN%20and%20internet-4cc9f0?style=for-the-badge">
</p>

Gearclash is an arena brawler for up to 8 pilots, people and AI bots. Play **Free-for-all**, where the most KOs win, or **Tag teams**, Amber against Cyan, with team KOs added together and no friendly fire.

<p align="center"><img src="docs/images/brawl.webp" alt="An eight-bot brawl in the Crossfire arena" width="800"></p>

## Pick your bot
<table>
  <tr>
    <td align="center" width="33%"><img src="docs/images/bot_rivet.png" width="180" alt="Rivet"><br><b>RIVET</b><br>Bruiser, 170 HP</td>
    <td align="center" width="33%"><img src="docs/images/bot_zip.png" width="180" alt="Zip"><br><b>ZIP</b><br>Skirmisher, 100 HP</td>
    <td align="center" width="33%"><img src="docs/images/bot_volta.png" width="180" alt="Volta"><br><b>VOLTA</b><br>Controller, 125 HP</td>
  </tr>
</table>

| Bot | Role | Attack (left-click) | Special (right-click / Space) |
|---|---|---|---|
| **Rivet** | Bruiser, 170 HP | Haymaker: heavy close-range punch | Quake Slam: shockwave that knocks back and stuns (6 s cooldown) |
| **Zip** | Skirmisher, 100 HP | Twin Zap: rapid blaster bolts | Blink Dash: untouchable dash that zaps whoever it passes through (4 s) |
| **Volta** | Controller, 125 HP | Arc Orb: slow orb that bursts on impact | Tesla Field: zone that slows and shocks (8 s) |

Rivet carries a 50-point energy shield and Volta a 35-point one. The shield soaks damage first and recharges after 3 s without being hit. Zip has none.

## Two play styles
<table>
  <tr>
    <td width="50%"><img src="docs/images/teams.jpg" alt="Real-time: tag teams on The Rift"><br><sub>Real-time: tag teams on The Rift</sub></td>
    <td width="50%"><img src="docs/images/actions.jpg" alt="Actions: planning a jump"><br><sub>Actions: planning a jump</sub></td>
  </tr>
</table>

The host chooses **REAL-TIME** or **ACTIONS** in the lobby. Both work in free-for-all and tag teams.
- **Real-time:** the classic two-minute brawl.
- **Actions (turn-based):** each round, every pilot secretly plans one move, then all moves play out together. The host sets the planning time (5 to 20 s) and the number of rounds (6 to 20).
  - **Jump:** leap to a spot within your bot's range (Zip 320, Volta 240, Rivet 200). You can't be hit in the air, but landing in a pit is a fall.
  - **Attack:** fire your weapon at a spot once the jumps have landed.
  - **Skill:** use your special. It then needs one round to recharge.
  - **Guard:** take 60% less damage and almost no knockback this round.
  - Pick a move on the bar at the bottom (or keys 1 to 4), tap or click the arena to place it (a preview shows the jump arc, line of fire or skill area), then **LOCK IN** (or Enter). The round starts early once everyone has locked in; when the timer runs out, unlocked plans still count. Bots plan their own moves. Hits are 60% stronger than in real-time, and the most KOs win, with damage dealt breaking ties. KO'd bots come back next round.

## Arenas
The host picks the arena in the lobby with ◀ ▶ (a mini map shows the layout). Holes are pits: a bot that drives or is knocked in falls, and the last bot to hit it gets the KO. Zip's dash crosses pits safely.
| Arena | Layout |
|---|---|
| **Foundry** | The original: four blocks and two pillars |
| **Sinkhole** | One big pit in the middle |
| **Catwalks** | Four trenches with narrow bridges |
| **Crossfire** | Four round pits around the center |
| **Gridlock** | Eight blocks, no pits, lots of cover |
| **The Rift** | A chasm down the middle with two bridges |

## Power-ups
Hex tokens appear on marked pads every 7 s (at most 3 at a time). Drive over one to take it.
- **Repair Kit** (green): +60 HP.
- **Overclock** (yellow): resets your attack and special cooldowns.
- **Power Core** (red): 50% more damage for 10 s.
- **Aegis Plate** (cyan): take half damage for 10 s and refill your shield.

## Controls
- **Keyboard and mouse:** WASD or arrow keys to move, mouse to aim, left-click to attack (hold to keep firing), right-click, Space or Shift for the special.
- **Touch (MOBA style):** the stick bottom-left moves. Hold the big ATTACK button to keep firing at the nearest enemy in range, or drag it to aim by hand. Tap the SKILL button to cast at the nearest enemy, or drag it to aim (an indicator shows in the arena), release to cast, and slide onto the X to cancel. Touch controls appear automatically on phones, or as soon as a touch is detected.
- **Resign:** the RESIGN button under the timer, Esc, or the Android back button asks to confirm. In a 1v1, or when your team has nobody left, the other side wins at once. In a bigger match your bot leaves the arena and you watch the rest.

## Get started
1. Clone or download this repository.
2. Start Godot 4.4 or newer, click **Import**, and pick `project.godot`.
3. Press **F5** to run. The first open takes a few seconds while the art imports.

## Play online
- **Host:** click **HOST MATCH**. You get a room code (your LAN IP packed into 7 characters, like `C1KM-0A1`) and the plain IP.
- **Nearby matches:** on the same Wi-Fi or phone hotspot, a hosted match shows up under JOIN by itself (UDP 7778/7779 discovery). Tap it to join.
- **Join:** type the room code *or* the IP (for example `192.168.1.20`, or `1.2.3.4:7777`) and click **JOIN**.
- **Lobby (host):** choose **FREE-FOR-ALL** or **TAG TEAMS**, and click **+ ADD BOT** to fill empty spots with AI bots (up to 8 in total).
  - Each row has ⇄ to switch team, ↻ to change a bot's chassis, and ✕ to remove a bot or kick a player. Players can switch their own team.
- The host clicks **START MATCH**. After the match the host can pick **REMATCH** or **LOBBY**, for example to change teams or bots.
- A join that gets no answer gives up after 10 s with a hint. The host's lobby lists every local address it has, in case the room code picked the wrong network.
- If a player disconnects mid-match, their bot leaves, and the match ends only when a single player or team is left.
- Same Wi-Fi or LAN works out of the box. Allow Godot or the game through Windows Firewall when it asks.
- Over the internet, the host forwards **UDP port 7777** on their router and shares their public IP. Alternatively, both players join a virtual LAN such as Tailscale or ZeroTier and use the room code for that network's IP.
- **Practice vs bots** opens an offline lobby where you add bots (up to 7) and pick a mode. No network is needed.

The host's game is the authoritative server: it runs the simulation, hits, damage, score and timer. Clients send only their inputs, predict their own movement for responsiveness, and are corrected by 30 Hz snapshots.

# For developers

<details>
<summary><b>Test with two instances on one PC</b></summary>

**From the editor (easiest):** open *Debug > Customize Run Instances...*, tick **Enable Multiple Instances**, set the count to **2**, and give them these launch arguments:
- Instance 1: `-- --host --autostart --name=Host`
- Instance 2: `-- --join=127.0.0.1 --name=Guest --bot=zip`

Press F5. Both windows open, the guest joins and the match starts by itself.

**A full 8-player match with 2 windows:** use `-- --host --mode=teams --bots=6 --autostart=8` for instance 1, and keep instance 2 the same. The host adds 6 bots and starts when the guest joins. To test with 3 or 4 windows, raise the instance count and lower `--bots`.

**From a terminal:**
```
Z:\Godot\Godot_v4.x.exe --path C:\path\to\gearclash -- --host --autostart
Z:\Godot\Godot_v4.x.exe --path C:\path\to\gearclash -- --join=127.0.0.1 --bot=volta
```
Other testing flags: `--practice` (add `--bots=7` for a full offline match), `--mode=ffa|teams`, `--bots=N` (host), `--autostart=N` (start when N players are in), `--bot=rivet|zip|volta`, `--name=X`, `--matchtime=30` (host), `--autopilot` (the AI drives your bot), `--touch` (shows the touch controls on desktop), `--resign=N` (resign after N seconds), `--resignmenu=N` (open the resign dialog after N seconds), `--level=0..5` (arena), `--style=actions`, `--plantime=S` and `--rounds=N` (Actions mode), `--touchtest` and `--plantest` (scripted touch and planning input).

</details>

## Where things are
- `scripts/net.gd`: lobby, ENet host/join, room codes, launch flags
- `scripts/game.gd`: server simulation, abilities, snapshots, effects RPCs
- `scripts/bot.gd`: bot movement, prediction and reconciliation, visuals
- `scripts/hud.gd`, `scripts/menu.gd`, `scripts/touch.gd`, `scripts/planner.gd` (Actions planning bar): UI
- `scripts/levels.gd`, `scripts/holes.gd`, `scripts/pickup.gd`: arenas, pits and power-ups
- `scripts/gc.gd`: all tuning numbers (HP, damage, cooldowns, match length)
- `assets/`: SVG art, fonts and WAV sound effects

To export for Android, iOS, Web or Windows, see the export templates in Godot (*Editor > Manage Export Templates*). The project uses the Compatibility renderer, so it runs on mobile and web.

`Godot --path . res://tools/banner.tscn` renders the banner and the bot pictures on this page.

## Credits
Everything here is original: the bots, the arena, the vector art, the synthesized sound effects and the code. Fonts are Russo One and Rubik (SIL Open Font License; the license files are in `assets/fonts`).
