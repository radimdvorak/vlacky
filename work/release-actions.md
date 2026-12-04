# Vydávání z GitHub Actions

Workflow [Vydání](../.github/workflows/release.yml) dělá totéž co místní `tools/release.ps1 -Publish`, se stejnými klíči. Jiný klíč by rozbil aktualizace na zařízeních, proto se klíče negenerují, jen přenesou.

## Jak to běží

1. **Kontrola verze** (jen `main`): formát, část v `CHANGELOG.md`, prázdné Nevydáno, vyšší než všechna vydání.
2. **Testy** (`tests.yml`).
3. **Sestavení bez klíčů:** Windows ZIP a MSI s testem instalátoru; Android APK nepodepsané, s Maven závislostmi ověřenými podle `tools/gradle-verification-metadata.xml`. Gradle, Maven a pluginy běží jen tady. Každý build job předá ID svého artefaktu a SHA-256 souborů jako své výstupy.
4. **Podepsat a publikovat:** jediný job, který dostane klíče; má prostředí `release` a spustí se až po schválení. Artefakty stáhne podle ID a před podpisem porovná jejich SHA-256 s výstupy build jobů. `apksigner` APK podepíše a porovná otisk certifikátu s dosavadním (konstanta v `tools/release-ci.ps1`), `openssl` podepíše `latest.json` a ověří ho proti `updates/release_public.pem`, soubory se nahrají do draftu, stáhnou zpět, porovnají a teprve potom případně zveřejní (viz [Zveřejnění a latest](#zveřejnění-a-latest)).

Pull request, který mění sestavení nebo vydávání, projde stejnými kroky 1–3 a místo kroku 4 zkouškou s jednorázovými klíči (`tools/test-release.ps1`). Nic se nepublikuje.

Klíče jsou v prostředí proměnných jen v kroku podpisu; skript je zapíše do dočasné složky mimo repozitář a po použití ji smaže. Token pro publikaci dostane až poslední krok.

`latest.json` obsahuje i velikost a SHA-256 ZIP (`windows_zip`) a zdrojový commit (`source_commit`). Hra tato pole nečte; díky nim lze draft později ověřit celý proti podpisu.

## Jednorázové nastavení

Prostředí `release` (schvaluje vlastník, jen větev `main`) už existuje.

### Token pro vydávací repozitář

GitHub → Settings → Developer settings → Personal access tokens → **Fine-grained tokens** → Generate new token:

- Repository access: **Only select repositories** → `radimdvorak/vlacky-releases`
- Repository permissions: **Contents: Read and write** (nic dalšího; Metadata se přidá samo)
- Expiration: raději s koncem platnosti (např. rok) a poznámkou do kalendáře

### Vložení secrets

Na PC s klíči, v kořeni repozitáře, ve Windows PowerShellu. Hodnoty se nikam nevypíšou ani neuloží do dalšího souboru.

```powershell
$repo = 'radimdvorak/vlacky'
$signing = "$env:LOCALAPPDATA\Vlacky\signing"

# Klíč manifestu přímo ze souboru
cmd /c "gh secret set FEED_PRIVATE_KEY --env release --repo $repo < `"$signing\feed.private.pem`""

# Keystore jako base64, jen rourou
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$signing\release.keystore")) | gh secret set ANDROID_KEYSTORE_BASE64 --env release --repo $repo

# Heslo: v credentials.xml je chráněné DPAPI, rozšifruje ho jen tento účet Windows
. .\tools\android-common.ps1
Get-PlainPassword (Import-Clixml "$signing\credentials.xml").Password | gh secret set ANDROID_KEYSTORE_PASSWORD --env release --repo $repo

# Token: gh se zeptá a psaní nezobrazí
gh secret set RELEASES_TOKEN --env release --repo $repo

gh secret list --env release --repo $repo   # čtyři názvy, bez hodnot
```

Heslo vygeneroval `tools/android-signing.ps1` jako 64 znaků `0–9A–F` a v tomto tvaru se přenáší. Roura PowerShellu k němu přidá konec řádku; workflow proto okraje hodnot ořezává. Ručně změněné heslo s mezerami na okrajích nebo se znaky mimo ASCII by takto nešlo přenést.

`android-common.ps1` zapne v okně přísný režim; po vložení okno zavřete. Záloha složky `signing` zůstává nutná: ze secrets se hodnoty zpět přečíst nedají.

## Vydání (i z telefonu)

1. Na `main` musí být `CHANGELOG.md` s částí `## [x.y.z] – datum`, prázdné Nevydáno a pročištěné `README.md` a `PLAN.md` ([AGENTS.md](../AGENTS.md)). Drobnou úpravu lze udělat i v editoru na github.com.
2. V prohlížeči: repozitář → **Actions** → **Vydání** → **Run workflow** → větev `main`, **action** `publish` (sestaví a po jednom schválení rovnou zveřejní) nebo `draft` (jen draft k vyzkoušení na zařízení). Pole **version** lze nechat prázdné (vezme nejnovější verzi z `CHANGELOG.md`).
3. Po sestavení přijde žádost o schválení: v běhu **Review deployments** → `release` → **Approve and deploy**. Schválit lze i z upozornění v aplikaci GitHub. Před schválením zkontrolujte, že běh je z `main` a z commitu, který čekáte.
4. Při volbě `publish` se vydání po podpisu a zpětném ověření všech 7 souborů samo zveřejní jako *latest*. Při volbě `draft` si ho prohlédněte na [vlacky-releases → Releases](https://github.com/radimdvorak/vlacky-releases/releases), vyzkoušejte APK a zveřejněte ho **ne tlačítkem Publish release**, ale znovu přes **Run workflow** → **action** `publish-draft` (verze opět může zůstat prázdná) a schvalte.

### Dokončení draftu

Akce `publish-draft` nic nesestavuje a podpisové klíče nepotřebuje, jen `RELEASES_TOKEN`. Zveřejní draft jako *latest* pouze tehdy, když zároveň:

- pro verzi existuje právě jeden draft a žádné zveřejněné vydání s tímto tagem,
- verze je vyšší než všechna zveřejněná vydání (ověří se před stažením i těsně před zveřejněním),
- draft má právě sedm souborů vydání,
- podpis `latest.json` sedí proti `updates/release_public.pem` na `main`,
- APK, MSI, ZIP a `source-commit.txt` odpovídají podepsanému manifestu a `SHA256SUMS.txt` přesně těmto souborům,
- draft se během ověřování nezměnil: těsně před zveřejněním má stejnou dvojici název–ID u všech souborů a SHA-256, které o nich hlásí GitHub, odpovídají staženým a ověřeným.

Ruční zveřejnění na GitHubu nic z toho nehlídá a u starého zapomenutého draftu by mohlo vrátit *latest* na starší verzi.

### Zveřejnění a latest

**Pravidlo: v jednu chvíli jen jeden vydavatel** (Actions, místní `release.ps1`, nebo web GitHubu). Platí i pro úpravy: dokud publikace běží, draft neupravujte, nenahrávejte ani nemažte jeho soubory a neměňte jiná vydání, ani ručně, ani z druhého místa. Concurrency skupina workflow řadí za sebe jen běhy Actions.

Workflow i `release.ps1` těsně před zveřejněním znovu zkontrolují, že není zveřejněná stejná nebo vyšší verze a že soubory draftu jsou ty ověřené, a zveřejní ho podle ID. Potom jen přečtou, zda je *latest* nejvyšší zveřejněná verze; **nic samy neopravují**, protože druhý zápis by mohl *latest* sám vrátit zpět. Při nesouladu běh skončí chybou začínající „vX.Y.Z už je zveřejněná“.

Postup po takové chybě:

1. Tutéž verzi znovu nevydávejte, je venku.
2. Počkejte, až doběhne případné druhé vydávání, a na [Releases](https://github.com/radimdvorak/vlacky-releases/releases) zjistěte nejvyšší zveřejněnou verzi a které vydání je *latest*.
3. Pokud *latest* není na nejvyšší verzi, nastavte ho (na webu: upravit to vydání → *Set as the latest release*):

```powershell
gh release edit vNEJVYŠŠÍ --repo radimdvorak/vlacky-releases --latest
```

4. Zkontrolujte, že soubory vydání odpovídají jeho `SHA256SUMS.txt`.

Zbývající riziko: GitHub neumí zveřejnit podmíněně. Při porušení pravidla se může mezi poslední kontrolou a zveřejněním změnit draft nebo vyjít jiná verze, a *latest* pak zůstane na starší, dokud ho ručně neopravíte. Totéž platí, když se běh přeruší před kontrolou nebo se starší draft zveřejní tlačítkem na webu. Nainstalované hry se tím nevrátí zpět (nabízejí jen vyšší verzi), ale novější aktualizaci nedostanou a nové stažení bude starší. Po neobvyklém vydání proto *latest* zkontrolujte.

Po selhání v posledním jobu může zůstat draft. Když je nahraný celý, dokončete ho přes `publish-draft`; jinak ho smažte a spusťte `publish` nebo `draft` znovu (s draftem stejné verze se zastaví). Draft starší než poslední vydání jen smažte. Neschválený starý běh zrušte, jinak další čeká za ním.

Pro běžné opravy stačí jednokrokové `publish` (jedno schválení v GitHubu); pro větší verze, které chcete nejdřív zkusit na tabletu, použijte `draft` a po zkoušce `publish-draft`.

## Vydání přes agenta

Agent dělá všechno kromě rozhodnutí uživatele: **schválení nasazení v GitHubu** (u jednokrokového `publish` jedno schválení; u `draft` schválení draftu a pak pokyn + schválení `publish-draft`). Zadání *„Vydej novou verzi jako draft“* neznamená souhlas se zveřejněním.

| Krok | Kdo |
|---|---|
| 1. Navrhne verzi a novinky z `Nevydáno`, pročistí `README.md` a `PLAN.md` ([AGENTS.md](../AGENTS.md)) | agent, uživatel potvrdí text a režim (`publish` / `draft`) |
| 2. Commitne, pushne a spustí `publish` nebo `draft` | agent |
| 3. Zkontroluje commit a schválí běh | **uživatel** (stačí telefon) |
| 4. U `draft`: ověří draft (viz níže) a případně nainstaluje APK přes `adb` | agent / uživatel |
| 5. U `draft`: na výslovný pokyn „zveřejni“ spustí `publish-draft`, uživatel schválí | agent + **uživatel** |
| 6. Ověří `latest` a uklidí `PLAN.md` | agent |

```powershell
# jednokrokové vydání (1 schválení v GitHubu; verzi vezme z CHANGELOG.md)
gh workflow run release.yml --repo radimdvorak/vlacky --ref main -f action=publish
# nebo nejdřív jen draft (pro vyzkoušení APK před zveřejněním)
gh workflow run release.yml --repo radimdvorak/vlacky --ref main -f action=draft -f version=x.y.z
gh run list --repo radimdvorak/vlacky --workflow release.yml --limit 1
# po zkoušce draftu a pokynu uživatele
gh workflow run release.yml --repo radimdvorak/vlacky --ref main -f action=publish-draft
gh api repos/radimdvorak/vlacky-releases/releases/latest --jq .tag_name
```

**Agent běhy neschvaluje**, ani když mu to přihlášené `gh` technicky dovolí, a draft nezveřejňuje jinak než přes `publish-draft`. Čekající běh oznámí uživateli s odkazem a commitem. Stav `waiting` znamená, že se ještě nic nepodepsalo a draft neexistuje.

### Ověření draftu

Soubory stáhnout do nové dočasné složky mimo repozitář (`gh release download vx.y.z --repo radimdvorak/vlacky-releases --dir <složka>`) a po ověření složku smazat:

- draft má sedm souborů a `latest` je dál předchozí verze,
- `latest.json.sig` je **base64 text**: před `openssl dgst -sha256 -verify updates/release_public.pem` ho dekódovat (384 bajtů), jinak ověření selže i u správného vydání,
- soubory odpovídají `SHA256SUMS.txt` a `source-commit.txt` očekávanému commitu na `main`,
- `apksigner verify --print-certs` ukazuje otisk z `tools/release-ci.ps1` a `aapt dump badging` správnou verzi,
- `latest.json` číst jako UTF-8; poznámky odpovídají `CHANGELOG.md`.

Instalace: `adb install -r <apk>`. Při chybě hru **neodinstalovávat**, přišlo by se o uložený svět.

## Co hlídat

- Kdo může zapisovat do `main`, může po schválení pracovat s klíči: před schválením se podívejte na commit; na účtu mějte dvoufázové ověření a zvažte ochranu větve `main`.
- Přihlášené `gh` na PC (i pro AI agenty v něm) má práva vlastníka: umí spustit workflow i schválit nasazení. V prostředí `release` lze vypnout *Allow administrators to bypass configured protection rules*.
- **Přijaté zbytkové riziko:** podpisový job podepíše to, co sestavily build joby. Otisky v jejich výstupech chrání před záměnou souboru mezi joby, ne před kompromitovaným sestavením samotným, to by dostalo produkční podpis. Schvalovatel proto před schválením kontroluje commit.
- Akce jsou připnuté na SHA. Godot, šablony, knihovna Godotu, distribuce Gradle, Sentry SDK a Maven závislosti APK se ověřují hashem. Neověřuje se, co je předinstalované na runneru nebo si Android Gradle plugin doinstaluje přes Android SDK (SDK, build-tools, JDK, openssl, gh).
- Při změně verze Godotu upravte v `release.yml` všechny hashe, v `build.yml`, `tests.yml` a `nightly.yml` jejich vlastní.
- Po změně verze Godotu, Sentry SDK nebo jiné Android závislosti spusťte `tools/gradle-verification.ps1` (několik minut, stahuje vše znovu), zkontrolujte rozdíl v `tools/gradle-verification-metadata.xml` a commitněte ho. Jinak sestavení APK v Actions skončí na `Dependency verification failed`; stejná hláška bez vaší změny znamená, že se stažený soubor liší od dřívějšího, a je potřeba zjistit proč. Místní podepsané i ladicí sestavení tento soubor nepoužívá.

## Při úniku

Nejdřív zastavit přístup (zrušit token, smazat secret `gh secret delete NÁZEV --env release`), zrušit čekající běhy, projít historii běhů, commitů a vydání. Potom podle toho, co uniklo:

- **`RELEASES_TOKEN`:** token ihned zrušit a vytvořit nový. Zkontrolovat všechna vydání a soubory ve `vlacky-releases`; cizí smazat a poslední porovnat se `SHA256SUMS.txt` a `latest.json.sig`. Bez podpisových klíčů hra podvrženou aktualizaci nepřijme, ruční stažení z webu ale chráněné není.
- **Keystore a heslo:** útočník umí podepsat APK, které se nainstaluje přes hru. Doručit ho musí jinudy nebo se zapisovacím přístupem k vydáním (a pro aktualizaci ze hry i klíčem manifestu). Heslo samotné změnit nepomůže, uniklá kopie zůstává platná. Výměna certifikátu je náročná: rotace přes APK Signature Scheme v3 funguje až od Androidu 9, kontrolu podpisu v `tools/android-plugin/UpdatePlugin.java` by bylo nutné upravit a na starším Androidu zbývá nová instalace (bez uloženého světa, pokud se nepřenese). Nevydávejte nic dalšího, dokud není postup promyšlený.
- **Klíč manifestu:** sám nestačí, útočník potřebuje i zápis do `vlacky-releases`. Vygenerovat nový pár a vydat přechodnou verzi s podpisem **starým** klíčem a **novým** `updates/release_public.pem` v balíčku; to vyžaduje jednorázovou úpravu, protože vydávací skripty ověřují podpis proti stejnému souboru. Zařízení, která přechodnou verzi přeskočí, aktualizujte ručně.
- Po výměně klíče upravit secrets, místní zálohu a případně otisk certifikátu v `tools/release-ci.ps1`.
