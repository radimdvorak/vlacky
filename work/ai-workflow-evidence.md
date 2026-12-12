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
