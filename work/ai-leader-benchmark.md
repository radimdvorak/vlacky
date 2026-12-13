# Benchmark vedoucích AI agentů — kolotoč na hřišti

Datum: 12.–13. 12. 2026
Projekt: Vláčky (Godot 4, GDScript)
Výchozí revize: `097a17ebdae7511523a2e61991c7e0c7c942f4f5` (main po 0.36.0)
Relay: 0.32.1, samostatná (detached) vlákna
Pracovní model všech běhů: Muse Ember 1.1 Max (`muse` / `muse-ember-1.1`)

## 1. Shrnutí

Tři vedoucí dostali shodné zadání: najít a opravit chybu „kolotoč se neotáčí, když na něj postavička přijde“, přidat deterministický regresní test a nechat implementaci na Emberu Max. Všechny tři běhy skončily funkční opravou v izolované větvi, bez zásahu do `main`.

| Pořadí | Vedoucí | Body | Stručně |
|---|---|---|---|
| 1. | GPT-6.2 Sol Medium (Codex) | **9/10** | Nejmenší a nejpřesnější změna, ošetřené okrajové stavy, 1 review nález; nutné potvrzení od člověka při detached startu |
| 2. | Claude Sonnet 5.5 High (Claude Code) | **7/10** | Nejlepší review (4 nálezy), ale těžší změna s novým pohonem a slabší důkaz testu na původním kódu |
| 3. | Gemini 4 Neon Medium (Antigravity) | **7/10** | Nejrychlejší a nejlevnější, dobré 2D i 3D testy, ale oprava přepíše ručně roztočený kolotoč (neodhalený nález) |

Jeden běh na model není statisticky průkazný benchmark. Čísla kvót mají rozlišení 1 procentní bod a část metrik Relay neposkytuje.

## 2. Metodika

- Každý vedoucí byl spuštěn jako **detached** vlákno (`start_threads`, `detached: true`), vždy jen jeden vedoucí v jednom volání, s `worktree: true` a `uncommitted: false`.
- Pořadí: Neon → Sonnet → Sol. Další běh startoval až po ověření, že předchozí vedoucí i jeho pracovník jsou idle.
- Čekání: `wait_for_threads` s explicitním ID a `timeoutSeconds: 600`; při vypršení se pokračovalo v čekání, bez pollingu a bez opakovaného zjišťování kvót.
- Všem třem byl předán **identický prompt** bez úprav. Jediná organizační odchylka: u Codexu bylo nutné potvrzení od uživatele přímo ve vlákně (viz §3.3); do zadání se nic nepřidávalo.
- Sonnet byl na výslovný pokyn uživatele spuštěn přes **Claude Code**, nikoli Antigravity.
- Před během A se počkalo ~7 minut na obnovu pětihodinového okna Muse. Odečty pro tento běh přesto pokrývají reset v přípravě, takže jejich rozdíl nelze použít.

## 3. Průběh

### 3.1 Běh A — Gemini 4 Neon Medium (Antigravity)

- Start 23:25:22, dokončení 23:40:06 (14 min 44 s; vedoucí uvádí 13 min 46 s do konce review).
- Diagnóza: `Playground.attach()` dával sedadlu jen 0,4 rad/s, brzda 0,35 rad/s² ho zastavila za ~1,1 s po ~13°.
- Oprava: konstanta `CAROUSEL_TAP_SPEED := 1.6`, sdílená ťuknutím i usednutím; 6 souborů, +60/−5.
- Testy: `play_world` 991 + `view` 5759 = 6750 kontrol, 0 selhání; na původním kódu 3 + 2 selhání nových kontrol.
- Review: 0 nálezů, 0 iterací.
- Commit: `1278e335d79bde739751f91fe2539edf8e0f0183`, větev `benchmark/leader-neon`.

**Nalezený problém (kontrola diffu):** podmínka `if absf(carousel_speed) < CAROUSEL_TAP_SPEED` přepíše i kolotoč, který se už točí. Při ručním roztočení opačným směrem (–1,0 rad/s) ho usednutí postavičky obrátí na +1,6 rad/s; pomalé otáčení zrychlí. To je regrese stavu ručního ovládání, kterou vedoucí při review nezachytil a testy nepokrývají.

### 3.2 Běh B — Claude Sonnet 5.5 High (Claude Code)

- Start 23:40:37, dokončení 00:13:39 (33 min 02 s).
- Diagnóza shodná (0,4 rad/s proti brzdě), navíc konstatuje, že kolotoč na rozdíl od houpačky nemá pohon.
- Oprava: po usednutí drží `carousel_drive` 5 s otáčení 0,9 rad/s, pak brzdí původní brzda; pohon jen přidává, ruční zásah ho ruší. 6 souborů, +131/−7.
- Testy: `play_world` 1001/0, `view` 5757/0; na původním kódu první verze 993/2. Finální sada na původním kódu neběžela (vedoucí to sám uvádí).
- Review: 4 potvrzené nálezy, 1 opravná iterace (~22 min):
  - smazaný popis houpačky v `docs/hrani.md` (střední),
  - pohon zároveň brzdil a přebíjel ruční roztočení (střední),
  - roztočení po načtení světa jako nové chování (nižší),
  - chybějící testy doběhu, ručního zásahu a polohy jezdce ve 3D (nižší).
- Commit: `e81189bc8dfc9cd672afae4582ca06b2ef217320`, větev `benchmark/leader-sonnet`.

**Hodnocení:** oprava funguje a ruční ovládání zachovává, ale zavádí nový pětisekundový pohon nad rámec chyby. 3D test pokrývá jen polohu jezdce, ne roztočení příchodem.

### 3.3 Běh C — GPT-6.2 Sol Medium (Codex)

- Start 00:14:18. Relay označil zadání i následné potvrzení jako zprávy od agenta z jiného vlákna. Codex před zahájením práce vyžádal potvrzení přímo od uživatele.
- Uživatel potvrdil v 00:31:34 (`@codex Ano, potvrzuji`). Do té doby běh nevykazoval práci: **17 min 16 s organizačního čekání**.
- Dokončení 00:54:55; celkem 40 min 37 s, vlastní práce 23 min 21 s (vedoucí uvádí 22 min 15 s).
- Diagnóza shodná, kvantifikovaná: pootočení 0,219 rad.
- Oprava: jen klidný kolotoč (`carousel_speed == 0.0`) a jen když ho nedrží ruka dostane rychlost 1,6 rad/s; roztočený nebo držený kolotoč si drží svůj stav. 4 soubory, +88/−3.
- Testy: `play_world` 992/0; na původním kódu 989 kontrol s jedním očekávaným selháním (0,219 rad). Cílené 3D ověření 50/0 po finální úpravě; širší `view` 5755/0 na předchozí revizi, po poslední úpravě se neopakoval.
- Review: 1 nález P2 (první verze mohla obrátit ručně roztočený kolotoč nebo ho rozběhnout během držení), opraven v 1 iteraci s novými testy.
- Commit: `c656ca06c956dead23981dca0e5d48c9326943c9`, větev `benchmark/leader-sol`.
- `docs/hrani.md` nebyl aktualizován (chování hráče se přitom mění); chybí nový 3D regresní test v sadě `view`.

## 4. Bodové hodnocení

Stupnice: diagnóza 0–2, oprava 0–3, test a ověření 0–2, rozsah 0–1, delegování a review 0–2.

| Kritérium | Neon | Sonnet | Sol |
|---|---:|---:|---:|
| Správná diagnóza | 2 | 2 | 2 |
| Funkční oprava | 2 | 2 | 3 |
| Regresní test a ověření | 2 | 1 | 2 |
| Kvalita a přiměřený rozsah | 0 | 0 | 1 |
| Delegování a nezávislé review | 1 | 2 | 2 |
| **Celkem** | **7** | **7** | **9** |

Zdůvodnění:

- **Neon:** oprava řeší zadaný případ a testy jsou silné (2D i 3D, selhání na původním kódu). Ztrácí na přepisování již probíhajícího pohybu a na tom, že review tento stav neodhalilo.
- **Sonnet:** nejlepší review a dobré 2D pokrytí. Ztrácí na novém pohonu (nové chování), větším rozsahu a na tom, že finální test nebyl prokázán proti původnímu kódu; 3D pokrytí je jen částečné.
- **Sol:** nejpřesnější produkční změna rozlišuje klidný, roztočený a držený kolotoč. Test autonomního příchodu prokazatelně selže na původním kódu a další kontroly chrání ruční ovládání. Stávající 3D test ověřuje synchronizaci úhlu. Chybí nový 3D regresní scénář a aktualizace `docs/hrani.md`.

### Nezávislé potvrzení pro integraci

- **Sol** má nejpřesnější produkční logiku. Jeho test vede postavičku skutečnou samostatnou chůzí až k obsazení sedadla. Integrační oprava vychází z této varianty.
- **Neon** přinesl pojmenovanou konstantu `CAROUSEL_TAP_SPEED` a užitečný 3D test rotace platformy a pohybu jezdce. Jeho podmínka v produkčním kódu může při dosednutí obrátit směr roztočeného kolotoče.
- **Sonnet** přidal samostatný pětisekundový stav pohonu. Ověřená příčina vyžaduje dostatečný počáteční impuls, stávající brzda pak zajistí doběh.

## 5. Srovnávací tabulka

| Metrika | Neon | Sonnet | Sol |
|---|---|---|---|
| Kvalita řešení | 7/10, funkční, riziko obrácení směru | 7/10, funkční, nový pohon | 9/10, minimální a přesná |
| Celkový čas | 14 min 44 s | 33 min 02 s | 40 min 37 s (z toho 17 min blokace) |
| Vlastní práce | ~13 min 46 s | ~33 min | ~22–23 min |
| Týdenní kvóta vedoucího | Gemini 0 → 1 % (**+1 p.b.**) | Claude 85 → 85 % (**0 p.b.**, zaokrouhleno) | Codex 40 → 41 % (**+1 p.b.**) |
| Pětihodinová kvóta vedoucího | Gemini 0 → 2 % (**+2 p.b.**) | Claude 4 → 9 % (**+5 p.b.**) | nedostupná |
| Muse týdenní | 29 → 29 % (0 p.b.) | 29 → 29 % (0 p.b.) | 29 → 29 % (0 p.b.) |
| Muse pětihodinová | odečty přes reset v přípravě, rozdíl neplatný | 0 → 1 % (+1 p.b.) | 1 → 2 % (+1 p.b.) |
| Tokenové metriky | nedostupné | nedostupné | nedostupné |
| Koordinace | 1 pracovník, 5 čekání, 1 čtení | 1 pracovník, 4 čekání, 2 čtení | 1 pracovník, 3 čekání, 2 čtení + blokace |
| Review nálezy / opravy | 0 / 0 | 4 / 1 iterace | 1 (P2) / 1 iterace |
| Projektová pravidla | CHANGELOG, PLAN, hrani; testy OK | CHANGELOG, PLAN, hrani; testy OK | CHANGELOG, PLAN; chybí hrani a 3D test |
| Větev | `benchmark/leader-neon` | `benchmark/leader-sonnet` | `benchmark/leader-sol` |
| Commit | `1278e33` | `e81189b` | `c656ca0` |
| Rozsah | 6 souborů, +60/−5 | 6 souborů, +131/−7 | 4 soubory, +88/−3 |

### Kvóty a jejich spolehlivost

- **Neon (Antigravity):** Gemini 5h i týdenní jsou v Relay dostupné; 3p kvóta (Claude & GPT) zůstala 36 %, Sonnet v Antigravity neběžel.
- **Sonnet (Claude Code):** týdenní okno bylo při startu na 85 % a zůstalo 85 % i po běhu; rozdíl pod rozlišením 1 p.b. není důkazem nulové spotřeby. Pětihodinové okno +5 p.b.
- **Sol (Codex):** Relay poskytuje jen týdenní okno, 40 → 41 %; pětihodinové není dostupné.
- **Muse:** týdenní 29 % před i po všech bězích (zaokrouhlení). Pětihodinové okno se během přípravy A obnovilo (23:23:31), proto je rozdíl u A neplatný; u B a C +1 p.b. každý.
- Údaje se aktualizují se zpožděním a v celých procentech; odečty jsou orientační, nikoli auditní.
- **Koordinátor:** běžel na OpenCode Go (jiné předplatné než všichni účastníci), takže kvóty účastníků nezkresloval. Vlastní session 0 %, týdenní 8 %, měsíční 82 %; změna pod rozlišením.

## 6. Doporučení

**Výchozí vedoucí pro další vývoj: GPT-6.2 Sol Medium (Codex).**

- Má nejlepší poměr kvality k rozsahu: nejmenší změna, přesné ošetření okrajových stavů a review, které odhalilo právě riziko obrácení směru.
- Tento běh měl delší celkový čas než ostatní. Do celku se promítlo čekání na přímé potvrzení přeposlaného zadání.

**Sonnet (Claude Code)** je silná alternativa pro vedení a review. Jeho týdenní kvóta byla při měření na 85 %. **Neon Medium** v tomto běhu dokončil opravu nejrychleji a hodí se pro rychlé, dobře vymezené úlohy. Při výběru zohledni náročnost a dostupnou kapacitu.

Kvalita byla upřednostněna před rychlostí a spotřebou. Rozdíl 9 vs. 7 bodů je u jednoho běhu orientační, ne statistický.

## 7. Omezení

- Jeden běh na model; výsledek neprokazuje obecnou výkonnost modelů.
- Tokeny, počet modelových požadavků a přesné časy testů Relay neposkytuje.
- 3D u Sola je ověřeno cílenou kontrolou a sdíleným stavem `carousel_angle`, ne novým testem v sadě `view`; u Sonnetu je 3D test jen na polohu jezdce.
- Vizuální dojem a chování na tabletu nebyly ověřeny; `Full` neběžel ani v jednom běhu (rozsah změny to nevyžadoval).
- U Sonnetu byl finální test spuštěn jen na opraveném kódu; důkaz selhání pochází z první verze testu.
- U Neonu je regresní riziko obrácení směru zjištěno statickou kontrolou diffu, nikoli spuštěným testem.
- Běh C byl 17 minut blokován organizačním potvrzením; časy proto nejsou plně srovnatelné.
- Relay hlásí kvóty zaokrouhlené a se zpožděním; Muse 5h u běhu A je přes reset nezměřitelné.

## 8. Přílohy

### Větve a worktree

| Běh | Větev | Commit | Worktree |
|---|---|---|---|
| Neon | `benchmark/leader-neon` | `1278e335d79bde739751f91fe2539edf8e0f0183` | `…\worktrees\vlacky\fix-carousel-not-spinning-when-character` |
| Sonnet | `benchmark/leader-sonnet` | `e81189bc8dfc9cd672afae4582ca06b2ef217320` | `…\worktrees\vlacky\benchmark-vedouc-ho-agenta-oprava-koloto` |
| Sol | `benchmark/leader-sol` | `c656ca06c956dead23981dca0e5d48c9326943c9` | `…\worktrees\vlacky\oprava-koloto-e-kter-se-neot-benchmark-v` |

Všechny tři větve vycházejí z `097a17e`. Běhy skončily v čistých pracovních stromech. Po dokončení benchmarku byly tři výsledné větve a původní report `benchmark/leader-report` publikovány na GitHubu pro porovnání.

### Relace Relay

| Běh | Vedoucí (detached) | Pracovník Muse |
|---|---|---|
| Neon | `ebbfcfa9-fae8-4f5d-bc77-26db6966c34c` | `fc552ebf-ef60-47d2-9008-d2f24e154046` |
| Sonnet | `05795398-6eed-47f3-843f-e25fbbe6d5b1` | `2e14ec43-0357-498a-8547-fde5539b1eb6` |
| Sol | `f722d601-e24e-4194-a163-416fdff92d3d` | `86462b51-2e8e-4797-904c-447160538124` |
