# Velký 3D svět na Moto G73 — proč nesplňuje P95 ≤ 33,3 ms

**2026-11-26**, větev `relay/diagnostika-v-konu-velk-ho-3d-sv-ta-na-m` z `main` (`4b0e2f1`). Zařízení **Moto G73 5G** (PowerVR B-Series BXM-8-256, `gl_compatibility`/OpenGL ES), připojené přes Tailscale `100.80.203.28:46123` (bezdrátové ladění). Benchmarkový APK `cz.vlacky.hra.benchmark` v0.21.0, sestaven jednou a znovu použit přes `-Apk … -ReuseInstalled`; běžná hra ani uložený svět se nedotkly. Svět `large-3d.world.json` (6 600 × 4 608, 4 958 buněk, 7 822 stromů, 1 vlak, 2 auta), fixture `stress`, dynamická pojistka rozlišení u „skutečného hraní“ zapnutá. Tablet A7 nebyl k dispozici.

## Příkazy

```powershell
$apk = "$env:TEMP\vlacky-phone-largeworld-2a613efc092a4bccaa73695cac4a541a\view3d.apk"
$world = Join-Path $env:LOCALAPPDATA 'Vlacky\benchmarks\large-3d.world.json'
.\tools\android.ps1 -Release -View3DProbe -Output $apk   # sestavení jednou
.\tools\experiment-3d-android.ps1 -Device 100.80.203.28:46123 -KeepInstalled -ReuseInstalled `
  -Fixture stress -WorldFile $world -Profile large_world_hlod -Apk $apk -TimeoutSeconds 400
# totéž pro forest_hlod_play, forest_hlod_zoom (stress, se světem)
# cpu_cost (stress), gpu_cost (regular) bez -WorldFile
```

## Výchozí stav (`large_world_hlod` = ředění 0,7 + HLOD v2), 2 běhy

| Pohled | mean (ms) | P95 (ms) | max (ms) | viewport 3D | update | render fáze | sync | viewport CPU |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| mapa | 33,65 / 33,34 | 63,41 / 39,04 | 86,6 / 62,4 | 2000×900 | 13,6 / 12,1 | 12,7 / 10,4 | 0 | 0 |
| nadhled (wide) | 38,23 / 36,96 | 60,18 / 60,81 | 85,9 / 93,5 | 1680×756 | 8,2 / 8,0 | 15,4 / 14,0 | 2,7 | 11,5 / 10,4 |
| zblízka (close) | 39,62 / 40,75 | 62,34 / 73,08 | 98,0 / 97,9 | 1400×630 | 8,3 / 8,5 | 16,1 / 17,1 | 2,7 / 2,9 | 12,1 / 13,2 |
| kabina | 33,95 / 34,15 | 50,18 / 52,50 | 86,8 / 83,1 | 2040×918 | 9,5 / 9,9 | 12,8 / 13,3 | 4,3 / 4,4 | 8,8 / 9,2 |

`update` = `mean_main_update_ms` (CPU simulace), `render fáze` = `mean_render_phase_ms` (vykreslení + čekání na GPU/v-sync), `sync` = `mean_sync_camera_ms`, `viewport CPU` = `mean_viewport_cpu_ms` (CPU odeslání vykreslovacích příkazů); `mean_viewport_gpu_ms` je na PowerVR vždy 0 (nedostupné měření).

Sedí s dnešní baseline (mapa P95 ≈ 38–42, nadhled 55–72, zblízka 56–75, kabina 46–51): wide a close spadají do rozsahu, mapa má mezi běhy P95 39–63 (jitter). **Mapa má mean přesně ≈ 33,3 ms = 30 FPS, update + render ≈ 23 ms < 33,3 ms → mapa je omezená v-sync/stropem 30 FPS a její P95 nad 33,3 je jen jitter.** Mapa je v pořádku.

## Rozdělení CPU vs GPU

**Omezení je GPU (fill rate), ne CPU.** Pro velký svět má CPU simulace jen ≈ 8 ms (2 auta + 1 vlak), zatímco snímek je 37–41 ms; zbývajících ≈ 30 ms je vykreslení + čekání na GPU/v-sync. Konkrétně:

- `cpu_cost` (fixture `stress`, 32 aut, 5 vlaků — horní mez CPU): near view update **17,3 ms** (traffic.advance 5,7 ms, train 2,2 ms, view.sync 2,5 ms, čtení stavu ≈ 0,5 ms, nezměřený zbytek ≈ 4 ms), render ≈ 4,9 ms, celkem 30,4 ms. Velký svět má jen 2 auta a 1 vlak, takže provoz+vlak ≈ 0,8 ms místo ≈ 8 ms; zbytek ≈ 8 ms update je sync + čtení + nezměřený zbytek.
- `gpu_cost` (fixture `regular`, near view): **rozlišení je dominantní páka** — 75 % stran (−44 % pixelů) ušetří **−8,4 ms** mean / −8,7 ms P95, 50 % stran (−75 % pixelů) **−12,1 ms** / −13,5 ms. Změna stínování (per-vertex, Lambert, unshaded disky) dala do ±1,7 ms (šum), tedy cena **není v shaderu ani počtu vrcholů, ale v počtu vyplněných pixelů** (fill rate). PowerVR BXM je na pixely citlivější než Adreno 610 na A7 (tam 75 % ≈ −5,3 ms).
- Shodně s [work/large-3d-world.md](large-3d-world.md): `grove_diag` na stejném telefonu ukázal, že cena je ve vzdálené zeleni a klesá téměř lineárně s pixely; CPU (10–12 ms) a počet draw calls čas nemění.

## HLOD v2 na telefonu (dosud neověřeno)

`forest_hlod_play` (60 s na pohled, pojistka zapnutá; v2 = „trees“, výchozí `hlod_style=1`, práh 55):

| Pohled | thin70 mean / P95 | v2 mean / P95 | viewport | stromy thin70→v2 | trojúhelníky thin70→v2 |
|---|---:|---:|---|---:|---:|
| wide | 35,67 / 47,59 | 37,65 / 48,59 | 1680×756 → **2040×918** | 13 014 → 5 998 | 835 k → 628 k |
| mid | 45,19 / 60,57 | **41,75 / 58,10** | 1680×756 (stejné) | 13 859 → 9 125 | 1 024 k → 847 k |
| kabina | 33,78 / 43,90 | 33,62 / 49,21 | 2400×1080 → 2040×918 | 14 925 → 12 105 | 705 k → 618 k |

- **mid (jediný čistý A/B se stejným rozlišením): v2 −3,4 ms mean, −2,5 ms P95.**
- wide: pojistka s v2 zvedla rozlišení na 2040×918 (+47 % pixelů) při téměř stejném čase snímku — v2 je efektivnější na pixel.
- kabina se nemění (rozdíl v P95 je jitter/teplo; přepnutí hájků v2 mělo `switch_mean` 32,8 ms, pod průměrem případu).
- `forest_hlod_zoom` (pojistka vypnutá, 2400×1080): v2 **−5 ms** mean a **−3…−7 ms** P95 (slow: 46,7→41,4 mean / 70→63 P95; fast: 46,5→41,9 / 61→58). Přepnutí hájků (58–106 za běh) **nedělá špičky** — `switch_mean` 39,5–46,4 ms je na úrovni nebo pod průměrem případu, `switch_max` 57–76 ms pod maximem ostatních snímků (80–88 ms). Stejné jako na A7.

**Závěr: HLOD v2 je na telefonu přínosem** (jako na A7); zrychluje nadhledy a zoom a přepnutí nezpůsobuje špičky. v1 (slité koruny, `hlod_style=0`) už není potřeba a lze ji odstranit při samostatném úklidu.

## Rozdělení CPU/GPU ze záznamníku (`hitch_world`)

Menu benchmarku bylo vyšší než obrazovka telefonu na šířku (2400×1080) a tlačítka níž (`hitch_world` na y ≈ 1307, `render_cost` ≈ 1439, `fog_cost` ≈ 1109) nešla spustit ťuknutím. Po opravě spouštění (požadavek do souboru `vlacky-benchmark-request.json` místo ťukání, menu ve `ScrollContainer`) jde `hitch_world` změřit. Čtyři scénáře × 60 s, pojistka zapnutá, velký svět; `hitch-*.json` s rozpisem `update` / `render` / `before_step`:

| Scénář | mean / P95 / max (ms) | update | render | snímků ≥ 66,7 ms | snímků ≥ 100 ms |
|---|---:|---:|---:|---:|---:|
| wide_static (1680×756) | 36,5 / 50,8 / 79,9 | 6,0 | 10,7 | 14 | 0 |
| zoom_slow (1400×630) | 38,1 / 54,3 / 76,7 | 8,7 | 14,4 | 9 | 0 |
| zoom_fast (1400×630) | 38,5 / 55,8 / 99,0 | 9,4 | 14,9 | 32 | 0 |
| pan_orbit (1400×630) | 38,3 / 54,5 / 88,9 | 9,4 | 15,4 | 15 | 0 |

`update`/`render` jsou průměry přes všechny snímky; doplněk mean je `before_step` (čekání na GPU/v-sync). V pomalých snímcích (66,7–100 ms) je průměrný `update` jen 9–21 ms, ale `render` 32–40 ms a `before` 12–31 ms — **i nejhorší snímky jsou omezené vykreslením (GPU), ne CPU**. `lod_ms` (ModelLOD.update) je 0,2–2,6 ms a **žádný snímek nepřesáhl 100 ms**: periodický zásek z A7 se na telefonu neprojevuje. P95 (50–56 ms) je trvalá zátěž GPU + rozptyl, ne jednorázový zásek.

## Neproveditelné na telefonu (stav před opravou spouštění)

- Původně nešly spustit profily s tlačítkem pod hranou obrazovky (`hitch_world`, `render_cost`, `fog_cost`); rozdělení CPU/GPU proto dřív vznikalo z `cpu_cost`/`gpu_cost` a polí `mean_main_update_ms`/`mean_render_phase_ms`/`mean_viewport_cpu_ms` z `large_world_hlod`. Po opravě spouštění bez ťukání jsou tyto profily dosažitelné.

## Závěr a doporučené páky (seřazené podle očekávaného přínosu)

1. **Snížit počet vyplněných pixelů vzdálených hájků (fill rate), ne počet vrcholů ani stínování.** Cena je v překryvu korun (overdraw) — viz `grove_diag`. Konkrétní krok ověřitelný na telefonu: zesílit ředění (`Scenery.far_thin` pod 0,7) nebo zmenšit pixelovou stopu vzdálené koruny, a změřit `forest_hlod`/`grove_diag` na telefonu. `grove_diag` ukázal hustotu 50 % ≈ −12 ms, tedy řádově správná velikost. Dopad na vzhled: les je uvnitř řidší, obrysy zůstávají.
2. **Rozlišení je jediná prokázaná páka bez úpravy kresby** (gpu_cost: −8,4 ms za −44 % pixelů). Pojistka už ho snižuje (wide 1680×756, close 1400×630), další pokles je výtvarný kompromis (měkčí obraz).
3. **HLOD v2 už pomáhá** (v2 −3,4…−5 ms); v1 odstranit při úklidu.
4. **CPU není úzké místo** (update ≈ 8 ms) — optimalizace provozu/sync na telefonu nepřinese cíl.
5. **Mlha a stíny** nejsou na telefonu změřené (`fog_cost`/`render_cost` mimo obrazovku); velký svět běží v jasném večeru bez mlhy, takže nejsou pro tento cíl rozhodující.

## Ředění vzdálených lesů (`grove_diag`), 2026-11-26 večer

`main` `c2d1578` (0.22.1), APK se spouštěním přes soubor požadavku, telefon `10.0.0.51:33329` (místní síť), `-Fixture stress -WorldFile large-3d.world.json -Profile grove_diag`. Benchmark má strop **30 FPS (vsync)**, takže mean nemůže klesnout pod 33,3 ms. `far_thin` je **podíl vynechaných** vnitřních stromů ve vzdálených lesích (hra má výchozí 0,7 = 70 % vynecháno); `grove_diag` měří bez HLOD, oba průchody A/B/B/A po 7 s:

| Nadhled (wide) | ředění | mean (ms) | P95 (ms) | primitiv |
|---|---:|---:|---:|---:|
| base | 0 % | 43,5 | 49,6 | 1 137 k |
| thin_25 | 25 % | 40,7 | 46,8 | 1 029 k |
| thin_40 | 40 % | 38,6 | 43,8 | 966 k |
| **thin_70 (výchozí)** | 70 % | **34,4** | **40,7** | 835 k |
| density_75 / 50 | — | 41,4 / 38,2 | 47,0 / 43,3 | 994 k / 848 k |

| Zblízka (close) | mean | P95 |
|---|---:|---:|
| base | 53,1 | 59,2 |
| lean_both | 50,2 | 56,9 |

- Ředění šetří v nadhledu téměř lineárně **≈ 1,3 ms mean na každých 10 %**; výchozí 70 % už je u stropu 30 FPS (34,4 ms). Další ředění (např. 85 %) by dalo jen ≈ 2 ms a hlavně trochu P95; cíl P95 ≤ 33,3 ms při stropu 30 FPS znamená, že žádný snímek nesmí minout vsync, což samotné ředění nezajistí.
- **Hlavní problém je pohled zblízka** (53 ms mean, ≈ 20 ms nad cílem): vzdálené lesy ho skoro neovlivňují (`lean_both` −3 ms). Cenu je potřeba rozložit zvlášť (`render_cost`, `fog_cost`, `close_tune` jsou po opravě spouštění dosažitelné).
- CPU (`update` 4–7 ms) zůstává mimo úzké místo.

**Doporučený další krok:** rozložit cenu pohledu zblízka na telefonu (`close_tune`, `render_cost`, `fog_cost`) a podle výsledku vybrat páku; ředění nad 0,7 zkoušet až potom a jen s HLOD v2 (A/B v herním nastavení).

## Cena pohledu zblízka (`close_tune`, `render_cost`, `fog_cost`), 2026-11-26 večer

Stejný telefon a APK jako u `grove_diag`. `close_tune` běží na velkém světě s pojistkou a stropem 30 FPS, jeden průchod po 15 s na variantu, takže P95 je hlučné. `render_cost` a `fog_cost` běží na zátěžovém přípravku (32 aut, 5 vlaků) v blízkém pohledu bez stropu FPS, A/B/B/A.

| `close_tune` | zblízka mean / P95 | kabina mean / P95 | primitiv zblízka |
|---|---:|---:|---:|
| base (HLOD od 55) | 42,4 / 54,2 | 34,9 / 47,2 | 894 k |
| HLOD od 42 | 39,1 / 54,1 | 34,0 / 46,0 | 722 k |
| HLOD od 36 | 38,9 / 63,9 | 34,3 / 43,1 | 673 k |
| ředění od 28 | 41,1 / 60,9 | 34,4 / 53,7 | 815 k |

| `render_cost` (blízko) | mean | P95 | rozdíl mean |
|---|---:|---:|---:|
| base | 30,0 | 34,8 | — |
| bez stínů | 23,4 | 26,9 | **−6,6** |
| bez stromů | 25,3 | 29,6 | **−4,7** |
| bez záplav louky / trávy / obzoru / vody | 28,9–29,9 | 33,9–34,5 | ≤ −1,1 |
| pozastavená simulace | 30,5 | 37,8 | update 17 → 6 ms, snímek beze změny |

| `fog_cost` (mlha) | mean | P95 |
|---|---:|---:|
| mlha (výchozí) | 35,7 | 48,1 |
| bez malých vrstev | 27,6 | 34,9 |
| bez velkých vrstev | 30,2 | 39,1 |
| bez prostředí mlhy | 29,4 | 38,5 |

- **Stíny jsou zblízka největší jednotlivá položka (≈ 6,6 ms)**, stromy ≈ 4,7 ms; ostatní vrstvy jsou do 1 ms. Simulace snímek neprodlužuje, telefon čeká na GPU.
- Bližší HLOD (42) šetří zblízka ≈ 3 ms mean, P95 se v jednom průchodu nezměnilo.
- Mlha stojí 6–8 ms, ale velký svět je bez mlhy; důležité je to jen pro mlhavé počasí.
- **Hypotéza k ověření:** na PowerVR BXM (`ShadowCompatibility`) mají všechny neprůhledné materiály alpha scissor kvůli pádu kompilátoru ve stínovém průchodu, a to i při vypnutých stínech. Na dlaždicových GPU alpha test vypíná skrývání zakrytých ploch, takže překryv korun stojí víc. Pád se týkal jen stínového průchodu, proto při vypnutých stínech nemusí být tato cesta potřeba. Ověřit A/B bez stínů s kompatibilní cestou a bez ní.

## Kompatibilní materiály PowerVR a stíny v nadhledu, 2026-11-26 večer

**`compat_cost`** (nový profil; zátěžový přípravek, blízký pohled, bez stropu FPS, A/B/B/A): kompatibilní cesta `ShadowCompatibility` (alpha scissor s prahem 0 na všech neprůhledných materiálech) se odebere až po vypnutí stínů (`stripped=10` materiálů); se stíny se varianta nespustí kvůli původnímu pádu.

| Varianta | mean | P95 |
|---|---:|---:|
| se stíny (base) | 30,5 | 36,2 |
| bez stínů | 23,5 | 27,1 |
| bez stínů, bez kompatibilní cesty | 23,3 | 26,3 |

Hypotéza se **nepotvrdila**: kompatibilní cesta na telefonu nic nestojí. Stíny stojí ≈ 7 ms.

**`close_tune` s variantou `landscape_lite`** (velký svět, pojistka zapnutá, strop 30 FPS, dva průchody po 15 s): telefon s politikou stínů slabších GPU, tedy bez slunečního stínu v nadhledu, s kontaktními stíny (`fake_shadows`), v kabině stín zůstává. PowerVR BXM je dnes z této politiky vyjmuté (`SurfaceDetails.weak`).

| Varianta | zblízka mean / P95 | rozlišení zblízka | kabina mean / P95 |
|---|---:|---:|---:|
| base | 42,6 / 54,2 | 1400×630 (pojistka 2) | 34,5 / 47,7 |
| **landscape_lite** | **33,4 / 47,2** (39,9 a 54,5) | **1700×765 (pojistka 1)** | 34,0 / 51,3 |
| HLOD od 42 | 39,8 / 65,6 | 1400×630 | 34,4 / 49,6 |
| landscape_lite + HLOD 42 | 33,4 / 45,1 | 1700×765 | 34,4 / 53,0 |

- **Bez slunečního stínu v nadhledu je pohled zblízka na stropu 30 FPS** (−9 ms mean) a pojistka přitom zvedne rozlišení o 47 % pixelů. Kabina se nemění (stín v ní zůstává).
- HLOD od 42 sám šetří ≈ 3 ms mean, ale P95 se zhoršilo; v kombinaci s úsporným stínem nic významného nepřidá.
- **Doporučení:** zařadit telefon (PowerVR BXM) do politiky stínů slabších GPU jen pro sluneční stín v nadhledu a kontaktní stíny, ne pro ostatní úspory (`distance_details`, `lite_casters`, rozpočet pojistky 40 ms). Jde o viditelnou změnu: v nadhledu telefonu zmizí skutečné sluneční stíny a nahradí je kontaktní, jako na tabletu.

## Rozklad ceny slunečního stínu zblízka, 2026-11-26 noc

`close_tune` na velkém světě (pojistka zapnutá, strop 30 FPS), dva průchody po 15 s. Varianty jdou v pevném pořadí od `base`, proto je **P95 ovlivněné zahříváním** (base první, ostatní 62–68 ms); spolehlivější je průměr. Stín v nadhledu má na Androidu dosah 45 jednotek (`compact_shadows`, ortogonální mapa).

| Zblízka | mean (ms) | primitiv | co se mění |
|---|---:|---:|---|
| base | 42,5 | 894 k | dosah 45 |
| dosah 30 / 20 | 43,4 / 43,2 | 845 k / 715 k | kratší dosah stínu |
| stromy nevrhají (480 dávek) | 41,8 | 514 k | stínová mapa bez lesa |
| nic nevrhá (435 uzlů) | 40,8 | 493 k | jen příjem stínu |
| tvrdý filtr | 43,1 | 894 k | bez měkkého okraje |
| mapa 1024 | 41,6 | 894 k | menší stínová mapa |
| bez slunečního stínu v nadhledu | 33,7 (na stropu) | 495 k | pojistka v 1. běhu zvedla rozlišení na 1700×765 |

Kabina je ve všech variantách 34,1–34,5 ms (na stropu).

- **Počet ani dosah stínů cenu neurčují.** Kratší dosah nic neušetří a vrhání stínů celým lesem stojí jen ≈ 0,7 ms, všemi objekty ≈ 1,7 ms. Filtr a velikost mapy jsou do ≈ 1 ms.
- **Většinu ceny (≥ 7 ms, ve skutečnosti víc, protože varianta bez stínu narazí na strop) stojí samotné zapnutí slunečního stínu**, tedy stínový výpočet v každém pixelu obrazu nezávisle na tom, kolik stínů v něm je. Na PowerVR BXM to platí i za hranicí dosahu.
- Omezení stínů podle vzdálenosti nebo počtu proto na telefonu nepomůže. Pomůže jen vypnout sluneční stín v nadhledu a nahradit ho levnou náhradou: kontaktními kruhy jako na tabletu před maskami, nebo **malovanými stínovými maskami** (`painted_shadows`), které dnes používá jen tablet (Adreno 610) a které stín na zem promítají předem.

## Malované stínové masky na telefonu, 2026-11-26 noc

`close_tune` s variantou `painted` (politika tabletu: v nadhledu bez slunečního stínu, stromy nevrhají stín, na zemi malované masky `painted_shadows`; kabina má sluneční stín dál pro domy a vozidla). Velký svět, pojistka zapnutá, strop 30 FPS, dva průchody po 15 s, snímky obrazovky po každém případu (`MODEL_CAPTURE`, `close_*.png`, `cab_*.png` v temp složce běhu).

| Varianta | zblízka mean / P95 | rozlišení zblízka | kabina mean / P95 |
|---|---:|---:|---:|
| base (sluneční stín) | 42,5 / 53,4 | 1400×630 | 34,6 / 47,1 |
| **painted (masky)** | **33,3 / 38,4** | **2000×900** | **33,6 / 45,6** |
| landscape_lite (kontaktní kruhy) | 33,4 / 44,8 | 2000×900 | 34,5 / 48,8 |

- **Masky jsou zblízka nejlepší varianta**: strop 30 FPS, nejnižší P95 a pojistka zvedne rozlišení na 2000×900 (+104 % pixelů proti dnešku). Kabina se mírně zlepší, protože stromy nevrhají stín.
- **Vzhled:** dlouhé stíny stromů i domů na zemi zůstávají (měkčí, bez stínu na samotných objektech); tunel ztratí tmavou vlastní stínovou kresbu. Kontaktní kruhy ztratí dlouhé stíny úplně a obraz působí plošeji.
- **Cena přípravy:** přestavba po přepnutí na masky trvala 4,8 s (sluneční stín se stejnou krajinou 0,5 s z cache, kontaktní kruhy 1,4 s). Studenou stavbu a úpravu jedné buňky měří samostatně `painted_prepare` níže.

## Příprava 3D s malovanými maskami (`painted_prepare`), 2026-11-28

Nový profil `painted_prepare` (sdílí smyčku s `forest_hlod_prepare`): na velkém světě střídá `base` (sluneční stín v nadhledu) a `painted` (masky, bez slunečního stínu v krajině). Každá varianta má dvě kola v opačném pořadí: studená stavba (vymazaná cache oblastí i masek) a změna jedné buňky krajiny. Stavba běží celá najednou, bez rozložení do snímků.

| Případ | base wall (ms) | painted wall (ms) | z toho `ground_shadows` |
|---|---:|---:|---:|
| studená stavba | 1 575 / 1 568 | 4 970 / 4 978 | 3 728 / 3 730 (389 dlaždic, všechny miss) |
| úprava 1 buňky | 540 / 529 | 576 / 634 | 294 / 350 (3–6 miss) |

- **Úprava je v pořádku**: s maskami +40 až +100 ms proti slunečnímu stínu. Fáze `ground_shadows` při úpravě obsahuje i čekání na zbytek scenérie, které u `base` spadne do fáze `scenery` (250 ms), proto je čistý přírůstek menší než 300 ms. To je méně než 0,4–0,6 s naměřených na A7.
- **Studená stavba je o 3,4 s delší** (1,6 → 5,0 s), tj. při prvním vstupu do 3D. Cena je v rasterizaci 389 dlaždic, asi 9,6 ms na jednu. Polovina z nich patří večernímu slunci (`shadow_dusk`), které při prvním vstupu většinou není vidět.
- **Páky**: (1) líně stavět jen masky aktuální denní doby, druhou sadu dostavět až při přepnutí, takže studená stavba klesne asi o 1,9 s; (2) masky stavět až po zobrazení 3D postupně po snímcích, takže se 3D otevře za 1,6 s a stíny se doplní; (3) zmenšit rozlišení masky na telefonu.

### Masky po zobrazení, jen pro aktuální denní dobu a na vláknech (2026-11-28)

Úpravy ve `ground_shadows.gd`: (1) kreslí se jen masky aktuální denní doby, večerní sada až při přepnutí (druhá sada zůstává v cache pro návrat); (2) při první stavbě pod oznámením „připravuji“ se masky doplní až po zobrazení 3D; (3) rasterizace vyplňuje plně kryté úseky řádku nativním `fill_rect` a prochází hrany místo všech bodů na řádek (na PC 4,5 → 1,06 ms na dlaždici, výstup bajtově shodný); (4) chybějící dlaždice se na pozadí kreslí ve 3 pracovních vláknech, hlavní vlákno jen nahraje textury (≈ 0,55 ms na dlaždici) a přidá uzly po nejvýše 10 ms na snímek.

Postup ladění na telefonu: na hlavním vlákně mezi snímky (6 ms na snímek) trvalo doplnění 24–32 s, večer 15–37 s. Po zrychlení rasterizace a zvýšení na 10 ms na snímek 10 s a 13 s. Stejná práce běží mezi snímky 3–4× pomaleji než v jednom kuse (≈ 1,0 s), proto vlákna.

| Případ (Moto G73, velký svět) | čas | snímků | nejhorší snímek | práce hlavního vlákna |
|---|---:|---:|---:|---:|
| první otevření s maskami: obraz | 4,9 s (bez masek 4,2 s, stavba po částech) | | | |
| ↳ doplnění masek po zobrazení | 4,1 s | 125 | 43 ms | 1,17 s (hlavně promítání) |
| přepnutí na večer (203 dlaždic) | 2,1–2,2 s | 61–65 | 75 ms (149 ms po stavbě v jednom kuse) | 0,17–0,19 s |
| návrat ke dni (z cache) | 0,08 s | 2 | 64 ms | 0,03 s |
| úprava jedné buňky | 0,55–0,56 s (bez masek 0,51–0,56 s) | | | |
| studená stavba v jednom kuse | 2,5 s (bez masek 1,6 s) | | | |

Promítání stínů při studené stavbě se potom přesunulo také do vláken: masky po prvním otevření 3D jsou hotové za **1,24 s** (38 snímků, nejhorší 55 ms, hlavní vlákno 0,21 s) místo 4,1 s; přepnutí na večer beze změny (2,5 s, projekce je tam z cache). Masky jsou od 2026-11-28 na telefonu (BXM) výchozí.

