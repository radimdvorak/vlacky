# Lampy: předpočítané povrchy a světelný LOD

Měření porovnávací scény z 15. 11. 2026. Hybridní renderer nyní sdílí také běžná hra s ukládanými lampami; tabulky zachovávají výsledky konkrétního tehdy měřeného prototypu. **Doporučení: pokračovat hybridem; na Moto G73 splnil ve všech čtyřech pohledech P95 ≤ 33,3 ms.** PC nepotvrdilo jednoznačnou úsporu. Před integrací zbývá A7, počasí, dlouhý provoz a obnova cache při stavění.

## Co je vyzkoušené

- Jeden předvýpočet světelných skvrn pro zem a vozovku; pevné modely dostávají vzorky podle polohy, výšky a normály. Výsledek používá UV2/emisi původních materiálů bez dalšího průchodu. Zachovává i opravu materiálů pro PowerVR.
- Živá světla v hybridu ovlivňují pohyblivé objekty. Statická vrstva je z jejich masky vyřazená, takže se osvětlení nesčítá dvakrát. Kabina má nejvýše 4, blízký nadhled 2, vzdálený 0 světel. Výběr má hysterezi a postupné zhasínání.
- Změna den/večer ani kamery nevyvolává další předvýpočet. Změna řady lamp zatím přepočítá celou cache.
- Je to přibližné místní osvětlení, nikoli GI: bez odrazů a bez stínů od lamp. Budovy mají hrubší vzorkování, vegetace v MultiMesh a průhledné povrchy cache nepřebírají. Světlo může projít zdí. Plochy mostů a přechody mezi různými výškami ještě potřebují doladit. Obrazy různých technik proto nejsou fyzikálně shodné.

## Telefon: Moto G73 / PowerVR BXM-8-256

Zátěžový svět, 80 lamp, skutečná jízda. FPS jsou odvozené z průměru časů dvou opakování; P95 je rozsah samostatných výsledků, nikoli sloučený percentil.

| Pohled | Původní 4 světla: FPS / P95 ms | Hybrid: FPS / P95 ms | Živá světla v hybridu |
|---|---:|---:|---:|
| Kabina vlaku | 34,0 / 49,8–57,2 | **43,8 / 25,6–27,5** | 4 |
| Řidič auta | 30,1 / 43,9–44,6 | **40,8 / 31,7–32,1** | 4 |
| Blízký nadhled | 24,2 / 49,3–52,3 | **41,7 / 26,4–27,7** | 2 |
| Vzdálený nadhled | 32,4 / 37,4–39,0 | **45,5 / 25,6–27,8** | 0 |

Samotná cache bez živých světel dosáhla P95 25,3–27,3 ms. Proti levné dekorativní záři přidává hybrid v autě přibližně 2,4 ms do průměrného snímku (22,1 → 24,5 ms); lépe ale osvětluje vozidla i okolí. Výpočet cache trval **371–391 ms** mimo interval jízdy. Nejdelší finální snímek telefonu byl 87,5 ms (cache 87,4 ms, hybrid 86,7 ms), takže splněný P95 neznamená každý snímek pod limitem.

Telefon: viewport **1600 × 720**, MSAA vypnuté, běžné herní materiály, FPS pojistka vypnutá, strop FPS 0. Pokus požádal o vypnutí VSync, Android přesto hlásil **VSync 1**; výsledky nejsou měření neomezeného výkonu GPU. Telefon nebyl na nabíječce, v průběhu obou pracovních běhů teplota 26 → 30 °C a baterie 26 → 21 %. Není to zkouška dlouhodobého zahřátí.

## PC: RTX 4060 Laptop / i7-13700H

1280 × 720, 2× MSAA, VSync i strop FPS vypnuté. Stejných 40 případů, po 4 s místo telefonních 6 s.

| Pohled | Původní 4 světla: FPS / P95 ms | Hybrid: FPS / P95 ms |
|---|---:|---:|
| Kabina vlaku | 125,7 / 8,3–10,4 | 124,3 / 7,8–10,6 |
| Řidič auta | 112,3 / 9,6–11,8 | 106,3 / 9,5–11,5 |
| Blízký nadhled | 103,7 / 10,7–11,0 | 104,3 / 10,6–10,7 |
| Vzdálený nadhled | 99,8 / 10,8–12,9 | 104,3 / 10,8–10,9 |

PC nedokazuje všeobecné zrychlení; rozdíly jsou malé a mezi opakováními se mění. Příprava cache **182–294 ms**, 45 622 vrcholů, textura 613 × 485 včetně pomocného pásu (pole 613 × 483). V ukázkovém záběru přibylo přibližně 2,7 MB hlášené videopaměti; není to přesné měření celé paměťové režie. Dva snímky přesáhly 100 ms: 515 ms **bez lamp** a 528 ms s dekorativní září. Příčina není určená. V přerušeném vývojovém běhu telefonu byl i snímek 1 757 ms v kabině samotné cache; finální běh jej nezopakoval. Nelze z toho tvrdit, že špičky zmizely nebo že byly kompilací shaderů.

## Metoda a ověření

- 5 variant × 4 pohledy × 2 opačná pořadí: **40 případů na každém zařízení**. Varianty: žádné lampy, dekorativní záře 80 lamp, původní 4 reflektory, cache a hybrid. Zátěž zahrnuje 5 vlaků a 32 aut.
- Každá varianta načte stejný výchozí JSON v rámci zařízení. PC a telefon mají vlastní otisk světa, nelze z jejich rozdílu přímo vyvozovat poměr výkonu hardwaru. Teplý start 1,5 s v pauze; měření běžnou herní simulací, ne pevným krokem. Ověřena ujetá vzdálenost vlaků, aut i zvoleného vozidla. Zvuk vypnutý, večer bez mlhy.
- Časy zahrnují celý snímek a špičky se nefiltrují. Příprava cache a zachycování zastavené scény jsou mimo zamýšlený interval měření; telefonní snímky používají standardní třísekundovou pauzu benchmarku před rozjezdem.
- Cílená grafická kontrola prošla: přechody 4/2/0 světel, den/večer bez nového výpočtu, masky po obnovení kamery, skrytí vlastního vozidla, stejný uložený svět a obnovení původních modelů po vypnutí cache. Během všech měřených hybridních snímků se kontroluje viditelnost statické vrstvy.
- 18 finálních PC snímků: stejné kamery ve třech technikách, všechny čtyři roční doby, navíc kabina vlaku a auta v létě. Telefon má párové snímky auta a nadhledu. Lampy mají zimní čepici a sdílené prostorové dávky; nový pokus nemění dřívější ilustrační 2D model. Tělo lampy vlastní modelový LOD zatím nemá, světelný LOD je nyní sdílený i s běžnou hrou.
- [Úplná data finálních běhů](benchmarks/lamps-hybrid-2026-11-15.json), [spuštění a omezení prototypu](../experiments/lamps/README.md). PNG a logy zůstávají v systémovém temp. Benchmark byl aktualizovaný přes stávající izolovanou instalaci a ponechaný v telefonu; běžná hra se nezměnila.

## Další ověření

Změřit A7 a mlhu/sníh, delší teplotní běh a skutečné změny kolejiště. Zmenšit či rozdělit první předvýpočet a obnovovat jen okolí změněné lampy. Doladit sytost na světlých fasádách, vzorkování stěn, vyvýšené plochy a zakrytí zdmi. Potom porovnat 2/4 světla v kabině a FPS pojistku. Standardní ovládání, Zpět/Znovu a ukládání jsou již zapojené.

Technický podklad: [Godot BaseMaterial3D – UV2 a emise](https://docs.godotengine.org/en/4.7/classes/class_basematerial3d.html). Vestavěné LightmapGI se do tohoto uživatelsky stavěného světa za běhu nezapojovalo.

## Současné herní zapojení

Lampy jsou ve Stavbách, jednotlivě i řadou po zvoleném silničním/kolejovém úseku. Přesun, otočení, koš a historie používají stejné stavby jako zbytek hry; formát světa 30 zachovává načítání starších světů včetně lampových světů verze 29. Řada je jeden krok historie. Při změně kolejiště se staré osvětlení odstraní a z aktuálního modelu se připraví nové; den a večer přepínají jen intenzitu. Pohyblivé závory, výhybky, houpačky a vrata depa se do statického světla nezapečou. Drobné rostliny u patky mají volné místo ve 2D i 3D. Počet lamp je omezený na 256 na svět. Předvýpočet je stále přibližný a celkový; mosty a zakrytí zdmi zůstávají v plánu.

Herní integrace byla ověřena vlastními scénáři stavění, manipulace, načítání a přestaveb 3D, dále skutečným renderem všech čtyř období ve 2D i 3D. Přesná starší čísla z telefonu nejsou novým měřením této integrace ani výkonovou zárukou pro libovolné kolejiště.
