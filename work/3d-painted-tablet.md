# Stínové masky a herní LOD pro Galaxy Tab A7

Pilot navazuje na [návrh modelů](3d-model-lod-proposal.md) a [tabletový experiment](3d-model-lod-tablet.md). První herní rozsah: auta, otevřené nákladní vagony a listnáče. Autobusy, lokomotivy, jehličnany a postavy zatím používají současné modely.

## Statické stíny

`scripts/view3d/ground_shadows.gd` promítá zjednodušené siluety domků a vegetace do masek rovných oblastí 8 × 8 jednotek. Maska má 128 × 128 bodů, jednobodové okraje pro návaznost sousedů a mipmapy. Překryvy používají nejvyšší pokrytí, nikoli násobení tmavosti jednotlivých objektů. Jeden region znamená jeden vykreslovaný povrch, nikoli materiál pro každý strom.

Denní a večerní masky se připraví při stavbě 3D. Při přepnutí večera se jen vybere druhá sada. Při úpravě krajiny se znovu sestaví seznam siluet; textury nezměněných oblastí se znovu použijí a nepotřebné se odstraní. Úprava tedy může změnit i sousední oblast, kam stín dosahuje. Příprava spolupracuje s dělením stavby po snímcích. Nejde o LightmapGI ani o čtení celé obrazovky.

Materiál násobí barvu podkladu; bílá mimo siluety ji nemění. Sníh proto zůstává sněhem a tráva trávou. Za zataženého počasí jsou stíny slabší a v mlze se s vzdáleností ztrácejí. Automatická mlha se na tento násobící materiál neaplikuje, aby neobarvila prázdný obdélník masky. Použité režimy `blend_mul`, `unshaded`, `depth_draw_never` a `fog_disabled` popisuje [Godot](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html).

Domky a vegetace s maskou nevrhají zároveň živý sluneční stín. Slučování statických meshí zachovává zapnutí/vypnutí vrhání stínu. Živé stíny vozidel, stanic a infrastruktury zůstávají podle dosavadních pravidel; na A7 jsou v nadhledu vypnuté. Ruční vypnutí 3D stínů skryje i masky.

Omezení: maska leží na vodorovném podkladu těsně nad rovnou silnicí. Neobaluje násep, most či tunel a nestíní okolní stěny ani projíždějící vozidlo. Siluety jsou výtvarné přiblížení, zejména u členité koruny a komína. Zvýšené povrchy masku zakrývají; jejich stíny se tímto pilotem nenahrazují.

## Tři úrovně modelů

- Zblízka oblé karoserie, kola s náboji, zrcátka, členité koruny a prkna vagonů. Uprostřed méně segmentů, v dálce jednoduchá silueta. Společný neprůhledný atlas 512 × 256 s mipmapami vznikl z původního procedurálního návrhu; při hraní se textura negeneruje.
- Velikost v logických pixelech: LOD 0 nad 160 px, LOD 1 nad 60 px, jinak LOD 2. Hystereze 15 %, kontrola každých 250 ms. Změna rozlišení pojistkou nemění prahy LOD.
- Devět sdílených meshí je předpočítaných v `assets/models/painted/`; znovu je vytvoří `experiments/view3d/bake_detail_models.gd`. Na tabletu se jen načtou a přebarví bílé vrcholy karoserie či prken, nikoli sestavují z dílů. Všechny tři barevné varianty vozidla se připraví před změnou vzdálenosti. Přepnutí mění jen sdílený mesh. Mezi úrovněmi se zachovává stejná transformace, nikoli přizpůsobování každému AABB zvlášť. Pohled z auta odpovídá nižší karoserii.
- Listnáče zůstávají v prostorových MultiMesh dávkách; přerozdělí se jen skupiny se změněnou úrovní. Každý strom patří právě do jedné úrovně. Dávky mají ohraničení svého regionu, i když jejich nevyužité pozice ještě obsahují nulové transformace. Barvy jsou po instancích, původní kmeny a zimní sněhové čepice zůstávají.
- Auta a vagony drží barvy ze simulace. Vagon neobsahuje dekorativní bednu z galerie, ukazuje skutečný náklad. Identita vozidel a cestujících, přepínání kabin i skrytí vlastního vozidla zůstávají společné s dosavadní hrou. Výběr ignoruje stínové plochy a neviditelné instance LOD. Při dopadu prstu zachytí i sdílený mesh: změna LOD během krátkého dotyku tak nezmění zachycenou siluetu.

## Ověření

Cílená sada `view` ověřuje počet a barvy stromů, oddělené úrovně, společné meshe, kabinu, výběr, skutečné náklady, hysterezi, den/večer, vypnutí stínů, opakovanou stavbu, odstranění stínů po smazání stromů a návaznost masek. Skutečné PC rendery pokrývají původní a nový blízký nadhled, večer, zimu a pohled z auta. Snímky a logy jsou v systémovém temp.

Profil `painted` v `tools/experiment-3d-android.ps1` srovnává ve stejném APK původní grafiku, samotné masky a masky s herním LOD. Blízký nadhled 20, lokomotiva, auto a autobus; dvě opačná pořadí, 24 případů po 10 s plus zahřátí. Pevné základní rozlišení GPU, bez pojistky i ostření při stání, skutečné časování a rozjetá doprava s kontrolou ujeté vzdálenosti. P95 ≤ 40 ms je kritérium A7; průměr a maxima se hodnotí zvlášť. Běžná hra se při měření neinstaluje ani nepřepisuje, benchmark zůstává nainstalovaný.

Profil `painted_final` navazuje čtyřmi případy s běžným automatickým rozlišením a zapnutou pojistkou: zoom a posun nadhledu, kabina lokomotivy, řidič v mlze a zimní sněžení večer. Každý případ měří 18 s; příprava po snímcích i snímky z displeje leží mimo interval měření. Při změně sezony za hraní se zachová poslední 3D obraz pod hláškou přípravy a po dostavění se obnoví stejná kabina.


## Ladění a cena přípravy

Původní herní politika 120/45 px prošla v `regular` (P95 LOD 23–36 ms), ale ve `stress` řidič v jednom opakování dosáhl 40,045 ms. Proto není finálním nastavením. Samotné masky nezaručují zrychlení: přidávají průhledné plochy, zatímco v nadhledu A7 už ani předtím neběžel živý sluneční stín. Smysl má hodnotit společně masky a levnější vzdálené meshe, nikoli slibovat ušetření celé ceny slunečního stínu.

První verze navíc sestavovala modely z dílů až na zařízení. Celá synchronní příprava měla v zátěži asi 2,7 s proti 0,32 s původní krajiny; po rozdělení se objevil i úsek práce kolem 73 ms. Finální větev proto používá předpočítané meshe a při kreslení masek umí předat snímek i mezi jednotlivými siluetami uvnitř regionu. Tyto časy jsou mimo měření provozu a nelze je zaměňovat za P95 hraní.


## Finální měření na A7

Pevné rozlišení 1280 × 768, bez pojistky, politika 160/60 px, dvě opačná pořadí ve stejném APK. Svět `stress`: 32 silničních vozidel, 5 vlaků, skutečně ujeté vzdálenosti v každém případě.

| Pohled a varianta | P95 ms (rozsah) | Průměr ms | Maximum ms |
| --- | ---: | ---: | ---: |
| Blízký nadhled, původní | 31.52–33.55 | 28.89 | 51.47 |
| Blízký nadhled, masky + LOD | 30.38–37.95 | 28.24 | 57.30 |
| Kabina vlaku, původní | 31.80–38.08 | 27.93 | 71.18 |
| Kabina vlaku, masky + LOD | 39.22–39.78 | 29.36 | 66.78 |
| Řidič auta, původní | 31.60–39.68 | 28.67 | 53.47 |
| Řidič auta, masky + LOD | 31.98–39.59 | 28.72 | 58.75 |
| Autobus, původní | 35.26–38.67 | 28.69 | 57.95 |
| Autobus, masky + LOD | 39.03–39.70 | 29.70 | 55.98 |

Všech osm finálních LOD průchodů za jasna splnilo P95 ≤ 40 ms; nejmenší rezerva je jen asi 0,2 ms v kabině. Nejde o zrychlení všech pohledů: průměr se podle pohledu zvýšil až zhruba o 1,4 ms. Rozptyl referencí mezi opakováními je výrazný; rozdíly nelze vydávat za čistý čas GPU. Maxima 40–67 ms u LOD zůstávají samostatnou otevřenou věcí.

Automatické rozlišení a pojistka ve `stress`, po 18 sekundách:

| Případ | P95 ms | Průměr ms | Maximum ms | Konečné rozlišení |
| --- | ---: | ---: | ---: | --- |
| lod_zoom | 33.54 | 26.33 | 66.47 | 1280 × 768 |
| lod_cab | 31.93 | 26.75 | 66.35 | 1600 × 960 |
| lod_driver_fog | 41.81 | 28.82 | 83.95 | 1088 × 653 |
| lod_evening_snow | 34.84 | 28.39 | 72.34 | 1280 × 768 |

**Mlha u řidiče nesplnila limit**: P95 41,81 ms v celém 18s intervalu, i když pojistka přešla na stupeň 1. Z těchto souhrnů nelze oddělit náběh od ustáleného stavu ani připsat zhoršení jen LOD. V mlze tedy není ověřeno 25+ FPS; potřebuje delší měření s časovými okny a podle výsledku úspornější LOD či rozlišení. Ostatní tři případy limit drží.

Příprava finálního světa bez dělení vykázala asi 1,42–1,47 s, proti původním 0,31–0,32 s. Při dělení měly první tři případy nejdelší úsek práce asi 51–54 ms. Nejde o čas celého snímku a příprava není součástí výše uvedeného P95. První vstup proto stále stojí delší čekání pod hláškou; optimalizace a tepelné ověření ve vlastním kolejišti zůstávají v plánu.

Ve vydání 0.8.0 bylo herní zapnutí omezené na Android s Adreno 610. Na následné rozšíření samotných modelů bez omezení GPU navazuje [ověření s pojistkou](3d-models-all-platforms.md); stínové masky zůstávají samostatnou tabletovou politikou. Cílená sada `view` prošla 176 kontrolami včetně změny meshe mezi stiskem a uvolněním. Finální skutečné snímky z tabletu byly prohlédnuté v nadhledu, kabině i u řidiče v mlze. Běžná hra nebyla přepsaná; žádné vydání se nepřipravovalo.

[Strojově čitelné výsledky všech běhů a SHA-256 APK i modelů](benchmarks/3d-painted-tab-a7-2026-11-12.json). Snímky a původní logy jsou v adresářích systémového temp uvedených v tomto souboru.
