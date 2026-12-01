# Zahrada se dvěma stromy a dvěma záhony

První krok schválené zeleninové varianty: skutečný model ve 2D i 3D, běžné umístění a manipulace. Plot s průchodem, dva ovocné stromy, dva záhony s mrkví a zelím, lavička, sud a konev. Zalévání, růst a sklizeň do nákladu jsou navazujícím krokem v PLAN.md; model nemá samostatné časovače ani neuvadá.

Druhý krok: záhony samy dorůstají a zralou mrkev lze vytáhnout do bedýnky. Podrobnosti níže.

## Měřítko a společná kresba

- Půdorys 300 × 232 světových jednotek, menší než hřiště 360 × 225. Zahrada nepřidává zvýšený ostrov; podklad leží na terénu.
- Stromy mají 3D výšku 1,2 a šířku koruny 0,68, shodně s běžnými stromy hřiště a v rozsahu lesa. Ve 2D se kreslí přes `LandscapeArt.draw_tree`.
- Sedák lavičky 43 × 8 × 4 ve výšce 20, tedy 0,86 × 0,16 × 0,08 ve výšce 0,4 v 3D; stejné rozměry jako sedák zastávky a hřiště.
- Dva záhony mají vnější rozměry přibližně 97 × 61 a výšku 10, tj. 1,94 × 1,22 × 0,2 v 3D. Plot je vysoký 0,6. Domek zůstává vyšší než stromy i vybavení.
- `scripts/garden_art.gd` sdílí polohy a výšky obou rendererů. `scripts/plot_feature.gd` sdílí kontrolu půdorysu s hřištěm.

## Období a LOD

| Prvek | Období ve 2D i 3D | 3D |
| --- | --- | --- |
| Dva stromy | Jarní květy, letní plody, podzimní barvy, zimní sníh | `_broadleaf` → `_foliage` → `model_lod.add_grove`, tři LOD |
| Listy zeleniny | Jarní malé rostliny, letní a podzimní paleta, zimní sněhové hrbolky | Sdílené skupiny keřů, tři LOD |
| Mrkev v záhonu | Jen když je záhon zralý; v zimě schovaná pod sněhem, na jaře, v létě i na podzimu oranžová kořen a zelená nať | Vlastní drobná síť s `distance_detail`, ťuknutelná |
| Plot, záhony, lavička, sud a konev | Sníh na horních plochách a plotě | Sloučená statická síť, bez vlastního LOD |
| Plody a drobné kovové pásky | Jarní květy / plody, v zimě zmizí či jsou nahrazené sněhem | Oddělená sloučená síť s `distance_detail` |

Stav je záměrně statický: nic se nemění v podpisu přestavby 3D za běhu a zahrada nemá `_process`. Formát světa 30 přidává volitelný druh stavby, starší světy migrují bez přidání zahrady. Kontroly ukládání používají vlastní dočasný soubor, nikdy hráčův svět.

## Růst, zalévání a sklizeň

Oba záhony mají vlastní stav růstu od 0 (zasazený) do 1 (zralá mrkev) a přecházejí čtyři fáze: klíček, lístky, listy a plod. Záhon roste sám, asi 150 s od výsevu do zralosti. Postavička, která záhon zalije, nechá půdu mokrou na 60 s a po tu dobu roste třikrát rychleji; samotné zalití mu přidá hned trochu růstu. V zimě se neroste.

- **Sklizeň:** ťuknutí na zralý záhon vytáhne mrkev a na místě vznikne bedýnka s mrkví, kterou dítě odveze vlakem, autem i autobusem. Záhon začíná znovu od výsevu. Bedýnka s mrkví je ve 2D i 3D poznatelná; v 3D na ní mrkev vyčnívá. Ve 3D mrkev neprojde překážkou: budova před ní výběr zruší, vlastní plot zahrady ji neskryje. Proto zahrada drží svou síť pod vlastním kořenem (`unmerged`) a neslouží se společnou sítí krajiny; je to o dva kresicí volání na zahradu víc.
- **Zima:** pod sněhem se neroste ani po zálivce; postavička záhon obejde bez vody a půda zůstane suchá.
- **Ukládání a historie:** růst obou záhonů se ukládá s ostatním světem, přežije restart a jde přes Zpět/Znovu. Bedýnka s mrkví se ukládá a obnovuje spolu s nákladem.
- **Překreslování:** zahrada překresluje svou scénu jen když záhon přejde do další fáze (samotná zralost je také fáze) nebo když postavička právě zalévá; jinak jen čte stav.

### Živý stav proti statické přestavbě 3D

Růst záhonu nesmí přestavovat celou 3D krajinu. Rostliny záhonů proto mají vlastní skupinu (`model_lod.add_grove` se stejnými sdílenými křemi a třemi úrovněmi detailu jako ostatní keře) a při změně fáze se jen přepočítá jejich velikost; podpis přestavby 3D růst neobsahuje. Mrkev je v 3D samostatná drobná síť s `distance_detail`, která se objeví a zmizí podle zralosti.

| Prvek | Živý stav | Uložení | 2D | 3D |
| --- | --- | --- | --- | --- |
| Růst záhonu | `garden.growth[0..1]`, 0–1 | `growth` ve stavbě | Velikost rostlin a barva půdy | Velikost rostlin živě, bez přestavby |
| Vlhká půda | `garden.wet[0..1]`, sekundy | Neukládá se (po odpaření stejná půda) | Tmavší půda | Zatím jen ve 2D |
| Zralá mrkev | Růst = 1 | Plyne z růstu | Oranžová kořen s naťí | Vlastní ťuknutelná síť |
| Bedýnka s mrkví | `cargo.produce` | `produce` u nákladu | Mrkev vyčnívá z bedny | Mrkev vyčnívá z bedny |

### Známé mezery

- Ve 3D nejsou kapky ani konev při zalévání a není tam tmavší vlhká půda; to je zatím jen ve 2D.
- Mrkev je v 3D drobný detail, takže se z velké dálky nepozná.
- Bedýnka s mrkví není ve 3D odlišená barvou, jen tvarem mrkve na ní.

## Ověření

První PC ověření, 15. 11. 2026, před spojením s lampami: regrese umístění, přesunu, otočení, koše, historie, ochrany před kolejí/silnicí/vodou a restartu uloženého světa. V úplném běhu prošlo deset sad včetně `world_store` (218) a `view` (281); nová příprava scénáře v `advanced_play` nejprve chybně obnovovala snímek do již obsazeného světa. Po opravě na čerstvý izolovaný svět prošla celá tato sada se stejnými 1286 kontrolami. Tehdejší pokrytí všech sad bylo 2459 kontrol. Herní chyba v obnovení se tím nereprodukovala; skutečný diskový restart zahrady prošel již v prvním běhu.

Osm skutečných renderů všech období v obou pohledech s domky, lesem a autobusovou zastávkou jako měřítkem bylo prohlédnuto. Výstupy v systémovém temp: `vlacky-garden-final-a0c4010d1a214981ae144fadc680b062/`, včetně `garden-seasons.png`. Prvotní Full report: `vlacky-tests-4b2270390d734e4b8ae7f10466b8c590/`; dokončená tematická sada: `vlacky-tests-e4023c3a211f4aebb0f0d6d4cd386d8d/`.

### Krátké měření PC

RTX 4060 Laptop GPU, Compatibility/OpenGL, viewport 1280 × 720, stejný snímek `regular`, 9 tratí, 3 vlaky a 10 silničních vozidel. 0, 1 a 6 zahrad ve stejném výřezu, jasno/léto, stíny zapnuté, pojistka rozlišení vypnutá. **Skutečný provoz**, nikoli pevný krok: každý případ 12 s po 2 s přípravy. Obnovená vozidla jsou explicitně rozjetá; vlaky v každém případě ujely souhrnně přibližně 1550 světových jednotek, auta 5191–6464. Simulace při dlouhém snímku čas dopravy omezuje, proto je u 2D případu s dlouhými snímky kratší cesta aut, přesto skutečně jedou.

| Pohled | Zahrady | Průměr ms | P95 ms | Maximum ms |
| --- | ---: | ---: | ---: | ---: |
| 2D | 0 | 10,42 | 8,45 | 517,86 |
| 2D | 1 | 8,33 | 8,42 | 9,40 |
| 2D | 6 | 8,68 | 8,48 | 522,26 |
| 3D | 0 | 8,33 | 8,46 | 8,62 |
| 3D | 1 | 8,33 | 8,46 | 8,66 |
| 3D | 6 | 8,33 | 8,46 | 9,62 |

Krátké případy splňují PC limit P95 ≤ 33,3 ms. P95 není záruka každého snímku: v 2D se objevily záseky kolem půl sekundy také bez zahrady, ve vykreslovací/čekací fázi (`draw_wait_ms` přibližně 518/522 ms, vlastní update asi 1 ms). Příčina z jednoho běhu není určená a nelze ji připsat zahradě. Příprava mimo měřený interval měla maximum 0,71 s. Počet volání ve 3D vzrostl z přibližně 402 na 452; stejné průměry při synchronizaci kolem 120 Hz neznamenají nulovou cenu modelu. Čítač grafické paměti Godotu vzrostl asi z 77,4 na 78,1 MiB, není to měření celé paměti procesu.

Záznam a výsledky jsou v temp `vlacky-garden-benchmark-984471d6a13d473490c82722d78e2e87/`. První pokus měření odhalil zastaralý odkaz experimentu na odstraněné tlačítko `_view`; diagnostika nyní používá `_view_map` a `_view_3d`, stejně jako hra. Až opravený běh slouží jako zdroj čísel. Reprodukce: spustit skutečný engine se skriptem `res://experiments/view3d/garden_benchmark.gd` a `--output=<temp/results.json>`; bez headless režimu.

Po měření byly pouze posunuty drobné plody směrem na povrch koruny, aby je 3D listí nezakrývalo. Počet sítí, materiálů, instancí i způsob aktualizace se nezměnil; měření se po této vizuální opravě neopakovalo. Finální sezonní snímky už ji obsahují. Detailní letní pohledy v temp: `vlacky-garden-close-2d.png` a `vlacky-garden-close-3d.png`.

## Telefon po spojení s lampami, 15. 11. 2026

Moto G73 5G, bezdrátové ADB přes Tailscale, izolovaný balíček `cz.vlacky.hra.benchmark`. Aktualizace stávající instalace s `-KeepInstalled`; běžná hra a její svět zůstaly nedotčené. Benchmark zůstal nainstalovaný a na konci pozastavený.

Měřené spojení obsahuje zahradu i aktuální main s lampami, formát světa 30. Migrace zachovává světy verze 29 s lampami a starší verze. Regresní uložení na PC nyní navíc kontroluje společný restart zahrady a lampy i migraci samostatného lampového světa.

Profil `gameplay_garden`, `regular`: 9 tratí, 3 vlaky, 10 silničních vozidel, léto/jasno, stíny zapnuté, pojistka rozlišení vypnutá, 3D viewport 2000 × 900, snímky displeje 2400 × 1080. Každá varianta má stejný výchozí svět, kameru a plochu krajiny. **Běžný provoz SceneTree, žádný pevný krok:** po dvousekundové přípravě se měří 12 s. Vozidla se po načtení explicitně rozjedou; v každé variantě ujela auta souhrnně 6451–6472 a vlaky přibližně 1550 světových jednotek.

| Pohled | Zahrady | Průměr ms | P95 ms | Maximum ms |
| --- | ---: | ---: | ---: | ---: |
| 2D | 0 | 16,84 | 20,44 | 50,54 |
| 2D | 1 | 16,76 | 21,04 | 45,40 |
| 2D | 6 | 16,83 | 19,69 | 46,63 |
| 3D | 0 | 19,60 | 24,32 | 56,88 |
| 3D | 1 | 19,91 | 23,78 | 39,89 |
| 3D | 6 | 21,67 | 25,92 | 37,15 |

Krátké případy splnily telefonní limit P95 ≤ 33,3 ms. Šest zahrad přidalo k průměru 3D asi 2,1 ms; podobné P95 neznamená nulovou cenu. Jednotlivé delší snímky překročily 33,3 ms, P95 není záruka každého snímku. Mimo měřený interval se při přípravě vyskytly snímky 0,57–0,77 s také bez zahrad. Půlsekundový provozní zásek z PC se v těchto telefonních intervalech neopakoval. Jde o krátký test, nikoli teplotní nebo paměťové měření. Telefon se nabíjel; na konci měl 100 % a hlášenou teplotu baterie 30 °C.

První běh na telefonu dokončil všechny případy, ale příprava PC exportu mezitím restartovala hostitelské ADB a několik snímků se stáhlo pozdě. Kvůli správné obrazové kontrole byl celý profil zopakován s `-ReuseInstalled -Apk <původní.apk> -KeepInstalled`, bez dalšího sestavení či instalace. Tabulka pochází z druhého, úplného běhu a jeho snímky byly prohlédnuté ve 2D i 3D.

Dotykové události ADB ověřily nabídku Stavby → Zahrada, položení v oddáleném pohledu, přesun za lavičku, otočení úchytem, vrácení natočení, odhození do koše a obnovení přes Zpět. Vedle obnovené zahrady byla přidána lampa. Přímo po události může screenshot ještě zachytit předchozí snímek; výsledky byly ověřené po dokončení vykreslení. Log testovací aplikace po ručním hraní neobsahoval chybu ani pád. Přesné souřadnice testu nenahrazují posouzení pohodlí dítětem.

Artefakty v systémovém temp: `vlacky-tablet-3d-65ee7e0251b54fc0b32783b8412e4daa/` obsahuje původní `view3d.apk` a první běh; `vlacky-tablet-3d-686dcbda13a348a1ba9e40ec8a54387a/` obsahuje výsledný `results.json`, log a šest správných snímků. Dotykové snímky: `vlacky-garden-placed-phone.png`, `vlacky-garden-moved-phone.png`, `vlacky-garden-rotated-phone.png`, `vlacky-garden-undo-phone.png`, `vlacky-garden-trash-phone.png`, `vlacky-garden-final-phone.png`.

Zbývá Galaxy Tab A7, delší hraní, zahřátí, paměť, počasí a posouzení modelu s dítětem. Zalévání a sklizeň zůstávají navazujícím krokem.

## Růst a sklizeň, ověření na PC, 17. 11. 2026

Regresní `Full` prošel (2669 kontrol), z toho `advanced_play` 1422 a `view` 323. Nové kontroly v `tests/garden_checks.gd` pokrývají růst bez vody, růst na mokré půdě, zimní zastavení a suchou půdu po zimní chůzi, rozpoznání zralé mrkve, zalití, sklizeň do bedýnky, Zpět/Znovu a uložení růstu i bedýnky; `tests/garden_view_checks.gd` pokrývá růst rostlin v 3D bez přestavby světa, objevení a ubrání mrkve, ťuknutí na mrkev, to, že budova před mrkví výběr zruší, a to, že vlastní plot zahrady její mrkev nikdy neskrývá.

Skutečné rendery všech čtyř období v 2D i 3D s domky, lesem a autobusovou zastávkou jako měřítkem jsou v systémovém temp: `vlacky-garden-renders` (2D a 3D) a `vlacky-garden-close` (3D zblízka). Prohlédnuty byly všechny. V zimě jsou záhony pod sněhem bez mrkve, v létě je mrkev v obou záhonech dobře vidět; na první verzi byla v druhém záhonu schovaná v listí, mrkev proto stojí v půdě před svou rostlinou.

Výkon na tabletu ani telefonu zatím neměřen. Zahrada teď běží průběžně, takže je to třeba ověřit s `-KeepInstalled` dřív, než se přidají další živé prvky.
