# KodePvP

Open-world PvP and duels for **World of Warcraft: Forever** (1.60.1): private communities, rankings by faction with medals, a global ranking, territory control points, coins, shop, missions and achievements. No servers: addons talk to each other through hidden messages.

PvP de mundo abierto y duelos para **World of Warcraft: Forever** (1.60.1): comunidades privadas, rankings por facción con medallas, ranking global, puntos de control, monedas, tienda, misiones y logros. Sin servidores: los addons se comunican con mensajes ocultos.

- CurseForge: https://www.curseforge.com/wow/addons/kodepvp
- License / Licencia: MIT

## Publishing a new version / Publicar una versión

1. Update `## Version:` in `KodePvP.toc`, `ns.VERSION` in `Core.lua`, add a `## X.Y.Z` section to `CHANGELOG.md` (English first, then Spanish) and the in-game changelog (`ns.CHANGELOG` in `UI.lua`).
2. Commit and push to `main`. When the version in `KodePvP.toc` changes, the **Publicar en CurseForge** action creates the tag `X.Y.Z` and the GitHub release, and uploads the file to CurseForge (game version 1.60.1, from `## Interface: 16001`).

Sube la versión en el `.toc` y en `Core.lua`, añade su sección a `CHANGELOG.md`, haz Commit y Push a `main`, y la acción publica sola.
