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
