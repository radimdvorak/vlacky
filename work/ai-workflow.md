# Práce AI agentů na Vláčcích

Doporučený postup, ne pevná vazba na modely. Model vybírej podle úlohy (návrh → silnější, rutina → levnější) a dostupných předplatných. Claude Pro je volitelné.

## 1. Role modelů

| Model | Vhodný na |
|---|---|
| DeepSeek V4.1 Flash 1017 Max (OpenCode Go) | Pracovní: běžné až středně složité funkce, cílené opravy, menší refaktoringy |
| DeepSeek V4.1 Flash 1017 High | Pracovní: jednodušší změny, testy, benchmarky, analýza výsledků, dokumentace |
| Codex Sol 6.2 Medium (ChatGPT Plus) | Vedoucí v Relay; nezávislé review; technické analýzy; diagnostika; složitější návrhy |
| Codex Sol 6.2 High | Eskalace nejasných chyb, společná architektura, náročná geometrie a výkon |
| Gemini 4 Neon Medium (Antigravity / Google AI Pro) | Druhý vedoucí; analýzy, návrhy, review; High pro obtížnější problémy |
| ChatGPT | Návrhové konzultace, diagnostická zadání, screenshoty, vyhodnocení s uživatelem |
| Codex Terra 6.1 Medium / High (ChatGPT Plus) | Pracovní: průzkum, testy, dokumentace, běžné implementace; High složitější. Sdílí kapacitu Codexu se Solem |
| Gemini 4 Hydrogen Medium / High (Antigravity / Google AI Pro) | Pracovní: průzkum, testy, běžné implementace; High složitější. Sdílí kapacitu Gemini s Neonem |
| Claude Sonnet 5.5 Medium / High (Claude Code / Claude Pro, nebo Antigravity) | Třetí vedoucí a review: Medium plánování, koordinace, review; High obtížnější analýzy. V Antigravity samostatná kvóta |
| Claude Opus 5.5 High (Claude Code / Claude Pro, nebo Antigravity) | Expertní eskalace, složitá architektura, obtížný debugging, kritické review. Ne výchozí vedoucí kvůli kvótě |
| Claude Haiku 5.5 Medium / High / Xhigh (Claude Code / Claude Pro, volitelně) | Pracovní: Medium průzkum a dokumentace; High běžné implementace, opravy, testy; Xhigh (případně Max) složitější vymezené úlohy. Sdílí kapacitu Claude se Sonnetem a Opusem |

## 2. Pravidla spolupráce

1. **Implementace → pracovní agent.** DeepSeek, Terra, Hydrogen a (s Claude Pro) Haiku jsou rovnocenné rodiny, ne pořadí záloh. Vedoucí vybírá podle náročnosti, vhodnosti, dosavadních výsledků a kapacity. Silnější model není nutný, je-li řešení správné a ověřené.
   - **Výjimka: vedoucí implementuje sám**, jen pokud platí **všechny** podmínky: příčina známá a ověřená (ne hypotéza); potřebný kontext už načtený; změna lokální; regresní riziko nízké; ověření jednoduché (cílený test nebo profil); režie delegování by byla nepřiměřená. Rozhoduje posouzení, ne počet řádků. Chybí-li kterákoli, deleguje. V závěru krátce zdůvodní, proč byly podmínky splněné, a o review rozhodne podle bodu 3.
   - **Vždy delegovat:** změny sdílené simulace (doprava, vlaky, postavičky, kolize, rezervace), architektury, ukládání a formátu světa, složitých algoritmů a geometrie. Vedoucí navrhne a vymezí, implementuje pracovník.
2. **Náročný návrh a diagnostika → Sol, Neon nebo Sonnet.** Medium; High při vysoké složitosti nebo nestačí-li Medium; Opus pro mimořádně obtížné úlohy, je-li dostupný.
3. **Nezávislé review → Sol, Neon nebo Sonnet Medium podle rizika.** Reviewuje agent, který změnu neimplementoval (i u změny vedoucího): diff proti cílové větvi, související soubory, regresní rizika, testy. Potvrzené nálezy obvykle opraví původní pracovník. U rizikových změn nebo sporných závěrů High, Opus nebo jiný nezávislý model. Drobné rutinní úpravy review nepotřebují.
4. **Screenshoty a vizuální kvalita → uživatel.** Vzhled, čitelnost a dojem „působí to jako hračka“ posuzuje uživatel (případně s ChatGPT). Agent připraví srovnání, ale sám nerozhoduje, že vzhled je v pořádku.
5. **Benchmarky a ověření → pracovní agent:** DeepSeek High, Terra Medium, Hydrogen Medium nebo Haiku Medium/High podle zavedených skriptů. Naměřená čísla se neupravují odhadem.
6. **Eskalace místo pokusů naslepo.** Reprodukovatelnou lokální chybu řeší vhodný pracovník. Nedaří-li se příčinu najít, oprava zasahuje do společné architektury nebo nejde ověřit, předej Solu, Neonu nebo Sonnetu Medium/High, případně Opusu. Pracovní model nezakládá velký refaktoring „na zkoušku“.
7. **Jedna větev = jeden agent**, bez paralelních zápisů. Před předáním je strom čistý nebo commitnutý, včetně Godot metadat (`.uid`, `.import`) z `--import`.
8. **Předání obsahuje:** větev a commit SHA (u práce bez změn ověřovanou revizi), změny, testy a měření s výsledky, otevřená rizika a neověřené věci. Bez toho se práce nepřebírá.
9. **Merge a vydání jen na výslovný pokyn uživatele.** Zelené testy ani hotová dokumentace nejsou souhlas.

## 3. Hierarchické řízení v Relay

### 3.1 Vedoucí, výběr a delegování

- **Vedoucí:** Sol 6.2 Medium, Neon Medium, nebo (s Claude Pro) Sonnet 5.5 Medium. High při obtížné diagnostice, architektuře nebo rizikovém rozhodnutí. Opus High je expertní eskalace, ne výchozí volba.
- **Výběr pracovníka:** vedoucí vybírá sám, pokud uživatel nerozhodne. Výslovnou volbu respektuj; při nedostupnosti ji nezaměňuj bez souhlasu. Malý jasný úkol může uživatel zadat přímo pracovníkovi; hierarchie není povinná.
- **Delegování:** samostatná vlákna Relay (`start_threads`). Poskytovatele, model a reasoning vedoucí určí podle katalogu (`list_agents`), bez rutinního dotazu na uživatele. Používej předplatná: DeepSeek v OpenCode Go, Terru v Codexu s ChatGPT Plus, Hydrogen v Antigravity s Google AI Pro, Haiku v Claude Code s Claude Pro. Ne placené API ekvivalenty.
- **Claude v Antigravity:** v předplatném Google AI Pro lze přes `agent: "antigravity"` bez dodatečných kreditů spouštět `claude-sonnet-5-5` a `claude-opus-5-5`. Podmínka pro Claude Code platí i pro Sonnet a Opus jako vedoucí nebo reviewery.
- Vlákna Relay nejsou nativní subagenti poskytovatele, kteří nemusí přepnout na jiného poskytovatele. Schvalovací mechanismy Relay respektuj.

### 3.2 Náročnost

- Rutina, průzkum, testy, benchmarky: DeepSeek High, Terra Medium, Hydrogen Medium, Haiku Medium/High.
- Běžné až složitější implementace: DeepSeek Max, Terra Medium/High, Hydrogen Medium/High, Haiku High/Xhigh (případně Max).
- Používej jen úrovně reasoning, které agent nabízí. Nezvyšuj reasoning bez důvodu; sleduj rychlost, správnost a spotřebu na dokončený úkol.

### 3.3 Dostupnost předplatných

- Na začátku většího úkolu nebo při změně ověř `list_agents` (agenti a modely) a `usage_limits` (limity, stav účtu).
- Instalace, přihlášení, přítomnost modelu ani neznámá kvóta **nejsou** důkaz aktivního předplatného nebo bezpečného účtování.
- Využívej jen účty hrazené předplatným, bez automatického čerpání kreditů. Nelze-li stav nebo účtování ověřit, dej přednost agentovi s ověřeným účtováním.
- Potvrzení uživatele vyžádej jednou při změně stavu, ne před každým úkolem. Neaktivní předplatné nebo nepřihlášeného agenta vynech; po aktivaci ho lze znovu zařadit. Claude není povinnou součástí workflow.

### 3.4 Volba podle kvóty

- Pro každý účet urči omezující dlouhé okno (`weekly` / `monthly`; u OpenCode Go zejména měsíční) a jeho **rezervu tempa**:

  `rezerva = (zbývající % / max(zbývající dny, 1)) / (100 % / délka okna)`

  `> 1×` znamená přebytek k dočerpání před resetem, `< 1×` napjaté okno k šetření. Minimum 1 den brání zkreslení v posledních hodinách před obnovou.
- Krátké `session` okno a absolutní zbytek dlouhého okna hlídej jako pojistku, aby účet na úkol stačil.
- Při srovnatelné vhodnosti preferuj pracovníka s vyšší rezervou tempa z **jiného** předplatného, než používá vedoucí.
- Sdílená kapacita: Sol a Terra (Codex); Neon a Hydrogen (Gemini); modely třetích stran v Antigravity mají vlastní kvótu; Sonnet, Opus a Haiku sdílejí Claude Pro. Zohledni samostatné limity modelů, pokud je poskytovatel hlásí. Limity nesleduj opakovaně bez důvodu.
- Role nejsou striktní: Claude, Codex i další lze podle výhledu spotřeby střídat. Opus zůstává eskalací. Review veď pokud možno jinou rodinou modelů než implementaci.

### 3.5 Modely třetích stran v Antigravity

- Aktuálně `claude-sonnet-5-5` a `claude-opus-5-5`. GPT modely v katalogu nejsou; pokud přibudou, platí totéž.
- Součást předplatného Google AI Pro bez dodatečných kreditů, s **vlastní kvótou (5h + týdenní)** oddělenou od Gemini i od přímého Claude Pro.
- Používej cíleně, primárně na **nezávislé review** (`readOnly: true`, diff a související soubory) nebo úzkou eskalaci, ne na rutinní implementaci. Výchozí `claude-sonnet-5-5` (`medium`); `claude-opus-5-5` jen při vysokém riziku.
- Kvótu Antigravity nezjišťuj neoficiálními skripty; údaj může dodat uživatel. U snímku zohledni čas pořízení, zda značí vyčerpanou nebo zbývající kvótu a kdy se okno obnoví.

### 3.6 Neznámá a vyčerpaná kvóta, fallback

| Situace | Postup |
|---|---|
| Relay limit nezobrazuje (Antigravity) | Označ jako **neznámý**, ne nulový ani plný. Zkus model, je-li účtování známé jako běžné předplatné; při hrozícím vyčerpání preferuj ověřenou kapacitu |
| Vyčerpané krátké okno | Odstaví skupinu do obnovy, i když je týdenní kapacita volná |
| Chyba limitu nebo nedostupnost | Ukonči pokus a zbytek úkolu předej agentovi s kapacitou spolu s ověřenými nálezy a otevřenými body. Neopakuj slepě |
| Extra Usage, placené kredity, změna účtu, placené API | Jen s výslovným souhlasem uživatele; nikdy automaticky |
| Vhodný model není v předplatném | Informuj uživatele |
| Náhradní reviewer (vyčerpaný Claude v Antigravity) | Gemini Neon Medium nebo Claude Code se Sonnetem Medium. Vyber agenta, který změnu neimplementoval a má kapacitu do obnovy i pro rozsah review. Při srovnatelné kapacitě jiná rodina než implementátor. Sol použij podle rezervy; při napjatém týdnu ho šetři na koordinaci |

### 3.7 Zadání, podklady, izolace a spotřeba

- **Zadání:** cíl, výchozí větev nebo revize, soubory a hypotézy, omezení, očekávané ověření, stručný výstup. Nepředávej celou historii; pomocník se řídí `AGENTS.md`.
- **Podklady pro statické review:** rozsah, SHA cílové revize, commit nebo diff necommitnutých změn, soubory, očekávaný výstup. Odmítne-li režim jen pro čtení Git, vedoucí předá diff a soubory dostupným kanálem (přístupová omezení Relay platí); chybějící části reviewer uvede jako neověřené.
- **Izolace:** zápis jen ve vlastním worktree (`worktree: true`), bez tichého návratu do hlavního checkoutu; výchozí revizi ověř. Paralelní zápisy do stejné větve nejsou dovolené. Před převzetím zkontroluj čistý strom a commit.
- **Počet agentů:** zpravidla jeden pomocník, výjimečně dva pro skutečně nezávislé úkoly. Nespouštěj agenty kvůli rutině a nedeleguj rekurzivně.
- **Advisor:** jen při obtížném rozhodnutí nebo slepé uličce; běžně nemá přístup ke kódu. Ověření souborů nebo diffu řeš cíleným vláknem jen pro čtení.
- **Spotřeba:** šetři hlavně kontext a limit vedoucího. Neskenuj opakovaně repozitář, nepřenášej dlouhé logy, nepouštěj více reviewerů automaticky.

### 3.8 Převzetí a review

- Vedoucí vyčká na výsledek (`wait_for_threads`), převezme stručný report a podrobnosti si vyžádá cíleně (`read_thread`).
- U významnějších změn ověří diff proti výchozí revizi, závislosti a regresní rizika, bez opakování průzkumu či implementace.
- Rizikovější změnu, kterou implementoval vedoucí, reviewuje jiný agent. U kosmetické nebo zjevně izolované drobnosti review vynech.
- Potvrzené nálezy opraví původní pracovník, případně jiný podle kapacity.

## 4. Průběh v praxi

Cíl a omezení → zjištění stavu (`git status`, větev) → vymezení úkolu vedoucím (větší změna má nejdřív krátký plán — co, proč, jak se ověří — a schválení, pokud jde o vzhled nebo herní pravidla) → implementace v izolovaném worktree a ověření → review podle bodu 3 → opravy → merge, změna verze, tag či vydání jen se souhlasem uživatele. Výsledky měření patří do `work/`, novinky do `CHANGELOG.md`, otevřené body do `PLAN.md`. V předání uveď i neověřené věci (například telefon nebo konkrétní svět).
