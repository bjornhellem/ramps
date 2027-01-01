# Ramps

Parkour for cars: hop, thrust and flip a buggy from ledge to ledge up a mountain, against bots or friends on the same network.

![Sunbreak Canyon](docs/ramps.jpg)

It is not a race. You get points for every platform, camp, long jump, flip and gold ring, and the most points win. Some stretches are fast. Others make you stop, look, hop straight up and let the thrusters carry you over the edge. Fall, and you start again at the last camp. After five falls, **R** takes you past the obstacle, without the points.

## Download

Get the newest version from [Releases](https://github.com/bjornhellem/ramps/releases).

| System | Play | Host without a screen |
|---|---|---|
| Windows (x64) | `Ramps-<version>-windows-x64.zip` | `RampsServer-<version>-windows-x64.zip` |
| macOS (Apple and Intel) | `Ramps-<version>-macos.zip` | `RampsServer-<version>-macos.zip` |
| Linux (x64) | `Ramps-<version>-linux-x64.tar.gz` | `RampsServer-<version>-linux-x64.tar.gz` |
| Linux (arm64) | | `RampsServer-<version>-linux-arm64.tar.gz` |

Windows shows a SmartScreen warning the first time, because the game has no Windows code signing certificate. Choose *More info*, then *Run anyway*, but only for a file you got from the page above. The Mac versions are signed and checked by Apple.

The game can update itself: choose **Update** in the menu.

**From source:** install [Godot 4.8](https://godotengine.org) and run `./play.command`.

## Controls

| | Keyboard and mouse | Controller |
|---|---|---|
| Drive, brake, reverse | W S | Right and left trigger |
| Steer | A D | Left stick |
| Thrusters, push where the nose points | Space or Shift | A or B |
| In the air: nose up, nose down | S W | Left stick |
| Brake and turn on the spot. In the air: flips and rolls | C or right mouse button | LB |
| The car's two abilities | Q E | X Y |
| Use what you picked up | F or left mouse button | RB |
| Back to the last camp | R | Back |
| Look around | Mouse | Right stick |
| Pause | Esc | Start |

**Up a wall:** stop a car's length away, hold S and the thrusters, and let go of S when you are above the edge. A full tank lasts a little over a second, and fills again after a second with the wheels on the ground. Nose down is a fast dive, nose up without thrust is a brake.

**Being tried out:** this way of flying is on Pinewhistle Ridge and in the paddock. The other five mountains still have a hop on Space (A) and lifting thrusters on Shift (B). The ring below the car shows where you will land. Green is good.

The tyres can only do so much at once. Brake before a bend, not in it: too fast and the car runs wide. Ice and mud make every stop longer. The nose dives when you brake, and a hit on the corner turns a car round.

## Cars

| Car | Abilities | |
|---|---|---|
| Billy | Second wind, Headbutt | Good at everything, best at nothing |
| Thumper | Belly slam, Rock toss | Heavy and hard to push |
| Dragonfly | Wings, Downwash | Flies far, light as a leaf |
| Hornet | Sting rocket, Drop mine | Shoots |
| Hopper | Mega leap, Grapple | Jumps highest |
| Badger | Afterburner, Mud spray | Fast, with good grip. Jumps with the afterburner pay more |

Matches pay money, more against better bots. Spend it in the **garage** on engine, tyres, springs, thrusters, gyro and paint. Every obstacle can be done by every car without upgrades. The host of a LAN game can choose the same cars for all.

## Mountains

Pinewhistle Ridge (logs), Sunbreak Canyon (swinging boulders), Frostfang Pass (ice), Emberfell (lava, geysers and falling rock), Gale Fjord (gusts of wind), Toadstool Deep (bouncing mushrooms). There is also a paddock to practise in.

Games: **Climb** (points on the way to the summit), **Trick show** (three minutes of tricks) and **Last goat** (the lowest one is out every 40 seconds).

## Graphics

Five levels, from old laptops to strong graphics cards, plus your own mix. The game guesses a level the first time. A MacBook Air M2 gets Medium, about 60 FPS in full screen. *Keep it smooth by itself* lowers the resolution a little when frames come late.

## Play together

One player chooses *Play together*, *Host a game*. The others see it in their list, or type the address. Everybody needs the same version. The game uses UDP port 27980, and 27981 for finding games: allow both in the firewall. On a Mac, say yes when it asks about the local network.

## Dedicated server

Unpack `RampsServer` and start `RampsServer` (Linux), `RampsServer.console.exe` (Windows) or `start-server.command` (macOS). From source: `./server.sh`. It needs no screen. Matches follow each other, and bots fill the empty seats.

| Option | |
|---|---|
| `--port=N` | UDP port (27980) |
| `--name=TEXT` | What players see in the list |
| `--map=NAME` | pinewhistle, sunbreak, frostfang, emberfell, galefjord, toadstool or any |
| `--mode=NAME` | climb, tricks or last |
| `--time=N` | Minutes for a climb: 6, 9, 12 or 20 |
| `--bots=N` | Bots fill the match up to N cars |
| `--skill=N` | How good bots are, 0 to 3 |
| `--max-players=N` | 1 to 8 |
| `--stock` | Nobody uses upgrades |

Ctrl+C stops it. It says in the log when there is a new version, but never replaces itself.

The traffic is **not encrypted**. To play over the internet, use a VPN such as Tailscale or WireGuard instead of opening the port to everybody.

## Check a download

Every release has `release.json`, a list of the files with their SHA-256, and `release.json.sig`, signed with a key that is not on GitHub. The game checks both before it updates itself, and installs nothing if anything is wrong. To check by hand, save the first key in `data/update_keys.json` as `public.pem`:

```sh
openssl dgst -sha256 -verify public.pem -signature release.json.sig release.json
shasum -a 256 Ramps-*.zip          # compare with release.json
gh attestation verify Ramps-<version>-linux-x64.tar.gz -R bjornhellem/ramps     # Windows and Linux builds
```

## Where things are

| | |
|---|---|
| `scripts/defs.gd`, `scripts/maps.gd` | Cars, upgrades, rules, mountains |
| `scripts/track.gd` | Builds the course and the land |
| `scripts/car.gd`, `scripts/bot.gd` | How cars and bots behave |
| `scripts/world.gd`, `scripts/net.gd`, `scripts/server.gd` | The match, the network, the dedicated server |
| `scripts/scenery.gd`, `scripts/carmesh.gd`, `scripts/view.gd`, `scripts/hud.gd` | What you see |
| `scripts/main.gd`, `scripts/menu.gd`, `scripts/updater.gd` | Menus and updates |
| `tools/` | Makes the sounds, the builds and the releases |
| `tests/run.sh` | Every test without a screen |

Co-programmed by bjornhellem and Claude. MIT license, see [CREDITS.md](CREDITS.md).
