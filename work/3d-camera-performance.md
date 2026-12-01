# Pohyb 3D kamery — současný stav

2026-11-10, Galaxy Tab A7 SM-T500 / Adreno 610, Godot 4.7.2 release, Compatibility. [Úplná data a otisk APK](benchmarks/3d-camera-2026-11-10.json).

## Výsledek

Vykreslování uzavřených instancí vynechává jejich zadní stěny a matné materiály nepočítají odlesky. Detail geometrie, plné rozlišení 1280 × 768 a původní stíny zůstávají. Povrchy jsou matné; varianty byly porovnány na skutečných PC snímcích, včetně sezon, mostů, tunelů a kabin.

Přímé srovnání v jednom APK: každý referenční případ obnoví původní oboustranné materiály a odlesky, jinak používá stejnou scénu i pohyb. Běžný svět má tři vlaky a deset silničních vozidel, zátěžový pět a 32.

| Scénář | Běžný FPS před → po | P95 ms před → po | Zátěž FPS před → po | P95 ms před → po |
| --- | ---: | ---: | ---: | ---: |
| Posun | 32,0 → 41,2 | 42,14 → 30,45 | 30,4 → 36,1 | 39,92 → 31,49 |
| Zoom | 28,2 → 36,7 | 53,28 → 34,77 | 27,5 → 34,2 | 45,96 → 36,00 |
| Posun a zoom | 30,7 → 38,3 | 42,76 → 33,50 | 29,1 → 34,8 | 40,34 → 33,65 |

Po úpravě: otáčení 40,9 FPS / P95 28,33 ms v běžném světě a 36,3 / 30,99 ms v zátěži. Posun už splnil P95 do 33,3 ms; zoom a kombinace jsou stále mírně nad cílem. Ojedinělé snímky zůstávají delší: u zátěžového posunu maximum 58,76 ms, zoomu 61,94 ms a kombinace 51,10 ms.

## Co měření rozlišilo

- Čistý posun se ukázal méně náročný než původní kombinovaný scénář; největší propad způsoboval zoom do náročnějších částí krajiny.
- Diagnostické vypnutí stínů a zmenšení viewportu zlepšilo výkon. Pozastavení simulace neodstranilo cenu pohybujícího se obrazu. To ukazuje na význam vykreslování; nelze celý rozdíl označit za čistý GPU čas.
- Vynechávání opakovaných transformací samo nepřineslo průkazné zrychlení a není součástí výsledné úpravy.
- [GPU časování Godotu](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html#class-renderingserver-method-viewport-get-measured-render-time-gpu) na tomto zařízení vrací nulu, proto se považuje za nedostupné. Používají se časy celých snímků, P95 a srovnávací varianty, ne údaj 0 ms jako důkaz nulové GPU zátěže.

## Metoda a ověření

Profil `camera`: samostatný statický pohled, posun, zoom, otáčení, kombinace, tři původní referenční varianty a tři diagnostické varianty (bez stínů, poloviční viewport, pauza). Referenční a nové nastavení se měří ve stejném sestavení s běžnou herní lištou a společným řadičem kamery. Rozsah a dráhy kamery jsou v datech i `Comparison.camera_pose`.

Každý případ načte nový svět ze stejného snímku, zahřeje se při pauze nejméně dvě sekundy a potom měří přibližně osm sekund. Všechny herní případy ověřují skutečně ujetou vzdálenost vlaků a aut. Pauza je výslovně označená jako diagnostika. Jde o 22 úplných jednotlivých měření, ne dlouhodobý test spotřeby ani garantované FPS. Při průzkumu se zkrátil diagnostický detail v Android logu; současný profil posílá úplný kratší souhrn a oba uvedené běhy prošly validací.

Prošlo 102 integračních kontrol s nativním vykreslením, 36 kontrol pohledů a 20 kontrol Android nástrojů. Benchmark zůstal nainstalovaný, běžný uložený svět se nepoužil.

Další práce: jednotlivé špičky a zoom. První příprava 3D krajiny zůstává samostatným následujícím bodem; její algoritmus se v této úpravě nemění.
