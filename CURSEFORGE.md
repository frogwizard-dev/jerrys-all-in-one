Summary (CurseForge's one-line field):

For controller players on WoW Forever: gamepad fixes, flight and boat routes on the map, dungeon entrances and zone info.

Logo: Images/logo.png (512x512, made by _tools/make_jerry_logo.py).

Description:

# Jerry's All-in-one

One addon for playing WoW Forever with a controller. It fixes the small things the gamepad UI makes awkward, and puts the travel and zone facts you'd otherwise look up on the world map.

## On the world map

- **Flight masters**: your side's and the neutral ones, on the world, continent and zone maps. Ones you haven't found yet are greyed. Hover one to see where it flies, drawn along the real flight paths.
- **Boats, zeppelins and the Deeprun Tram**: an icon in each town with a dock, saying where its boats go. Hover it to see the crossings drawn, across to the other continent on the world map and off the edge of a continent map. Forever's new routes are there too.
- **Dungeon and raid entrances**: on zone and continent maps, with the instances behind each and their levels. Blackrock Mountain lists all five behind it, Dire Maul its three wings.
- **Zone info**: point at a zone and a box shows its level range (coloured against your level), whose territory it is, the fishing skill it needs and the skill at which fish stop getting away, its dungeons and raids, and its herbs, ores and fishing pools with the skill each needs, coloured by yours: red if you can't gather it, orange to green while it still raises your skill, grey once it doesn't. Herbs and ores turn on and off separately, so you can keep just your own profession's. The box sits in a corner of the map, or anywhere you drag it.

It all works with the controller's map cursor as well as the mouse.

## Current zone panel

A small panel under the minimap shows the same zone info for wherever you are. It hides in combat, and you can drag it anywhere, pick a spot in the settings or turn it off.

## Zone journal

Hold LB and press R3 (or type `/jerry journal`):

- **Herbs, ores and fishing pools**: each with the zones it grows in, most spawns first, coloured by your skill.
- **Dungeons and raids**: every one with its levels, size and where its entrance is.
- **Zones**: every zone's info in one list.

The D-pad picks, LB and RB change the tab, X filters (only what still raises your skill, or nothing far above your level), Y jumps to the zone you're in, and B closes.

## Gamepad fixes

- **Bag buttons** in their own row above your items, backpack first.
- **Clean Up Bags** on L3 while your bags are open.
- **Junk to sell or destroy**: the cheapest junk in your bags is numbered, 1 for the first to go, with the total on the bag window's bottom bar. Food, trade goods, quest items and tools are never marked.
- **At a vendor**: repairs and grey items sold as the window opens, with a message saying what it cost and what you got.
- **Quick invite**: target the mob you need and hold RT, press R3 to invite the player killing it.
- **Peek map**: hold LT and hold R3 to see the map while you keep moving.
- **Quest tracking**: L3 on a quest in the Map & Quest Log tracks or untracks it.
- **Feed pet** (hunters): hold RB and press R3 to feed your pet without opening your bags.
- **Party health**: hold the friendly targeting button in a party and each portrait shows a health bar and %.

Every button can be moved to another stick click or combination in the settings, and a button guide shows them on your first login with the gamepad UI on. If Improved Forever is installed, the buttons start unset so the two don't clash.

## At the auction house

Ctrl+click an item, in the auction house's lists or your bags, to see it in a window beside the auction house. The auction house stays open: Blizzard's dressing room closes it whenever there isn't room on screen for both. Gear goes on your character, and more items join it until you press Reset; mounts and companions show on their own. Drag to turn the model, and use the mouse wheel to zoom. This needs the mouse, and works with the gamepad interface on or off.

## Coming from Gamepad QoL

Gamepad QoL is now part of this addon and gets no more updates. Keep both on for one login: your Gamepad QoL settings are copied across, and until you turn Gamepad QoL off it keeps doing its job while this one waits. Then turn Gamepad QoL off in the AddOns list and reload.

## Settings

`/jerry` or `/aio` opens the settings in a window made for the controller: LB and RB change the page (Gamepad, Map, Zone info, Auction house, What's new), the D-pad picks and changes, B closes. The mouse works too. It's also under Options > AddOns.

## What's new

Each update's notes are on the Files tab (click a version). In game, the first login after an update shows them in a box (with the gamepad interface on, a line in chat), and they stay on the settings' What's new page.

## Credits

Herb, ore and pool spawn counts come from Forever Nodes by Lvcid (MIT), whose positions came from GatherLite by Wuild (MIT). Zone fishing levels are the original ones, as kept by AzerothCore. Everything else is read from the game's own data. Thanks to Improved Forever (markgravity) for showing how to add controller buttons without upsetting the gamepad UI.
