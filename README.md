# Vláčky

Klidná hra pro děti na volné stavění železnice, silnic a krajiny. Nejsou tu body, prohrávání ani povinné úkoly: dítě si postaví vlastní svět a hraje si s ním. Pro Android tablet a Windows PC, zdarma a bez reklam.

**[Stáhnout pro Android a Windows](https://github.com/radimdvorak/vlacky-releases/releases/latest)** · [Jak se hraje](docs/hrani.md) · [Novinky](CHANGELOG.md) · [Soukromí](PRIVACY.md) · [Jak přispět](CONTRIBUTING.md) · [Licence MIT](LICENSE)

![Mapa světa ve 2D: jezero s loďkou, trať, silnice, hřiště a lištu nástrojů](docs/images/mapa.png)

| | |
| --- | --- |
| ![Totéž ve 3D z nadhledu](docs/images/3d-nadhled.png) | ![Pohled zpoza vláčku u přejezdu](docs/images/vlak.png) |
| ![Pohled z autobusu na silnici a vlak za přejezdem](docs/images/auto.png) | ![Pohled z loďky na jezero a molo](docs/images/lodka.png) |

## English

*Vláčky* ("Little Trains") is a calm, open-ended building game for children: lay tracks and roads, shape the landscape and watch trains, cars and boats come to life. No scores, no losing, no tasks. For Android tablets and Windows PCs; free and ad-free. The game texts are in Czech; most controls are pictures.

**[Download for Android and Windows](https://github.com/radimdvorak/vlacky-releases/releases/latest)** · [Privacy](PRIVACY.md#english) · [Contributing](CONTRIBUTING.md#english) · [MIT License](LICENSE)

## Co v ní je

- Kreslení kolejí a silnic prstem, výhybky, mosty, tunely a přejezdy. Volitelná Mřížka (pravoúhlá nebo i s úhlopříčkami po 45°) pomáhá s pravidelnými ulicemi, Magnet s domky u cest, Chodník u silnice přidá chodníky podél vozovky a v nástroji Chodník vznikne ťuknutím na silnici přechod pro chodce.
- Vlaky s vagony, stanice, náklad a cestující; auta, autobusy a plachetnice.
- Domečky, zahrady, hřiště, potoky a jezírka; roční období (i s automatickým střídáním), počasí, ráno, den, večer a noc (i automaticky plynoucí) se skutečnými hvězdami, Mléčnou dráhou, planetami, Sluncem a Měsícem s fázemi.
- 3D pohled na krajinu, z kabiny vozidla i za postavičkami; postavičky a zvířátka v něm chodí a hýbou nohama.
- Pozorování noční oblohy ve 3D: obrázky souhvězdí na skutečných hvězdách, kompas a dalekohled na Měsíc, planety i Plejády.
- Zpět/Znovu u každé úpravy a automatické ukládání.
- Nastavení pro rodiče (zvuk, aktualizace, hlášení chyb, posílání světů) je chráněné podržením tlačítka a odesílání je ve výchozím stavu vypnuté.

Podrobné ovládání: **[Jak se hraje](docs/hrani.md)**.

## Instalace

**Android:** Android 8 a novější, procesor arm64.

1. Na tabletu otevři odkaz na nejnovější verzi a v části **Assets** stáhni `Vlacky-<verze>.apk`.
2. Otevři stažený soubor; pokud Android požádá, povol instalace z prohlížeče.
3. Zvol **Instalovat** a **Otevřít**.

Hra kontroluje nové verze krátce po spuštění a při návratu do aplikace nebo jejího okna; opakované návraty kontroluje nejvýše jednou za minutu. Během souvislého hraní kontroluje každých šest hodin. Novou verzi označí oranžová tečka na **nabídce ☰**, ruční kontrola je v **☰ → Aktualizace**. Na Androidu i Windows nabídne stažení a instalaci a před instalací uloží kolejiště. Ve Windows stáhne a ověří MSI, po stisku **Instalovat** zavře hru a otevře instalátor; po dokončení spusť hru z nabídky Start. U starších vydání bez údajů pro ověření MSI otevře stránku vydání.

**Windows:** Windows 10/11, 64 bitů. Stáhni a spusť instalátor `Vlacky-<verze>-windows-x64.msi`. Hru nainstaluje pro aktuálního uživatele bez administrátorských práv a přidá ji do nabídky Start. Novější MSI nahradí starší instalaci; odinstalovat lze přes Nastavení Windows. Uložené kolejiště zůstane zachováno.

Pokud instalátor nejde otevřít přímo ze hry, zavři hru, stáhni MSI z odkazu na nejnovější vydání a spusť ho ručně. Původní instalaci není potřeba odinstalovat.

Přenosná varianta: rozbal celý `Vlacky-<verze>-windows-x64.zip` a spusť `Vlacky.exe`; `Vlacky.pck` musí zůstat vedle něj. MSI i EXE zatím nemají podpis Authenticode. Obě varianty používají stejné uložené kolejiště v uživatelských datech Godotu.

## Ukládání

Hra ukládá změny na pozadí po 2 s klidu, nejvýše jednou za 10 s. Samotný pohyb vozidel a kamery zachytí přibližně každých 30 s; nezměněná stojící scéna snímek nevytváří. Svět je v `user://world.json` se zálohou `world.json.bak`. Před uspáním, zavřením nebo instalací aktualizace se poslední dokončená úprava uloží ihned. Po spuštění vlaky a auta stojí, dokud na ně dítě neťukne. Starší uložené světy se automaticky převedou. Poškozený soubor bez platné zálohy hra nepřepíše a oznámí, že se změny zatím neukládají.

## Hlášení chyb

V nabídce ☰ → Hlášení chyb může dospělý povolit nebo vypnout odesílání technické diagnostiky službě Sentry. Výchozí stav je vypnutý. Souhlas se ukládá odděleně od kolejiště. Bez nastaveného projektu se nic neodesílá. Reporty obsahují chybu, údaje o zařízení, počty objektů, stav 3D kamery a omezenou historii akcí; nepřikládají uložený svět, screenshoty, běžné logy ani lokální proměnné GDScriptu.

## Vývoj

Godot 4.7 (Standard): otevři `project.godot` a spusť F5. Pravidla práce a ověřování jsou v [AGENTS.md](AGENTS.md).

### Diagnostika pádů

Android i Windows export automaticky připraví Sentry SDK 2.5.0 s ověřeným SHA-256 do dočasného pracovního adresáře. Projektovou DSN lze předat přes `-SentryDsn` nebo `SENTRY_DSN`; pro vývoj v editoru připraví SDK `tools/sentry-sdk.ps1 -Destination . -Dsn '<HTTPS DSN>'`. Stažené binární soubory v `addons/sentry/` se necommitují. [Nastavení Sentry a zkouška pádu na telefonu](work/crash-reporting.md).

### Posílání světů

Zapnuté Posílání zašifruje svět v zařízení veřejným klíčem z `diagnostics/worlds-public.pem` (RSA + AES-256 + HMAC) a pošle ho `POST` prostředníkovi v Cloudflare Workers ([`server/upload-worker`](server/upload-worker/README.md)). Ten zkontroluje tvar obálky a limity a uloží ji do soukromého repozitáře `radimdvorak/vlacky-svety` jako `worlds/<zařízení>/<soubor>.json`. Hra neobsahuje žádný token, jen veřejnou adresu workeru v `diagnostics/upload.json` (`{"endpoint": "https://…/v1/worlds"}`); s prázdnou adresou se Posílání nedá zapnout. Na vývojovém PC ji lze přepsat proměnnou `VLACKY_UPLOAD_ENDPOINT` (např. `http://localhost:8787/v1/worlds` pro `wrangler dev`). Soukromý klíč vytvoří `tools/world-key.ps1` jen v `%LOCALAPPDATA%\Vlacky\world-key` (zálohuj do Bitwardenu) a světy s ním rozšifruje `tools/decrypt-worlds.ps1 -Source <složka> -Output <složka>`.

### Testy

```powershell
# jednou na počítači (platí pro nové terminály; run.ps1 ji načte i v již běžících):
[Environment]::SetEnvironmentVariable('GODOT_CONSOLE', 'C:\cesta\Godot_console.exe', 'User')
.\tests\run.ps1                    # Quick: krátký průřez
.\tests\run.ps1 -Profile Play      # integrační scénáře hraní
.\tests\run.ps1 -Profile Full      # všechny regresní sady
.\tests\run.ps1 -Suite zoom        # jedna sada
.\tests\run.ps1 -List              # profily a sady
```

Každá sada má vlastní časový limit (asi trojnásobek naměřené délky, `$suiteTimeouts` v `tests/run.ps1`); `-TimeoutSeconds` ho přepíše pro všechny sady. Logy a `results.json` vznikají v systémovém dočasném adresáři. Na GitHubu spouští [`tests.yml`](.github/workflows/tests.yml) pro každý pull request a push do `main` profil `Full` ve Windows a testy [upload workeru](server/upload-worker/README.md) v Ubuntu; po selhání testů hry přiloží k běhu jejich logy. Každou noc navíc [`nightly.yml`](.github/workflows/nightly.yml) pouští průzkumnou simulaci stavění (`tools/simulate_building.ps1`) se stálými i denně se měnícími seedy a při nálezu uloží logy s replay souborem; souběžně spouští i příběhový profil `Story` (při selhání uloží jeho logy) a průzkumnou simulaci živého hraní (`tools/simulate_play.ps1`) se stálými i denními seedy pro profily `Town`, `Generated`, `RoadsStress` a `Village` (při selhání uloží její logy). Ručním spuštěním workflow lze vybrat konkrétní profil, seedy a počet kroků pro cílenou reprodukci. Testy nikdy nepřepisují skutečné uložené kolejiště. Benchmark na PC: `tools/performance_probe.ps1`, volitelně `-Extended` pro provoz, ukládání, náhledy stavění a navigaci. [Výsledky a omezení měření](work/performance-report.md). Společnou simulaci ve větším světě měří `tools/simulation_probe.ps1` pevným krokem: čas vlaků, staveb a aut, počty drahých dotazů a otisk poloh; `-Baseline <adresář>` porovná polohy s dřívějším během. Kresbu 2D ve stejném světě rozkládá `tools/draw_probe.gd` (skutečný renderer): kreslicí volání a trojúhelníky po vrstvách, `-- --capture=<png>` uloží detail k porovnání vzhledu.

Průzkumná simulace stavění používá skutečný vstup myši a dotyku, opakovatelné seedy a kontroly geometrie, pěší sítě, stavebních pomůcek (Mřížka, Magnet, automatické chodníky, lávky, přístupové chodníčky, řady lamp a přesuny Rukou), průchodu sítí, rušení tahů a Zpět/Znovu. Běží samostatně mimo `Full`; nález vrací kód 1, chyba běhu nebo timeout kód 2. Postup před každým krokem, stavy před/po a souhrn pokrytí ukládá do temp. [Aktuální nálezy](work/building-simulation-report.md).

```powershell
.\tests\run.ps1 -Profile Simulation
.\tools\simulate_building.ps1 -Seeds 731,2026,42 -Steps 80
.\tools\simulate_building.ps1 -Replay tests\fixtures\construction\road-middle-join.json -Render
.\tools\simulate_building.ps1 -Seeds 2026 -Steps 60 -ProfileRoads
.\tools\simulate_building.ps1 -SelfTest
```

`-Render` ověří skutečnou kresbu a uloží PNG nálezů do temp. `-ProfileRoads` přidá `road-profile.json` s časy plánování, kontrol a obnovy silnic pro každou operaci; vnořené časy se nesčítají. Simulace je bez zvuku a má vypnuté ukládání hry. Další stavební situace a pravidla lze doplňovat do `tests/simulation/actions.gd` a `tests/simulation/audit.gd`.

Snímky do README vyrobí `tools/readme_shots.gd` skutečnou hrou (potřebuje vykreslování, ne `--headless`) z **kopie** uloženého světa: `godot --path . --resolution 1600x900 --script res://tools/readme_shots.gd -- --world=<kopie>/world.json --output=<složka>`; ukládání je vypnuté a cesty uvnitř `user://` skript odmítne.

Průzkumná simulace příběhů postaviček vyjíždí pevným krokem a hlídá každou postavičku: jestli někdo jde dlouho, nedojde, čeká na vlak, který odjede, nebo nechá bedýnku ležet. Hlídá i vstupy dítěte do rozběhnutého příběhu: Zpět a Znovu, uložení a načtení za chůze, odnesení či smazání cíle, plný dav, zimu a pauzu, ťuknutí ve 3D, dlouhý běh a příběhy s automatickými chodníky, lávkami přes potoky a přesuny Rukou. Běží mimo `Full`; nález vrací kód 1. Nové situace a hlídače se doplňují do `tests/story_simulation_test.gd`.

```powershell
.\tests\run.ps1 -Profile Story
```

Na připojeném tabletu používej při každém měření:

```powershell
.\tools\performance_android.ps1 -KeepInstalled
```

Samostatná měřicí aplikace `cz.vlacky.hra.benchmark` běží bez zvuku a zachová skutečné kolejiště. `-KeepInstalled` ji po měření ponechá nainstalovanou; další běh ji aktualizuje přes `adb install -r`. Bez tohoto přepínače ji skript odinstaluje a příště instaluje znovu, což může opakovaně vyvolávat oznámení Family Linku o nové aplikaci. Obecná oznámení o instalacích ponech zapnutá; omezení oznámení při aktualizaci benchmarku je potřeba ověřit na tabletu. Parametr `-Apk` zopakuje měření se stejným sestaveným benchmarkem; používej ho také s `-KeepInstalled`.

### 3D experiment pro PC

Samostatná scéna nabízí 2D stavění, 3D nadhled a kabinu lokomotivy nad stejnou simulací. Spusť `.\tools\experiment-3d.ps1`; ukládání je vypnuté. [Ovládání, omezení a ověření](experiments/view3d/README.md). [Porovnání technik osvětlení lamp](experiments/lamps/README.md) běží na PC (`tools/lamps-pc.ps1 -Hybrid`) i Androidu (`tools/experiment-3d-android.ps1 -Profile lamps -KeepInstalled -Device <zařízení>`).

### Android: sestavení a instalace přes adb

Potřeba je Godot 4.7.2 se šablonami, JDK 17 a Android SDK. Ověřené cesty si nástroje pamatují v `%LOCALAPPDATA%\Vlacky\android-tools.json`.

```powershell
.\tools\android.ps1 -InstallTemplates -Check    # jednou: Android šablony
.\tools\android.ps1 -InitializeSigning         # jednou: vydávací klíče
.\tools\android.ps1 -Release -Install          # sestaví, nainstaluje přes adb a spustí
.\tools\android.ps1 -Release -Install -Device IP:PORT
.\tools\install-android.ps1 -Apk C:\cesta\Vlacky-0.11.2.apk
```

- Na tabletu povol ladění USB a potvrď počítač; `unauthorized` znamená nepotvrzený dialog.
- Instalace používá `adb install -r` a aplikaci nikdy neodinstaluje.
- Soukromé klíče jsou v `%LOCALAPPDATA%\Vlacky\signing\`, mimo Git. Bez nich nejdou vydávat kompatibilní aktualizace. Zálohu vytvoří `tools/backup-android-signing.ps1 -Output C:\bezpecna-slozka\vlacky-signing.zip`.
- **Přechod ze staré ladicí instalace** nedělej ruční odinstalací, smazal bys kolejiště. Použij `tools/install-android.ps1 -Apk … -MigrateDebug`: svět nejdřív zazálohuje do `%LOCALAPPDATA%\Vlacky\backups\`, ověří ho a nová aplikace ho při prvním spuštění převezme.

### Windows: sestavení

Stačí Godot 4.7.2 a Windows exportní šablony; MSI se sestavuje pomocí součástí Windows (`WindowsInstaller.Installer`, `makecab.exe`). JDK ani Android SDK se pro samostatné sestavení Windows nepoužívají.

```powershell
.\tools\windows.ps1 -InstallTemplates -Check    # jednou: Windows x64 šablony
.\tools\windows.ps1 -Version 0.11.2 -OutputDirectory C:\vystup\Vlacky-0.11.2-windows-x64
```

Vznikne složka hry a sousední MSI i ZIP. Sestavení automaticky ověří exportované EXE, vykreslení a základní ovládání v izolovaném kolejišti; logy a snímek jsou v systémovém temp. Instalátor ukládá hru do `%LOCALAPPDATA%\Programs\Vlacky\`. Ověření instalace, aktualizace, odmítnutí starší verze a odinstalace spustí `tools/test-windows-installer.ps1 -SourceDirectory C:\vystup\Vlacky-0.11.2-windows-x64`; používá vlastní testovací identitu i dočasné složky a skutečné kolejiště neotevírá.

### Sestavení na GitHubu

Workflow [Sestavení desktopu](.github/workflows/build.yml) lze spustit ručně v Actions s verzí `x.y.z`. Pull requesty měnící sestavení používají testovací verzi `0.0.2`. V artefaktech běhu jsou po dobu 7 dnů (u pull requestů 2 dny) nepodepsané Windows x64 ZIP a MSI a experimentální Linux x86_64 `tar.gz` (Compatibility/OpenGL). Windows obsahuje Sentry s hlášením ve výchozím stavu vypnutým. Linuxový balíček Sentry vynechává, protože sestavovací skript SDK připravuje nativní knihovny jen pro Windows a Android.

### Vydání

Android APK, Windows MSI a ZIP, podepsané informace o aktualizaci obou platforem a kontrolní součty se publikují společně do veřejného [vlacky-releases](https://github.com/radimdvorak/vlacky-releases); zdrojový kód je ve veřejném repozitáři `radimdvorak/vlacky`.

Vydává se primárně z GitHubu workflow [Vydání](.github/workflows/release.yml). Spouští se ručně z `main` a podpisové klíče použije až po schválení nasazení. Nastavení a postup popisuje [work/release-actions.md](work/release-actions.md).

1. V [CHANGELOG.md](CHANGELOG.md) přesuň novinky z **Nevydáno** pod `## [x.y.z] – datum`.
2. Pročisti `README.md` a `PLAN.md` podle [AGENTS.md](AGENTS.md), commitni a pushni do `main`.
3. Spusť vydání a v běhu schval **Review deployments** → `release`:

```powershell
gh workflow run release.yml --repo radimdvorak/vlacky --ref main -f action=publish -f version=x.y.z
# nebo action=draft (vyzkoušet), po zkoušce action=publish-draft
```

Záložní místní vydání (bez Actions, nikdy souběžně s během v Actions):

```powershell
.\tools\release.ps1 -Version x.y.z            # místní sestavení obou platforem
.\tools\release.ps1 -Version x.y.z -Publish   # publikace, volitelně -Install pro tablet
```

Místní skript vyžaduje `gh`, `openssl` a předpoklady obou sestavení. Spustí Full, ověří Windows export, sestaví a podepíše APK a `latest.json`. Nejdřív vytvoří draft; zveřejní jej až po stažení a porovnání všech nahraných souborů pomocí SHA-256. Odmítne nečistý checkout, změnu commitu během běhu, nižší nebo existující verzi i chybějící novinky v changelogu. Poznámky bere z changelogu. Starší `tools/release-android.ps1` zůstává pro vydání pouze Androidu.

Výpis vydání obsahuje čas začátku, délku a výsledek jednotlivých kroků i celého běhu. U importů a exportů Godotu ukazuje také PID, limit čekání a čísla opakovaných pokusů; argumenty příkazů se do časování nevypisují.

Hra při aktualizaci ověřuje podpis manifestu, adresu, verzi, velikost a SHA-256 souboru; na Androidu navíc balíček a podpis APK. Instalaci potvrzuje systém Android nebo Windows Installer. MSI má v podepsaném manifestu vlastní údaje `windows.url`, `windows.size` a `windows.sha256`.

### Struktura

- `scripts/main.gd`: vstup, koordinace světa a ukládání.
- `scripts/world_state.gd`: společný stav a datové rozhraní pro různé pohledy ([popis](work/world-state.md)).
- `scripts/track*.gd`, `rail_*.gd`: koleje, napojování, mazání, výhybky a stavby.
- `scripts/train.gd`, `station.gd`, `cargo.gd`, `character_art.gd`: vlaky, stanice, náklad a cestující.
- `scripts/roads.gd`, `road_*.gd`: silnice, křižovatky, přejezdy a auta.
- `scripts/streams.gd`, `landscape*.gd`, `world_generator.gd`: voda, krajina a náhodný svět.
- `scripts/world_store.gd`, `history_state.gd`: ukládání s migrací a historie Zpět/Znovu.
- `scripts/toolbar.gd`, `zoom_control.gd`, `ui/icons.gd`: lišta, zoom a ikony ([Tabler Icons](https://tabler.io/icons), MIT; [návod k ikonám](assets/icons/README.md)).
- `scripts/soundscape.gd`, `sounds/`: hudba a zvuky ([původ zvuků](sounds/README.md)).
- `scripts/updates/`, `addons/android_updates/`, `tools/`: aktualizace, Android plugin a vydávací nástroje.

## Licence

Kód, grafika i hudba jsou pod licencí [MIT](LICENSE). Ikony [Tabler Icons](https://tabler.io/icons) mají vlastní licenci MIT ([`assets/icons/tabler/LICENSE`](assets/icons/tabler/LICENSE)); samostatný offline hvězdný katalog (`data/astronomy/hyg_stars.bin`, odvozený z HYG Database v4.1) je šířen pod licencí CC BY-SA 4.0 ([`data/astronomy/LICENSE`](data/astronomy/LICENSE)); mapa povrchu Měsíce pochází z NASA SVS CGI Moon Kit (volné dílo), Mléčná dráha z NASA SVS Deep Star Maps 2020 (volné dílo, data Gaia DR2: ESA/Gaia/DPAC) a výpočty poloh Měsíce, planet a Jupiterových měsíců vycházejí z Astronomy Engine (MIT); spojnice souhvězdí pocházejí ze Stellaria (CC BY-SA 4.0), ilustrace souhvězdí od Johana Meurise jsou pod Free Art License 1.3, textury planet pro dalekohled ze Solar System Scope (CC BY 4.0) a české hlasové názvy z hlasu Piper `cs_CZ-jirka-medium` (CC0, základ CC BY 4.0), viz [`data/astronomy/THIRD_PARTY_NOTICES.txt`](data/astronomy/THIRD_PARTY_NOTICES.txt); Sentry SDK se stahuje až při sestavení a řídí se svou licencí.

Code, graphics and music are released under the [MIT License](LICENSE); the standalone star catalog data file (`data/astronomy/hyg_stars.bin`, derived from HYG Database v4.1) is licensed under CC BY-SA 4.0 ([`data/astronomy/LICENSE`](data/astronomy/LICENSE)); the Moon surface map comes from NASA SVS CGI Moon Kit (public domain), the Milky Way texture from NASA SVS Deep Star Maps 2020 (public domain, Gaia DR2 data: ESA/Gaia/DPAC), the Moon, planet and Galilean moon ephemerides are ported from Astronomy Engine (MIT); constellation lines come from Stellarium (CC BY-SA 4.0), constellation art by Johan Meuris is under the Free Art License 1.3, telescope planet textures from Solar System Scope (CC BY 4.0) and Czech voice names from the Piper voice `cs_CZ-jirka-medium` (CC0, base model CC BY 4.0), see [`data/astronomy/THIRD_PARTY_NOTICES.txt`](data/astronomy/THIRD_PARTY_NOTICES.txt).
