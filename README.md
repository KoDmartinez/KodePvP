# KodePvP

Open-world PvP and duels for **World of Warcraft: Forever** (1.60.1): private communities, rankings by faction with medals, a global ranking, territory control points, coins, shop, missions and achievements. No servers: addons talk to each other through hidden messages.

PvP de mundo abierto y duelos para **World of Warcraft: Forever** (1.60.1): comunidades privadas, rankings por facción con medallas, ranking global, puntos de control, monedas, tienda, misiones y logros. Sin servidores: los addons se comunican con mensajes ocultos.

- CurseForge: https://www.curseforge.com/wow/addons/kodepvp
- License / Licencia: MIT

## Publishing a new version / Publicar una versión

1. Update `## Version:` in `KodePvP.toc`, `ns.VERSION` in `Core.lua`, `CHANGELOG.md` (English first) and the in-game changelog (`ns.CHANGELOG` in `UI.lua`).
2. On GitHub: **Releases > Draft a new release**, tag `vX.Y.Z` (same as the .toc), **Publish release**.
3. The **Publicar en CurseForge** action packages the addon and uploads it to CurseForge (game version 1.60.1, from `## Interface: 16001`).
