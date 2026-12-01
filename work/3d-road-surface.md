# Mezery v zatáčkách 3D silnic

15. 11. 2026, PC, Godot 4.7.2, Compatibility/OpenGL. Oprava nad `f8729d6`, oddělená od rozpracovaných zvířecích modelů.

## Příčina a oprava

`world_view.gd::_strip` kreslí pro každý úsek samostatný obdélník. Při změně směru se obdélníky uvnitř zatáčky překryjí, ale na vnější straně zůstane trojúhelníková mezera. Ve stejné podobě jako na uživatelském snímku se to podařilo reprodukovat na jednoduché silnici ve tvaru S i u odbočky.

Nový `scripts/view3d/road_surface.gd` doplňuje na vnější straně zaoblený spoj. Trojúhelníky mají správné pořadí pro pohled shora při zatáčení vlevo i vpravo. Spoj používá přesnou společnou výšku konců sousedních úseků, včetně mostních nájezdů. Ošetřené jsou opakované body, uzavřená smyčka i úplné otočení směru; nevzniká dlouhá ostrá špička v těsné vracečce.

Používá se pro vozovku a středové čárkované značení. Koleje, potoky a ostatní pásy mají dosavadní kresbu. Trasy aut, jízdní pruhy, přednosti, závory, výškové profily a ukládání se touto opravou nemění. Nejde o nový herní objekt ani novou sezonní variantu.

Spoje se přidávají do stejného sloučeného meshe při přípravě 3D: přibývá několik trojúhelníků v obloucích, žádný uzel, materiál nebo samostatné kreslicí volání. Nejde o telefonní měření FPS.

## Ověření

- Tematická sada `view`: 269 kontrol, bez chyby. Nová geometrická regrese pokrývá rovinu, oba směry zatáček od 20 do 180 stupňů, vnější rohy, smyčku, opakovaný a zhroucený tah, orientaci trojúhelníků, výšku rampy a překrytí povrchu křižovatek T/X. Stávající sada dále kontroluje pohledy, cestující, hřiště a geometrii závor.
- Skutečně vykresleno šest shodných kamer před opravou a po ní: nízký pohled ve směru silnice, opačný směr, křižovatka, most, těsná vracečka a nadhled. Reprodukce obsahuje křižovatky T/X, železniční přejezd a odvozený silniční most přes potok.
- Mezi variantami souhlasí SHA-256 JSON světa, všechny transformace kamer, FOV i rozlišení 1280 × 800. Mezery byly na původních snímcích viditelné a po opravě ve zkontrolovaných záběrech zmizely. Pro diagnostiku jsou vypnuté živé stíny; geometrie se mezi variantami srovnává za stejného osvětlení.
- PNG a logy zůstávají v systémovém temp. [Manifest porovnání](benchmarks/3d-road-surface-2026-11-15.json). Oba renderové běhy skončily s kódem 0 bez chyby skriptu nebo rendereru; sandbox vypsal pouze známou chybu čtení kořenových certifikátů.

Mobilní vykreslení na PowerVR a A7 a delší jízdu ve vlastním světě je ještě potřeba prohlédnout; původní uživatelův svět nebyl součástí této reprodukce.

## Opakování

```powershell
& $env:GODOT_CONSOLE --path . --script res://experiments/view3d/road_surface_probe.gd -- "--capture=$env:TEMP\vlacky-road-capture"
```

Skript má vypnuté ukládání, automatické aktualizace i zvuk a nemění běžné kolejiště. Uloží šest PNG a `roads.json`; lze jej použít i pro další kontroly stejné scény po změně rendereru.
