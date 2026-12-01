# Lesní cesta: výkon na Galaxy Tab A7

Měření 2026-11-18, Galaxy Tab A7 SM-T500 (Adreno 610), USB `R9TR30LB53J`, napájený a odemčený. Příkaz:
`tools\experiment-3d-android.ps1 -Device R9TR30LB53J -Profile gameplay_forest -Fixture regular -KeepInstalled`.
Profil `gameplay_forest` (`experiments/view3d/forest_fixture.gd`) pokládá 0, 1 a 6 klikatých lesních cest
(700 jednotek) vedle běžné dopravy; každý případ běží 12 s v reálném čase s hrou a jejím ovládáním.

| Případ | Snímky | Průměr ms | P95 ms | Max ms | Volání kreslení |
|---|---|---|---|---|---|
| 2D mapa, 0 cest | 720 | 16,7 | 18,1 | 46,2 | 115,6 |
| 2D mapa, 1 cesta | 720 | 16,7 | 18,0 | 53,9 | 115,6 |
| 2D mapa, 6 cest | 721 | 16,7 | 18,2 | 41,7 | 115,6 |
| 3D nadhled, 0 cest | 632 | 19,0 | 22,0 | 32,8 | 130,1 |
| 3D nadhled, 1 cesta | 633 | 19,0 | 21,9 | 34,0 | 130,0 |
| 3D nadhled, 6 cest | 615 | 19,5 | 22,5 | 35,4 | 129,1 |

Kritérium A7 je P95 ≤ 40 ms: splněno ve 2D i 3D. Šest cest přidá ve 3D asi 0,5 ms průměru a 0,5 ms P95, počet
volání kreslení se nemění (dirt je jeden sloučený povrch). Ojedinělé maximum ve 2D (46–54 ms) je i bez cest.

Neměřeno: houpání aut (v profilu na cestách nejezdí žádné auto), kabina a řidič na lesní cestě, telefon Moto G73.
