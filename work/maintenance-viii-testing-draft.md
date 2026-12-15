# Návrh oddílu pro `work/maintenance-viii.md`: Testing Productivity Baseline

> Návrh kapitoly z měření Maintenance VIII-A na revizi `6057a3ea` (`origin/main`, vydaná 0.41.0).
> Strojově čitelná data: `work/benchmarks/maintenance-viii-a-testing-2026-12-15.json`.
> Čísla níže nejsou odhady; kde odhad je, je označen jako model nebo proxy.

## Metodika a prostředí

Měřeno bylo na Intel Core i7-13700H (14 jader, 20 vláken), 64 GiB RAM, Windows 11 Pro,
PowerShell 5.1 a Godotu 4.7.2.stable (konzolový build přes `GODOT_CONSOLE`).
Běhy probíhaly přísně sekvenčně, jeden CPU-zatěžující běh v souběhu nikdy; profily přes
`tests/run.ps1` s výchozími 3 workery a zahřátou importní cache (studený import je měřen zvlášť).
Časy sad a počty kontrol pocházejí z `results.json` každého běhu.
První test v novém worktree běžel s `-Jobs 1`.

Srovnatelnost s předchozí dokumentací je dobrá: závěrečné Full na téže revizi je v
`work/astronomical-sky.md` zdokumentované s 16 595 kontrolami a 0 selhání, a naměřené Full
dává přesně 16 595 kontrol a 0 selhání. Pokrytí je tedy totožné.

Každý profil byl spuštěn jednou; Full navíc dvakrát se 3 workery a jednou se 4 workery
(rozptyl zdi běh-proti-běhu −1,2 %, viz níže). Stejná sada v různých profilech se liší
typicky do ±7 %, malé sady až o 19 %.

## Import a režie nového worktree

| Měření | Čas |
|---|---|
| Studený import (`--headless --path . --import` bez `.godot`) | 24,6 s |
| Zahřátý import (opakování) | 9,4 s |
| `git worktree add` | 1,2 s |
| První import v novém worktree | 27,6 s |
| Od `worktree add` po spustitelný test (add + první import) | 28,7 s |
| Po dokončení první sady (`zoom`, `-Jobs 1`, 94 kontrol PASS) | 40,6 s |

Nový pracovní agent tedy zaplatí za plně připravený worktree zhruba půl minuty a za první
splněnou kontrolu asi 40 s. Import po přidání `.gd` nebo assetu dál stojí 9,4 s i se zahřátou
cache; runner si import sám pouští jen při neúplné cache (limit 90 s, `tests/run.ps1:125`).

## Profily

Všech 8 změřených běhů prošlo: 0 selhaných sad, 0 timeoutů.

| Profil | Zeď (s) | Kontrol | Nejdelší sada |
|---|---|---|---|
| Full (3 workery) | 130,8 | 16 595 | `view` 87,2 s |
| Play | 65,4 | 3 721 | `play_traffic` 65,3 s |
| UI | 82,5 | 11 911 | `view` 82,4 s |
| Quick | 33,4 | 1 998 | `building` 27,4 s |
| Saving | 23,0 | 521 | `world_store` 22,9 s |
| Navigation | 16,6 | 426 | `world_input` 16,6 s |
| Railway | 6,5 | 251 | `erasing` 6,5 s |
| Cargo | 4,6 | 97 | `station_placement` 4,5 s |

Časy jednotlivých sad běhu Full: `view` 87,2 s (10 602 kontrol, 64 % všech kontrol Full),
`play_traffic` 65,4 s, `play_roads` 43,5 s, `play_world` 34,8 s, `advanced_play` 29,0 s,
`building` 28,8 s, `world_store` 25,6 s, `world_input` 19,0 s, `zoom` 11,9 s a pět sad pod 7 s.

Profil UI je v praxi čas sady `view`: ostatní dvě sady končí do 28 s a zeď 82,5 s určuje
sama `view`. Profil Play je fakticky jen `play_traffic`: zeď 65,4 s určuje tato jediná sada
(65,3 s), ostatní končí do 46,2 s. `play_traffic` je proto kandidátem na cílené zrychlení
stejně jako `view` — každá úspora v ní posune zeď Play přímo a při vyšších počtech workerů
i zeď Full.

## Kritická cesta Full a využití workerů

Součet časů všech 14 sad je 373,7 s; při 3 workerech je ideální dolní hranice 124,6 s
a naměřených 130,8 s odpovídá využití workerů 95,2 %. Ztráta není v nečinnosti na konci
(ta činí jen asi 6 s nad ideálem), ale v pořadí fronty: `view` je v profilu Full 5. a
startuje až v 43,5 s, po dokončení `play_roads`; 43,5 + 87,2 = 130,7 s pak určuje konec běhu.
Simulace přidělování přesně podle runneru (fronta v pořadí profilu, uvolnění workeru dalšímu
v pořadí) vrací 130,72 s proti naměřeným 130,80 s, takže řazení níže stojí na ověřeném modelu.

Naměřené varianty Full podle počtu workerů (stejná revize, současné pořadí profilu):

| Běh | Zeď | Kontrol | Selhání/timeouty | `view` | Nejmenší rezerva k limitu |
|---|---|---|---|---|---|
| 3 workery, 1. běh | 130,8 s | 16 595 | 0 / 0 | 87,2 s | `world_store` 43 % limitu |
| 3 workery, 2. běh | 129,2 s (−1,2 %) | 16 595 | 0 / 0 | 86,1 s (−1,3 %) | `world_store` 44 % |
| 4 workery | 116,8 s (−10,7 %) | 16 595 | 0 / 0 | 86,8 s (−0,5 %) | `world_store` 47 % |
| 5 workerů | neběžel | — | — | — | — |

Pět workerů runner odmítl dřív, než cokoli spustil: `tests/run.ps1:8` má strop
`ValidateRange(1, 4)`. Reálný běh s 5 workery tedy bez změny infrastruktury změřit nejde.
Při 4 workerech rostou velké sady o 4–10 %, malé relativně víc (`continuous_erasing` +24 %
je +1,4 s), ale `view` neroste; rezerva k timeoutům zůstává na nejhorší sadě víc než
dvojnásobná. Současné pořadí při 4 workerech je pořád kritická cesta přes `view`
(start v 29,9 s + 86,8 s = 116,7 s proti zdi 116,8 s).

Modelové scénáře (z časů naměřených běhů, bez soupeření o CPU nad rámec běhu):

| Scénář | Zeď modelu |
|---|---|
| 3 workery, současné pořadí (model) | 130,7 s |
| 3 workery, sestupně podle délky (LPT) | 124,8 s (−4,6 %) |
| 4 workery, současné pořadí (naměřeno 116,8 s; model 116,7 s) | 116,7 s |
| 4 workery, LPT (z časů běhu se 4 workery) | 99,1 s (−24,2 %) |
| 5 workerů, jakékoli pořadí (model z časů se 4 workery) | 86,8 s = čas `view` |
| `view` rozdělená na 2–4 díly (3 workery, LPT) | 124,7–125,9 s bez režie, 128–132 s s +4 s režie na díl |

Interakce počtu workerů a rozsekání `view` je klíčová pro VIII-D:

- **3 workery:** zeď stojí na celkové práci sad (373,7 s). Přeuspořádání fronty dá nejvýš
  −4,6 % a rozsekání `view` zeď nezlepší; pomáhá jen cíleným běhům.
- **4 workery:** naměřených −10,7 % bez jakékoli změny pořadí. Váže už celková práce
  (385,5 s po inflaci), takže pomáhá přeuspořádání na LPT (model 99,1 s); rozsekání `view`
  (model 101,1–101,3 s s režií) zeď při 4 workerech spíš mírně zhorší.
- **5 workerů:** `view` (86,8 s) se stává podlahou zdi — při pěti workerech startuje hned
  a všechno ostatní se vejde vedle ní, takže modelová zeď je přesně její čas, strop
  −33,7 % proti 130,8 s před započtením inflace při 5 workerech. Teprve tady rozsekání
  `view` začíná Full pomáhat (model 80,7 s při rozdělení na 2 díly).

Doporučení k počtu workerů: **výchozí 3 ponechat pro běžnou práci na sdíleném PC**
(souběh více agentů násobí soupeření o CPU a historicky právě při zatížení stroje vznikaly
flake), **4 workery používat pro samostatné plné běhy na volném stroji** — naměřených
−10,7 % hned a modelově −24 % po přeuspořádání, s rezervou timeoutů stále nad dvojnásobkem
limitu na nejhorší sadě. Pět workerů má smysl až po rozsekání `view` a po přeměření inflace
a rezerv; strop validace v `tests/run.ps1:8` je pak vědomé rozhodnutí, ne detail.

Poznámka k pořadí: pouhé přesunutí `view` na první místo při zachování zbytku pořadí dává
modelem 133,2 s, tedy hůř než současnost; pomáhá až plné sestupné seřazení podle naměřených
délek. Komentář v `tests/run.ps1:19-20` („nejdelší sady startují první“) přitom pro `view`
neplatí, protože ta je v pořadí pátá.

## Sada `view` a návrh jejího rozdělení

`tests/view_test.gd` má 6 806 řádků (386 kB), běží 82–87 s a obsahuje 10 602 kontrol,
tedy 64 % kontrol celého Full. `tests/astronomy_checks.gd` má 1 762 řádků a běží jako
jeden z modulů uvnitř `view`, ne jako samostatná sada.

Rozpad času `view` na oblasti dnes změřit nejde: `_run()` (`tests/view_test.gd:31-428`)
je jeden sekvenční řetěz nad jedním sdíleným světem a netiskne časy skupin ani nenabízí
filtr na skupinu; tiskne jen souhrn `Views: N checks` (`tests/view_test.gd:439`) a případné
diagnostiky modulů. Přepínače `--*-only` pokrývají jen okrajové moduly pozdní fáze
(garden, playground, boat, forest, christmas, snowman, walkway crossings, water, terminal,
bridges, cull). Změřené minimum: `--garden-only` (31 kontrol) běží 6,1 s včetně startu enginu
a fixtury, takže každá nová sada z rozsekání zaplatí řádově 4–6 s režie navíc.

Před řezem je proto potřeba levná instrumentace (v VIII-D, ne v auditu): dobrovolný výpis
času jednotlivých skupin, třeba za parametrem `--timing`, aby se dělilo podle naměřeného
času, ne podle počtu řádků. Současné proxy (řádky a statická volání `_check`) je slabé:
v celém souboru je 863 statických volání `_check`, běhových kontrol 10 602, protože cykly je
násobí. Největší funkce řádkově jsou `_telescope_checks` (634 řádků, `tests/view_test.gd:1495`),
`_sky_explorer_checks` (552, ř.885), `_day_clock_3d_checks` (363, ř.3078),
`_pointer_stick_checks` (322, ř.2505) a `_figure_camera_checks` (318, ř.4601); největší moduly
`character_lod_checks.gd` (7 022 řádků), `astronomy_checks.gd` (1 762) a `painted_view_checks.gd` (1 124).

Závislosti pro řez určuje sdílený svět a pořadí v `_run()`: svět vzniká v ř.115, čisté moduly
běží před 3D fixturou (ř.119-134), první vstup do 3D v ř.155-175 postaví pohled, fixtura
smyčkové dráhy s vlakem, auty a osobou (ř.177-209) živí všechny kabinové skupiny a
`_sync_cache_checks` (ř.222) potřebuje už postavený pohled. Rozdělení podle skutečných
závislostí, s náhradními názvy sad:

| Navržená oblast | Obsah (skupiny a moduly z dnešního `view`) | Fixtura navíc |
|---|---|---|
| Základní 3D vykreslování a synchronizace | první vstup do 3D, sestavení krajiny, vrstvy země a chodníky, ballast bed, standardní renderer, `_sync_cache_checks` | čerstvý svět + vstup do 3D |
| UI, vstup a kamery | modální zámek, panely ve 3D, HUD dotyk, pointer-stick, `_input_stress_checks`, picking, overview focus, přesnost pohledu | svět + 3D + vlakoví pasažéři podle skupiny |
| Astronomie, Planetárium a dalekohled | čisté moduly (`astronomy`, `sun_moon`, `milky_way`, `planet`, `deep_sky`, `constellation`, `visibility`) a stromové `_sky_explorer_checks`, `_telescope_checks`, denní hodiny 3D | čistá část žádnou; stromová svět + 3D |
| Modely, animace a LOD | `character_lod`, `painted_view`, lampy a LOD, culled figures, zahrada, hřiště, loď, terminál, vánoce, sněhulák, kouřové varianty, přechody | svět, většinou bez kabiny |
| Cache a výkonové invarianty | `_infrastructure_cache_checks`, `_landscape_bridge_cache_checks`, `_cold_rebuild_cache_checks`, `_grove_cache_checks`, cull rendery, render options, parita davu | postavená krajina (nejdražší fixtura) |

Tyto oblasti nejsou stejně velké a bez instrumentace nelze říct, která nese čas; řez má být
veden až po naměření časů skupin. Převodník pokrytí: žádné volání se nekopíruje, každá skupina
přejde do právě jedné nové sady a řídicím kritériem je shoda počtu kontrol Full (16 595)
před a po přesunu.

Dopad na kritickou cestu Full při 3 workerech je malý (model výše: lepší vyvážení ocasu
asi −5 %), pokud celková práce sad neklesne. Dopad na cílené běhy je velký: dnes změna
v jedné oblasti platná celou sadu `view` za 82–87 s; po rozdělení platí jen oblast.
Při odhadu rovných dílů by jedna oblast stála řádově 20–35 s včetně režie startu,
tedy −60 až −75 % proti celému `view` (skutečnost závisí na naměřených časech skupin).

## Profil „Astronomy“ a rychlejší cílené ověřování

Samostatný profil Astronomy je proveditelný ve dvou krocích:

1. **Čisté moduly hned.** `astronomy_checks`, `sun_moon_checks`, `milky_way_checks`,
   `planet_checks`, `deep_sky_integration_checks`, `constellation_checks` a
   `visibility_checks` se dnes volají z `view` před jakoukoli fixturou světa
   (`tests/view_test.gd:124-132`) a potřebují jen předávané `_check` (stromové varianty
   deep-sky a souhvězdí potřebují `SceneTree`, ne svět). Přesun stejných volání do tenké
   sady `astronomy_test.gd` je mechanický a pokrytí zůstává jedno ku jedné.
2. **Stromové části až s rozsekáním view.** `_sky_explorer_checks` (Planetárium),
   `_telescope_checks` (dalekohled, 634 řádků) a kabinová varianta průzkumníka oblohy
   potřebují svět, první vstup do 3D, případně vlak jako subjekt kabiny; patří do oblasti
   „Astronomie, Planetárium a dalekohled“ výše.

Zachování pokrytí ve Full: přesouvá se, nekopíruje. Volání odebraná z `view` se odstraní,
nová sada `astronomy` vstupuje do Full místo nich a také do profilu UI, protože UI dnes
astronomické kontroly kryje právě přes `view`. Přijímací kritérium přesunu je shoda
počtu kontrol Full před a po (16 595) a nulové selhání v profilech UI, Astronomy i Full.
Profil Quick astronomii dnes neobsahuje a nemá proč začít.

Čas samostatného čistého astronomického bloku nebyl v VIII-A změřen, protože uvnitř
`view` není dělitelný bez instrumentace; interní diagnostiky modulů (Slunce/Měsíc
kolem 103 µs na pár volání, události jednoho dne 29 ms) naznačují, že čistá aritmetika
je levná a hlavní čas bude režie enginu a počet kontrol, nikoli výpočty. I konzervativně
jde proti dnešních 82–87 s za celé `view` o násobné zrychlení cíleného běhu při změnách
astronomie.

Obecně pro cílené ověřování platí pořadí dnešní nabídky: nejlevnější je `-Suite <sada>`
a tematické profily (Cargo 4,6 s, Railway 6,5 s, Navigation 16,6 s, Saving 23,0 s);
nejdražší díra je, že každá změna pohledu nebo astronomie nutí platit celé `view`.
Rozsekání `view` tuto díru zavírá a zároveň dává profilům UI smysl nezávislý na jedné sadě.

## `results.json`: co chybí

Dnešní `results.json` (`tests/run.ps1:242-244`) obsahuje `Profile`, `Jobs`, `Seconds`,
`Checks`, `FailedSuites` a u sad `Name`, `Mode`, `Passed`, `Checks`, `Seconds`,
`TimedOut`, `ExitCode`, `ScriptErrors`. Chybí zejména:

- vazba na commit — nelze poznat, nad kterou revizí běh proběhl;
- příznak dirty pracovního stromu — běh nad necommitnutými změnami je k nerozeznání od čistého;
- čas zahájení běhu a verze Godotu;
- použité timeouty sad;
- časy zahájení a konce jednotlivých sad (pořadí v `Suites` je pořadí dokončení), takže
  kritickou cestu nelze z `results.json` přesně zrekonstruovat; musela se odvozovat z modelu;
- popis stroje.

Návrh pro VIII-D: doplnit `Commit` (z `git rev-parse HEAD`, jinak `unknown`), `Dirty`
(bool z `git status --porcelain`), `StartedAt` (ISO), `GodotVersion` (první řádek
`--version`), a u každé sady `TimeoutSeconds` a `StartOffsetSeconds`. Cena je několik
volání git před během, hluboko pod jednou sekundou; bez toho zůstává každé srovnání
časů historicky neukotvené.

## Stabilita a timeouty

V tomto měření prošlo vše bez selhání a bez timeoutu (8 běhů profilů, Full dvakrát se
3 workery a jednou se 4 workery, `zoom` v novém worktree, `--garden-only`). Rozptyl
běh-proti-běhu u Full se 3 workery je malý: zeď −1,2 %, `view` −1,3 %. Nejmenší rezerva
k limitu je `world_store` (43 % limitu při 3 workerech, 47 % při 4 workerech), pak `zoom`
na 40 %; `view` běží na 29 % limitu 300 s a `play_traffic` na 22 %.

Dokumentace a runner se ve věci timeoutů rozcházejí: `docs/dev/testing.md:38` uvádí pro
`view` limit 60 s, ale `tests/run.ps1:43` má 300 s — naměřených 82–87 s by limit podle
dokumentace porušilo. Dokumentace také nezmiňuje `building` 90 s a `world_input` 60 s
z `tests/run.ps1:44-45`. Větu „limity jsou zhruba trojnásobek měřené doby“
(`docs/dev/testing.md:38`) je třeba číst opatrně: pro `play_traffic` je limit 300 s proti
komentáři asi 46 s osamoceně (`tests/run.ps1:37`), protože počítá i se zatížením při
paralelních bězích. Při přechodu na 4 workery je třeba rezervy přeměřit, ne přepočítat.

Historicky zdokumentované nestability se v tomto klidném běhu neukázaly: selhání
`building` při souběžném zatížení stroje (`work/astronomical-sky.md:316`) a časovací guard
Slunce/Měsíce hlásící při zatížení 254–359 µs proti limitu 250 µs
(`work/astronomical-sky.md:339`). Pravidlo, že timeout ve Full při více workerech není
důkaz regrese a rozhoduje sekvenční běh `-Jobs 1`, tím zůstává v platnosti.

## Doporučené cíle pro VIII-D a jejich realističnost

**Cílené testování −30 až −50 %: realistické, po rozsekání `view` spíš konzervativní.**
Dnes cílená změna pohledu/astronomie platí celých 82–87 s sady `view`. I hrubý odhad
jedné oblasti po rozdělení (20–35 s včetně startu) je −60 % a víc; rezerva na to, že
změna zasahuje dvě oblasti nebo že fixtura oblasti je drahá (cache), cíl −30 až −50 %
ponechává dosažitelný i bez dokonalého řezu. Podmínka: nejdřív instrumentace časů skupin,
aby řez kopíroval skutečné oblasti práce, a profil Astronomy pro čistou astronomii.

**Full −15 až −25 %: při 3 workerech nereálné jen přeuspořádáním; se 4 workery naměřeně
dosažitelné.** Strop přeuspořádání fronty při 3 workerech je −4,6 % a rozsekání `view`
samo zeď nezlepší, protože součet práce sad 373,7 s se dělením nemění (přičte jen režii).
Cíl −15 % při 3 workerech vyžaduje o 11 % méně celkové práce sad a −25 % o 21 % méně;
to je program na rychlejší kontroly a fixtury, ne na řazení. Běh se 4 workery v současném
pořadí už dnes dává naměřených 116,8 s (−10,7 %) bez selhání, s nejmenší rezervou timeoutu
47 % limitu (`world_store`) a inflací velkých sad do 10 %. S přeuspořádáním fronty na LPT
počítá model z těchto časů 99,1 s (−24,2 %). Cíl −15 až −25 % je tedy splnitelný kombinací
4 workerů a řazení; zbývá ověřit reálný běh LPT a chování při souběhu více agentů.
Při 5 workerech (dnes strop validace runneru) je modelová zeď přesně čas `view`
86,8 s (−33,7 % strop) a rozsekání `view` začne pomáhat až tam — viz interakce výše.

Doporučené pořadí kroků pro VIII-D:

1. Doplnit `results.json` o commit, dirty, timestamp, verzi Godotu, timeouty a offsety sad.
2. Přidat dobrovolný výpis časů skupin v `view` a jednou změřit rozpad 82–87 s na oblasti.
3. Vytvořit sadu a profil „Astronomy“ přesunem čistých modulů; ověřit shodu 16 595 kontrol.
4. Rozdělit `view` na pět oblastí podle naměřených časů; ověřit shodu kontrol a plochy profilů.
5. Seřadit frontu Full sestupně podle naměřených délek a změřit skutečný běh LPT se
   4 workery proti výchozímu stavu z této kapitoly (naměřeno 116,8 s v současném pořadí,
   model LPT 99,1 s); podle výsledku a rezerv timeoutů rozhodnout, zda se 4 workery stanou
   výchozími pro samostatné běhy. Zvažování 5 workerů až po rozsekání `view`, s vědomým
   zvednutím stropu v `tests/run.ps1:8` a přeměřením inflace; případně upravit timeouty
   v `tests/run.ps1` i v `docs/dev/testing.md`.

Neověřené body: časy skupin uvnitř `view`, reálný běh Full s 5 workery (strop validace
runneru) a s LPT řazením při 4 workerech, čas čistého astronomického bloku samostatně.
