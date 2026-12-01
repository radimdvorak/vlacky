# Lampy: PC pokus a výkon

15. 11. 2026, větev `experiment/lamps-pc` nad `0f8569c`. [Naměřená data a souhrny všech případů](benchmarks/lamps-pc-2026-11-15.json), [spuštění prototypu](../experiments/lamps/README.md).

## Výsledek

Běžné snímky s 20 i 80 lampami mají na tomto PC rezervu; zachycené půlsekundové špičky ale vyžadují samostatné prověření. Skutečná světla proti samotné svítící hlavici a plošné záři viditelně osvětlují také auta a okolní objekty. Nejčitelnější výkonnostní dopad se ukázal v zátěžovém pohledu řidiče. Rozdíl mezi limitem dvou a čtyř světel byl menší než rozptyl běhů; toto měření neprokazuje, že dvě světla jsou na PC rychlejší než čtyři.

Pro další PC prohlídku lze ponechat čtyři nejbližší světla bez stínů. Před integrací ověřit obě možnosti na telefonu a A7 a dořešit herní zapojení. FPS silného PC nelze přepočítat na mobilní zařízení.

### Řidič, 80 lamp

Průměr je aritmetický průměr časů dvou běhů; FPS = 1000 / tento čas. P95 je rozsah samostatných percentilů obou běhů, nikoli jejich průměr nebo percentil spojených vzorků. Špičky se z dat neodstraňovaly.

| Svět | Varianta | Průměr ms | FPS | P95 ms |
|---|---|---:|---:|---:|
| Běžný | Bez lamp | 5,84 | 171 | 6,39–6,45 |
| Běžný | Záře, 80 lamp | 6,47 | 155 | 6,59–7,52 |
| Běžný | Záře + 2 světla | 6,21 | 161 | 6,54–7,35 |
| Běžný | Záře + 4 světla | 6,04 | 166 | 6,48–6,75 |
| Zátěžový | Bez lamp | 7,45 | 134 | 8,37–8,62 |
| Zátěžový | Záře, 80 lamp | 8,75 | 114 | 9,19–11,07 |
| Zátěžový | Záře + 2 světla | 11,61 | 86 | 10,75–11,40 |
| Zátěžový | Záře + 4 světla | 11,90 | 84 | 10,71–13,44 |

Zátěžové varianty se skutečnými světly měly v prvním opakování dlouhý snímek, který zvyšuje uvedený celkový průměr. **Samostatně druhé opakování stejného řidičského případu:** 130 FPS bez lamp, 122 se září, 102 se dvěma světly a 102 se čtyřmi. Časy 7,71 → 8,19 → 9,78/9,77 ms; v těchto čtyřech případech nebyla půlsekundová špička. Tento výřez nenahrazuje úplné výsledky v tabulce.

V kabině vlaku a blízkém nadhledu se malé rozdíly překrývají s variabilitou běhů; záporný rozdíl proto nepovažovat za zrychlení díky lampám. Nejvyšší P95 libovolného případu byl 8,26 ms v běžném a 13,44 ms v zátěžovém světě. Všechny případy tedy splnily zde používaný PC cíl P95 ≤ 33,3 ms, nikoli záruku každého snímku.

### Dlouhé snímky

V devíti z 84 měřených případů byl alespoň jeden snímek delší než 100 ms, maximum **522,64 ms**. Objevily se i bez lamp a v jednom případě také ve druhém opakování. Příčina nebyla v tomto pokusu profilovaná; není prokázané, že jde pouze o překlad shaderů. Neoznačovat celý provoz za bez záškubů a neodečítat je z průměru. Před integrací samostatně prověřit první aktivaci světel a tyto špičky.

## Podmínky

- Intel Core i7-13700H, NVIDIA GeForce RTX 4060 Laptop GPU, ovladač OpenGL NVIDIA 617.14, Godot 4.7.2, Compatibility/OpenGL.
- Pevné 1280 × 720, 2× MSAA, VSync vypnutý, bez stropu FPS a bez dynamické pojistky rozlišení. Jde o průchodnost bez omezení FPS, ne o předpověď FPS hry se zapnutou synchronizací.
- Běžný svět má 3 vlaky a 10 silničních vozidel; zátěž 5 vlaků a 32 vozidel. V každém světě stejný uložený výchozí JSON pro všechny varianty. Je to skutečný provoz (`realtime`), nikoli pevný krok na vykreslený snímek.
- 0 lamp, 20/80 se září, 20/80 s limitem dvou a čtyř světel. Tři pohledy × sedm variant × dvě opakování × dva světy = **84 případů**. Druhé opakování obrací pořadí variant.
- 1,5 s zahřátí při pauze, poté 4 s jízdy; potvrzená ujetá vzdálenost vlaků, aut a zvoleného vozidla ve všech případech. Při dlouhém snímku může běžná simulace urazit méně, takže se další záběr nemusí mezi běhy přesně shodovat. Není to izolovaný test statické geometrie ani izolovaný čas GPU.
- Herní večer bez mlhy. Běžné osvětlení a stíny světa jsou stejné mezi variantami; místní světla ani sloupy nepřidávají další živé stíny. Rozsvícené hlavice a lokální skvrny zůstávají i mimo dosah skutečných světel.
- Limit 2/4 je velikost fondu, ne vždy počet skutečně aktivních světel. V zátěžovém nadhledu s 20 lampami byly při limitu čtyři v dosahu tři. Skutečné průměry a maxima jsou v datech.
- Lampy jsou rozložené po celém světě; nadhled je **blízký**, ne snímek všech 80 lamp najednou. Instance se vyřazují po prostorových dávkách. Samostatný nejhorší případ se všemi lampami v jednom záběru zatím není změřený.
- Počty kreslicích volání, primitiv, videopaměť a CPU čas přípravy lamp jsou zaznamenané pro každý případ. Videopaměť zahrnuje celý svět a zahřáté cache, nikoli jen lampy. GPU čas nebyl samostatně měřený. Zvuk je ztlumený, ukládání a automatické aktualizace vypnuté; běžná hra se neměnila.

## Prototyp a ověření

- Samostatný PC pokus, bez nové položky v herní nabídce a bez změny JSON modelu světa. Presety 0/20/80, úsporná záře nebo 2/4 místní světla, původní simulace i herní kamery. [Ovládání a příkazy](../experiments/lamps/README.md).
- Řada tahem po existující silniční křivce: náhled, rozestup podle délky trasy, držení strany, vynechání vybraných překážek a blízkých lamp, jedno Zpět pro celý tah. Skutečné události myši vytvořily řadu a vrátily ji; uložený svět zůstal shodný. Ověřené také rozsvícení večer, zhasnutí skvrn i skutečných světel ve dne a zachování počtu přestaveb 3D.
- Výpočet řady: **8 kontrol bez chyby**, včetně opačného směru, stálého počátku při prodlužování, bodového tahu a délky oblouku. Sdílený 3D experiment: **143 kontrol bez chyby**. Opravený zastaralý odkaz jeho nástrojů na původní tlačítko Pohled a kontrola večera po dřívějším změkčení denního světla; herní osvětlení se touto opravou testu nemění.
- **24 skutečných srovnávacích záběrů**: stejný zastavený výchozí svět, kamera a rozmístění pro záři / 2 / 4 světla; srovnání s nulou lamp. Všechna období v nadhledu, v létě navíc kabina a řidič. Kontrolovány shodné kamery a podpisy rozmístění. [Manifest snímků](benchmarks/lamp-captures-2026-11-15.json). Navíc čtyři skutečné mapy s 2D ilustrací lamp. PNG jsou jen v temp.

| Vlastnost | Stav prototypu |
|---|---|
| Jaro/léto/podzim | Stejný sloup; sezonní krajina kolem něj |
| Zima ve 2D a 3D | Bílá čepice na hlavici, ověřené snímky |
| Sdílení 3D modelů | Tělo, svítící hlavice a skvrny v prostorových dávkách |
| LOD drobností | Zatím chybí vzdálenostní zjednodušení záře; používá se vyřazování celých dávek |
| Změna večera | Živé přepnutí světla a hlavice, bez přestavby geometrie |

## Co zbývá

Telefon a A7, den a mlha, dlouhé hraní a širší záběr s mnoha lampami. Dále kompletní nástroj Stavby/Ruka, jednotlivé přesuny a otáčení, Znovu a uložení, větvení tahu na křižovatkách, průjezdné profily, mosty a náspy, maskování skvrn a zakrytí světla zdmi. Lampy zatím nepřenášet do běžného `main` jako dokončenou funkci. Doporučení pro nejbližší krok: posoudit podobu na stejných snímcích a pak měřit 2/4 světla na mobilních GPU.

Podklady pro volbu: [SpotLight3D v Godotu 4.7](https://docs.godotengine.org/en/4.7/classes/class_spotlight3d.html), [prostorové dávky MultiMesh a jejich limity světel](https://docs.godotengine.org/en/4.7/classes/class_multimesh.html). Limit 2/4 je konzervativní experimentální volba, nikoli výsledek telefonního měření.
