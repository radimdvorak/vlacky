# Evidence AI workflow

## Maintenance VII – spotřeba vedoucího Solu

Odečet po závěrečném měření 12. 12. 2026 na schválené revizi `0aa472b`. Zdroj tokenů je místní `token_count` vedoucího vlákna `gpt-6.2-sol`. Rozpis etap je v [závěrečném předání Maintenance VII](maintenance-vii-summary.md#spotřeba-solu).

| Metrika | Naměřená hodnota |
|---|---:|
| Vstup mimo cache | 835 010 tokenů |
| Vstup z cache | 145,65 milionu tokenů |
| Výstup celkem | 239 960 tokenů |
| Reasoning zahrnutý ve výstupu | 84 295 tokenů |
| Týdenní čerpání účtu Codex | 29 → 33 → 37 % |

Relay ukázal 29 % na začátku VII-D, 33 % na začátku závěrečného ověření a 37 % po jeho měření. Údaj je za sdílený účet Codex (Sol a Terra). **Změnu týdenní kvóty nelze připsat pouze tomuto vláknu.** Kumulativní tokeny místního vlákna a procenta sjednocené kvóty jsou dvě samostatné metriky.

## Character Art VI – spotřeba agentů při závěrečné integraci

12. 12. 2026, od zadání „závěrečná integrace před 0.36.0“ po předání rozlišení A7. Dřívější
etapy VI (implementace, měření a škálování) v číslech nejsou.

| Agent a role | Tokeny | Kvóta na začátku → na konci |
|---|---|---|
| Claude Sonnet 5.5, vedoucí (137+ požadavků) | vstup z cache 31,2 mil., zápis do cache 0,88 mil., výstup 124 tis. | Claude týdně 79 → 84 % |
| Muse Ember 1.1 Max, pracovník | nezjištěno | Muse týdně 20 → 28 % |
| Claude Sonnet 5.5 přes Antigravity, review produkčního diffu | nezjištěno | Claude a GPT týdně 9 → 36 % |
| Codex Sol 6.2 Medium, cílené review | vstup 643 tis. (z toho 569 tis. z cache), výstup 3,9 tis. (reasoning 0,7 tis.) | Codex týdně 39 → 40 % |

Meze údajů:

- Procenta patří **celým účtům**, ne tomuto úkolu. Kvótu Codexu sdílejí Sol, Terra i další
  modely a vlákna; kvótu Claude vedoucí i cokoli dalšího na účtu; kvótu modelů třetích
  stran v Antigravity všechna jejich vlákna. Rozdíl nelze přičíst jednomu agentovi.
- Relay uvádí celá procenta a krátká okna se mezitím obnovovala, proto porovnávám jen
  týdenní okna.
- Tokeny vedoucího jsou z místního záznamu vlákna k okamžiku odečtu (závěr v nich chybí),
  tokeny Sola z místního záznamu jeho vlákna. Nejsou to údaje o fakturaci.
- Týdenní kvóta Gemini byla 100 % mimo tento úkol; Gemini se tu nepoužilo.
- Placené čerpání se nezapínalo.

Poznámky k běhu: Muse dvakrát skončil chybou obsahového filtru (pomohlo až nové vlákno) a
dvě jeho tvrzení o vzhledu na G73 neobstála při ověření vedoucím. Malou změnu rozlišení
implementoval vedoucí sám (výjimka v `ai-workflow.md`), proto ji reviewoval jiný model.

## Benchmark vedoucích agentů (plán, po vydání 0.36.0)

Zapsáno 12. 12. 2026. Jde jen o plán: benchmark se nespouští a pravidla v [ai-workflow.md](ai-workflow.md) se nemění.

### Porovnávané konfigurace vedoucího

- Codex Sol 6.2 Medium.
- Claude Sonnet 5.5 High.
- Gemini 4 Neon Medium přes Antigravity.

Sonnet přes Antigravity se nepovažuje automaticky za totožnou konfiguraci se Sonnetem v Claude Code.

### Shodné podmínky

- Stejný pracovní subagent Muse Ember 1.1 Max.
- Identické zadání a výchozí commit.
- Pro každý běh samostatné čisté vlákno a worktree.
- Běhy jdou postupně, nikdy souběžně.
- Stejné akceptační testy a nezávislé review výsledku.
- První benchmark se provede existujícími funkcemi Relay. Funkci Agent Benchmark přímo v Relay zvážíme později.

### Hodnocení

| Metrika | Váha |
|---|---:|
| Správnost a kvalita výsledku | 35 % |
| Efektivita delegování | 20 % |
| Spotřeba tokenů a kvót | 20 % |
| Celková doba řešení | 15 % |
| Samostatnost a dodržení zadání | 10 % |

### Co se eviduje u každého běhu

- Spotřeba zvlášť za vedoucího, pracovníka a reviewera: tokeny včetně cache a reasoningu a počet požadavků.
- Počet delegací a opravných kol a závažnost nálezů.
- Čerpání krátkodobých i týdenních kvót před během a po něm.
- Rozdíly v účtování poskytovatelů a sdílení kvót mezi vlákny. Změnu sdílené kvóty nelze bez dalšího připsat jednomu vláknu.

### Úlohy a postup

- **A.** Menší herní funkce.
- **B.** Oprava složitější chyby.
- **C.** Výkonnostní optimalizace.

Nejprve proběhne jen benchmark A; o B a C se rozhodne podle jeho výsledků. Pokud by předplatné Claude skončilo dřív, zvážíme první benchmark ještě před jeho vypršením.

### Výchozí předpoklad k rozdělení rolí

Preferovaným kandidátem na běžné vedení je Neon Medium, protože Google AI Pro je předplacené na rok. Sol Medium je alternativa a Sol High zůstává pro náročnou diagnostiku.

### Doplnit před spuštěním

- Přesné zadání úlohy A a její akceptační testy.
- Model nezávislého reviewera, stejný pro všechny běhy.
- Bodovací stupnici pro jednotlivé metriky, stanovenou předem.

## Maintenance VIII-D – DeepSeek V4.1 Flash 1214 jako pracovník (experiment)

Úloha: Testing Productivity (manifest kontrol, provenance, dělení monolitu `view` na šest sad, profily `Astronomy`/`Performance`, LPT, měření, timeouty); 2026-12-15, 1 vlákno, 6 zadání. **Jediná etapa není A/B benchmark** – výchozí strategie se nemění; srovnání s Muse Ember 1.1 Max (C0, jiná úloha) není kontrolované.

| Kritérium | Zjištění |
|---|---|
| Model a reasoning | Relay `list_agents`: `opencode-go/deepseek-v4.1-flash`, název „DeepSeek V4.1 Flash 1214“, efforty low/high/max; použit `max`. **Verzi „1214“ nelze nezávisle ověřit** – ověřitelné je jen ID a název z Relay; poskytovatel build nevystavuje. Předplatné OpenCode Go (ne placené `opencode/…`/Zen); končí 17. 12. 2026 22:25 |
| Dodržení instrukcí | Dobré: správný `HEAD`/větev (přejmenování na požadovanou), opt-in manifest, žádné zásahy do `scripts/`, soubory `.uid`, anonymizovaná data bez osobních cest, výslovné vypsání neúspěchů (cíle Full −15–25 % nenaplněny, uvedeno poctivě). Slabiny: přesun kontrol vyřadil z Full dvě funkční podmínky (zachytilo až review), zbylé dynamické labely |
| Samostatnost | Vysoká u návrhu manifestu a nástroje (fáze 1 bez zásahu); průzkum, hranice sad podle naměřených časů, měřicí skript, kroky ověření řešil sám |
| Předčasná ukončení | **3×:** (a) tah skončil rozbitým voláním nástroje (v textu značky DSML) bez výsledku, (b) tah skončil prázdnou zprávou bez commitu i testů, (c) opravné kolo skončilo příslibem „finální ověření běží na pozadí“, výsledky přišly až později samostatnou zprávou. (a)–(b) vyžadovaly pokyn vedoucího (2 zásahy) |
| Počet zásahů vedoucího | 2 pokyny kvůli ukončení + 1 opravné kolo po review (nálezy), + zadání fází; vedoucí neopravoval kód |
| Doba práce | Fáze 1 ~2 h, fáze 2 ~2,5 h vč. ukončení, fáze 3 ~2 h (83 min jen měření), opravy review ~1,5 h; celkem ~6,5 h wall, většina čekání na testy na pomalém PC |
| Tokeny a kvóta | Tokeny nedostupné (Relay). OpenCode Go po etapě: session 1 %, týden 3 %, měsíc 83 % (výchozí hodnota neměřena, měsíc končí s předplatným) |
| Kvalita podle Sol review | 2 kola. Kolo 1: 3 důležité (funkční podmínky přesunuty z Full; ukončení procesového stromu a timeout; provenance z jiného adresáře/`DiffHash`) + 2 drobné. Kolo 2: 2 důležité (hrany ukončení potomků; složený manifest popsat jako inventář) + 2 drobné. Žádný kritický nález; metodika manifestu a měření označeny jako věrohodné, pokrytí labelů ověřeno nezávisle; klíčová slabina = chybějící kontrola obsahu přesunutých podmínek |
| Zátěž vedoucího | Nízká–střední: čekání, kontrola diffu proti revizi, 2 pokyny po ukončení, review a zpracování nálezů |

Praktický závěr (předběžný, jedna úloha): vhodný na dobře vymezenou testovací/nástrojovou práci s dlouhými ověřovacími běhy; ve zpětné vazbě je třeba hlídat předčasná ukončení tahu (zadání s explicitním „neukončuj bez commitu a reportu“ a kontrola po každém tahu) a obsahové (ne jen počtové) pokrytí při přesunech testů. Výchozí strategii neměnit.
