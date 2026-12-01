# LOD člověka a králíka: Moto G73

Měření 15. 11. 2026, zdrojový commit `1cd478e`, větev `experiment/3d-pc`. [Naměřená data včetně detailů a SHA-256 APK](benchmarks/3d-characters-moto-g73-2026-11-15.json).

## Verdikt

Nové modely s automatickým LOD mají v těchto scénách prakticky stejný průměrný čas snímku jako původní postavy: rozdíl −0,25 až +0,08 ms. V zátěžovém světě přitom sníží geometrii celé scény o 6–15 %. Je to prostor pro hezčí postavy bez významného průměrného zpomalení, nikoli prokázané zrychlení hry.

P95 zátěžové kabiny vyšlo s novými postavami trochu hůře. Kabina při pevném plném rozlišení nesplňuje telefonní cíl P95 ≤ 33,3 ms už s původními modely. Auto a nadhled cíl splnily v obou světech i s novým automatickým LOD. Z těchto krátkých běhů nelze určit příčinu rozdílu kabiny ani potvrdit dlouhodobou plynulost.

## Výsledky

Časy v ms, menší je lepší. Průměr je aritmetický průměr obou běhů; P95 je rozsah jejich samostatných percentilů, nikoli percentil spojených vzorků. „Detail stále“ vynucuje nový LOD 0 a slouží pouze k diagnostice. „Automaticky“ používá běžné přepínání všech tří úrovní.

### Běžný svět: 36 postav, z toho 26 převážených

| Pohled | Modely | Průměr | P95 |
|---|---|---:|---:|
| Kabina vlaku | Původní | 25,35 | 44,25–44,81 |
| Kabina vlaku | Detail stále | 25,42 | 42,80–43,57 |
| Kabina vlaku | Automaticky | 25,33 | 43,58–43,68 |
| Auto | Původní | 24,52 | 30,83–31,27 |
| Auto | Detail stále | 24,64 | 31,15–31,63 |
| Auto | Automaticky | 24,50 | 31,18–31,77 |
| Nadhled | Původní | 21,52 | 25,79–26,93 |
| Nadhled | Detail stále | 21,63 | 27,11–27,26 |
| Nadhled | Automaticky | 21,40 | 25,96–27,19 |

### Zátěžový svět: 148 postav, z toho 74 převážených

| Pohled | Modely | Průměr | P95 |
|---|---|---:|---:|
| Kabina vlaku | Původní | 27,09 | 39,71–42,74 |
| Kabina vlaku | Detail stále | 27,20 | 40,06–41,45 |
| Kabina vlaku | Automaticky | 27,17 | 43,05–43,14 |
| Auto | Původní | 25,82 | 30,10–30,39 |
| Auto | Detail stále | 26,22 | 30,68–31,07 |
| Auto | Automaticky | 25,82 | 30,42–30,51 |
| Nadhled | Původní | 24,02 | 27,30–27,64 |
| Nadhled | Detail stále | 24,12 | 27,17–27,84 |
| Nadhled | Automaticky | 23,77 | 27,26–27,30 |

Ve stresové scéně klesl průměrný počet primitiv celé scény proti původním modelům o 6,21 % v kabině, 7,35 % v autě a 15,47 % v nadhledu. Proti trvalému novému LOD 0 je pokles přibližně 27 %, 30 % a 43 %. Počet kreslicích volání zůstává podobný; samotná výměna meshe postavy jej výrazně nesnižuje.

Nejdelší zachycený snímek všech variant byl 86,3 ms. V měřených intervalech se sekundový záškub neobjevil; první načtení a příprava 3D jsou mimo ně.

## Podmínky a kontroly

- Moto G73 5G, PowerVR BXM-8-256, Compatibility/OpenGL. Zařízení `100.80.203.28:35021`, stejný APK pro oba světy.
- Celkem 36 úspěšných případů: dva světy × tři varianty × tři pohledy × dvě opakování. Druhé opakování obrací pořadí variant.
- Každý případ začíná stejným JSON svého světa. Simulace běží běžným zpracováním hry (`realtime`), nikoli pevným krokem na vykreslený snímek. Po 2 s zahřátí při pauze následuje 8 s skutečného provozu. Ve všech případech ověřena ujetá vzdálenost sledovaného vozidla, prvního vlaku i auta.
- Běžný svět: 24 lidí a 12 králíků. Zátěž: 80 lidí a 68 králíků, včetně dalších čekajících na čtyřech stanicích. Obsazena i prázdná místa ve vagonech a autech.
- Rozlišení je pevné a stejné mezi variantami: kabina a nadhled 2400 × 1080, auto 2000 × 900. Adaptivní změny a doostření při stání jsou z porovnání vyloučené.
- Vozidla a vegetace mají ve všech variantách stejné současné LOD. Shodné měkčí denní světlo (energie slunce 0,27), bez mlhy. Původní varianta vypíná pouze nové postavy.
- Počty postav, příznaky variant a součet konečného rozdělení LOD byly ověřeny v každém případu. Rozdělení LOD v datech je stav na konci, nikoli časový průměr; `payload_visible_nodes` neznamená počet objektů skutečně viditelných kamerou.
- GPU čas není dostupný (`gpu_ms=0`). Časy CPU a fáze kreslení zahrnují čekání a neurčují přesný čas GPU. Paměť zahrnuje zahřáté modelové cache, takže původní varianta není izolované měření paměti pouze starých postav.
- Baterie 49 → 45 %, její teplota na začátku i konci 26 °C, na obou koncích bez nabíječky. Nejde o měření teploty čipu ani dlouhou tepelnou zkoušku.
- Benchmark byl ztlumený a zůstal nainstalovaný. Druhý svět použil stejný APK bez nové instalace. Běžná hra ani nastavení oznámení se neměnily.
- PC: 18 krátkých případů obou světů, tematická sada `view` 240 kontrol, kontroly Android nástrojů 47; vše prošlo. Prohlédnuty skutečné snímky automatického LOD z kabiny a nadhledu zátěže, bez zjevné chyby zobrazení.

## Co ještě ověřit

Postavy byly po měření na přání uživatele převzaté do `main`; zbývá Galaxy Tab A7 a ruční prohlídka blízkých postav na nástupišti, ve vagonech a přechodů při pomalém zoomu a jízdě. Tyto běhy neověřují studenou první přípravu, dlouhé hraní ani ostatní zvířata, která dosud vlastní LOD nemají. Osoby a králíci zůstávají podle dosavadního návrhu stejní ve všech ročních obdobích.

Převzetí zachovává FPS pojistku běžné hry: při trvalém překročení rozpočtu snižuje rozlišení a po klidném úseku ho zkouší obnovit. Nepřepíná samo modely na jednodušší úroveň a nezaručuje FPS při omezení geometrií nebo CPU. Tento srovnávací benchmark měl pojistku vypnutou kvůli shodnému rozlišení variant. Měřicí profil a jeho diagnostické přepínače zůstávají v experimentální větvi.
