# akr_multicharacter

**English** · [Türkçe okumak için tıklayın](README.tr.md)

Bigrise Technologies · FiveM / QBox · [akr_spawn](https://github.com/akrturkiye/akr_spawn)

An English and Turkish character selector for Kartal Studio V with live, rotatable previews, character creation and full-name deletion confirmation. Returning characters select a destination on the map. New characters choose an apartment and edit their appearance.

> [!IMPORTANT]
> This guide covers `qbx_core` **1.24.1**. Apply **both server guards** in installation steps 3 and 4. Check them again after every QBox update.

## Why both server guards are needed

In QBox 1.24.1, switching off the built-in character menu leaves two sets of server handlers available to clients. Requests that reach those handlers skip the rate limits and account locks in [akr_multicharacter](server/main.lua).

- **Character selection and creation.** The guard in `server/character.lua` disables the built-in list, preview, login and creation callbacks and the old deletion event. QBox checks the slot limit itself, but its creation callback does not enforce AKR's [minimum age of 18 and nationality rules](server/identity.lua). Its login callback also runs independently of AKR's spawn selection.
- **Deletion.** The guard in `server/player.lua` covers a separate callback with the same name as the deletion event. QBox checks ownership there, but it does not ask for the character's full name. Leaving this callback enabled would let a player skip AKR's deletion confirmation.

Both guards depend on `characters.useExternalCharacters`. Setting it to `false` and restarting the server restores the built-in registrations. Keep the server exports available to AKR.

## Upgrading from V1.2

Back up your custom settings, then install the complete V1.3 packages for both resources. Keep each resource’s Lua and web files together. The interface messages changed in this version. Restore your custom settings and restart the server. The existing QBox guards and database schema stay the same.

## Installation

### 1. Dependencies and layout

Enable OneSync. Install the resources listed in the [manifest](fxmanifest.lua) and their dependencies. Start `spawnmanager`, `ox_lib`, `oxmysql`, `qbx_core`, `ox_inventory`, `qbx_idcard`, `qbx_properties` and `illenium-appearance` before the AKR resources.

If the QBox, appearance and property tables (`players`, `playerskins`, `properties`) are already installed, no additional SQL import is needed. The NUI runs without a build step. Download this repository and [akr_spawn](https://github.com/akrturkiye/akr_spawn). Remove any `-main` suffix or extra wrapper folder from the extracted ZIPs. Keep the exact resource names.

```text
resources/
├── [AKR]/
│   ├── akr_multicharacter/fxmanifest.lua
│   └── akr_spawn/fxmanifest.lua
└── [qbx]/
    └── qbx_core/
```

### 2. QBox settings

Stop the server and back up the three files below. Paths are relative to `resources/[qbx]/qbx_core/`. Use your own `qbx_core` directory if the group name differs.

In **`config/client.lua`**, set these two values in the existing `characters` table. Keep the other fields intact.

```lua
useExternalCharacters = true,
startingApartment = true,
```

### 3. First guard — `server/character.lua`

Insert the `if` line at the **very top of the file**, before the existing `local config` line. The file should start like this.

```lua
if require 'config.client'.characters.useExternalCharacters then return end

local config = require 'config.server'
```

In external mode this skips registration of the built-in `getCharacters`, `getPreviewPedData`, `loadCharacter` and `createCharacter` callbacks and the legacy `qbx_core:server:deleteCharacter` network event.

### 4. Second guard — `server/player.lua`

Find this **single callback registration** between the `DeleteCharacter` and `ForceDeleteCharacter` functions.

```lua
lib.callback.register('qbx_core:server:deleteCharacter', DeleteCharacter)
```

**Replace** that line in place with the following block. Remove any remaining unguarded copy of the registration.

```lua
if not require 'config.client'.characters.useExternalCharacters then
    lib.callback.register('qbx_core:server:deleteCharacter', DeleteCharacter)
end
```

This file registers a separate deletion callback under the same name. Guard only that registration. Preserve both functions, `Login` and `exports('DeleteCharacter', ForceDeleteCharacter)`. AKR uses that server export for deletion.

If a different version moved the code, locate the registrations by name. Skip any guard already implemented by your version. If `server/character.lua` also performs unrelated work, review it before adding a file-wide return.

### 5. Startup

Place these lines after the dependencies in `server.cfg`.

```cfg
ensure akr_spawn
ensure akr_multicharacter
```

If `ensure [AKR]` already starts both resources, use that single group entry. The manifest declares the dependency on `akr_spawn`. Disable competing character and spawn menus. This flow does not require `qbx_spawn`. Check group entries such as `ensure [qbx]` as well. Keep FiveM's `spawnmanager` enabled. Fully restart the server.

## Interface language

`akr_multicharacter` and `akr_spawn` share the `akr_locale` setting. **Both use English by default** if the setting is missing or unsupported, even when `qb_locale` is set to Turkish.

Add one line to `server.cfg` before `ensure [AKR]` or the individual AKR startup entries. Use `setr` so clients receive the value.

| Language | Line in `server.cfg` |
| --- | --- |
| English (default) | `setr akr_locale "en"` |
| Turkish | `setr akr_locale "tr"` |

Edit [locales/en.json](locales/en.json) or [locales/tr.json](locales/tr.json) in this resource to change its text. Keep the JSON keys intact. Missing translations fall back to English. To add another language, copy `en.json` in both resources, use a two-letter language code for the filenames and set `akr_locale` to that code.

Restart the server after changing the setting. Other resources, including the apartment and appearance menus, keep their own language settings.

When the nationality list is enabled, a new character starts with no nationality selected. The list always opens at the top and follows the interface language for sorting. Choosing a translated label saves the original QBox value. Job and grade names come from QBox.

## Configuration

| File | Settings |
| --- | --- |
| [config.lua](config.lua) | `brand`, `location` (index in QBox `characters.locations`), `cameraDistance`, `cameraFov` and `modelTimeout` in milliseconds |
| `qbx_core/config/server.lua` | `characters.defaultNumberOfCharacters` and `characters.playersNumberOfCharacters`. Overrides are checked in `license2` then `license` order. Reducing the limit preserves existing characters. |
| `qbx_core/config/client.lua` | `enableDeleteButton`, `profanityWords`, `limitNationalities` and `dateMin`. Keep dates in `YYYY-MM-DD` format. AKR calculates the upper limit by subtracting 18 years from the server date. |
| `qbx_core/data/nationalities.lua` | Nationality list. Display labels are under `ui.nationalities` in each language file. Only edit the values, as the keys match QBox records. |
| `qbx_core/config/shared.lua` | `starterItems` are awarded on creation only. Check the server console if the inventory takes longer than 15 seconds or an item fails to load. Later logins do not retry automatically. |
| `akr_spawn/config.lua` | Fixed destinations and their order on the map |

First and last names each require at least two letters and allow up to five words and 50 UTF-8 bytes. Turkish letters, spaces, hyphens and apostrophes are supported. For deletion, the server checks ownership, session state and the exact full name. If `qbx_core:server:characterDeleted` does not arrive within 15 seconds, AKR reports no success. Check the records before retrying.

## Verification

Run these commands with Lua 5.4 from the server data directory.

```sh
lua "resources/[AKR]/akr_multicharacter/tests/check_core.lua"
lua "resources/[AKR]/akr_multicharacter/tests/server.lua"
lua "resources/[AKR]/akr_multicharacter/tests/client.lua"
lua "resources/[AKR]/akr_multicharacter/tests/server.lua" tr
lua "resources/[AKR]/akr_multicharacter/tests/client.lua" tr
```

- [check_core.lua](tests/check_core.lua) looks for the documented settings, both guards and the deletion export. Pass a custom `qbx_core` directory as the first argument if needed. Inspect any `REVIEW` lines manually. This text check cannot verify runtime event registrations.
- The other tests use the layout above, QBox configuration and both AKR resources. [bridge.lua](tests/bridge.lua) simulates FiveM calls. No database connection is needed. The tests cover interrupted logins, stale map actions, property access, preview reuse and starter items. The server test deliberately triggers a database error to verify lock cleanup.

### FiveM checklist

1. Test a birthday that turns 18 today and one that turns 18 tomorrow. Only the first should be accepted.
2. Create a character, choose an apartment and save the appearance. Verify that starter items are granted only once.
3. Rotate the preview. Back out of the map, switch characters and verify their property lists. Disconnect with the map open and check that the last position is preserved.
4. Disconnect after apartment selection but before saving the appearance. The editor should reopen after spawn selection for a property owner with no active skin.
5. **Use a disposable test character** to try an incorrect name followed by the correct full name. Deletion permanently removes related records listed in QBox's `characterDataTables`.

To roll back, stop the server, remove both AKR resources from startup, restore the backed-up QBox files and your previous character and spawn configuration, then restart.

## License

The bundled Barlow Condensed fonts are distributed under the [SIL Open Font License 1.1](web/Barlow-OFL.txt).

Code and documentation are licensed under [MIT](LICENSE). © 2026 Bigrise Technologies. The Kartal Studio V logo (`logo.png`) is excluded from this license.
