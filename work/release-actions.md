# Vydávání z GitHub Actions

Workflow [Vydání](../.github/workflows/release.yml) dělá totéž co místní `tools/release.ps1 -Publish`, se stejnými klíči. Jiný klíč by rozbil aktualizace na zařízeních, proto se klíče negenerují, jen přenesou.

## Jak to běží

1. **Kontrola verze** (jen `main`): formát, část v `CHANGELOG.md`, prázdné Nevydáno, vyšší než všechna vydání.
2. **Testy** (`tests.yml`).
3. **Sestavení bez klíčů:** Windows ZIP a MSI s testem instalátoru; Android APK nepodepsané. Gradle, Maven a pluginy běží jen tady.
4. **Podepsat a publikovat:** jediný job s prostředím `release`, spustí se až po schválení. `apksigner` APK podepíše a porovná otisk certifikátu s dosavadním (konstanta v `tools/release-ci.ps1`), `openssl` podepíše `latest.json` a ověří ho proti `updates/release_public.pem`, soubory se nahrají do draftu, stáhnou zpět, porovnají a teprve potom případně zveřejní.

Pull request, který mění sestavení nebo vydávání, projde stejnými kroky 1–3 a místo kroku 4 zkouškou s jednorázovými klíči (`tools/test-release.ps1`). Nic se nepublikuje.

Klíče jsou v prostředí proměnných jen v kroku podpisu; skript je zapíše do dočasné složky mimo repozitář a po použití ji smaže. Token pro publikaci dostane až poslední krok.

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

`android-common.ps1` zapne v okně přísný režim; po vložení okno zavřete. Záloha složky `signing` zůstává nutná: ze secrets se hodnoty zpět přečíst nedají.

## Vydání (i z telefonu)

1. Na `main` musí být `CHANGELOG.md` s částí `## [x.y.z] – datum`, prázdné Nevydáno a pročištěné `README.md` a `PLAN.md` ([AGENTS.md](../AGENTS.md)). Drobnou úpravu lze udělat i v editoru na github.com.
2. V prohlížeči: repozitář → **Actions** → **Vydání** → **Run workflow** → větev `main`, verze. **Jen draft** je zapnuté.
3. Po sestavení přijde žádost o schválení: v běhu **Review deployments** → `release` → **Approve and deploy**. Schválit lze i z upozornění v aplikaci GitHub. Před schválením zkontrolujte, že běh je z `main` a z commitu, který čekáte.
4. S draftem: [vlacky-releases → Releases](https://github.com/radimdvorak/vlacky-releases/releases) → draft → zkontrolovat sedm souborů a poznámky → tužka → **Publish release** (jako *latest*). Bez draftu se vydání po ověření zveřejní samo.

Po selhání v posledním jobu může zůstat draft. Smažte ho (nebo zveřejněte, pokud je úplný) a spusťte workflow znovu; s draftem stejné verze se zastaví. Neschválený starý běh zrušte, jinak další čeká za ním. Nevydávejte současně místně i z Actions.

Doporučené první použití: vydat nejbližší verzi jako draft, stáhnout APK a nainstalovat ho přes stávající hru na jednom zařízení, teprve potom zveřejnit.

## Co hlídat

- Kdo může zapisovat do `main`, může po schválení pracovat s klíči: před schválením se podívejte na commit; na účtu mějte dvoufázové ověření a zvažte ochranu větve `main`.
- Přihlášené `gh` na PC (i pro AI agenty v něm) má práva vlastníka: umí spustit workflow i schválit nasazení. V prostředí `release` lze vypnout *Allow administrators to bypass configured protection rules*.
- Akce jsou připnuté na SHA. Godot, šablony, knihovna Godotu, distribuce Gradle a Sentry SDK se ověřují hashem; Maven závislosti Gradle buildu a nástroje předinstalované na runneru (Android SDK, JDK, openssl, gh) ne.
- Při změně verze Godotu upravte v `release.yml` všechny hashe, v `build.yml` a `tests.yml` jejich vlastní.

## Při úniku

Nejdřív zastavit přístup (zrušit token, smazat secret `gh secret delete NÁZEV --env release`), zrušit čekající běhy, projít historii běhů, commitů a vydání. Potom podle toho, co uniklo:

- **`RELEASES_TOKEN`:** token ihned zrušit a vytvořit nový. Zkontrolovat všechna vydání a soubory ve `vlacky-releases`; cizí smazat a poslední porovnat se `SHA256SUMS.txt` a `latest.json.sig`. Bez podpisových klíčů hra podvrženou aktualizaci nepřijme, ruční stažení z webu ale chráněné není.
- **Keystore a heslo:** útočník umí podepsat APK, které se nainstaluje přes hru. Doručit ho musí jinudy nebo se zapisovacím přístupem k vydáním (a pro aktualizaci ze hry i klíčem manifestu). Heslo samotné změnit nepomůže, uniklá kopie zůstává platná. Výměna certifikátu je náročná: rotace přes APK Signature Scheme v3 funguje až od Androidu 9, kontrolu podpisu v `tools/android-plugin/UpdatePlugin.java` by bylo nutné upravit a na starším Androidu zbývá nová instalace (bez uloženého světa, pokud se nepřenese). Nevydávejte nic dalšího, dokud není postup promyšlený.
- **Klíč manifestu:** sám nestačí, útočník potřebuje i zápis do `vlacky-releases`. Vygenerovat nový pár a vydat přechodnou verzi s podpisem **starým** klíčem a **novým** `updates/release_public.pem` v balíčku; to vyžaduje jednorázovou úpravu, protože vydávací skripty ověřují podpis proti stejnému souboru. Zařízení, která přechodnou verzi přeskočí, aktualizujte ručně.
- Po výměně klíče upravit secrets, místní zálohu a případně otisk certifikátu v `tools/release-ci.ps1`.
