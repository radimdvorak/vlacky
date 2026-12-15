# Historie AI workflow (nepovinné čtení)

Tady žijí příběhy, ze kterých vznikla pravidla v [work/ai-workflow.md](ai-workflow.md) a [AGENTS.md](../AGENTS.md). Soubor se **automaticky nenačítá** a nic v něm není závazné — závazné jsou jen normativní věty v povinných dokumentech. Nové zkušenosti patří sem (jako historie s datem a omezeními) a jejich praktický závěr se zapracuje do existujícího pravidla; viz „Údržba instrukcí“ v `work/ai-workflow.md` §4.

## Benchmark vedoucích „kolotoč“ (12.–13. 12. 2026, historie)

Jeden úkol s jedním během na model porovnal Sol Medium, Neon Medium a Sonnet jako vedoucí; podrobnosti a výsledky jsou v [ai-leader-benchmark.md](ai-leader-benchmark.md). Sám benchmark se označuje za neprůkazný (jeden běh nic nedokazuje) a jeho pořadí se nebere jako univerzální závěr pro jiné úlohy.

Z něho pocházely dvě zastaralé věty „Sol Medium je výchozí vedoucí / výchozí pro běžnou koordinaci“, které byly v rozporu s pozdějším rozhodnutím uživatele (výchozí vedoucí Gemini 4 Neon Medium, pracovník Muse Ember 1.1 Max, primární nezávislý reviewer GPT-6.2 Sol Medium). Obě věty byly odstraněny v Maintenance VIII-B; z benchmarku zůstává jen historická zkušenost, že jeden úkol dává nanejvýš vodítko a výběr se řídí náročností, dostupností a kvótami.

## Zastaralá lokální báze vláken (VIII-A, 2026-12, historie)

Při Maintenance VIII-A byl lokální `main` o 73 commitů pozadu za `origin/main` a Relay zakládá worktree z lokálního HEAD, takže pracovní vlákna startovala ze zastaralé báze a přehled změn byl zavádějící. Odtud závazné pravidlo výchozí revize v `work/ai-workflow.md` §3.7 (ověřit `origin/main`, SHA explicitně v zadání, ověřit skutečný `HEAD`).

## Zkušenosti z Astronomical Sky II (2026-12, historie)

- Muse Ember Max se osvědčil v samostatných implementačních úkolech, včetně více paralelních vláken s oddělenými soubory.
- U pixelové shody se pracovník bez měřitelné tolerance zacyklí — odtud pravidlo o měřitelných akceptačních kritériích v `work/ai-workflow.md` §3.8.
- Pracovník opakovaně končil tah slibem („Full doběhne, pak commitnu“) a práci dokončil až v dalším tahu — odtud dokončovací podmínka (commit + doběhlé testy) a ověřování skutečného stavu vedoucím (`git status`/`git log`, `results.json`, čas commitu proti času výsledků).
- Tehdejší formulace eskalace zněla „po třech neúspěšných pokusech změnit postup nebo eskalovat“. V Maintenance VIII-B byla sjednocena s přísnější formulací ze Sky IV na jednu větu (dvě cílené opravné iterace); třípoková verze už neplatí.
- Timeouty ve `Full` s více workery nebyly důkaz regrese; rozhodlo až sekvenční A/B (`-Jobs 1`).
- Capture s renderem v `--headless` nic nevykreslí a proces visí.
- Výkonové regrese, které testy nezachytí (pravidelná špička při posunu data, výroba textur za běhu), odhalilo až měření na A7 rozložené v čase s A/B proti předchozí verzi.
- Když cílené review opakovaně nacházelo okrajové případy téže opravy (odložené zveřejnění data, dočasný stav oken), bylo levnější přístup zjednodušit a stav odstranit, než ho dál záplatovat.
- Při pádu vlákna (chyby poskytovatele) vedoucí převzal necommitnutý diff po vlastní kontrole; commit označil jako dokončený vedoucím a Full pustil na integraci.
- Opakovaná cílená kola review na diff od poslední revize zachytila i chybu v pravidle navrženém vedoucím — odtud opakované review po závažných opravách.

## Zkušenosti z Astronomical Sky IV (2026-12, historie)

- Ember Max spolehlivě zvládl data, licence, galerii, měření na A7 i G73 a rutinní integraci a zůstal hlavním pracovním modelem.
- V dalekohledu Etapy IV nechal Ember šest nálezů P1 v orientaci a vykreslení (převrácené planety, zrcadlené měsíce, ořez prstenců). Opus High je opravil v jednom kole i s testy chování. Odtud včasná eskalace složité geometrie a matematiky na schopnější model a hranice dvou cílených opravných iterací v `work/ai-workflow.md` §3.8.
- U vizuálního ladění zabránily bloudění průběžné rendery prohlížené vedoucím během práce a krátké pokyny s limitem iterací (například „nejvýš 2–3 pokusy, pak zapiš riziko“).
- Ověřovací review po výkonnostních úpravách nacházelo zejména souběhy asynchronního načítání: zrušený výběr, odchod z režimu, přepnutí rendereru.

## Stavy předplatných a kvóty (prosinec 2026, historie)

Stav k prosinci 2026: ChatGPT Plus, Google AI Pro a Muse Code High Usage aktivní, Claude Pro volitelné. OpenCode Go mělo zrušené automatické obnovení; pravidlo zní podmíněně — po skončení předplatného (plánovaný konec **17. 12. 2026**) DeepSeek přes OpenCode Go automaticky vynech, ledaže je dostupný v jiném povoleném předplatném. Aktuální stav vždy ověř přes `list_agents` a `usage_limits` (`work/ai-workflow.md` §3.3), ne podle tohoto historického zápisu.

Podrobná fallback tabulka platila v prosinci 2026 takto (normativní jádro — tři principy — je dnes v `work/ai-workflow.md` §3.6): neznámá kvóta Antigravity se označovala jako neznámá, ne nulová ani plná; vyčerpané krátké okno odstavilo skupinu do obnovy i při volné týdenní kapacitě; při chybě limitu se pokus ukončil a zbytek úkolu se předal agentovi s kapacitou i s ověřenými nálezy; Extra Usage, placené kredity, změna účtu a placené API jen s výslovným souhlasem uživatele; po skončení OpenCode Go se DeepSeek automaticky vynechával; náhradní reviewer při nedostupnosti Sol byl Neon High, Sonnet nebo Opus podle rizika, ideálně jiná rodina než implementátor.

Detaily kvót Antigravity (prosinec 2026): modely třetích stran (`claude-sonnet-5-5`, `claude-opus-5-5`) měly v Google AI Pro vlastní kvótu (5h + týdenní) oddělenou od Gemini i od přímého Claude Pro a používaly se cíleně jako alternativní nezávislé review nebo úzká eskalace, ne na rutinní implementaci. Kvóta Antigravity se nezjišťovala neoficiálními skripty; údaj mohl dodat uživatel a u snímku se zohledňoval čas pořízení a to, zda značí vyčerpanou, nebo zbývající kvótu. Závazné jádro (neznámá kvóta není nulová ani neomezená, zákaz neoficiálního zjišťování) zůstává v `work/ai-workflow.md` §3.5–§3.6. Postup přípravy snímku v rozlišení telefonu/tabletu na PC žije v [docs/dev/android-perf.md](../docs/dev/android-perf.md), ne tady.
