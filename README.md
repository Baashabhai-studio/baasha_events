# baasha_events

Free events, rewards, missions, levels and playtime for a FiveM roleplay server. It runs on **QBCore,
Qbox and ESX** because every framework call goes through `baasha_bridge`.

Players get an event every 30 minutes (configurable) with an optional join, plus manual events,
a weekly calendar, daily missions, streaks, levels, badges and seasons. No entry fees, no bets, no
lucky draws: rewards are only for playing.

---

## Requirements

| Resource | Needed for |
|---|---|
| `ox_lib` | the bridge UI (progress bars, text, input, confirm) |
| `baasha_bridge` | framework, money, items, jobs, permissions, notify, logs, security (**included in the download zip**) |
| `oxmysql` | every table |
| OneSync | buckets, server spawned vehicles, NPCs |
| `baasha_theme` | optional: paints the pages with your colours and logo |
| `baasha_phone` | optional: the Events phone app |

## Install

1. Put `baasha_events` in your `resources` folder.
2. Import `sql/install.sql` (optional — the resource creates the tables itself).
3. Add to `server.cfg`, **after** `baasha_bridge` and `baasha_phone`:

   ```cfg
   ensure baasha_events
   ```

   Full order example:

   ```cfg
   ensure ox_lib
   ensure qb-core            # or es_extended / qbx_core
   ensure oxmysql
   ensure ox_inventory       # your inventory / banking / target
   ensure baasha_bridge
   ensure baasha_phone
   ensure baasha_theme
   ensure baasha_events
   ```

4. Give your admins the ace (or rely on your framework admin group):

   ```cfg
   add_ace group.admin baasha_events.admin allow
   ```

5. Restart the server. The console prints `[baasha_events] ready, framework: qbcore` and one line
   for every run state change.

The first start writes **one starter event per type** (`Config.DefaultEvents`) into the database.
Those coordinates are a starting point — rebuild your favourites with the builder, it takes two
minutes each.

## Commands and keys

| Command | What it does |
|---|---|
| `/events` | the player page (Next, Schedule, Profile, Missions, Leaderboards, Rewards) |
| `/join` | join the event in the notice phase |
| `/leave` | leave your current event |
| `/eventmute` | mute / unmute event notices for this session |
| `/eventsadmin` | the admin panel (`baasha_events.admin` ace or bridge admin) |
| `F7` | join, remapped in `Config.JoinKey` |

`ESC` closes every page. The builder has its own keys (below).

## Configuration

| File | Contents |
|---|---|
| `config.lua` | run limits, notice time, buckets, security limits, XP, levels, caps, playtime, missions, badges, seasons, the default events |
| `config_types.lua` | builder point kinds, vehicle lists, fish, NPC models, event weapons, rewards per difficulty, gameplay tuning |
| `config_server.lua` | **Discord webhooks only** — never in a shared file |

The admin page can change (and saves through restarts, `baasha_events_settings`): auto on/off,
interval, notice seconds, quiet hours, min players online, no repeat, max parallel runs, difficulty
mix toggle, daily caps, playtime reward and toggle, streak and level rewards, daily missions, and the
season end.

## How a run works

1. **Notice** — the event is announced 2 minutes before the start (config). Every player gets a card
   at the top centre (name, difficulty, line, reward, joined/max, countdown, `[F7] Join`). After 12
   seconds it shrinks to a small pill with the countdown. `/eventmute` hides it for the session.
2. **Join** — `/join`, `F7` or the button. Police and EMS on duty cannot join unless the event allows
   it; dead players cannot join; a full event refuses. One event per player.
3. **Start** — if fewer than the minimum joined, the event is cancelled and everybody is told.
   Otherwise each player's position, heading, health, armour and routing bucket are saved, the screen
   fades, everyone moves into the run's own bucket and gets the event vehicle when the type has one.
4. **During** — a slim HUD (top right): name, timer, goal line, live position or team score. Route
   blip and marker on the next objective. Races count down 3-2-1-GO with the vehicles frozen.
5. **End** — a results screen (place, time or score, reward, XP, top 5) for 8 seconds, then everyone
   is faded and put back exactly where they were. Event vehicles, NPCs, props and weapons are removed.

A player who leaves, disconnects or crashes is removed cleanly. If they dropped during a run they are
put back at their saved position on reconnect (kept for 1 hour). Up to `Config.MaxParallelRuns` runs
at once (default 2), each in its own bucket from the reserved range (default 7000-7099).

## The 18 event types

Each type needs its points placed in the builder. `points` is what the type needs; the builder card
shows the minimum and maximum of every kind.

### Normal

| Type | Points to place | Goal |
|---|---|---|
| `delivery` | start, depot, 5-20 drops | Load 3 parcels at the depot, deliver to any drop. Most deliveries wins. |
| `hiking` | start, 2-20 checkpoints, finish | On foot only. A vehicle removes you. All finishers are paid, top 3 extra. |
| `cycle_race` | grid, 2-30 checkpoints, finish | Bicycle race, racer-to-racer collision off. |
| `treasure` | start, 1 search area, 5-30 treasure spots | 3-8 spots are hidden, the hint circle shrinks every minute, `E` digs. Most treasures wins. |
| `fishing` | start, 1-6 zones | `E` in a zone starts the timing minigame. Heaviest total wins. |
| `photo_hunt` | start, 5-20 targets | Find the place, aim the camera (25 m, 35 degrees) and press `E`. Most photos wins. |

### Hard

| Type | Points to place | Goal |
|---|---|---|
| `car_race` | grid, 2-30 checkpoints, finish | Fastest through the checkpoints, laps 1-5. |
| `offroad_race` | grid, 2-30 checkpoints, finish | Same, off-road vehicles. |
| `boat_race` | grid, 2-30 checkpoints, finish | Same on water, checkpoints drawn as buoys. |
| `air_race` | grid, 2-30 rings, finish | Fly through the rings; a crash respawns you after 5 s with +10 s. |
| `trucking` | start, trailer, 1-3 drops | Hook the trailer, deliver it with health left. |
| `save_npc` | start, 1 area, 3-10 NPC spots, hospital | Teams of 1-4, find the hurt NPC, carry them to the hospital. |

### Very hard (event weapons)

| Type | Points to place | Goal |
|---|---|---|
| `heist` | team A start, team B start, vault, 2-4 loot, escape | Robbers take the loot and escape with at least half; guards stop them. |
| `convoy` | start, 2-12 route points, destination, 1-6 attacker spawns | Defenders drive the van to the destination with health left. |
| `rescue_fire` | start, hostage, 4-12 enemy spawns, extraction | Clear or sneak, free the hostage, bring them out. Co-op. |
| `survival` | arena, 4-12 enemy spawns | 5 waves, leaving the arena gives a 5 second warning. |
| `koth` | zone, team A spawns, team B spawns | The team with the most players inside scores 1 per second. |
| `marathon` | 3-6 stages, checkpoints, finish | Car, bike, foot or boat stages, the vehicle changes at every stage. |

Every type also has: `minPlayers`, `maxPlayers`, `timeLimit`, `teams`, `laps`, `vehicle`, rewards,
`xp` per place, `allowedJobs`, `blockedJobs`, `allowDutyServices` and `minOnline` in its settings.

## Building an event

1. `/eventsadmin` → **New event** → pick a type card.
2. The page closes and the in-world builder starts:

   | Key | Action |
   |---|---|
   | aim | a ghost marker follows the camera (raycast up to 200 m) |
   | `E` | place a point of the selected kind |
   | `Z` | undo the last point |
   | mouse wheel | change the point kind |
   | `Q` / `R` | rotate the heading |
   | `Page Up` / `Page Down` | raise / lower air rings |
   | `[` / `]` | change the radius of a search area |
   | `Shift` | fine steps, `Ctrl` | big steps |
   | `Enter` | save (name, difficulty and settings in the form) |
   | `Backspace` / `Esc` | cancel (with a confirm) |

3. The side card shows every kind with `placed / maximum`; a kind turns green when its minimum is
   met. `Enter` only opens the save form when every minimum is satisfied.
4. **Test alone** runs the event for you only, without rewards, notices or other players.

Placed points are saved as JSON in `baasha_events_defs`, so an event can be edited, duplicated,
disabled or deleted from the panel at any time.

## Rewards, caps and XP

- Rewards per difficulty for 1st, 2nd, 3rd and "finished" live in `Config.Rewards`. Every entry is
  `{ type = 'money', account = 'bank', amount }`, `{ type = 'item', name, count, value }` or
  `{ type = 'xp', amount }`. A type definition can override its own lists.
- If a reward item does not fit in the inventory it is paid as money at its `value`.
- Daily caps per license (default $25,000 event money and 10 reward items). Over a cap the player
  still gets place, stats and XP and sees "Daily reward limit reached".
- XP: joining, every place (type settings first, then `Config.XP`), missions, playtime.
  Levels use `100 * level ^ 1.5`, up to 100; `Config.LevelRewards` pays on the levels you choose.
- Level rewards, streak rewards, mission rewards and season rewards are not counted against the
  daily event cap.

## Playtime, missions, streaks, badges, seasons

- **Playtime**: every minute the server checks the player. Moving more than 3 m in the last 10
  minutes (or being in a vehicle that moved, or being in an event) counts as active. Every 60 active
  minutes: $1,000 and 50 XP, up to 8 per day.
- **Missions**: 3 random missions per player per day from `Config.Missions`, progress tracked by the
  server, rewards and XP on completion, a new set at midnight.
- **Login streak**: a day counts after 20 active minutes; rewards at 3, 7, 14 and 30 days; a missed
  day resets it.
- **Badges**: `Config.Badges` rules (wins, events, all difficulties, streak, level, season top 3).
- **Seasons**: 30 days by default. Season points are the XP earned inside the season. At the end the
  top 3 get a title and a reward (config), the leaderboard resets, all-time stats stay. Announced in
  game, on the phone and on Discord.

## Discord

Webhooks live in `config_server.lua`:

```lua
ServerConfig.Webhooks = {
    announce = 'https://discord.com/api/webhooks/...',   -- an event went to notice
    results  = 'https://discord.com/api/webhooks/...',   -- results, weekly top 3, season winners
}
```

Empty means off. Requests are queued and sent at most one per 2 seconds. The admin page can turn the
announce and results embeds off. The weekly top 3 is sent every Monday at 12:00 server time.

## Phone app

When `baasha_phone` is started the resource registers the **Events** app on start and removes it on
stop. It shows NEXT, MISSIONS and PROFILE. The page asks the game for its data and, when the phone
sandboxes that request, shows a clean "Open /events in game" card instead. **Test this in game**:
the phone iframe is not simulated anywhere else. This resource ships no app icon, so the phone uses
its default icon for the app.

## For other resource developers

GlobalState (updated on every change):

```lua
GlobalState.baashaEvents = {
    state = 'idle' | 'notice' | 'running',
    next = { label, difficulty, startsAt },          -- startsAt = os.time() seconds
    running = { { label, players } },
}
```

Server exports:

```lua
exports.baasha_events:IsInEvent(src)          -- true / false
exports.baasha_events:GetRunOf(src)           -- { id, type, name, difficulty, players, startedAt } or nil
exports.baasha_events:StartEvent(defId)       -- true, runId / false, error
exports.baasha_events:GetNextEvent()          -- { label, difficulty, startsAt } or nil
exports.baasha_events:AddXP(src, amount, why) -- xp, oldLevel, newLevel
```

Server event:

```lua
AddEventHandler('baasha_events:finished', function(runId, typeId, results) end)
```

While a player is in a run `Player(src).state.baashaEvent` is the run id (other scripts, like an
anticheat, can read it). It is cleared when the run ends.

## Security notes

- The server decides everything; the client only reports. Every action goes through one net event
  (`baasha_events:server:action`), rate limited, checked against the player's **server-side** coords
  (6 m on foot, 15 m in a vehicle, 25 m in the air) and against an impossible-travel check (straight
  distance divided by the max speed of the mode). Three bad reports call `Bridge.Security.Flag` and
  remove the player.
- Kills in combat modes are cross-checked: the victim must be an NPC of that run.
- Rewards are paid only by the server at the end, never from a client event.
- Every reward is logged through `Bridge.Logs.Log('events', ...)`.

## Adding a new event type

1. `shared/types.lua` — `EventTypes.Register('my_type', { label = 'type.my_type.label',
   difficulty = 'hard', icon = 'fas fa-star', points = { 'start', 'checkpoint', 'finish' },
   limits = { checkpoint = { 2, 20 } }, defaults = { minPlayers = 2, maxPlayers = 12, timeLimit = 600 } })`.
2. `locales/en.lua` — add `type.my_type.label`, `type.my_type.line` and a `point.*` label for any new
   point kind (and its `Config.PointKinds` entry in `config_types.lua`).
3. `server/types/my_type.lua` — return `{ start(run), onAction(run, src, action, data), tick(run),
   finish(run) }` and call `EventTypes.SetHandler('my_type', T)`. Use `Runs.Points(run, kind)`,
   `Runs.SpawnVehicle`, `Runs.Teleport`, `Runs.Check`, `Runs.SetObjective`, `Runs.Finished`,
   `Runs.ResultsBy` and `NPCs` / `Teams` / `Progress` like the existing files.
4. `client/types/my_type.lua` — return `{ start(data), stop(), onUpdate(data) }` (plus optional
   `draw(ctx)` and `interact(ctx)`) and call `EventTypes.SetClientHandler('my_type', T)`.
5. Restart. The type appears in the admin type picker automatically, grouped by difficulty.

## Troubleshooting

| Symptom | Check |
|---|---|
| console says oxmysql is not running | `ensure oxmysql` before `baasha_events` |
| `[baasha_events] database is not ready` | MySQL connection; the resource waits 60 s on start |
| no notices | `Config.SettingsDefaults.auto`, quiet hours, `minOnline`, at least one enabled event |
| an event cancels instantly | fewer players joined than `minPlayers` (test alone skips that) |
| nobody gets a vehicle | the type needs `vehicle` (or a `Config.Vehicles` list) in its defaults |
| admins cannot open `/eventsadmin` | `add_ace group.admin baasha_events.admin allow` |
| the phone app is missing | `baasha_phone` must be started **before** `baasha_events` |

Made by **Baasha Bhai Studio** — https://www.baashabhai.com

## More from Baasha Studio

- Website and more free scripts: https://www.baashabhai.com
- Custom scripts, maps and full FiveM servers: https://www.baashabhai.com/custom-builds
- Discord (support): https://discord.gg/WNQPjS4Hct
