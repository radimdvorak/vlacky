# Kompatibilní 3D stíny pro PowerVR

Oprava zařazená do vydání 0.6.4, ověřeno 2026-11-11. Původní pád a malá reprodukce jsou v [diagnostice pádů](crash-reporting.md).

## Rozsah opravy

`scripts/view3d/shadow_compatibility.gd` vybírá alternativní materiál pouze pro Android, skutečně používaný renderer `gl_compatibility` a GPU BXM-8-256. Rozpoznává také jiné psaní názvu výrobce, velikost písmen a oddělovače. Neomezuje se na model telefonu; neplatí pro ostatní PowerVR, jiné GPU, Windows ani Mobile/Vulkan. Verze ovladače není podmínkou, protože nemáme ověřenou hranici opravených verzí.

Společné továrny běžných i vrcholově obarvených materiálů v `world_view.gd` nastaví alpha scissor. Práh je **0**, nikoli 0,5 z původní malé reprodukce: změna vybírá jinou cestu shaderu, nemá ořezávat původně neprůhledné objekty podle alfa kanálu. Shader používá práh jako uniformu, ne jako součást klíče varianty ([zdroj Godotu](https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/scene/resources/material.cpp)). Oprava nemění rozlišení, geometrii ani počty vozidel.

Materiály nesou vlastní značku a slučování je nadále přijímá jako neprůhledné. Skutečné průhledné a ořezávané materiály se nepřeznačují. Zůstávají společné modely vozidel i statické regiony. Výběr se provede před tvorbou prvních materiálů; diagnostika může příznak před sestavením výslovně přepsat, aby šla dál reprodukovat původní chyba.

Sentry kontext `railway` a tag `shadow_compatibility` zaznamenávají aktivaci této cesty; samostatný údaj `shadows_3d` dál rozlišuje zapnuté světelné stíny. Přepínač v nabídce zůstává zachovaný. Projekt má také `sentry/options/attach_log=false`, aby už startovní validace SDK odpovídala zákazu přikládání logů a neblokovala měření na Androidu bez souborového logování.

## Ověření

- Full: 2 029 kontrol bez selhání. Kontroly zahrnují cílení na GPU, oba druhy materiálů, shodu sloučených polí vrcholů/normál/barev/indexů, nulovou alfu, sdílení vozidlových modelů a zachování skutečné průhlednosti. Po úpravě výchozího nastavení SDK prošla také sada `world_input` (120 kontrol), nativní API SDK a 27 kontrol Android nástrojů.
- Skutečný kontrolní render na NVIDIA RTX 4060 Laptop: původní a vynucená kompatibilní cesta byly pixelově shodné (maximální rozdíl 0), také pro sloučené barevné objekty s alfou 0 a 0,25.
- Moto G73 5G, Android 14, PowerVR BXM-8-256, OpenGL ES 3.2 `1.15@6133110`: automatická detekce potvrdila `shadow_compatibility: true`. Použitá byla release šablona a oddělený balíček `cz.vlacky.hra.benchmark`; benchmark zůstává nainstalovaný. Běžná hra a její uložené kolejiště se nespouštěly ani nepřepisovaly.

Telefon prošel sedmi případy profilu `tablet` a jedenácti případy `camera`, včetně nadhledu, vlakové/automobilové/autobusové kabiny, zoomu, otáčení a kombinovaného pohybu, bez pádu či skriptové chyby. Šlo o stejný výchozí snímek zátěžové scény: 8 tratí, 5 vlaků, 32 silničních vozidel, 699 stromů, 12 domů, 744 buněk krajiny a 109 statických uzlů. Snapshot SHA-256: `7cd51ed04ac3cc653a3cd827f7f258b66c0d39dca940e6cd537bf3ac25a74543`.

Časování používá běžné zpracování SceneTree, nikoli pevný simulační krok na snímek: 2 s rozehřátí a 8 s měření každého případu. Vozidla byla skutečně rozjetá; součet ujeté vzdálenosti vlaků byl v jedoucích případech přibližně 3 300 světových jednotek za měření. Následující hodnoty platí pro zapnuté stíny a běžné rozlišení viewportu **1600 × 720**, nezahrnují diagnostické poloviční rozlišení ani pauzu:

- Nadhled: 52,8 FPS, P95 22,6 ms; vlaková kabina: 52,9 FPS, P95 23,5 ms.
- Zoom kamery: 54,8 FPS, P95 24,3 ms; kombinovaný pohyb: 51,4 FPS, P95 23,7 ms.
- Pět produkčních variant kamery s herním UI: přibližně 51–55 FPS, P95 nejvýše 24,9 ms.

Jde o čas celého snímku, nikoli čistý GPU čas (ten zde měření vracelo jako 0). Cena samotného obejití chyby proti původním funkčním stínům není změřená: původní cesta na tomto telefonu padá. Při prvním vstupu do 3D se v rozehřátí objevil snímek 3,95 s; běžné FPS tuto přípravu shaderů nezahrnuje. Nadhled i kabina byly navíc vizuálně prohlédnuty v samostatném hraní; zatím nejde o dlouhodobé hraní uživatelova vlastního kolejiště.

Měřicí APK má SHA-256 `48394d6df2412064c135dd605e18e2fcb0a1d7b40f1ad06e6ef917d33482e09b`. Podrobné výsledky zůstávají v systémovém temp:

- `C:/Users/drad/AppData/Local/Temp/vlacky-tablet-3d-8bd520a78ee74a36843cc70341a2aa5f/results.json`
- `C:/Users/drad/AppData/Local/Temp/vlacky-tablet-3d-67dbcb687d2140cdb04e1613300cf972/results.json`
- Kontrolní rendery: `C:/Users/drad/AppData/Local/Temp/vlacky-shadow-opacity-render-428f8c22025047c78077be9a182050f8/`.
- Snímky telefonu: `C:/Users/drad/AppData/Local/Temp/vlacky-shadow-compat-phone-visual-9c4399a01b7e4d679ee0ce4127ebdb77/`.
