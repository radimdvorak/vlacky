# Práce AI agentů na Vláčcích

Doporučený postup, ne pevná vazba na modely. Model vybírej podle úlohy (návrh → silnější, rutina → levnější) a dostupných předplatných. Claude Pro je volitelné. Pořadí pracovních agentů v §1 je preference, ne pevná posloupnost; vedoucí může zvolit vhodnější model přímo podle náročnosti, zkušeností, dostupnosti a kvót.

## 1. Role modelů

**Výchozí sestava napříč projektem:**

- **Vedoucí:** Gemini 4 Neon Medium (pro komplexnější úkoly zvyš na Gemini 4 Neon High, ale zachovej Sol Medium jako primárního reviewera).
- **Pracovník:** Muse Ember 1.1 Max.
- **Primární nezávislý reviewer:** GPT-6.2 Sol Medium (Codex).

Důvod preference Sol Medium pro review: prakticky ověřené výsledky, rychlost review, schopnost odhalovat hraniční případy a příznivá spotřeba kvóty. Tato pravidla mají přednost před starším rozdělením reviewerů.

Preferované pořadí pracovních agentů (preference, nikoliv pevná posloupnost):

1. Muse Ember 1.1 Max – hlavní pracovní agent pro implementaci, opravy, průzkum, testování a benchmarky.
2. Gemini 4 Hydrogen Medium – první pracovní rezerva.
3. Gemini 4 Hydrogen High – náročnější implementace a diagnostika.
4. Codex Terra Medium/High – další pracovní rezerva.
5. Claude Haiku High/Xhigh – pokud je dostupné Claude Pro.
6. DeepSeek V4.1 Flash 1017 High/Max – pokud je dostupné OpenCode Go.

Muse Ember používej prostřednictvím poskytovatele `muse` v Relay; přesné ID modelu a dostupné reasoning ověř přes `list_agents` (aktuálně `muse-ember-1.1`). Výchozí je Max; High lze experimentálně použít pro rutinní práci, pokud je potřeba šetřit kapacitu.

| Model | Vhodný na |
|---|---|
| Muse Ember 1.1 Max (Muse Code, poskytovatel `muse` v Relay) | Hlavní pracovní: implementace, opravy, průzkum, testování a benchmarky. Výchozí Max; High experimentálně pro rutinu při šetření kapacity |
| DeepSeek V4.1 Flash 1017 Max (OpenCode Go, jen dokud předplatné běží) | Pracovní: běžné až středně složité funkce, cílené opravy, menší refaktoringy |
| DeepSeek V4.1 Flash 1017 High (OpenCode Go, jen dokud předplatné běží) | Pracovní: jednodušší změny, testy, benchmarky, analýza výsledků, dokumentace |
| Codex Sol 6.2 Medium (ChatGPT Plus) | **Primární nezávislý reviewer** napříč projektem; technické analýzy; diagnostika; vedoucí v Relay |
| Codex Sol 6.2 High | Mimořádně složité, architektonicky významné nebo rizikové review; eskalace nejasných chyb, společná architektura, náročná geometrie a výkon |
| Gemini 4 Neon Medium (Antigravity / Google AI Pro) | **Výchozí vedoucí**; analýzy, návrhy, koordinace; High pro komplexnější úkoly nebo jako alternativní reviewer při nedostupnosti Sol |
| ChatGPT | Návrhové konzultace, diagnostická zadání, screenshoty, vyhodnocení s uživatelem |
| Codex Terra 6.1 Medium / High (ChatGPT Plus) | Pracovní: průzkum, testy, dokumentace, běžné implementace; High složitější. Sdílí kapacitu Codexu se Solem |
| Gemini 4 Hydrogen Medium / High (Antigravity / Google AI Pro) | Pracovní: průzkum, testy, běžné implementace; High složitější. Sdílí kapacitu Gemini s Neonem |
| Claude Sonnet 5.5 Medium / High (Claude Code / Claude Pro, nebo Antigravity) | Silná alternativa pro vedení a review. Medium pro plánování, koordinaci a review, High pro obtížnější analýzy. V Antigravity samostatná kvóta |
| Claude Opus 5.5 High (Claude Code / Claude Pro, nebo Antigravity) | Expertní eskalace, složitá architektura, obtížný debugging, kritické review. Ne výchozí vedoucí kvůli kvótě |
| Claude Haiku 5.5 Medium / High / Xhigh (Claude Code / Claude Pro, volitelně) | Pracovní, preferovaně High/Xhigh: High běžné implementace, opravy, testy; Xhigh (případně Max) složitější vymezené úlohy; Medium jen lehký průzkum a dokumentace. Sdílí kapacitu Claude se Sonnetem a Opusem |

## 2. Pravidla spolupráce

1. **Implementace → pracovní agent.** Preferované pořadí (§1): Ember, Hydrogen, Terra, (s Claude Pro) Haiku, (s OpenCode Go) DeepSeek. Je to preference, ne pevná posloupnost; vedoucí může zvolit vhodnější model přímo podle náročnosti, vhodnosti, dosavadních výsledků, dostupnosti a kapacity. Silnější model není nutný, je-li řešení správné a ověřené.
   - **Výjimka: vedoucí implementuje sám**, jen pokud platí **všechny** podmínky: příčina známá a ověřená (ne hypotéza); potřebný kontext už načtený; změna lokální; regresní riziko nízké; ověření jednoduché (cílený test nebo profil); režie delegování by byla nepřiměřená. Rozhoduje posouzení, ne počet řádků. Chybí-li kterákoli, deleguje. V závěru krátce zdůvodní, proč byly podmínky splněné, a o review rozhodne podle bodu 3.
   - **Vždy delegovat:** změny sdílené simulace (doprava, vlaky, postavičky, kolize, rezervace), architektury, ukládání a formátu světa, složitých algoritmů a geometrie. Vedoucí navrhne a vymezí, implementuje pracovník.
2. **Náročný návrh a diagnostika → Sol, Neon nebo Sonnet.** Medium; High při vysoké složitosti nebo nestačí-li Medium; Opus pro mimořádně obtížné úlohy, je-li dostupný. Sol Medium je výchozí i pro běžnou koordinaci a review; Sol High jen na náročnější diagnostiku, architekturu, složité algoritmy a riziková rozhodnutí – při koordinaci spotřebovává výraznou část týdenní kvóty, nepoužívej ho automaticky jen proto, že jde o vedoucího.
3. **Primární nezávislý reviewer → GPT-6.2 Sol Medium (Codex).**
   - Sol Medium je první volbou pro nezávislé review všech netriviálních produkčních změn (i u změny vedoucího).
   - Review prováděj přednostně v samostatném `readOnly: true` vlákně s čistým kontextem, zadáním a příslušným diffem (diff proti cílové větvi, související soubory, regresní rizika, testy).
   - Reviewer nesmí sám opravovat posuzovaný kód; opravy deleguje vedoucí na implementačního pracovníka.
   - Po opravě závažných nálezů požaduj opakované nezávislé review výsledného diffu.
   - Sol High používej pro mimořádně složité, architektonicky významné nebo rizikové změny.
   - Pokud je Sol zároveň vedoucím nebo implementačním agentem, preferuj review jinou modelovou rodinou.
   - Neon High, Claude Sonnet nebo Opus ponech jako alternativní reviewery při nedostupnosti Sol nebo vyčerpání jeho kvóty.
   - U čistě dokumentačních a triviálních změn může postačovat kontrola vedoucím agentem.
   - Vedoucí zůstává odpovědný za posouzení relevance nálezů, kvalitu oprav, výsledky testů a konečné rozhodnutí o začlenění změny.
4. **Screenshoty a vizuální kvalita → uživatel.** Vzhled, čitelnost a dojem „působí to jako hračka“ posuzuje uživatel (případně s ChatGPT). Agent připraví srovnání, ale sám nerozhoduje, že vzhled je v pořádku.
5. **Benchmarky a ověření → pracovní agent:** Ember (Max, pro rutinu i High), Hydrogen Medium, Terra Medium, Haiku Medium/High, případně DeepSeek High jen s běžícím OpenCode Go, podle zavedených skriptů. Naměřená čísla se neupravují odhadem.
   - **Telefon a tablet: nejdřív PC v rozlišení zařízení.** Potřebuje-li agent ze zařízení snímek, video nebo jiný výstup v jeho rozlišení, nejdřív scénář, kameru a postup odladí na PC v okně stejného rozlišení (`--resolution`; Moto G73 2400×1080, Galaxy Tab A7 2000×1200) a teprve hotový postup přenese na zařízení, ať je cyklus vývoj → sestavení → testování rychlejší. Nevejde-li se okno na obrazovku, stačí stejný poměr stran. Pravidla podle grafiky se na PC sama nezapnou, vynuť je parametrem (např. pevné části). Náhled z PC nenahrazuje ověření na zařízení (GPU, shadery, výkon, dotyk) a ve výsledku se tak označí.
6. **Eskalace místo pokusů naslepo.** Reprodukovatelnou lokální chybu řeší vhodný pracovník. Nedaří-li se příčinu najít, oprava zasahuje do společné architektury nebo nejde ověřit, předej Solu, Neonu nebo Sonnetu Medium/High, případně Opusu. Pracovní model nezakládá velký refaktoring „na zkoušku“.
7. **Jedna větev = jeden agent**, bez paralelních zápisů. Před předáním je strom čistý nebo commitnutý, včetně Godot metadat (`.uid`, `.import`) z `--import`.
8. **Předání obsahuje:** větev a commit SHA (u práce bez změn ověřovanou revizi), změny, testy a měření s výsledky, otevřená rizika a neověřené věci. Bez toho se práce nepřebírá.
9. **Merge a vydání jen na výslovný pokyn uživatele.** Zelené testy ani hotová dokumentace nejsou souhlas.

## 3. Hierarchické řízení v Relay

### 3.1 Vedoucí, výběr a delegování

- **Výchozí sestava a vedoucí:** výchozí vedoucí je **Gemini 4 Neon Medium** (pro komplexnější úkoly **Neon High**), výchozí pracovník **Muse Ember 1.1 Max** a primární nezávislý reviewer **GPT-6.2 Sol Medium** (Codex). Claude Sonnet 5.5 Medium/High a Codex Sol Medium zůstávají dostupné jako alternativní vedoucí. Sol High používej jen na mimořádně složité, architektonicky významné nebo rizikové review a diagnostiku – při běžné koordinaci spotřebovává výraznou část týdenní kvóty. Opus High je expertní eskalace, ne výchozí volba.
- **Zkušenost z benchmarku kolotoče:** Sol Medium je výchozí vedoucí, Neon Medium se osvědčil pro rychlé úlohy a Sonnet je silná alternativa i reviewer. Jeden úkol dává vodítko pro výběr. Rozhoduj průběžně podle náročnosti, dostupnosti a kvót. [Výsledky benchmarku](ai-leader-benchmark.md)
- **Výběr pracovníka:** vedoucí vybírá sám, pokud uživatel nerozhodne. Výslovnou volbu respektuj; při nedostupnosti ji nezaměňuj bez souhlasu. Malý jasný úkol může uživatel zadat přímo pracovníkovi; hierarchie není povinná.
- **Delegování:** samostatná vlákna Relay (`start_threads`). Poskytovatele, model a reasoning vedoucí určí podle katalogu (`list_agents`), bez rutinního dotazu na uživatele. Pracovní pořadí viz §1. Používej jen aktivní předplatná: Ember v Muse Code (poskytovatel `muse`; přesné ID ověř v `list_agents`, výchozí Max), Hydrogen v Antigravity / Gemini s Google AI Pro, Terru v Codexu s ChatGPT Plus, Haiku v Claude Code jen s Claude Pro, DeepSeek v OpenCode Go jen dokud předplatné běží. Ne placené API ekvivalenty.
- **Claude v Antigravity:** v předplatném Google AI Pro lze přes `agent: "antigravity"` bez dodatečných kreditů spouštět `claude-sonnet-5-5` a `claude-opus-5-5`. Podmínka pro Claude Code platí i pro Sonnet a Opus jako vedoucí nebo reviewery.
- Vlákna Relay nejsou nativní subagenti poskytovatele, kteří nemusí přepnout na jiného poskytovatele. Schvalovací mechanismy Relay respektuj.

### 3.2 Náročnost

- Rutina, průzkum, testy, benchmarky: Ember (výchozí Max; High experimentálně pro rutinu, je-li třeba šetřit kapacitu), Hydrogen Medium, Terra Medium, Haiku Medium/High, DeepSeek High jen s běžícím OpenCode Go.
- Běžné až složitější implementace: Ember Max, Hydrogen Medium/High, Terra Medium/High, Haiku High/Xhigh (případně Max), DeepSeek Max jen s běžícím OpenCode Go.
- Používej jen úrovně reasoning, které agent nabízí. Nezvyšuj reasoning bez důvodu; sleduj rychlost, správnost a spotřebu na dokončený úkol.

### 3.3 Dostupnost předplatných

- Na začátku většího úkolu nebo při změně ověř `list_agents` (agenti a modely) a `usage_limits` (limity, stav účtu).
- Instalace, přihlášení, přítomnost modelu ani neznámá kvóta **nejsou** důkaz aktivního předplatného nebo bezpečného účtování.
- Využívej jen účty hrazené předplatným, bez automatického čerpání kreditů. Nelze-li stav nebo účtování ověřit, dej přednost agentovi s ověřeným účtováním.
- **Stav předplatných:** ChatGPT Plus, Google AI Pro a Muse Code High Usage jsou aktivní; Claude Pro je volitelné. OpenCode Go má zrušené automatické obnovení a současné předplatné doběhne 17. 12. 2026 – po něm DeepSeek automaticky vynech, není-li dostupný v jiném povoleném předplatném.
- Muse Code má pětihodinovou i týdenní kvótu; obě sleduj přes `usage_limits`, jsou-li dostupné.
- Potvrzení uživatele vyžádej jednou při změně stavu, ne před každým úkolem. Neaktivní předplatné nebo nepřihlášeného agenta vynech; po aktivaci ho lze znovu zařadit. Claude není povinnou součástí workflow.

### 3.4 Volba podle kvóty

- Pro každý účet urči omezující dlouhé okno (`weekly` / `monthly`; u OpenCode Go zejména měsíční) a jeho **rezervu tempa**:

  `rezerva = (zbývající % / max(zbývající dny, 1)) / (100 % / délka okna)`

  `> 1×` znamená přebytek k dočerpání před resetem, `< 1×` napjaté okno k šetření. Minimum 1 den brání zkreslení v posledních hodinách před obnovou.
- Krátké `session` okno a absolutní zbytek dlouhého okna hlídej jako pojistku, aby účet na úkol stačil.
- Při srovnatelné vhodnosti preferuj pracovníka s vyšší rezervou tempa z **jiného** předplatného, než používá vedoucí.
- Sdílená kapacita: Sol a Terra (Codex); Neon a Hydrogen (Gemini); modely třetích stran v Antigravity mají vlastní kvótu; Sonnet, Opus a Haiku sdílejí Claude Pro. Zohledni samostatné limity modelů, pokud je poskytovatel hlásí. Limity nesleduj opakovaně bez důvodu.
- Muse Code: pětihodinové i týdenní okno hlídej jako pojistku (viz §3.3); neznámá kvóta Antigravity neznamená nulovou ani neomezenou kapacitu (viz §3.6). Během čekání na pracovníka kvóty opakovaně nezjišťuj (§3.9).
- Role nejsou striktní: Claude, Codex i další lze podle výhledu spotřeby střídat. Opus zůstává eskalací. Review veď pokud možno jinou rodinou modelů než implementaci.

### 3.5 Modely třetích stran v Antigravity

- Aktuálně `claude-sonnet-5-5` a `claude-opus-5-5`. GPT modely v katalogu nejsou; pokud přibudou, platí totéž.
- Součást předplatného Google AI Pro bez dodatečných kreditů, s **vlastní kvótou (5h + týdenní)** oddělenou od Gemini i od přímého Claude Pro.
- Používej cíleně, primárně jako **alternativní nezávislé review** při nedostupnosti Sol nebo vyčerpání jeho kvóty (`readOnly: true`, diff a související soubory) nebo na úzkou eskalaci, ne na rutinní implementaci. Výchozí `claude-sonnet-5-5` (`medium`); `claude-opus-5-5` jen při vysokém riziku.
- Kvótu Antigravity nezjišťuj neoficiálními skripty; údaj může dodat uživatel. U snímku zohledni čas pořízení, zda značí vyčerpanou nebo zbývající kvótu a kdy se okno obnoví.

### 3.6 Neznámá a vyčerpaná kvóta, fallback

| Situace | Postup |
|---|---|
| Relay limit nezobrazuje (Antigravity) | Označ jako **neznámý**, ne nulový ani plný. Zkus model, je-li účtování známé jako běžné předplatné; při hrozícím vyčerpání preferuj ověřenou kapacitu |
| Vyčerpané krátké okno | Odstaví skupinu do obnovy, i když je týdenní kapacita volná |
| Chyba limitu nebo nedostupnost | Ukonči pokus a zbytek úkolu předej agentovi s kapacitou spolu s ověřenými nálezy a otevřenými body. Neopakuj slepě |
| Extra Usage, placené kredity, změna účtu, placené API | Jen s výslovným souhlasem uživatele; nikdy automaticky |
| OpenCode Go skončilo | DeepSeek automaticky vynech; pokračuj dalšími pracovníky z §1, pokud zbývá kapacita v povolených předplatných |
| Vhodný model není v předplatném | Informuj uživatele |
| Náhradní reviewer (nedostupný nebo vyčerpaný Sol) | Gemini Neon High, Claude Sonnet 5.5 (Antigravity nebo Claude Code) nebo Opus podle rizika. Vyber agenta, který změnu neimplementoval a má kapacitu do obnovy i pro rozsah review. Při srovnatelné kapacitě jiná rodina než implementátor |

### 3.7 Zadání, podklady, izolace a spotřeba

- **Zadání:** cíl, výchozí větev nebo revize, soubory a hypotézy, omezení, očekávané ověření, stručný výstup. Nepředávej celou historii; pomocník se řídí `AGENTS.md`.
- **Podklady pro statické review:** rozsah, SHA cílové revize, commit nebo diff necommitnutých změn, soubory, očekávaný výstup. Odmítne-li režim jen pro čtení Git, vedoucí předá diff a soubory dostupným kanálem (přístupová omezení Relay platí); chybějící části reviewer uvede jako neověřené.
- **Izolace:** zápis jen ve vlastním worktree (`worktree: true`), bez tichého návratu do hlavního checkoutu; výchozí revizi ověř. Paralelní zápisy do stejné větve nejsou dovolené. Před převzetím zkontroluj čistý strom a commit.
- **Počet agentů:** zpravidla jeden pomocník, výjimečně dva pro skutečně nezávislé úkoly. Nespouštěj agenty kvůli rutině a nedeleguj rekurzivně.
- **Advisor:** jen při obtížném rozhodnutí nebo slepé uličce; běžně nemá přístup ke kódu. Ověření souborů nebo diffu řeš cíleným vláknem jen pro čtení.
- **Spotřeba:** šetři kontext, počet modelových požadavků i reasoning tokeny vedoucího. Neskenuj opakovaně repozitář, nepřenášej dlouhé logy, nepouštěj více reviewerů automaticky a neopakuj úspěšné testy bez nové změny nebo konkrétní pochybnosti (viz §3.9).

### 3.8 Převzetí a review

- Vedoucí vyčká na výsledek podle §3.9, převezme stručný report a podrobnosti si vyžádá cíleně (`read_thread`).
- U významnějších změn ověří diff proti výchozí revizi, závislosti a regresní rizika, bez opakování průzkumu či implementace.
- Rizikovější změnu, kterou implementoval vedoucí, reviewuje jiný agent. U kosmetické nebo zjevně izolované drobnosti review vynech.
- Potvrzené nálezy opraví původní pracovník, případně jiný podle kapacity.
- **Zkušenosti z Astronomical Sky II (2026-12):**
  - Muse Ember Max se osvědčil v samostatných implementačních úkolech, včetně více paralelních vláken s oddělenými soubory.
  - Delegovaný úkol musí mít jednoznačná akceptační kritéria: měřitelné tolerance (např. „≤ 1 % pixelů > 3/255“), požadované testy a profily a co znamená hotovo. Bez tolerance se pracovník u pixelové shody zacyklí.
  - Pracovník nesmí úkol označit za dokončený, dokud má necommitnuté změny, nedoběhlé testy nebo jen slíbené budoucí výsledky („běží“, „pošlu po dokončení“).
  - Vedoucí ověřuje skutečný stav: `git status` a `git log` ve worktree, běžící procesy a `results.json` testů. Na rozběhnutý Full počká sám a pak požádá jen o commit a report.
  - Po třech neúspěšných pokusech o tutéž opravu musí pracovník změnit postup nebo eskalovat vedoucímu.
  - Timeouty ve `Full` s více workery nejsou důkaz regrese. Rozhoduje sekvenční A/B (`-Jobs 1`).
  - Sol Medium zůstává primárním nezávislým reviewerem. Opakovaná cílená kola na diff od poslední revize zachytila i chybu v pravidle navrženém vedoucím.
  - Pracovník Muse často končí tah slibem („Full doběhne, pak commitnu“) a práci dokončí až v dalším tahu. Vedoucí proto vyžaduje blokující čekání uvnitř tahu a stav ověřuje sám (čas commitu proti času `results.json`, počet kontrol sady `view` odpovídající reportu).
  - Capture s renderem nesmí běžet s `--headless`: v headless režimu se nic nevykreslí a proces visí.
  - Výkonové regrese, které testy nezachytí (pravidelná špička při posunu data, výroba textur za běhu), odhalilo až měření na A7 rozložené v čase a doplněné A/B proti předchozí verzi. Měření proto rozkládej po časových úsecích a srovnávej se snímky nad limitem, ne jen s P95.
  - Když cílené review opakovaně nachází okrajové případy téže opravy (odložené zveřejnění data, dočasný stav oken), je levnější zjednodušit přístup a stav odstranit, než ho dál záplatovat.
  - Při pádu vlákna (chyby poskytovatele) vedoucí převezme necommitnutý diff jen po vlastní kontrole a s ověřenými sadami. Commit označí jako dokončený vedoucím a Full pustí na integraci.
- **Zkušenost z Astronomical Sky IV (2026-12):**
  - Ember Max zůstává hlavním pracovním modelem. Spolehlivě zvládl data, licence, galerii, měření na A7 i G73 a rutinní integraci.
  - **Eskalace po neúspěšných opravách.** Když pracovník ani po dvou cílených opravných iteracích neodstraní tentýž závažný problém, zvaž eskalaci na schopnější model. U složité 3D geometrie, matematických transformací a vykreslování eskaluj včas na Opus High, Sol High nebo Neon High, podle dostupnosti a kvót. V dalekohledu Etapy IV nechal Ember šest P1 v orientaci a vykreslení (převrácené planety, zrcadlené měsíce, ořez prstenců). Opus High je opravil v jednom kole i s testy chování.
  - **Průběžné rendery a krátké pokyny.** Vedoucí prohlíží rendery během práce pracovníka. Krátké pokyny s limitem iterací (například „nejvýš 2–3 pokusy, pak zapiš riziko“) zabrání bloudění u vizuálního ladění.
  - **Ověřovací review po výkonnostních úpravách.** Hledá zejména souběhy asynchronního načítání: zrušený výběr, odchod z režimu, přepnutí rendereru.

### 3.9 Úsporná koordinace a čekání

- Po delegování neopakuj práci pomocníka: souběžně neprováděj stejný průzkum, diagnostiku ani implementaci bez konkrétního důvodu. Během čekání lze řešit jen skutečně nezávislou část práce, je-li to účelné a bez duplicity.
- Při delší práci pomocníka čekej přes `wait_for_threads` s `timeoutSeconds: 600`, umožňuje-li to aktuální verze Relay. Po vypršení čekání přímo pokračuj v čekání; zadání znovu neanalyzuj, repozitář znovu nečti a průběžný report nevyžaduj bez nové relevantní informace.
- Krátké opakované pollingové dotazy nepoužívej, lze-li využít čekací mechanismus Relay.
- Pomocník používá `message_lead` jen při překážce, nutnosti rozhodnutí nebo důležitém nálezu vyžadujícím reakci vedoucího.
- Přes `read_thread` načítej cíleně jen potřebné zprávy; celou historii pracovníka nečti automaticky.
- Po dokončení převezmi stručný report, ověř relevantní diff a zajisti nezávislé review podle rizika změny. Úspěšné testy bez nové změny nebo konkrétní pochybnosti neopakuj.
- Cíl: vedoucí skutečně koordinuje. Šetři i počet modelových požadavků a reasoning tokeny vedoucího, nejen vstupní kontext.

## 4. Průběh v praxi

Cíl a omezení → zjištění stavu (`git status`, větev) → vymezení úkolu vedoucím (větší změna má nejdřív krátký plán — co, proč, jak se ověří — a schválení, pokud jde o vzhled nebo herní pravidla) → implementace v izolovaném worktree a ověření → review podle bodu 3 → opravy → merge, změna verze, tag či vydání jen se souhlasem uživatele. Výsledky měření patří do `work/`, novinky do `CHANGELOG.md`, otevřené body do `PLAN.md`. V předání uveď i neověřené věci (například telefon nebo konkrétní svět).
