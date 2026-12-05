# Práce v repozitáři

Godot 4, GDScript, kresba světa přes `_draw()`.

Rozdělení práce mezi AI agenty, delegování a pravidla předávání popisuje [work/ai-workflow.md](work/ai-workflow.md). Agent v roli vedoucího (nebo kdo má o delegování rozhodnout) si ho **musí načíst před prvním zásahem do kódu**; pracovní agent v něm čte alespoň pravidla předání.

## Komunikace při práci

Platí pro všechny agenty včetně DeepSeeku v OpenCode. Následující pravidla průběžné komunikace platí zejména pro vedoucího agenta a agenta pracujícího přímo s uživatelem; při delegování se řiď také pravidly níže.

- Na začátku a při důležitém nálezu, změně postupu nebo překážce napiš 1–2 věty. U delší práce občas stručně řekni, co už víš a co právě ověřuješ. Po každém čtení souboru nebo příkazu hlášení vynech.
- Výstup průzkumu shrň jako závěr, jeho dopad na úkol a případně odkaz `soubor:řádek`. Výčty funkcí a polí, přepisy kódu, výstupy příkazů a dlouhé zprávy pomocných agentů do chatu nekopíruj. Ukaž jen krátkou ukázku, pokud je nutná k pochopení nálezu nebo ji uživatel chce.
- Na konci stručně uveď výsledek, ověření a případné otevřené riziko. Podrobný rozbor dej na vyžádání nebo když ho uživatel potřebuje k rozhodnutí.

### Komunikace při delegované práci

- Vedoucí agent komunikuje s uživatelem, koordinuje práci a shrnuje výsledky pomocných agentů. Uživatel nemá dostávat stejný report od každého agenta.
- Pomocný agent ve vlastním vlákně píše krátké statusy jen při důležitých nálezech, změně postupu nebo překážce. Hlášení po každém příkazu ani pravidelný popis rutinní práce nejsou potřeba.
- Vedoucího kontaktuj během práce (v Relay např. přes `message_lead`) pouze tehdy, když potřebuješ rozhodnutí, upřesnění zadání nebo vyřešení překážky. Jinak stačí závěrečný report.
- Závěrečný report pomocného agenta uvádí výsledek, dotčené soubory, větev a commit SHA (u práce bez změn ověřovanou revizi), provedené testy a měření s výsledky a otevřená rizika či neověřené body. Důležité informace dej na začátek.
- Podrobné logy a rozsáhlé analýzy nech ve vlastním vlákně nebo ve vhodných souborech podle pravidel repozitáře. Vedoucímu předej závěry a odkazy; další podrobnosti si vyžádá jen tehdy, když je potřebuje k rozhodnutí nebo ověření.
- Nezamlčuj selhání, nejasnosti ani neprovedené ověření kvůli stručnosti.

## Směr hry

Malá živá železniční krajina inspirovaná Pok Pok. Dítě si samo vymýšlí, co bude dělat: stavět, vozit náklad a cestující, objevovat reakce okolí.

- Žádné body, prohry, časový tlak ani povinné úkoly; náklad nemá předepsané místo doručení.
- Pomalé animace, jemné zvuky a srozumitelná odezva na dotyk; ovládání objevitelné bez čtení.
- Stavění a hraní se nepřepínají povinným režimem: vlak může jezdit, zatímco dítě jinde staví.
- Rozvíjet po malých hratelných krocích a zkoušet na tabletu.

## Dokumentace

- `README.md`: stručný úvod (česky a krátce anglicky), instalace, ukládání a vývojové příkazy.
- `docs/hrani.md`: podrobné ovládání a herní prvky; při změně funkce uprav příslušné místo zde.
- `PRIVACY.md` (česky i anglicky): co hra posílá po síti. Při každé změně odesílaných dat nebo síťových funkcí ho aktualizuj.
- Pro `README.md` i `docs/hrani.md` platí: žádná historie úprav, počty testů ani podrobnosti ověřování. Při změně funkce uprav příslušné místo, nepřidávej odstavce „doplněk“.
- `PLAN.md`: jen připravované věci — další krok, co vyzkoušet na tabletu, návrhy, nápady a odložené. Hotový bod z plánu odstraň (případně doplň do README), nenechávej odškrtnuté seznamy.
- `CHANGELOG.md`: co je nového ve které verzi (pravidla níže). Podrobná historie zůstává v Gitu.

## Přiměřené ověřování

- Po malé změně spusť jen profil dotčené oblasti přes `tests/run.ps1`: `UI`, `Navigation`, `Railway`, `Cargo`, `Saving` nebo `Play` (integrované kroky 4–8). Konkrétní sadu lze vybrat přes `-Suite`.
- Výchozí `Quick` je krátký průřez stavěním, vstupem, gumou a skutečným ukládáním; z `advanced_play` vybírá jen integrační smoke scénáře. Použij ho, pokud změna zasahuje více oblastí a úplný běh není potřebný. `Play` a výslovné `-Suite advanced_play` vždy spouštějí všechny integrační scénáře.
- `Full` spusť jednou před předáním větší změny herního stavu, po úpravě společných testovacích pomocníků nebo pokud cílená sada nepokrývá dopad změny. Pokud je potřebný `Full`, nepouštěj před ním ještě `Quick`.
- Po úspěšném běhu ho neopakuj bez nové změny, selhání nebo konkrétní nevyřešené pochybnosti.
- Čistě vizuální drobnost, například tvar ikony, ověř jedním skutečným renderem. Nepřidávej pro ni novou testovací sadu ani nespouštěj automaticky všechny sady.
- Render 3D určený k posouzení vzhledu musí ukazovat to, co vidí hráč: nástroj na rendery nastaví `view.model_lod_enabled = true` (hra ho zapíná ve `view_mode.gd` vždy mimo měřicí profily). Bez toho se auta, autobusy a vagony kreslí záložními krabicemi a doplňky navázané na vozidla (světla, náklad) se neověří na skutečných modelech. Testy 3D vzhledu vozidel mají mít i variantu se zapnutými LOD modely.
- Nové kontroly přidávej pro nové chování nebo opravenou regresi do existující tematické sady. Nekopíruj scénáře, které už mají stejné pokrytí jinde; počet kontrol není cíl.
- Pro dokončení krátkých animací v testech použij `TestSupport.settle_animations(self)`. Skutečné časovače vstupu, ukládání a nutné uvolnění audia musí zůstat ověřené.
- Pro částečné posunutí animace použij `TestSupport.advance_animations`; neukládající izolované světy zakládej přes `TestSupport.fresh_world`. Při měření porovnávej stejné profily a počet kontrol, využij temp `results.json`; rychlejší Quick nenahrazuje úplné pokrytí Full.
- Běžné sady mají `persistence_enabled = false`. Test ukládání používá výhradně vlastní dočasný adresář; skutečný `user://world.json` se testováním nesmí změnit.
- Po přidání nového `.gd` skriptu nebo importovaného assetu (`.svg`, `.png`, `.ogg` apod.) spusť před commitem `Godot --headless --path . --import`, zkontroluj `git status` a commitni vygenerovaná metadata (`.uid`, `.import`). CI v kroku importu selže, pokud metadata chybí; chybějící soubory hlásí hned i `tests/run.ps1`.
- `Simulation` je samostatný průzkumný profil stavění, mimo regresní `Full`. Nález je nenulový výsledek s replay souborem; neoznačuj takový běh jako úspěšný. Po opravě patří zkrácená reprodukce do odpovídající regresní sady. Podrobnější běh, přehrání a kontrolu samotného simulátoru nabízí `tools/simulate_building.ps1`; všechny výstupy zůstávají v temp.

## Měření na tabletu s Family Linkem

- Při každém spuštění `tools/performance_android.ps1` používej `-KeepInstalled`, včetně opakování přes `-Apk`. Benchmark `cz.vlacky.hra.benchmark` ponechávej nainstalovaný a aktualizuj přes stávající instalaci; bez výslovného požadavku uživatele ho neodinstalovávej. Opakované nové instalace mohou vyvolávat oznámení Family Linku.
- Také pro 3D experiment používej `tools/experiment-3d-android.ps1 -KeepInstalled`. Sdílí benchmark balíček; `-Apk <předchozí.apk> -ReuseInstalled` opakuje běh bez sestavení a instalace. Nejde o aktualizaci běžné hry.
- Při více připojených zařízeních předávej skriptům vždy `-Device <sériové číslo nebo adresa:port>`, ať se nikdy nezměří na jiném zařízení. Moto G73 lze měřit i vzdáleně přes Tailscale (`adb connect <ip>:<port>`): port bezdrátového ladění se mění po každém zapnutí a po restartu, telefon musí být odemčený, probuzený a nejlépe na nabíječce (jinak se uspí a měření selže na „launcher did not start“).
- Obecná oznámení Family Linku o instalacích aplikací ponech zapnutá. Nepovažuj potlačení oznámení při aktualizaci benchmarku za ověřené, dokud se nepotvrdí na tabletu.

- Kritérium plynulosti 3D (P95 času celého snímku při skutečném provozu): **tablet Galaxy Tab A7 alespoň 25 FPS, tedy P95 ≤ 40 ms**; telefon (Moto G73) a PC alespoň 30 FPS, tedy P95 ≤ 33,3 ms. Průměr a ojedinělé delší snímky se uvádějí zvlášť; P95 není záruka každého snímku.
- Výsledky benchmarku musí uvádět časování: skutečný provoz používá běžné zpracování hry; pevný krok 1/60 s na vykreslený snímek slouží jen k diagnostice. Jeho FPS neoznačuj za plynulost běžného hraní. Po načtení snímku explicitně rozjeď testovaná vozidla a ověř skutečně ujetou vzdálenost.

## Úklid dočasných souborů a worktree

- Logy, screenshoty, exporty, APK a dočasné klony patří do systémového temp pod prefix `vlacky-`, nikdy do repozitáře ani worktree.
- Maž jen výstupy vlastní práce, nebo vše ostatní až na výslovný pokyn uživatele. Nesahej na položky mladší než 30 minut ani na nic, co používá jiné běžící vlákno nebo agent (jeho worktree, APK pro `-ReuseInstalled`, rozběhnuté měření).
- Vždy ponech sdílené cache `vlacky-godot-<verze>`, `vlacky-android-setup`, `vlacky-sentry-sdk` a poslední znovupoužitelné APK z `main` (`vlacky-tablet-3d-*`). `vlacky-releases` a `vlacky-svety` (odeslané světy) maž jen na pokyn. Skutečný uložený svět (`user://`) a hlavní checkout se nemažou nikdy.
- Dočasné klony obsahují `.git` objekty jen pro čtení; maž je přes `Remove-Item -Recurse -Force`, v Pythonu s obsluhou chyby, která zruší atribut jen pro čtení. Před úklidem a po něm uveď volné místo na disku.
- Worktree nemaž smazáním adresáře, ale přes `git worktree remove <cesta>` a následně `git worktree prune`. Odstraň ho až tehdy, když je čistý (`git status`), jeho větev je sloučená do `main` (`git branch --merged main`) nebo to uživatel výslovně chce, a žádné vlákno v něm nepracuje. Worktree Relay vláken (`%APPDATA%\Relay Experimental\worktrees\vlacky\`) patří jejich vláknům.
- Sloučenou větev maž přes `git branch -d`; nesloučenou (`-D`) jen na výslovný pokyn uživatele.

## Nové objekty: roční období a LOD

U každé nové stavby, rostliny nebo vozidla zkontroluj a při dokončení kroku v odpovědi uveď (tabulkou nebo seznamem), co z toho má:

- **Roční období:** zima má mít sněhovou variantu ve 2D i 3D (barvy, čepice, bílý plot). Rostliny (stromy, keře, živé ploty, záhonky) mají mít i jarní a podzimní barvy shodné ve 2D a 3D; ve 3D je bereš ze `_foliage()`, ve 2D z paletové tabulky podle `world._season`. Stavby bez rostlin mají zatím jen zimní variantu (domky, zastávka, depo). Ověř skutečným renderem všech čtyř období ve 2D i 3D; výsledek ukaž.
- **LOD ve 3D:** stromy a keře se kreslí sdílenými skupinami se třemi úrovněmi (`model_lod.add_grove`), auta a vagony sdílenými modely s LOD. Drobné detaily (čáry, květiny, tráva) mají vzdálenost, od které se skryjí (`distance_detail`). Stavby jsou jedna sloučená síť bez vlastního LOD. Nový prvek, který je rostlina nebo vozidlo, použij ze sdílených cest, ne jako ruční kvádry či válce.
- **Dynamický stav:** hodnoty, které se mění za běhu (vrata, závory), nepatří do podpisu přestavby 3D; přenášej je živou hodnotou jako `barrier`.
- Při chybějícím LOD nebo období to výslovně napiš jako mezeru, ne jako hotovou věc. Měření výkonu na tabletu se tím nenahrazuje.

## Novinky a vydání

- Každou změnu, kterou hráč pozná (nová funkce, změna ovládání, viditelná oprava), zapiš do `CHANGELOG.md` v části `## [Nevydáno]`: krátce, česky, z pohledu hráče, bez technických detailů a počtu testů. Interní úpravy nástrojů a testů tam nepatří.
- Každá verze začíná jednovětým shrnutím do 140 znaků (hra ho ukáže v nabídce aktualizace); celá část verze má nejvýše 2000 znaků, protože tvoří poznámky vydání.
- Při vydání verze `x.y.z`:
  1. Přesuň obsah `Nevydáno` pod `## [x.y.z] – RRRR-MM-DD` a část `Nevydáno` ponech prázdnou. Vydávací skript bez toho publikování odmítne.
  2. Pročisti `README.md`: zkontroluj, že stručně odpovídá vydané hře; slouč rozrostlé části a odstraň zastaralé informace.
  3. Pročisti `PLAN.md`: odstraň hotové a neplatné body, ponech jen připravované věci.
  4. Úklid dokumentace commitni před spuštěním `tools/release.ps1 -Version x.y.z -Publish`; publikuje se jen čistý commit. Společné vydání obsahuje Android APK s podepsaným manifestem, Windows x64 MSI a ZIP a kontrolní součty. Starší `release-android.ps1` zůstává pro vydání pouze Androidu.

Příkazy a profily jsou v `README.md`. Engine lze předat parametrem `-Godot`, proměnnou `GODOT_CONSOLE` nebo najít jako `godot`/`godot4` v PATH. Screenshoty a logy patří do systémového dočasného adresáře.
