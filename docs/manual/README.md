# Grenzmark player manual

**English** · [Deutsch](README.de.md)

Documented build: development after v0.0.4 Alpha, 2026-12-09.

## Contents

1. First settlement
2. Roads, workers and goods
3. Production chains
4. Military and territory
5. Waterways and ships
6. Menus and controls
7. Language, saving and leaving
8. Troubleshooting and glossary

## 1. First settlement

You manage buildings and transport routes. Workers automatically travel to workplaces and perform their jobs; you do not give them individual movement orders.

1. Choose New game. Set map size, type and opponents. A flat map without opponents is a useful starting point. The shareable world seed describes the generated world; DEVMAP is a special test map.
2. Start the game. The progress bar shows which stage of map generation is running. Your headquarters (HQ) contains initial goods, workers and soldiers. Workers and carriers leaving the HQ walk through its door to the flag. H centers the camera on the HQ. Drag with the right or middle mouse button to pan, and use the wheel to zoom.
3. Press Space or select the building-site toggle on the bottom bar. Markers identify flag, small/medium/large building, mine and harbor sites. Look for the dock and anchor on the gold harbor marker. The game prepares markers while the camera is still. Far out, markers appear only around the screen center. Pan to the area of interest or zoom in to see more detail. Building requires your territory; a border tile alone is insufficient.
4. Click a suitable site to open the filtered build menu. Start with a woodcutter near trees and a sawmill. Tooltips show construction costs and production inputs/outputs. Reserve enough boards and stone to finish this supply chain.
5. Each building receives an entrance flag. Click it, choose Build road and click a flag connected to HQ. The game finds a route; blocked or unsuitable terrain can prevent a connection.
6. Wait for materials and workers. On uneven ground at larger sites, the leveler arrives first with a shovel. The builder then goes to work with a hammer. Both walk from the flag to the work site and back to the flag when their work is done. A production worker, such as a miller, walks from the flag to the building entrance before taking up the job. Click the building to inspect its status, delivered materials and warnings.
7. Add a forester to replenish trees, a quarry near stone and food production. Expand gradually: simultaneous construction sites compete for materials.

![Builder between the headquarters flag and door](hq-door.png)

![Progress bar while generating a map](ladeanzeige-en.png)

![Builder walking from the flag to the construction site](site-builder.png)

![Miller on the path from the flag to the mill entrance](site-miller.png)

![Building-site markers appear in the center first on a flat test map at minimum zoom](bauhilfe-fokus.png)

![Gold harbor marker alongside other building-site symbols on a hand-painted test shore](bauhilfe-hafen.png)

## 2. Roads, workers and goods

Flags are transport junctions and temporary goods buffers. Roads connect flags; carriers move goods along segments. Inserting a flag into a road splits the segment and allows another connection. Flag and road windows offer removal and road-building actions.

A road carrier shows the actual good at their hand while carrying it. For example, a carrier can bring a log from headquarters to a sawmill and return with boards. When waiting empty-handed, the carrier occasionally looks down the road and stretches.

![Road carrier with a log on the road from headquarters to the sawmill](traeger-ware.png)

Buildings order supplies through the network. A worker needs a reachable workplace and, for relevant professions, a suitable tool. HQ/storehouse windows show goods and professions including zero quantities. Inventory distinguishes soldier ranks in reserve.

Distribution weights determine which consumers receive scarce input goods. A higher weight means a larger share. Transport priority instead determines which goods move first during congestion. Tool production supports weighted ongoing production and immediate one-off orders; all-zero tool weights can stop automatic selection.

The goods-output house rule changes who carries finished goods from a building to its flag. By default the worker/door carrier delivers. When enabled in Settings, road carriers collect goods from buildings.

## 3. Production chains

- Woodcutter → wood; sawmill turns wood into boards. Foresters plant replacement trees. Quarry workers extract surface stone.
- Farm → grain; mill → flour; bakery uses flour and water → bread. Wells provide water. Fisheries and hunters provide other food. Pig farms and slaughterhouses provide meat.
- Mines need a matching deposit and food. Fish, meat and bread are alternatives, not three mandatory simultaneous inputs. A house rule can allow beer too.
- Iron ore + coal → iron at the smelter. Iron + boards → tools at the toolmaker. Iron + coal → swords and shields at the smithy.
- Grain + water → beer at the brewery. Gold + coal → coins at the mint. Weapons and beer support recruitment; coins support promotion.

Click buildings for exact requirements, output buffers and productivity. Productivity measures activity, not guaranteed current output. Missing inputs/workers, depleted resources or full outputs may stop work. P or Stop toggles production for the selected own building.

## 4. Military and territory

Occupied military buildings extend territory. A guardhouse holds 3 soldiers, a watchtower 6 and a fortress 9. Harbors also have garrisons. Construction alone is insufficient: soldiers must arrive. Building directly on the border is restricted.

Open Military from the management bar. Recruitment, defender/attacker strength and garrison targets for interior, middle and border positions have separate sliders. Lower targets can send excess soldiers back to storage. Soldiers walk through entrances and return with ranks preserved; disconnected demolition has a fallback to avoid losing them.

Click a military building to see its garrison. Each stationed soldier has a rank badge, with the highest ranks shown first. Larger garrisons use a second row. Hover over a badge to see the rank name and how many slots are occupied. Dimmed slots are empty. The five ranks are Private, Sergeant, Lieutenant, Major and Brigadier general. Enable coin requests in the building window to permit promotion. The HQ inventory distinguishes reserve from stationed soldiers.

![Fortress garrison with nine soldiers and all five rank badges across two rows](garnison-en.png)

To attack, select an enemy military building and use Attack. An own building with available soldiers must be in range; insufficient troops or attack settings can prevent dispatch. Combat is simplified. Individual duels, defender behavior and land-building capture remain tracked in issue #17: not every Settlers II rule is implemented.

## 5. Waterways and ships

Waterways connect suitable coastal flags. A water carrier needs a boat supplied by a shipyard; the connection may wait for one. Waterway boats and sea ships are different systems.

Harbors require designated harbor points. In the shipyard window, choose boats or ships. Expedition in a harbor orders materials and a ship, starting when ready; clicking again cancels preparation. Naval attack prepares a ship with soldiers for a reachable enemy harbor. Tooltips show missing materials, ship or target. These are early Alpha systems.

Fog hides unexplored areas and can be toggled. Geologist and Scout in the flag window are disabled placeholders, not available exploration commands yet (issue #21).

## 6. Menus and controls

Main menu: New game, Load game, Settings, Manual, Quit. Settings contains language, UI size, starting options, house rules and the design editor.

During play the bottom bar groups Build, Management and System actions. Select buildings, flags and roads to open their windows. Drag title bars to move windows; controls collapse or close them. Right-click inside a window closes it. Clicking the minimap centers the camera.

- B: build window. Space: building sites. 1: flag mode. 2: road mode. 9/Delete: demolition. 0: close windows and return to selection.
- Escape: open the game menu or resume. Save/load dialogs, settings and active build modes close first.
- S: settings. I: inventory. M: minimap. H: headquarters. Y: hide/show interface.
- F: fog. K: enable/disable AI. J: cycle opponent AI. P: stop/resume selected building production.
- Pause: pause/resume simulation. + / -: speed (0.25×–8×).
- F2: quicksave. F3: load latest save. F5: save dialog. F9: load browser.
- Left-click: select or perform current action. Right/middle drag: pan. Wheel: zoom.

Management offers Buildings, Statistics, Tools, Military, Distribution and Transport. System opens settings, with Save, Load, Manual and Main menu. The permanent goods bar is optional. The design editor changes asset layouts and writes project design files; it is a customization/development tool, not a map editor.

## 7. Language, saving and leaving

Open Settings in the main menu or press S during play. At Sprache / Language choose Deutsch or English. Text changes immediately and the preference survives restarting. Save names and world codes are not translated. Other settings/start options can have different persistence rules.

Escape pauses the game and opens the game menu with Resume, Save, Load, Settings, Main menu and Quit. Choose Save in the game menu or press F5 while playing to name a slot; the same name overwrites that slot. F2 uses the last used name or a quicksave slot. Load/F9 lists saves. A successful load replaces the current game. Save first to keep current progress. If a save is rejected, the game displays “Cannot read saved game.” During play, the current game stays open. After an attempted load from the main menu, confirm the message to return there. Deleting a slot in the browser removes that save.

![Message after selecting an incomplete save from the main menu](ladefehler-en.png)

![The game menu opened with Escape](pause-en.png)

Returning to the main menu or closing the window with unsaved changes pauses the simulation and asks whether to save. Save and leave writes to the last slot (or quicksave), then leaves. Do not save discards progress since the last save. Cancel restores the game and its previous pause state. Saving failure keeps the game open. An unchanged saved state needs no prompt. Forced process termination or power loss cannot show a dialog.

Manual is available in the main menu and in-game settings. Its text is bundled for offline use; repository editions also include screenshots.

## 8. Troubleshooting and glossary

- Building does not finish: check continuous road connection to HQ, boards/stone, delivered materials, leveling and arriving builder. Do not spend all starting boards before the sawmill works.
- Building does not produce: read its warning; check worker/tool, inputs, local resources, output buffer and Stop state.
- Goods do not arrive: check road connections, carriers, flag congestion, distribution and transport priorities; waterways need boats too.
- Military building stays empty: check reserve, roads and the relevant garrison slider. Coins promote soldiers; they do not replace recruits.
- Cannot build: check territory, terrain, site size, objects, flag spacing and entrance. Harbors require harbor points.
- Report bugs with build version, world seed, steps and expected/actual result; include screenshots or saves if useful.

HQ = headquarters and initial storage. Flag = road junction with goods buffer. Garrison = stationed soldiers. Reserve = soldiers in storage. Input/output = consumed/produced goods. Deposit = resource used by a mine. World seed = reproducible starting-world description, not a savegame.

Known limits: early Alpha balancing, AI and animation; no multiplayer; incomplete audio; no guarantee of future save compatibility. The building-site overlay loads markers as you pan to a new part of the map.

## Screenshots

Screenshots: Settings, in-game settings and the exit prompt (0.0.2-dev).

![settings — en](settings_en.png)

![game — en](game_en.png)

![leave — en](leave_en.png)
