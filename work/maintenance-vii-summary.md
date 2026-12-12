# Maintenance VII – závěrečné vyhodnocení a předání

Stav k 12. 12. 2026. VII-B je ověřená produkční optimalizace obnovy přání. VII-D je schválené dílčí zlevnění CPU synchronizace. Dosavadní VII-D neprokázala lepší plynulost celého snímku. Produkční volba rozlišení čeká na výtvarné posouzení.

## Revize a návaznost

| Etapa | Větev | Ověřená revize | Navazuje na |
|---|---|---|---|
| Character Art VI Integration | `experiment/character-art-vi-integration` | `1eb536c31aef4d17c34146a46a77a00eb095a307` | Samostatná integrační větev |
| VII-A | `maintenance/vii-a-a7-performance-analysis` | `1999e29d12ccf4f706c73517162f0aaaa3edb9a3` | Character Art VI Integration |
| VII-B | `maintenance/vii-b-wish-performance` | `f778a23b7c9a2c94fc04786618042dc13a46d153` | VII-A |
| VII-C | `maintenance/vii-c-render-resolution` | `7aa501f48132f59f1f11fc4fab02cb7bf246fe95` | VII-B |
| VII-D | `maintenance/vii-d-view-sync` | `33997d53b44c5fc5a699a0e62293c1193b2f6573` | VII-C |
| Závěrečné ověření a předání | `maintenance/vii-d-view-sync` | tento záznam a benchmarkové commity po `33997d5` | VII-D |

## Přínosy a omezení

- **[VII-A](maintenance-vii-a.md).** Fyzické měřítko bufferu, časy jednotlivých snímků, CPU/GPU sondy a izolátor `a7wish`. Všech 66 snímků v horních 5 % izolované referenční scény obsahovalo `_refresh_wishes`. Její diagnostické přeskočení snížilo P95 z 57,0 na 42,4 ms. V běžném světě byl rozdíl ustáleného P95 proti zdroji 0.35.0 jen +0,16 ms. Srovnatelný těžký dav v 0.35.0 chybí.
- **[VII-B](maintenance-vii-b.md).** `scripts/main.gd` sdílí obsazení cílových slotů a plochy dveří uvnitř jedné obnovy. Pro crowding čte polohy a odznaky jednou a odmítá vzdálené páry před alokací klíče. Zachovává pravidla, pořadí, četnost a zpracování postav mimo záběr. Stejná živá sonda na A7 naměřila P95 59,2 → 46,8 ms a 117 → 17 snímků nad 50 ms z přibližně 50 s. Celková práce obnovy klesla o 64 % z 51,0 ms/s. Trvalé záznamy jsou v [datech VII-A](benchmarks/maintenance-vii-a-a7-2026-12-12.json) a [datech VII-B](benchmarks/maintenance-vii-b-2026-12-12.json).
- **[VII-C](maintenance-vii-c.md).** Měřila skutečné fyzické rozměry 3D bufferu s vypnutým guardem a pořídila 12 originálních PNG 2000 × 1200 px. V běžném nadhledu měl dnešní 100% základ P95 35,84 ms. Ve smíšeném davu osmi postav byl P95 při 100 / 85 / 80 / 70 % 46,79 / 40,88 / 38,33 / 32,33 ms. V hustém davu s animací a limitem 16 byl P95 při 100 / 80 / 70 % 54,24 / 46,01 / 42,90 ms. Tato davová sonda měla vlastní nastavení stínů a MSAA. První snímky po dvou přepnutích frame guardu v davu trvaly 87,78 a 71,32 ms. Běžný nadhled ani kabina ve 48s kontrolách nepřepnuly.
- **[VII-D](maintenance-vii-d.md).** `scripts/view3d/infrastructure.gd` předpočítává při konfiguraci geometrie vztahy silničních mostů, podpor a přejezdů využívané při výpočtu výšky náprav. Numerická parita prošla, samotný `road_height` na PC klesl z 14,53 na 5,64 µs. A7 potvrdila úsporu `view.sync` 0,7–1,2 ms, přibližně 9–12 %. V předchozím ABBA při 100% davovém bufferu se P95 celého snímku nezlepšil a P99 hustého davu vyšel 56,62–58,84 ms v A a 60,23–60,42 ms v B. To je výchozí otevřená otázka závěrečného ověření.

## Společná konfigurace na A7

Galaxy Tab A7 (SM-T500, Compatibility, Godot 4.7.2), oddělený `cz.vlacky.hra.benchmark`, aktualizace na místě s `-Device` a `-KeepInstalled`. Všechna ramena běžela při vypnutém frame guardu, živé dopravě i přáních z VII-B, s oběma shaderovými režimy a společným limitem 16.

Regular používá běžnou fixturu a čtyři benchmarkové chodce (dva lidé, kočka a pes). Kontrola v obou pohledech potvrdila zvolenou shaderovou techniku, limit i pohyb lidí a obou zvířat. Auta i vlak jely. Vyhodnocuje se konečných 17 s z 22s sběru. V nadhledu je produkční politika A7 s pozemními stíny a bez sluneční mapy stínů, kabina má stejnou produkční politiku s aktivní sluneční mapou. Oba pohledy používají produkční nastavení MSAA vypnuto. Kamera kabiny je na jedoucí lokomotivě, takže konfigurace shaderu a pohyb figur ve světě samy neurčují počet figur v záběru.

Hustý dav používá `a7final`, 24 lidí a 12 zvířat v záběru, 16 aktivních animací a obnovený stejný počáteční stav 13 vozidel pro každé rameno. Ve všech závěrečných vzorcích bylo animováno 10 zvířat a šest lidí. Kamera je shodná s původní davovou sondou, stíny a MSAA odpovídají A7 v nadhledu (painted ano, sluneční mapa a MSAA vypnuté). Sonda žádá VSync off. Regular hlásí VSync 1, proto srovnáváme A/B pouze uvnitř davové sondy. ABBA používá 25 s na rameno po 5 s zahřátí. APK se shodují v kompilovaných skriptech pod `scripts/` a `experiments/` s jediným rozdílem v `infrastructure.gdc`; A používá tento soubor ze základu `e42813d`, B má předpočet `1e103c7`. Baterie měla na začátku jednotlivých ramen 26,5 až 27,5 °C a termální stav byl vždy 0. Percentily jsou spočtené z raw intervalů přes nearest rank. Draw calls jsou průměry v regular a mediány v davu. Video MiB je údaj rendereru.

| Pohled / rameno | Fyzický 3D buffer | Snímky | P50 / P95 / P99 (ms) | >40 / >50 ms | `view.sync` P50 (ms) | Průměr `main_update` (ms) | Draw calls | Video MiB |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Regular / nadhled · 80 % · VII-D | 1024 × 614 | 715 | 23,73 / 25,63 / 26,87 | 0,00 % / 0,00 % | — | 14,66 | 265,1 | 136,5 |
| Regular / kabina · 100 % · VII-D | 1600 × 960 | 654 | 26,01 / 31,45 / 34,52 | 0,31 % / 0,31 % | — | 14,86 | 205,9 | 141,4 |
| Hustý dav · A1 bez VII-D | 1024 × 614 | 1027 | 24,29 / 26,97 / 28,21 | 0,10 % / 0,00 % | 8,897 | 21,73 | 77,0 | 120,0 |
| Hustý dav · B1 s VII-D | 1024 × 614 | 1052 | 23,72 / 26,43 / 27,98 | 0,10 % / 0,00 % | 8,166 | 21,14 | 77,0 | 120,0 |
| Hustý dav · B2 s VII-D | 1024 × 614 | 1053 | 23,71 / 26,40 / 27,90 | 0,00 % / 0,00 % | 8,173 | 21,11 | 77,0 | 120,0 |
| Hustý dav · A2 bez VII-D | 1024 × 614 | 1026 | 24,33 / 26,90 / 28,43 | 0,00 % / 0,00 % | 8,958 | 21,74 | 77,0 | 109,8 |

Všechny pohledy se v této konfiguraci vešly s P95 pod 40 ms. V hustém davu klesl medián `view.sync` v párech AB a BA o 0,73 a 0,79 ms. P95 byl 26,90–26,97 ms bez VII-D a 26,40–26,43 ms s ní. P99 byl 28,21–28,43 ms bez VII-D a 27,90–27,98 ms s ní. Rozdíly P99 po obrácení pořadí byly -0,23 a -0,53 ms. Při posouzení reprodukce sledujeme, zda se stejný směr a přibližně dříve pozorovaná velikost změny projeví v obou opačně seřazených párech.

**Rozhodnutí pro předání.** Dřívější zhoršení P99 se ve společné konfiguraci nezopakovalo. VII-D lze převzít jako CPU úsporu pro tuto konfiguraci. Původní pozorování při 100% bufferu a se stíny původní sondy zůstává samostatný výsledek. Velký rozdíl proti absolutním časům hustého davu v VII-C/D nelze připsat samotné VII-D. Závěrečný test používá produkční politiku stínů a MSAA a porovnává příčinu pouze uvnitř této stejné konfigurace.

Reprodukce používá u regular `tools/experiment-3d-android.ps1 -Profile hitch_gameplay -Fixture regular -FrameGuard off -HitchNoProbes -HitchWalkShader -HitchWalkLimit 16 -HitchViews near -HitchViewportScale 0.8 -MeasureSeconds 22 -SteadyFromSeconds 5` a druhý běh s `-HitchViews cab -HitchViewportScale 1`. Dav používá `tools/character-walk-android.ps1 -WalkMode a7final`. Ve všech bězích se přidává `-Device <A7> -KeepInstalled`, při použití existujícího APK také `-Apk <cesta>`.

## Testy a review

- VII-A a VII-C byly diagnostické etapy. Ověření zahrnovalo skutečné běhy na A7 a kontroly benchmarkových nástrojů.
- VII-B prošla nezávislým review Claude Sonnet 5.5 a následnými opravami cílených testů. Full na `742a846` prošel se 10 992 kontrolami ve 14 sadách. Report je součástí `f778a23`.
- VII-D prošla statickým review Claude Sonnet 5.5 nad původním výpočtem a skutečným diffem. Testy pokryly rekonfiguraci přejezdu, přesnou paritu výšek včetně uzavřeného okruhu a návrat chodící postavy do záběru. Full připravené VII-D prošel s 11 004 kontrolami ve 14 sadách. Závěrečné změny jsou omezené na benchmark a dokumentaci. PowerShell prošel kontrolou syntaxe a oba benchmarkové režimy skutečným během na A7. Full ani nezávislé review se neopakovaly.

## Pokyny pro integraci

`git merge-base --is-ancestor` potvrdil, že vzdálená Character Art VI Integration na `1eb536c` je předkem VII-D. `git merge-tree --write-tree` pro `1eb536c` a `33997d5` skončil s kódem 0. Výsledek `7f8723cf20870e18cbc3f8c1fd1507fc596701ec` se shoduje se stromem VII-D. Spojení s `main` na `874f81f` bylo v simulaci textově čisté, s výsledným stromem `e8bb4526d50d57fecd6eb37845557914c9d2ab24`. Skutečný merge během předání neproběhl.

Produkční diff vůči Character Art VI Integration je omezený na `scripts/main.gd` (VII-B) a `scripts/view3d/infrastructure.gd` (VII-D). Současná nastavení jsou v `scripts/view3d/view_mode.gd`, `render_options.gd` a `frame_guard.gd`. Nejdřív se uplatní pevný cap profilu, pak pevný render faktor, potom automatika s guardem. Pro Compatibility musí benchmark kontrolovat fyzickou velikost SubViewportu.

Po schválení obrazu je doporučený **80% nadhled, 100% kabina a 70% nouzové minimum vůči původnímu 100% základu**. Příklad pro základ 1280 × 768 znamená minimum přibližně 896 × 538. Násobení 80 % × 70 % by dalo nežádoucích 56 % původní kvality. Ponechat stávající politiku stínů a guard využít při delší zátěži. Přechody mezi stupni v VII-C samy vytvořily krátký zásek. Produkční nastavení obrazu ani výchozí animace nejsou součástí tohoto předání. Doplnění 12. 12. 2026: animace i toto rozlišení zavedla integrace VI ([zpráva](character-art-vi-integration.md), rozlišení `dad0aac`).

## Uchování výsledků

Archiv `%TEMP%\vlacky-vii-summary-data\maintenance-vii-a7-artifacts.zip` obsahuje 328 výsledkových, obrazových a diagnostických souborů (46,1 MiB) a manifest SHA-256. Obsahuje všech 12 původních PNG z VII-C, oba záznamy regular a všechny čtyři syrové řady snímků závěrečného ABBA. Ověření archivu prošlo. Původní adresáře VII-A až VII-D i nové raw složky sond zůstaly k dispozici. V archivu zůstaly i logy z neplatných přípravných běhů; výsledková tabulka vychází pouze ze čtyř souborů `final-*.log` a dvou `regular-*.log`. APK a pracovní výstupy zůstaly v dočasných adresářích; archiv a PNG se necommitují.

## Spotřeba Solu

Místní telemetrie tohoto vedoucího vlákna hlásí model `gpt-6.2-sol`. Níže jsou přírůstky kumulativního `token_count` mezi začátky etap a stavem zachyceným po dokončení měření. Cacheovaný vstup už je zahrnutý ve vstupu a reasoning je součástí výstupu.

| Etapa | Vstup celkem | Z cache | Vstup mimo cache | Výstup | Z toho reasoning |
|---|---:|---:|---:|---:|---:|
| VII-A | 27 174 834 | 26 941 312 | 233 522 | 70 854 | 22 307 |
| VII-B | 66 599 624 | 66 447 744 | 151 880 | 73 430 | 33 406 |
| VII-C | 13 859 967 | 13 701 760 | 158 207 | 39 272 | 10 698 |
| VII-D | 20 763 885 | 20 532 864 | 231 021 | 26 277 | 7 720 |
| Závěrečné ověření | 18 084 572 | 18 024 192 | 60 380 | 30 127 | 10 164 |
| Celkem při odečtu | 146 482 882 | 145 647 872 | 835 010 | 239 960 | 84 295 |

Relay vykazoval čerpání týdenní kvóty Codexu 29 % na začátku VII-D, 33 % na začátku závěrečného ověření a **37 %** po jeho měření. To je +4 procentní body během závěrečného ověření a +8 bodů od začátku VII-D. Reset tohoto okna je 19. 12. 2026 přibližně v 07:59 SEČ. Procenta patří sdílenému účtu Codex, kde je kapacita společná pro Sol a Terru. Celý posun nelze připsat tomuto vláknu. Telemetrie tokenů je samostatný lokální údaj a nepředstavuje převod na týdenní kvótu nebo fakturaci.
