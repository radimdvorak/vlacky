# Práce AI agentů na Vláčcích

Doporučený postup, ne pevná vazba na modely (volba dle úlohy, dostupnosti, kvót). Příběhy a stavy předplatných: nepovinná historie [work/ai-workflow-history.md](ai-workflow-history.md); tady jen závazné závěry (§4).

## 1. Role modelů

**Výchozí sestava:**

- **Vedoucí:** Gemini 4 Neon Medium (komplexnější úkoly: Neon High).
- **Pracovník:** Muse Ember 1.1 Max.
- **Primární nezávislý reviewer:** GPT-6.2 Sol Medium (Codex).

Ostatní modely jsou rezervy podle tabulky; pořadí je preference, ne posloupnost. DeepSeek přes OpenCode Go: po skončení předplatného (OpenCode Go končí 17. 12. 2026) automaticky vynech, ledaže je dostupný v jiném povoleném předplatném.

| Model | Vhodný na |
|---|---|
| Muse Ember 1.1 Max (poskytovatel `muse` v Relay; ID přes `list_agents`) | Hlavní pracovní. Výchozí Max; High experimentálně pro rutinu |
| Codex Sol 6.2 Medium (ChatGPT Plus) | **Primární nezávislý reviewer**; analýzy, diagnostika |
| Codex Sol 6.2 High | Mimořádně složité/rizikové review; eskalace, geometrie, výkon |
| Gemini 4 Neon Medium/High (Antigravity / Google AI Pro) | **Výchozí vedoucí** (High u komplexnějších); analýzy, koordinace; alt. reviewer |
| ChatGPT | Konzultace, diagnostická zadání, screenshoty s uživatelem |
| Codex Terra 6.1 Medium/High (ChatGPT Plus) | Pracovní rezerva (High složitější); sdílí kapacitu se Solem |
| Gemini 4 Hydrogen Medium/High (Antigravity / Google AI Pro) | Pracovní rezerva (High složitější); sdílí kapacitu s Neonem |
| Claude Sonnet 5.5 Medium/High (Claude Code, nebo Antigravity) | Altern. vedoucí/reviewer; v Antigravity vlastní kvóta (§3.5) |
| Claude Opus 5.5 High (Claude Code, nebo Antigravity) | Expertní eskalace (architektura, debugging, kritické review); ne výchozí vedoucí (kvóta) |
| Claude Haiku 5.5 Medium/High/Xhigh (Claude Code, volitelně) | Pracovní rezerva (High/Xhigh); Medium jen lehký průzkum; sdílí kapacitu Claude |

## 2. Pravidla spolupráce

1. **Implementace → pracovní agent** podle §1. Je-li řešení správné a ověřené, silnější model není nutný.
   - **Výjimka: vedoucí implementuje sám**, jen jsou-li splněny **všechny** podmínky: příčina známá a ověřená (ne hypotéza); potřebný kontext načtený; změna lokální; regresní riziko nízké; ověření jednoduché (cílený test/profil); režie delegování nepřiměřená. Rozhoduje posouzení, ne řádky; chybí-li podmínka, deleguje. V závěru zdůvodní splnění a o review rozhodne podle bodu 3.
   - **Vždy delegovat:** seznam v [AGENTS.md](../AGENTS.md) („Delegování a izolace“, jediný zdroj); výjimka se na něj nevztahuje. Vedoucí navrhne a vymezí, implementuje pracovník.
2. **Náročný návrh a diagnostika → silný model** (Sol/Neon/Sonnet Medium; High při složitosti nebo když Medium nestačí; Opus výjimečně). Sol High jen na náročnou diagnostiku/architekturu/rizika: běžná koordinace jím spotřebovává výraznou část týdenní kvóty.
3. **Primární nezávislý reviewer → GPT-6.2 Sol Medium (Codex).**
   - První volba pro netriviální produkční změny (i vedoucího); přednostně samostatné `readOnly: true` vlákno s čistým kontextem, zadáním (v něm i pravidla pro reviewera z tohoto bodu) a diffem (proti cílové větvi, soubory, rizika, testy).
   - Reviewer kód neopravuje (opravy deleguje vedoucí); po opravě závažných nálezů výslovně opakované nezávislé review výsledného diffu.
   - Sol High jen pro mimořádně složité/architektonicky významné/rizikové změny. Je-li Sol vedoucí/implementátor, preferuj jinou rodinu; při nedostupnosti Sol Neon High/Sonnet/Opus — vždy agent, který změnu neimplementoval a má kapacitu do obnovy pro celý rozsah review.
   - Čistě dokumentační a triviální změny: postačí kontrola vedoucím. Vedoucí odpovídá za relevanci nálezů, kvalitu oprav, testy a konečné začlenění.
4. **Screenshoty a vizuální kvalita → uživatel.** Vzhled a dojem „jako hračka“ posuzuje uživatel (případně s ChatGPT); agent připraví srovnání, ale sám vzhled neschvaluje.
5. **Benchmarky a ověření → pracovní agent** podle §1 a skriptů. Čísla se neupravují odhadem. Příprava snímku v rozlišení zařízení: [docs/dev/android-perf.md](../docs/dev/android-perf.md) (PC v rozlišení zařízení; náhled nenahrazuje zařízení, označ tak výsledek).
6. **Eskalace** (nejasná příčina, zásah do společné architektury, nelze ověřit, opakovaný neúspěch) podle jediné věty v §3.8; velký refaktoring „na zkoušku“ pracovní model nezakládá.
7. **Jedna větev = jeden agent**, bez paralelních zápisů. Před předáním je strom čistý nebo commitnutý, včetně `.uid`/`.import` z `--import`.
8. **Předání obsahuje:** větev a SHA (bez změn ověřovanou revizi), změny, testy/měření s výsledky, rizika a neověřené věci. Bez toho se nepřebírá.
9. **Merge, verze, tag a vydání jen na výslovný pokyn uživatele** ([AGENTS.md](../AGENTS.md)); zelené testy ani dokumentace souhlas nejsou.

## 3. Hierarchické řízení v Relay

### 3.1 Vedoucí, výběr a delegování

- **Výchozí sestava** viz §1 a §2 bod 3. Alternativní vedoucí: Sonnet 5.5 Medium/High, Sol Medium. Opus High jen expertní eskalace, ne výchozí volba.
- **Výběr pracovníka** vedoucím, pokud uživatel nerozhodne; výslovnou volbu respektuj a při nedostupnosti nezaměňuj bez souhlasu. Malý jasný úkol může uživatel zadat přímo pracovníkovi.
- **Delegování** samostatnými vlákny Relay (`start_threads`); poskytovatel/model/reasoning podle `list_agents`, bez rutinního dotazu na uživatele, pořadí dle §1. Jen aktivní předplatná, ne placené API. Vlákna nejsou nativní subagenti; schvalování Relay respektuj.

### 3.2 Náročnost

- Rutina/průzkum/testy/benchmarky levnějším modelem, složitější implementace/diagnostika silnějším (tabulka §1). Jen nabízené úrovně reasoning; nezvyšuj bez důvodu, sleduj rychlost, správnost a spotřebu na dokončený úkol.

### 3.3 Dostupnost předplatných

- Na začátku většího úkolu či při změně ověř `list_agents` a `usage_limits`.
- Instalace/přihlášení/přítomnost modelu ani neznámá kvóta **nejsou** důkaz aktivního předplatného či bezpečného účtování. Jen předplacené účty bez automatického čerpání kreditů; nelze-li účtování ověřit, preferuj ověřený účet.
- Změnu stavu potvrď s uživatelem jednou, ne před každým úkolem; neaktivní předplatné nebo nepřihlášeného agenta vynech. Claude není povinnou součástí workflow.

### 3.4 Volba podle kvóty

- Omezující dlouhé okno (`weekly`/`monthly`) a **rezerva tempa**: `rezerva = (zbývající % / max(zbývající dny, 1)) / (100 % / délka okna)`; `> 1×` přebytek před resetem, `< 1×` šetři. Krátké `session` okno (u Muse Code i 5h) a absolutní zbytek hlídej jako pojistku.
- Při srovnatelné vhodnosti preferuj pracovníka s vyšší rezervou z **jiného** předplatného než vedoucí; sdílené skupiny dle §1, zohledni i samostatné limity jednotlivých modelů, hlásí-li je poskytovatel. Limity nesleduj opakovaně bez důvodu (během čekání vůbec ne, §3.9). Role nejsou striktní; review pokud možno jinou rodinou než implementace.

### 3.5 Modely třetích stran v Antigravity

- Přes `agent: "antigravity"` běží v Google AI Pro bez kreditů `claude-sonnet-5-5` a `claude-opus-5-5` (GPT tam nejsou; přibudou-li, totéž). Vlastní kvóta (5h + týdenní) oddělená od Gemini i Claude Pro; pro Relay neznámá (§3.6) a **nezjišťuj ji neoficiálními skripty** (údaj může dodat uživatel; zohledni čas pořízení, zda značí vyčerpanou nebo zbývající kvótu, a čas obnovy okna). Podmínka §3.3 platí i pro ně.
- Jen cíleně jako alternativní review (`readOnly: true`) nebo úzká eskalace, ne rutina; výchozí `claude-sonnet-5-5` (`medium`), Opus jen vysoké riziko.

### 3.6 Neznámá a vyčerpaná kvóta, fallback

1. Neznámý limit (Antigravity) = **neznámý**, ne nulový/plný. Zkus model při známém běžném předplatném; při hrozícím vyčerpání preferuj ověřenou kapacitu.
2. Vyčerpané krátké okno odstaví skupinu do obnovy. Při chybě limitu/nedostupnosti pokus ukonči, zbytek předej agentovi s kapacitou včetně nálezů a otevřených bodů; neopakuj slepě.
3. Extra Usage/kredity/změna účtu/placené API jen s výslovným souhlasem; bez vhodného modelu v předplatném informuj uživatele. Náhradní reviewer dle §2 bodu 3: agent, který změnu neimplementoval, jiná rodina než implementátor, s kapacitou do obnovy pro celý rozsah review.

### 3.7 Zadání, podklady, izolace a spotřeba

- **Zadání:** cíl, výchozí větev/revize, soubory a hypotézy, omezení, očekávané ověření, stručný výstup; bez celé historie (pomocník dle `AGENTS.md`). **Klient Muse nenačítá `AGENTS.md` automaticky** (ověřeno 2026-12-15, VIII-B): zadání pracovníka Muse proto musí začínat pokynem přečíst `AGENTS.md` a povinné části tohoto dokumentu (viz `AGENTS.md` úvod); stejně u každého klienta, jehož automatické načítání nebylo ověřeno.
- **Výchozí revize:** před etapou vedoucí `git fetch` + ověří `origin/main`; zadání nese větev a SHA; pracovník po vytvoření worktree porovná skutečný `HEAD` s přiděleným SHA; vedoucí při převzetí ověří výsledný diff proti `merge-base` té revize. Neshoda: bezpečná náprava (bez destruktivního resetu/přepisu/cizích worktree) nebo eskalace; naslepo nepokračuj.
- **Podklady pro statické review:** rozsah, SHA, commit/diff, soubory, očekávaný výstup. Git v `readOnly` odmítnut → předej diff/soubory dostupným kanálem; chybějící části reviewer označí jako neověřené.
- **Izolace:** zápis jen ve vlastním worktree (`worktree: true`), ne tichý návrat do hlavního checkoutu; paralelní zápisy do větve ne; před převzetím čistý strom + commit.
- **Počet agentů:** zpravidla jeden, výjimečně dva na nezávislé úkoly; bez rekurze a rutiny. **Advisor** jen na obtížné rozhodnutí/slepou uličku, běžně bez kódu; ověření diffu cíleným readOnly vláknem.
- **Spotřeba:** šetři kontext, požadavky i tokeny vedoucího; bez re-skenů, dlouhých logů, více reviewerů rutinně a opakování úspěšných testů (viz §3.9).

- **Jazyk (experiment VIII-E, ne A/B):** s uživatelem česky; zadání, koordinace, stavové/předávací reporty, review zadání i výsledků anglicky; projektová dokumentace a texty hry česky; identifikátory, chyby, citace a české herní texty beze změny; celé dokumenty a dlouhé reporty bez důvodu nepřekládat; AGENTS.md, CLAUDE.md a docs zatím nepřekládat.

### 3.8 Převzetí a review

- Vedoucí vyčká dle §3.9, převezme report, podrobnosti vyžádá cíleně (`read_thread`). U významnějších změn ověří diff proti výchozí revizi, závislosti a rizika, bez opakování průzkumu.
- Rizikovější změnu vedoucího reviewuje jiný agent; kosmetiku/zjevně izolovanou drobnost nech bez review. Potvrzené nálezy opraví původní pracovník (nebo jiný dle kapacity).

**Praktické závěry — pro pracovníka i vedoucího:**

- Měřitelná kritéria (tolerance např. „≤ 1 % pixelů > 3/255“, testy/profily, hotovo); bez tolerance se u pixelové shody pracovník zacyklí.
- Hotovo = commit + doběhlé testy v témže tahu; „běží“/slib není dokončení.
- Eskalace: nedaří-li se najít příčinu, oprava zasahuje do společné architektury, nelze ji ověřit, nebo po dvou cílených opravných iteracích téhož závažného problému přetrvává, změň postup nebo eskaluj; geometrii/matematiku a rizikové změny řeš včas schopnějším modelem (Opus/Sol/Neon High dle dostupnosti a kvót, i když Medium nestačí).
- Timeouty Full s více workery ≠ regrese; rozhoduje A/B (`-Jobs 1`). Uvedené vizuální postupy (cull rendery, kontaktní tabule v `docs/dev/testing.md`) spouštěj bez `--headless` — nic se nevykreslí; headless testy a `--import` nejsou dotčeny.
- Vizualní ladění: průběžné rendery, limit iterací (2–3 pokusy, pak zapsat riziko). Opakované okraje téže opravy: zjednoduš a stav odstraň místo záplat.
- A7: měření rozložené v čase, srovnání nad limitem i s předchozí verzí (A/B), ne jen P95.

**Praktické závěry — pro vedoucího:**

- Stav ověř sám (`git status`/`log` ve worktree, procesy, `results.json`); stáří `results.json` porovnej s časem commitu a počet kontrol s reportem; rozběhnutý Full počkej, pak žádej jen commit a report (blokující čekání v tahu pracovníka).
- Po pádu vlákna přebírej diff jen po vlastní kontrole s ověřenými sadami; commit označ jako dokončený vedoucím, Full na integraci.
- Review výkonových úprav: hledej souběhy async načítání (zrušený výběr, odchod z režimu, přepnutí rendereru).

### 3.9 Úsporná koordinace a čekání

- Během delegování neopakuj práci pomocníka; souběžně řeš jen účelnou nezávislou část.
- Delší práci čekej `wait_for_threads` (`timeoutSeconds: 600`), umožňuje-li to verze Relay (jinak bez pollingu, report jen při nové relevantní informaci); po timeoutu čekej dál bez reanalýzy zadání a rečtení repa; opakovaně nepolluj, jde-li čekat mechanismem Relay.
- `message_lead` jen při překážce/rozhodnutí/důležitém nálezu; `read_thread` cíleně, ne celou historii.
- Po dokončení report + ověřený diff + review dle rizika; úspěšné testy bez nové změny/pochybnosti neopakuj. Šetři požadavky i tokeny vedoucího.

## 4. Průběh v praxi a údržba instrukcí

Cíl a omezení → stav (`git status`, větev) → vymezení vedoucím (větší změna: krátký plán co/proč/jak ověřit + schválení u vzhledu/herních pravidel) → implementace ve worktree a ověření → review (§2 bod 3) → opravy → merge/verze/tag/vydání jen se souhlasem. Měření do `work/`, novinky do `CHANGELOG.md`, otevřené body do `PLAN.md`; neověřené (telefon, svět) uveď v předání.

**Údržba instrukcí:** novou zkušenost nejdřív do historie ([work/ai-workflow-history.md](ai-workflow-history.md)), závěr do existujícího pravidla tady nebo v `AGENTS.md`; nový odstavec jen výjimečně. Při změně instrukcí změř obě metriky (bajty; výřezy v [work/maintenance-viii.md](maintenance-viii.md)) a uveď je tam. Mapa pravidel VIII-B: [work/ai-rules-map.md](ai-rules-map.md).
