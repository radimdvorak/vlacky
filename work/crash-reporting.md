# Hlášení chyb přes Sentry

První implementace používá oficiální Sentry Godot SDK 2.5.0 (`96bfb46`). Android exportuje přes Gradle také experiment a diagnostické APK. SDK se samo neinicializuje: hra nejprve ověří konfiguraci a uložený souhlas dospělého. Regresní testy a neukládající světy sběr nezapínají; ruční tabletový 3D experiment má vlastní výslovně povolené napojení v odděleném benchmark balíčku.

## Nastavení projektu

Aktuální projekt je [`radim-dvorak/vlacky`](https://radim-dvorak.sentry.io/settings/projects/vlacky/), platforma Godot, přijímací adresa v regionu DE. Jeho veřejná DSN je v `diagnostics/sentry.json`; souhlas ve hře zůstává výchozí vypnutý. Na projektu je zapnuté odstraňování IP a pokročilé pravidlo `remove_user` pro `user.*` a `user.geo.*`. Automatika Seer je vypnutá.

1. Založit účet Sentry a Godot projekt Vláčky. Bezplatný tarif Developer pro začátek stačí.
2. V nastavení projektu zkopírovat Client Keys → DSN. Je to veřejná přijímací adresa, nikoli osobní token. Vybrat region ukládání dat a zkontrolovat serverové odstraňování IP adres a citlivých údajů.
3. DSN předat sestavení parametrem `-SentryDsn` nebo proměnnou `SENTRY_DSN`. Pro editor použít `tools/sentry-sdk.ps1 -Destination . -Dsn '<HTTPS DSN>'` a znovu importovat projekt. Tento příkaz přepíše `diagnostics/sentry.json`; samotný export mění jen svou dočasnou kopii projektu.
4. Ve hře povolit ☰ → Hlášení chyb. Souhlas je výchozí vypnutý a ukládá se do `user://crash-report-consent.json`, odděleně od světa. Bez souhlasu nebo DSN se SDK neinicializuje a nic neodesílá.
5. Vlastní e-mailové pravidlo se podle volby uživatele zatím nenastavuje; oprávnění `alerts:write` se nepřidává. Připojení Codexu/Clauda přes Sentry MCP je samostatné přihlášení vývojáře; do hry nepatří jeho přístupový token.

Sentry CLI 0.49.0 je na tomto PC přihlášené přes OAuth; přihlašovací údaje jsou mimo repozitář. Agent může reporty načítat přímo:

```powershell
npx --yes --package sentry@0.49.0 sentry issue list radim-dvorak/vlacky
npx --yes --package sentry@0.49.0 sentry event view radim-dvorak/vlacky '@latest'
```

Pro MCP klienta lze použít stejný přihlášený CLI proces jako stdio server: `npx --yes --package sentry@0.49.0 sentry mcp radim-dvorak/vlacky`. Přidání serveru do konkrétní aplikace je samostatný krok; v této relaci nebyl MCP konektor připojen. Založení projektu a čtení reportů bylo ověřeno přes CLI.

## Zkouška na telefonu bez připojeného tabletu

```powershell
$env:SENTRY_DSN = '<HTTPS DSN projektu>'
$apk = Join-Path $env:TEMP 'vlacky-crash-probe\Vlacky-crash-probe.apk'
.\tools\android.ps1 -CrashProbe -Output $apk
```

APK přenést do telefonu a nainstalovat ručně, nebo po ověření telefonu a balíčku `cz.vlacky.hra.crashprobe` použít `adb -s '<serial telefonu>' install -r $apk`. `tools/install-android.ps1` přijímá pouze běžnou hru. Diagnostický balíček má vlastní data a nikdy neotevírá ani neukládá běžné kolejiště. Nejde o vydání hry. Testovací tlačítka nejsou součástí běžného herního APK.

1. Nejdřív bez souhlasu ověřit, že odesílání není aktivní. V nastavení jej potom povolit.
2. Stisknout Odeslat testovací chybu a v Sentry najít odpovídající ID. ID samo nepotvrzuje doručení.
3. Stisknout Vyzkoušet nativní pád a potvrdit jej. Po skutečném ukončení aplikaci znovu otevřít, zkontrolovat report v Sentry a dostupný nativní stack trace.
4. Opakovat offline a připojit telefon až po dalším spuštění; ověřit uchování a následné doručení SDK. Při dalším spuštění se stejný pád nesmí objevit jako nová událost znovu.
5. Vypnout souhlas a ověřit, že další testovací zprávu aplikace odmítne. Samostatně ověřit běžné uspání a návrat bez falešného pádu.

Na tabletu lze stejnou diagnostickou aplikaci zkusit později. Benchmark při měření vždy ponechávat nainstalovaný přes `-KeepInstalled`; nová diagnostická aplikace je jiný balíček. Sentry projekt i souhlas musí být nastavené také pro běžnou hru a pro ruční 3D experiment, pokud se mají hlásit jejich pády.

## Rozsah a omezení

- SDK zachytává skriptové a nativní chyby a podle platformy také ANR. Žádná značka nečistého ukončení se automaticky nevydává za pád. Samostatná diagnostika systémového ukončení kvůli paměti ještě není implementovaná.
- Kontext světa se aktualizuje po 2 s, při vybraných akcích a při 3D zoomu nejvýše čtyřikrát za sekundu. Historie drží nejvýše 24 akcí. Sběr se souhlasem může mít režii; dopad na Androidu zbývá změřit.
- Přidává se verze hry/SDK/enginu, hardware, počty objektů, sezona, počasí, stav přípravy 3D a parametry kamery. Paměťové monitory Godotu nejsou plnou pamětí procesu ani důkazem OOM; některé monitory nejsou dostupné ve všech sestaveních.
- Logy, screenshoty, strom scény, zdrojové okolí a lokální proměnné GDScriptu se nepřikládají. Uložený svět se neserializuje do reportu. Nativní diagnostiku zpracovává SDK; na serveru je potřeba zachovat odstraňování citlivých údajů.
- SDK spravuje ukládání a opakované odesílání reportů. Při vypnutí se uzavře bez čekání na odeslání; už probíhající síťový požadavek nelze vzít zpět. Opětovné povolení může obnovit odesílání dříve zachované fronty SDK. Tento postup potřebuje ověření na zařízení.
- Seed v kontextu patří nové krajině vytvořené v aktuálním běhu. Neobnovuje pozdější úpravy dítěte a zatím se neukládá do schématu světa.

## Symboly a ověřování na PC

Pro každé testované/vydané sestavení uchovat přesnou verzi Godotu, typ šablony (debug/release), ABI a verzi Sentry SDK. Pro vydanou hru s Godotem 4.7.2 je dostupný oficiální archiv `Godot_native_debug_symbols.4.7.2.stable.template_release.android.zip`; pro SDK 2.5.0 existuje `sentry-godot-debug-symbols-2.5.0+96bfb46.zip`. Godot 4.7.2 samostatný archiv symbolů pro Android debug šablonu nenabízí: pro diagnostické APK je potřeba nejprve ověřit Build ID, případně získat symboly z odpovídající vlastní šablony. Symboly rozbalit a nahrát do příslušného projektu Sentry přes Debug Files. Před nahráním zkontrolovat Build ID vůči knihovnám APK; při vlastních šablonách použít symboly ze stejného sestavení. Do telefonu ani do veřejného APK symboly nepatří.

```powershell
.\tools\sentry-sdk.ps1 -Destination .
# Po importu projektu; SDK se při této kontrole neinicializuje ani nic neposílá:
& $env:GODOT_CONSOLE --headless --path . --script res://tools/check-crash-sdk.gd
.\tests\run.ps1 -Profile Full
```

Kontrola nativního API ověří skutečné načtení rozšíření a nastavení jeho objektů. Regresní kontroly souhlasu a omezení kontextu jsou součástí `world_input`; používají vlastní soubor v temp a náhradu SDK. Tyto kontroly nenahrazují přijetí nativního Android reportu v Sentry. Binární SDK, sestavení APK, logy a snímky vznikají v temp nebo v ignorovaném `addons/sentry/`.

Podklady: [Sentry Godot SDK](https://github.com/getsentry/sentry-godot), [symboly Godotu](https://docs.godotengine.org/en/stable/tutorials/platform/android/resolving_crashes_on_android.html), [Sentry MCP](https://mcp.sentry.dev/).

## Ověření 2026-11-11 bez Android zařízení

- Všechny regresní sady prošly. Při běhu Full přesáhl `advanced_play` výchozí limit 20 s; samostatný celý běh s limitem 60 s prošel za 24,43 s. Po poslední drobné úpravě zápisu souhlasu znovu prošel dotčený `world_input`.
- Na PC se skutečně načetlo nativní SDK 2.5.0 a kontrola jeho konfiguračního API prošla bez inicializace transportu. Nabídka i dialog byly zkontrolovány skutečným OpenGL renderem.
- Windows export vytvořil MSI/ZIP a prošel izolovanou kontrolou renderu, vstupu a jízdy vlaku. Diagnostické Android APK se sestavilo a prošlo ověřením podpisu; manifest obsahuje správný samostatný balíček a vypnutou automatickou inicializaci Sentry.
- Při úvodních kontrolách byla DSN prázdná; neověřovaly doručení do Sentry.

## Propojení Sentry 2026-11-11

- Založen Godot projekt `radim-dvorak/vlacky` a doplněna veřejná DSN. Odesílání syntetické CLI zprávy i její následné načtení fungují.
- Skutečná nativní inicializace a odeslání zprávy přes Godot SDK byly ověřeny v odděleném minimálním projektu s daty fyzicky v temp. Výsledek: [`VLACKY-4`](https://radim-dvorak.sentry.io/issues/160262739/), událost `b7a1fc0a2b87466e6e98638460169736`, backend `sentry.native.godot` 0.17.6. Dorazil technický kontext světa; nejsou přílohy, hodnoty IP ani geografická data. Úvodní syntetické CLI zprávy před promítnutím pravidel ještě měly odvozenou geolokaci; změna pravidel je zpětně nemaže.
- Diagnostické Android APK bylo znovu sestaveno s aktuální DSN; konfigurace byla ověřena i uvnitř výsledného balíčku.
- Vlastní e-mailové pravidlo není aktivní. Po přípravě náhledu a odmítnutí vytvoření kvůli chybějícímu `alerts:write` uživatel zvolil pokračovat bez vlastního pravidla. Přístup CLI se nerozšiřuje a další souhlas se nyní nevyžaduje. Výchozí pravidla Sentry zůstávají beze změny.
- Při úvodním propojení nebyl nativní Android pád ověřený; první skutečný report popisuje rozbor níže. Offline fronta, chování při uspání a režie na zařízení stále čekají na telefon nebo tablet. Při PC zprávě Sentry upozornilo na chybějící `debug_id` jednoho načteného modulu.

## Vydání 0.6.2

[Veřejné vydání](https://github.com/radimdvorak/vlacky-releases/releases/tag/v0.6.2) vzniklo z commitu `4c54acb`. Obsahuje běžnou hru pro Android a Windows; tlačítko pro úmyslný pád je pouze v odděleném diagnostickém APK. Odesílání zůstává výchozí vypnuté.

- Full prošel v čistém odděleném checkoutu (1 997 kontrol). Prošly také Windows render, vstup, instalace, aktualizace, odmítnutí starší verze, odinstalace testovací identity a zachování testovacích dat. Android APK i aktualizační manifest mají ověřené podpisy; nahrané artefakty skript znovu stáhl a porovnal SHA-256.
- Do Sentry bylo nahráno a serverem zpracováno šest souborů symbolů: Godot a libc++ pro Android arm64 release, Android rozšíření Sentry release a tři PDB knihoven Sentry/Crashpadu pro Windows x64. Nešlo o nahrání zdrojů hry. Godot Android archiv měl SHA-256 `4bc879f6ef3967dadd55d60382fe36cd79c700877280e5b410527a5ddcb72e49`, SDK archiv `8cc598193ea63837e9b1c2377a0ab8a30b47ee5d39aa6e25714079bf4e13fa4e`.
- Build ID byl porovnán přímo s výsledným APK: Godot `270121fef88100c19643517c328b5868e01d345c`, libc++ `ba615e4ff75bc2d8ba1eee93f983e02bc427c433`, Sentry `11223b21f37461b3bb9b1ec507a39a08fcc65503`. Windows Sentry DLL a PDB sdílejí Debug ID `bfb95da9-5705-4a53-ba39-ec07a78e07b3-1`; DLL/EXE knihoven Sentry v distribučním balíčku jsou shodné s ověřeným SDK.
- Ověřená shoda symbolů vydané hry nenahrazuje test nativního pádu na zařízení a nepotvrzuje symboly odlišné debug šablony diagnostického APK. U Windows tento krok ověřil symboly Sentry, nikoli celý engine Godotu.

## Skutečný pád PowerVR a přepínač stínů

[VLACKY-5](https://radim-dvorak.sentry.io/issues/160270924/), událost `bee24729795741f7433156dc2a9374ce` z 2026-11-11, pochází z běžné hry 0.6.2 na Moto G73 5G / Android 14 / PowerVR B-Series BXM-8-256, ovladač OpenGL ES 3.2 `1.15@6133110`. Poslední zaznamenané akce byly přepnutí do 3D krajiny a zoom. Report obsahuje skutečný nativní SIGSEGV s mechanismem `TombstoneMerged`; symbolikace rozlišuje `RasterizerSceneGLES3::_render_shadows`, `_render_shadow_pass`, `ShaderGLES3::_compile_specialization`, následně vendor `glCompileShader` a `GLSLCompileToUniflex` v `libufwriter.so`. Doručení i čitelnost stacku Android arm64 release jsou tím potvrzené.

Pád uvnitř kompilátoru ovladače odpovídá [hlášením Godotu pro MediaTek/PowerVR](https://github.com/godotengine/godot/issues/102413). Samotný report nedokazuje konkrétní chybný shaderový vzor ani ukončení pro nedostatek paměti. Pro srovnání verze 0.6.3 nabízí ☰ → **3D stíny: ano/ne**. Volba se zapisuje před změnou renderu do samostatného `user://graphics.cfg`, nevytváří ani nepřepisuje kolejiště a lze ji změnit v mapě před první přípravou 3D. Výchozí zůstává zapnuto. Report uvádí vybraný stav; po vzniku 3D skutečný stav světla, včetně diagnostických profilů.

Uživatel 2026-11-11 po zkoušce verze 0.6.3 na telefonu oznámil: „Bez stínů to nepadá.“ Výsledek spolu se stackem silně podporuje souvislost pádu s kompilací shaderu stínového průchodu v ovladači PowerVR. Vypnutí stínů je pro tento vyzkoušený scénář funkční obejití chyby; samotný ovladač tím opravený není. Delší hraní a zachování volby po restartu ještě nejsou uživatelem potvrzené. Při případném dalším pádu porovnat nový stack a stav stínů v reportu.

### Izolované srovnání stínových shaderů

`tools/shadow_probe.gd` se kopíruje pouze do samostatného APK **Vláčky – stíny**, balíček `cz.vlacky.hra.shadowprobe`. Používá release šablonu jako vydaná hra, stejné materiály, ortogonální stíny a produkční generátor stromů. Nekreslí ani neukládá běžné kolejiště; nemá automatické aktualizace. Běžné APK tento vstupní skript neobsahuje.

```powershell
$apk = Join-Path $env:TEMP 'vlacky-shadow-probe\Vlacky-shadow-probe.apk'
.\tools\android.ps1 -Release -ShadowProbe -Output $apk
```

Po připojení telefonu nejprve přes `adb devices -l` ověřit jeho model a autorizaci. Před `adb -s '<serial telefonu>' install -r $apk` zkontrolovat `aapt dump badging $apk`: přijmout pouze `cz.vlacky.hra.shadowprobe`. Instalovat přes existující diagnostickou aplikaci; nic neodinstalovávat. `tools/install-android.ps1` je určený výhradně pro běžnou hru a diagnostický balíček odmítne.

V samostatné aplikaci povolit hlášení chyb a postupně spouštět 1–4: kostka jako MeshInstance3D, totožná kostka jako MultiMesh, stromy jako jednotlivé MeshInstance3D a stejné stromy jako produkční MultiMesh. V obou lesních případech jde o 162 shodně rozmístěných stromů z 9 × 9 buněk; mění se pouze metoda kresby. Každý běh 20 sekund podle skutečného času otáčí a přibližuje kameru. Pro srovnání bez stínů se vrátit do nabídky, přepnout volbu a opakovat stejný případ. Úspěšný malý les nepotvrzuje stabilitu velkého kolejiště.

Před tvorbou 3D a pak každou sekundu se zapisuje ID případu, stav stínů, fáze a kamera do lokálního `user://shadow-probe-last.json` a při souhlasu do kontextu `shadow_probe` v Sentry. Poslední fáze zůstane zobrazena po restartu; aplikace zkoušku sama znovu nespouští. Pro připojený telefon zachytit logcat s řádky `SHADOW_PROBE`, nativní stack i případný nový Sentry report. Stav `render` po restartu znamená pouze nedokončenou zkoušku, sám o sobě nedokazuje pád.

Příprava na PC 2026-11-11: skutečný render všech čtyř scén, dokončení, vypnutí stínů a návrat do nabídky proběhly bez chyb; párové lesní scény mají 162 stejných stromů. Kontroly Android nástrojů prošly včetně odmítnutí neplatných kombinací ShadowProbe/Install/ostatní sondy. Sestavené release APK 0.6.3 má SHA-256 `dc6d1e4c4b6ab1d8113409dfb5c2b584e8e2fee82dec91d2768bb8a3a1bfa5d2`; ověřené jsou podpis, samostatný balíček, diagnostické příznaky a konfigurace Sentry. Všech pět nativních arm64 knihoven je binárně shodných s vydanou hrou 0.6.3, tedy také engine a jeho nahrané symboly. Na telefonu zatím nebylo nic instalováno ani spuštěno.

Na připojeném Moto G73 dne 2026-11-11 byla tato samostatná diagnostika nainstalována přes `install -r`. Zkouška `cube_mesh` se stíny skončila nativním SIGSEGV už při prvním snímku (poslední vzorek 0,015 s). Logcat ukázal `GLSLCompileToUniflex` v `libufwriter.so`; po restartu se doručil Sentry event `d9d5b648581d4f10765128de1e945386`. Jeho symbolikace opět obsahuje `_render_shadows`, `_render_shadow_pass` a `_compile_specialization`, kontext potvrzuje `cube_mesh` a `shadows: true`. Stejná kostka bez stínů dokončila celý běh 20,016 s. K reprodukci tedy nejsou nutné velká krajina ani MultiMesh; další tři původní případy se stíny zatím nebyly potřeba spouštět.

Pro další zúžení byly přidány případy `cube_scissor` a `forest_scissor`: objekty zůstávají plně neprůhledné, ale zapnuté alpha scissor s prahem 0,5 přiměje Godot použít vlastní stínový shader materiálu místo sdíleného shaderu pro neprůhledné objekty. Tuto větev rozlišuje [zdroj Godotu](https://github.com/godotengine/godot/blob/ed1daf0bf001b61586d9930840f2f1394092c079/drivers/gles3/rasterizer_scene_gles3.cpp). Na stejném telefonu `cube_scissor` dokončil běh 20,008 s a `forest_scissor` s 162 produkčními MultiMesh stromy 20,008 s; v obou případech byly stíny zapnuté a na skutečném snímku viditelné. Toto je ověřené obejití chyby pro malé diagnostické scény. Přesná chybná konstrukce shaderu v ovladači není určená; přenos do celé hry, velké kolejiště a výkon ještě nejsou ověřené. Render všech šesti variant na PC také prošel.

V diagnostice je zároveň opravené rušení dotyků dialogu hlášení emulovanou myší; otevření a zavření dialogu i následné spuštění případu byly ověřeny skutečnými dotyky přes ADB. Export ponechává ADB server běžet, aby nepřerušoval USB záznam. Poslední testované APK má SHA-256 `44bf8922d47916bed528f97f5202c612bd179739880c88185dab673e71ae6a7d`, zůstává nainstalované jako samostatný balíček. Běžná hra se během této zkoušky neaktualizovala ani nespouštěla.

### Přenos do společného rendereru

Oprava zařazená do 0.6.4 vybírá kompatibilitu automaticky podle Androidu, Compatibility/OpenGL a GPU BXM-8-256. Používá nulový práh ořezu, zachovává slučování i sdílené modely a stav zaznamenává do Sentry. Na Moto G73 prošla zátěžová scéna se zapnutými stíny v nadhledu, kabinách i při zoomování; kontrolní render na PC byl pixelově shodný s původní cestou. [Implementace, rozsah ověření a naměřená časování](powervr-shadows.md).
