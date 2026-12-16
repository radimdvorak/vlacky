# Nové objekty, CHANGELOG, vydání a úklid

Pravidla pro agenty jsou v [AGENTS.md](../../AGENTS.md). Tady je checklist a postup.

## A. Nový vizuální objekt (stavba, rostlina, vozidlo)

V odpovědi u každé položky uveď stav; chybějící prvek označ jako mezeru.

1. **Druh a katalog.** Přidej druh do sdílené konstanty, ne jako nový řetězec v dalších souborech. Dnes se druh staveb opakuje v ~11 souborech a ikony jsou klíčované řetězci (audit A7).
2. **2D kresba.** Stavba má `scripts/<název>_art.gd` (vzor `house_art.gd`, `playground_art.gd`, `garden_art.gd`). Barvy řídí `world._season` a vánoční stav (`christmas_active()`). Zima má sněhovou variantu: barvy, čepici, bílý plot.
3. **Rostliny.** Jarní a podzimní barvy musí být shodné ve 2D i 3D. Ve 2D je bereš z paletové tabulky podle `world._season`, ve 3D z `_foliage()` v `scripts/view3d/scenery.gd`. Stavby bez rostlin mají zatím jen zimní variantu (domky, zastávka, depo).
4. **3D model a LOD.** Stromy a keře používají sdílené skupiny `model_lod.add_grove` se třemi úrovněmi (`scripts/view3d/model_lod.gd`). Auta a vagony používají sdílené modely s LOD. Drobnosti (čáry, květiny, tráva) mají `distance_detail`, aby se od dané vzdálenosti skryly. Stavby jsou jedna sloučená síť bez vlastního LOD. Rostliny a vozidla nedělej jako ruční kvádry nebo válce.
5. **Dynamický stav.** Hodnoty měnící se za běhu (vrata, závory) nepatří do podpisu přestavby 3D. Přenášej je živou hodnotou, jako `barrier`.
6. **Render.** Vyrenderuj všechna čtyři období ve 2D i 3D skutečným renderem. Vhodný je capture skript v `tools/*_capture.gd`, který umí roční období (např. `tools/trunk_capture.gd`). Ověř, že 3D render nastavuje `view.model_lod_enabled = true`, jinak neodpovídá hře. Výstupy ulož do `%TEMP%\vlacky-*` a výsledek ukaž. Vzhled posoudí uživatel.

## B. CHANGELOG a vydání

- Hráčem viditelné změny zapisuj do `CHANGELOG.md` do části `## [Nevydáno]`: krátce, česky, z pohledu hráče. Interní nástroje a testy tam nepatří.
- Každá verze začíná shrnutím do **140 znaků** (hra ho ukáže v nabídce aktualizace). Celá část verze má nejvýše **2000 znaků** (poznámky vydání na GitHubu).
- Vydání a publikaci spouštěj jen na výslovný pokyn uživatele. Pokyn „vydej“ určuje i režim: `publish` (rovnou zveřejnit), nebo `draft` (nejdřív vyzkoušet). Není-li řečeno, navrhni a nech potvrdit.
- **Primární cesta je GitHub Actions** (workflow [Vydání](../../.github/workflows/release.yml)). Sestavuje na čistém runneru a podpisové klíče dostane až po schválení uživatelem. Neblokuje lokální PC ani probíhající měření. Podrobnosti, secrets a obnova po selhání: [work/release-actions.md](../../work/release-actions.md).
- Postup vydání verze `x.y.z`:
  1. Přesuň obsah `Nevydáno` pod `## [x.y.z] – RRRR-MM-DD` (s krátkým shrnutím) a část `Nevydáno` ponech prázdnou. Bez toho workflow i `release.ps1` vydání odmítnou.
  2. Pročisti `README.md`: ověř, že stručně odpovídá vydané hře; slouč rozrostlé části a odstraň zastaralé informace. U opravné verze (patch) obvykle není co měnit.
  3. Pročisti `PLAN.md`: odstraň hotové a neplatné body, ponech jen připravované věci.
  4. Commitni a pushni do `main`. Workflow běží jen z `main` a vezme commit, na kterém `main` právě je.
  5. Spusť workflow:
     ```powershell
     gh workflow run release.yml --repo radimdvorak/vlacky --ref main -f action=publish -f version=x.y.z
     # nebo -f action=draft; po vyzkoušení a pokynu „zveřejni“ -f action=publish-draft
     gh run list --workflow=release.yml -L 1    # ID běhu
     ```
  6. **Řekni uživateli, že běh čeká na jeho schválení:** v běhu **Review deployments** → `release` → **Approve and deploy** (jde i z aplikace GitHub na telefonu). Schválení agent nikdy neprovádí sám. Uveď ID běhu a commit, ať může zkontrolovat, co schvaluje.
  7. Hlídej běh na pozadí (`gh run watch <id> --exit-status`). Po doběhnutí ověř `gh release view vX.Y.Z --repo radimdvorak/vlacky-releases`: tag, ne draft (u `publish`), 7 souborů a vydání je *latest*.
- **Jeden vydavatel najednou.** Actions, místní `release.ps1` a web GitHubu nikdy nespouštěj souběžně pro stejnou verzi. Když místní běh přerušíš, ověř, že nevznikl tag ani draft, a teprve pak spusť workflow.
- **Záložní cesta – místní `tools/release.ps1 -Version x.y.z -Publish`:** jen když Actions nejsou k dispozici, nebo když to uživatel výslovně chce. Vyžaduje čistý checkout (kontroluje `git status`), `gh`, `openssl`, Android SDK a klíče na tomto PC. Spouští Full a obě sestavení lokálně (desítky minut zátěže). Starší `tools/release-android.ps1` slouží jen pro vydání pouze Androidu.
- Společné vydání obsahuje Android APK s podepsaným manifestem, Windows x64 MSI a ZIP a kontrolní součty. Publikuje se do veřejného repozitáře `radimdvorak/vlacky-releases`.

### Automatické ověření draftu

`tools/verify-release-draft.ps1 -Version x.y.z` ověří GitHub release draft jen read-only operacemi (`gh api` GET a `gh release download` do nového prázdného `%TEMP%\vlacky-release-verify-*`; složku po ověření smaže). Nikdy nic nevytváří, neupravuje, nenahrává, nemaže ani nezveřejňuje a nemaže tagy. Kontroluje: právě jeden release s tagem `vX.Y.Z`, že je draft (publikovaný release odmítne), přesný seznam sedmi souborů včetně chybějících i neočekávaných položek, shodu verze v tagu, názvu, názvech souborů, `CHANGELOG.md`, `latest.json` a APK badging, `SHA256SUMS.txt` proti staženým souborům, podpis `latest.json.sig` proti `updates/release_public.pem`, APK podpis v2 a SHA-256 certifikátu proti `$publishedCertificate` v `tools/release-ci.ps1` (lze přepsat `-ExpectedCertificateSha256` nebo `-CertificateFingerprintFile`; bez známého otisku je výsledek `UNVERIFIED`, nikdy PASS), zdrojový commit (`source-commit.txt`, patička těla, `latest.json`) na `origin/main` a vztah `target_commitish`/tagu v release repozitáři, poznámky těla proti sekci CHANGELOG včetně limitů 140/2000 znaků a CI výsledky zdrojového commitu (viz níže). Každá kontrola se vypíše jako `PASS`, `FAIL` nebo `UNVERIFIED` s konkrétním důvodem; poslední řádek je `RESULT: PASS|FAIL|INCOMPLETE` a exit kód 0/1/2 (UNVERIFIED se nikdy nepočítá jako PASS). `-AllowPublished` je jen read-only diagnostika publikovaného vydání, výslovně označená „NOT a draft verification“; kontrola draftu zůstává FAIL a exit kód je nenulový.

CI (`ci-results`) pro přesný zdrojový SHA čte všechny stránky (`--paginate --slurp`) a `PASS` dá jen když:

- existuje úspěšný běh `release.yml` spuštěný `workflow_dispatch` a v jobech právě jeho posledního pokusu (`actions/runs/{id}/attempts/{n}/jobs`, stránkovaně) jsou úspěšné `Podepsat a publikovat` (vytváří draft; samotný běh `publish-draft` ho přeskočí), `Testy / Hra (Godot, Windows)` a `Testy / Upload worker (Ubuntu)`; stejnojmenné kontroly jiných běhů se nepočítají a joby z různých běhů se neskládají;
- žádný běh ani job tohoto commitu (i z `build.yml` nebo `nightly.yml`) neselhal a nečeká.

Selhání nebo čekání je `FAIL`; chybějící povinný důkaz, chybějící `total_count` nebo méně položek než `total_count` je `UNVERIFIED`. Draft z místního `tools/release.ps1` proto nemá CI `PASS`. Po přejmenování jobů uprav `Get-ReleaseVerifyRequiredCi` (test to hlídá).

`CHANGELOG.md`, `updates/release.json`, `project.godot`, `export_presets.cfg` a `updates/release_public.pem` se čtou jen přes `git show` ze zdrojového commitu; pokud tam nejdou přečíst (nejdřív `git fetch`), jsou dotčené kontroly `UNVERIFIED`, pracovní kopie se nepoužije. Očekávaný otisk certifikátu se naopak bere z lokálního `release-ci.ps1` nebo parametru.

Poznámky: `project.godot`, `updates/release.json` a `export_presets.cfg` mají v repu výchozí verze, které build skripty při staged sestavení přepisují na vydávanou verzi; nástroj proto ověřuje jejich repository/package metadata a verzi vydání kontroluje v APK badging a `latest.json` (detail kontroly vypíše výchozí hodnoty). Release repozitář `vlacky-releases` je oddělený od zdrojového: jeho tag `vX.Y.Z` ukazuje na commit release repozitáře (`target_commitish`), zatímco zdrojový commit se ověřuje v `source-commit.txt`, `latest.json`, těle vydání a na `origin/main`. Offline testy `tools/test-verify-release-draft.ps1` (fixtures se stubovaným `gh`/`apksigner`/`aapt`/`openssl`, negativní scénáře) jsou zařazené v release workflow mezi testy nástrojů.

## C. Úklid dočasných souborů a worktree

### Temp (`%TEMP%\vlacky-*`)

- Logy, screenshoty, exporty, APK a klony patří do `vlacky-*`. Každý běh `tests/run.ps1` má vlastní složku `vlacky-tests-<guid>`.
- Před úklidem a po něm zapiš volné místo na disku, aby byl přínos vidět.
- Maž jen výstupy vlastní práce. Nesahej na položky mladší **30 minut** a na nic, co používá jiné běžící vlákno nebo agent: jeho worktree, APK pro `-ReuseInstalled`, rozběhnuté měření.
- **Vždy ponech** sdílené cache `vlacky-godot-<verze>`, `vlacky-android-setup`, `vlacky-sentry-sdk` a poslední znovupoužitelné APK z `main` (`vlacky-tablet-3d-*`).
- **Než smažeš složku s měřením**, zkopíruj JSON výsledků a provenienci potřebnou pro závěry do verzovaného `work/...` přes `tools/preserve-measurement.ps1 -Source <složka běhu> -Destination <work/...>` (kopíruje jen top-level `*.json`, existující odlišný soubor odmítne přepsat a nic nemaže), nebo složku výslovně označ jako jednorázovou příkazem `tools/preserve-measurement.ps1 -Source <složka běhu> -MarkDisposable` (vytvoří `DISPOSABLE.txt`). Bez jednoho z těchto kroků se `%TEMP%\vlacky-*` s výsledky nemaže; samotný úklid ani tento helper nemažou nic, co je pro závěry potřeba.
- `vlacky-releases` a `vlacky-svety` (odeslané světy) maž jen na výslovný pokyn.
- Skutečný uložený svět (`user://`) a hlavní checkout se nemažou nikdy.
- Dočasné klony obsahují `.git` objekty jen pro čtení. Maž je přes `Remove-Item -Recurse -Force`. Pokud to selže, použij Python s obsluhou chyby, která zruší atribut jen pro čtení, a zkus to znovu.

### Worktree

- Worktree neodstraňuj smazáním adresáře. Použij `git worktree remove <cesta>` a potom `git worktree prune`.
- Odstraň jen worktree, který je čistý (`git status`), jehož větev je sloučená do `main` (`git branch --merged main`), nebo který uživatel výslovně chce odstranit. V žádném případě ne ten, v němž pracuje vlákno.
- Worktree Relay v `%APPDATA%\Relay Experimental\worktrees\vlacky\` patří jejich vláknům.
- Sloučenou větev maž `git branch -d`. Nesloučenou (`-D`) jen na výslovný pokyn uživatele.
