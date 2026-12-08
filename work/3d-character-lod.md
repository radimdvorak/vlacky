# Člověk a králík – první LOD postav

14. 11. 2026, PC, Compatibility/OpenGL. První hratelný krok v `experiment/3d-pc`; do `main` zatím nepřevádět bez posouzení vzhledu a měření na zařízeních.

## Podoba

- Člověk: oblé tělo, boty, krátké ruce, jednoduché vlasy, oči a nos. Původní barva oblečení zůstává barvou hráčova cestujícího.
- Králík: dlouhé lehce rozevřené uši, růžový vnitřek, čumáček, tlapky a ocásek. Původní světlá srst; úrovně zachovávají délku uší a polohu hlavy.
- LOD 1 ubírá obličej a jemnou geometrii, LOD 2 ponechává barevnou siluetu a hlavu, u králíka dlouhé uši. V nejvzdálenější úrovni se drobné končetiny spojují s tělem.
- Postavy podle původního zadání nemění podobu s ročním obdobím a nedostávají sněhové čepice. Mapa má původní 2D kresbu. Stanice kolem nich používá své sezonní varianty.

## Zapojení

`scripts/view3d/character_models.gd` připravuje geometrii, `model_lod.gd` ji ukládá a sdílí stejnou cestou jako vozidla. Člověk sdílí model podle barvy a úrovně, králík podle úrovně bez zbytečných kopií pro osobní barvu cestujícího. Každá postava je jeden sloučený mesh s původním materiálem; nevzniká další textura, průhledný přechod nebo vykreslovací průchod.

Všechny tři úrovně vznikají před použitím a během postupné přípravy 3D lze jejich stavbu rozdělit do snímků. Při zoomu se přepíná připravený mesh na stejném uzlu; vlastní poloha, natočení, měřítko a vrstvy pro pohled z vozidla zůstávají stejné. Nový cestující vložený do už připraveného světa si případný chybějící model připraví při prvním zobrazení, nikoli při následných přechodech LOD.

Prahy promítnuté výšky jsou 70 a 25 bodů obrazovky s dosavadní 15% rezervou proti přeskakování. Kontrola běží ve stávajícím intervalu 250 ms a počítá i skutečné měřítko pasažéra v autě či autobusu. Viditelnost cestujících za skly i skrytí vlastního vozidla z kabiny se zachovává.

Při kontrole stanice se opravily související rozměry a usazení: plošina ve 3D nyní používá společný obrys s mapou a náklad i postavy stojí na jejím povrchu ve výšce 0,14. `PayloadPose.support_kind` je pouze čtený údaj pro projekci, nemění JSON uloženého světa.

## Geometrie

Skutečné počty trojúhelníků sloučeného modelu, nikoli odhad FPS:

| Model | Původní | LOD 0 | LOD 1 | LOD 2 |
|---|---:|---:|---:|---:|
| Člověk | 396 | 1 944 | 376 | 60 |
| Králík | 768 | 2 184 | 560 | 96 |

Zblízka je nový model detailnější a dražší než původní. Ve střední a vzdálené úrovni geometrie ubývá; počet kreslicích volání na postavu se samotným LOD nesnižuje. [Měření Moto G73](3d-character-phone.md) ukázalo podobný průměrný čas snímku proti původním modelům; zátěžová kabina měla trochu horší P95. První příprava, izolovaná paměť a tablet zatím změřené nejsou.

## Ověření

- Cílený `view`: 237 kontrol; `station_placement`: 43 kontrol. Nové scénáře ověřují všechny tři úrovně, úbytek geometrie, společné kotvy, sdílení barev, zachování uložení, naložení do vagonu, výšku na nástupišti, viditelnost za skly auta, vrstvu vlastní kabiny a stabilitu u prahů.
- Skutečně vykresleno 32 záběrů: původní model a tři vynucené LOD, nástupiště a vagony, jaro/léto/podzim/zima. Navíc čtyři skutečné mapy 2D. Barvy postav zůstávají stejné po celý rok.
- Fotoaparát, projekce, rozlišení, transformační kotvy a sdílený herní stav jsou v porovnání kontrolované a nemění se mezi úrovněmi. U zvětšeného LOD 2 se záměrně ukazuje jeho hrubá geometrie, která je v běžné hře vidět až pod přibližně 25 body výšky.
- PNG a logy pouze v systémovém temp; [manifest snímků a geometrie](benchmarks/3d-character-captures-2026-11-14.json). Konečný běh dokončen s kódem 0 bez chyb skriptů nebo rendereru.

Ostatní zvířata mají stále původní jediný model. Jejich LOD, reálné přechody při delším hraní a výkon se posoudí v dalším kroku.

## Převzetí do main

> Pozdější stav (2026-12-08): model člověka nahradila malovaná hračka z [character-art-ii.md](character-art-ii.md). Původní člověk popsaný v této studii je jen v historii (`1b6056f` na větvi `experiment/character-art-ii`); `character_capture.gd` u člověka místo něj ukazuje LOD 0 jako referenci.

Začleněno nad verzí 0.10.0 včetně nové výšky postav na hřišti; usazení na nástupišti její hodnotu zachovává. Úplná sada při začlenění: 2 399 kontrol bez chyby, včetně hřiště a FPS pojistky. Skutečný renderer znovu vytvořil 32 srovnávacích snímků a čtyři sezonní mapy; snímky jsou pouze v temp. Osoby a králíci mají tři úrovně LOD a po celý rok stejné barvy; ostatní zvířata vlastní LOD zatím nemají. [Výsledky telefonu a zbývající ověření A7](3d-character-phone.md).
