# Detaily 3D podle vzdálenosti

Schválený postup: nejprve Moto G73, potom Galaxy Tab A7; po výsledcích telefonu uživatel schválil pokračování na tabletu v této práci a commit ověřených kroků. Kritérium plynulosti (od 2026-11-12): tablet P95 ≤ 40 ms (25+ FPS), telefon a PC P95 ≤ 33,3 ms (30+ FPS), viz AGENTS.md. Starší měření níže používají původní limit 33,3 ms pro oba. Zachovat Compatibility/OpenGL, společnou simulaci, současné rozlišení a nastavení vyhlazování.

## První pokus na telefonu

1. Změřit výchozí `regular` a `stress`, nadhled, kabiny a pohyb kamery při běžném herním časování a skutečně jedoucí dopravě. Uchovat otisk sestavení a světa, P95, průměr, maximum, vykreslovací volání a paměť.
2. Omezit vzdálené trsy a květiny. Oddělit drobnosti od základní krajiny, zachovat deterministické umístění. Použít malé prostorové dávky, nativní visibility ranges a hysterezi; během jízdy nevytvářet geometrii. Siluety stromů, domy a dopravu zachovat.
3. Vyzkoušet jemnou kresbu střechy a dřeva na domcích a štěrku na náspu. Sdílené neprůhledné textury s mipmapami; zachovat dávkování po materiálu a oblasti. Nové drobnosti bez dalších stínů, světel a průhledných vrstev. Nejprve malý rozsah, ne přestavba všech modelů.
4. Porovnat vypnutý pokus, samotné omezování drobností a celý pokus ve stejném sestavení. Zkontrolovat skutečný obraz telefonu, přechody při zoomu a jízdě, zimu a večer. Přijetí: žádné znatelné zhoršení proti základu, P95 ≤ 33,3 ms a pokud možno rezerva k 30 ms; zaznamenat i delší špičky a zahřátí. P95 není záruka každého snímku nad 30 FPS.
5. Do ověření na tabletu ponechat jeho současný vzhled a nastavení. Měření používá jen oddělený benchmark s `-KeepInstalled`; skutečné kolejiště se nepoužívá.

## Stav po tabletu a další kroky (2026-11-12)

**Hotovo (0.7.0):** vzdálené trsy a květiny ustupují (visibility range 24, hystereze 3, dávky ~10 × 10 jednotek), textury domků a štěrku, na všech zařízeních. Tablet: omezení drobností šetří 3–4 ms, textury nic nestojí. Louka, stíny a obloha změřeny profilem `cost`; slabší GPU mají lehčí úroveň (stín jen v kabině a řidiči, kmeny a keře bez stínu). Podrobnosti: [3d-visual-quality.md](3d-visual-quality.md).

**Důsledek, který nebyl záměr:** visibility range se počítá od kamery. Nadhled je 34 a více jednotek od středu, takže trsy a květiny jsou v nadhledu skryté úplně a vidět jsou jen z blízka (kabina, řidič, zoom).

**Co zbývá s ohledem na LOD, v doporučeném pořadí:**

1. **Rozsah podle pohledu a zoomu: hotovo** na všech zařízeních (`View.detail_range_for`, `set_detail_zoom`). Na tabletu zoom zdražil o 2 ms a P95 dosáhl 33,8 ms (limit 33,3), zapnuto na žádost uživatele; sledovat při hraní. Na telefonu zatím neměřeno.
2. ~~Další druhy objektů s vlastním dosahem~~ **zamítnuto:** úplné skrytí řádků polí, plotů a živých plotů ušetřilo v `regular` 0,6–1,9 ms a ve `stress` nic (původní návrh: řádky pole (`slab`, nejvíc instancí), ploty a živé ploty, kmeny a koruny keřů, kontaktní kruhy. Cíl je méně instancí a vykreslovacích volání v nadhledu; siluety stromů a domy zůstávají.
3. ~~Stíny podle vzdálenosti~~ (znovu zkoušeno s limitem 40 ms a dynamickým rozlišením: statické přiblížení se stínem P95 56–68 ms, také „jen ve stání“; zamítnuto) **zamítnuto na tabletu:** stín při přiblížení stál 8–12 ms P95 a přepnutí přidávalo záseky ([měření](3d-visual-quality.md)). Místo toho **hotovo:** kontaktní kruhy pod stromy a domky se protahují od slunce (falešný stín, [měření](3d-visual-quality.md)).
4. **Mesh LOD a LOD celých modelů** (domky, vozidla, jehličnany) jen pokud měření ukáže přínos: modely jsou už nízkopolygonové a MultiMesh přepíná viditelnost celé dávky, ne jednotlivé instance. Automatické `ImporterMesh` LOD pro procedurální `ArrayMesh` nezavádět bez důkazu.
5. **Měření:** stejné APK a světy `regular` i `stress`, skutečná doprava, nově také delší běh (teplo, ojedinělé snímky 55–68 ms) a snímky displeje. Rezerva tabletu v `stress` je jen asi 1 ms.

## Rozsah prvního provedení

- Trsy a květiny jsou v dávkách přibližně 10 × 10 jednotek 3D světa. Končí ve vzdálenosti 24 jednotek od středu AABB s hysterezí 3 jednotky. Základní krajina, stromy, ploty, pole a vozidla zůstávají.
- Domky sdílejí neutrální atlas 256 × 256 a barvu dál nesou vrcholy. UV souřadnice přežijí sloučení domku i regionu. Bílá část atlasu zachovává jednobarevné stěny a zasněženou střechu.
- Štěrk má opakovanou texturu 128 × 128 se souřadnicemi odvozenými z polohy ve světě; velikost kamínků se nemění podle délky kolejového segmentu. Násep zůstává jednou dávkou bez stínu. Obě textury mají mipmapy; nejde o průhledné překryvy.
- Textury se zjednodušují mipmapami. V prvním pokusu se nepřepínají celé modely domků ani různé materiály podle vzdálenosti; toto omezení drží nízký počet dávek a nevytváří přeskoky povrchu.
- Android má pokus automaticky jen na PowerVR BXM-8-256. Adreno 610 a neznámé GPU ponechávají původní větve kresby. PC slouží také pro kontrolu vzhledu.

## Podklady

- [Godot: mesh LOD](https://docs.godotengine.org/en/stable/tutorials/3d/mesh_lod.html), [visibility ranges a omezení prolínání](https://docs.godotengine.org/en/stable/classes/class_geometryinstance3d.html), [mipmapy](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html#mipmaps-generate).
- Výchozí měření: [telefon a vzhled](3d-visual-quality.md), [pohyb kamery na tabletu](3d-camera-performance.md).

## Telefon: výsledek 2026-11-11

[Data, otisk APK a světa](benchmarks/3d-details-moto-g73-2026-11-11.json). Moto G73, PowerVR BXM-8-256, Compatibility, obraz 2000 × 900, stíny zapnuté, MSAA vypnuté. Celkem 30 případů: tři varianty v pěti pohledech a dvou velikostech provozu. Profil `details` střídá varianty v jednom APK, vždy z čerstvé kopie stejného světa. Skutečné časování, 2 s zahřátí při pauze a 8 s měření, ověřená jízda vlaků i aut. Časy jsou celé snímky včetně čekání, nikoli čistý GPU čas.

P95 v ms, původní vzhled → omezení drobností a textury:

| Pohled | Běžný svět | Zátěžový svět |
| --- | ---: | ---: |
| Nadhled | 24,06 → 22,86 | 24,32 → 22,77 |
| Kabina vlaku | 21,90 → 21,88 | 22,95 → 23,25 |
| Řidič auta | 28,06 → 27,76 | 30,95 → 32,40 |
| Zoom | 29,20 → 28,39 | 30,44 → 28,64 |
| Posun se zoomem | 27,61 → 25,46 | 29,15 → 27,12 |

- P95 zůstává pod 33,3 ms, ale auto v zátěži má rezervu jen 0,9 ms a je asi o 1,5 ms pomalejší. Cíl rezervy kolem 30 ms tedy není splněný v každém pohledu; dlouhodobé zahřátí ještě není ověřené. Jde o jeden srovnávací průchod, malé rozdíly mohou být šum.
- Průměr nového vzhledu 17,6–22,6 ms v běžném světě a 19,5–24,0 ms v zátěži. Ojedinělé delší snímky přetrvávají: maxima nového vzhledu 37–58 ms (běžný) a 48–51 ms (zátěž). P95 není garance minimálních 30 FPS.
- Omezení drobností snižuje v nadhledu počet vykreslovacích volání přibližně o 14. Textury přidají proti samotnému omezení zhruba 7–16 volání podle pohledu; výsledný nadhled je téměř na původním počtu. Cena textur v monitoru video paměti je přibližně 63 kB, nejde o celkovou paměť procesu. Příprava geometrie je přibližně o 20–30 ms delší než původní větev, mimo měřenou jízdu.
- PC skutečný render prošel 115 kontrolami včetně UV po sloučení, mipmap, zachování světa a vypnutí pokusu pro tablet. Detailní snímky, letní i zimní prostředí a kabiny byly zkontrolovány. `view` má 66 kontrol bez chyby chování; jeden běh prošel celý, další skončil již známým hlášením 4 objektů a 1 prostředku při ukončení, takže tento druhý běh není čistě úspěšný.
- Skutečné snímky telefonu z nadhledu a kabiny potvrdily vykreslenou scénu a kresbu štěrku a střech. Screenshoty a úplné logy zůstávají v systémovém temp. Benchmark zůstal nainstalovaný, běžná hra se neaktualizovala.
- První pokus nového profilu měl příliš dlouhé zprávy pro limit Android logu; byl přerušen a do výsledků není započítaný. Nový krátký přenos má kontrolu délky a všech 30 výsledků prošlo validací.
