# Character Art VI-B — návrh rozšíření animace na všechny vzhledy (návrh, neimplementováno)

Stav: implementační návrh pro rozhodnutí před zahájením VI-B. Vychází z VI-A (vertex shader),
VI-A2 (pevné části jako dlouhodobý kompatibilní fallback, pilotně 3 kombinace vzhledu/oblečení),
VI-A3 (profil švihu `cubic` jako výchozí při zapnuté animaci) a A7 ověření. Produkční animace
zůstává výchozě vypnutá (`person_walk_request = "off"`); VI-B na tom nic nemění.

## Rozsah

- **18 vzhledů** (`PersonLooks.count()`, indexy 0–17 v `scripts/person_looks.gd`) × **7 stavů
  oblečení** (dress 0 plain, 1 plain-christmas, 2 spring, 3 autumn, 4 winter, 5 christmas,
  6 seasonal-summer; `scripts/person_outfits.gd`). Skutečný počet různých geometrií je menší:
  `normalize_dress(look, dress)` pro vzhledy bez sezónní varianty kódy sbalí, takže unikátních
  párů (look, dress) je míň než 18×7; přesné číslo dopočítá test (viz kontroly níže).
- Animace jen v LOD 0 a 1 (jako dnes); LOD 2 zůstává statický jeden mesh / jeden draw call.
  Stojící postavičky statické ve všech LOD.
- Jediné omezení pilotu je dnes `PersonWalk.rigid_pilot_ok(look, dress)` (look 0/dress 0,
  look 2/dress 0, look 0/dress 4–5). VI-B ho nahrazuje ověřeným seznamem (ne prostým odstraněním):
  vzhled vstupuje do rigid větve až po průchodu kontrolami níže. Shaderová větev omezení pilotu
  nemá (běží na všech vzhledech, případně limituje jen strop animovaných).

## Společný zdroj geometrie

Beze změny architektury: jeden cacheovaný mesh varianty (LRU `PERSON_VARIANT_LIMIT = 540`
v `scripts/view3d/model_lod.gd`, klíče look/dress/barva/LOD podle dneška) nese v UV2 kódy částí
a váhy z jediného zdroje pravdy `scripts/view3d/person_rig.gd` (0 tělo, 1/2 nohy, 3/4 ruce,
5/6 poloviny sukně; UV2.y = váha). Shader kódy/waahy čte ve vertex shaderu, pevné části
`PersonWalk.split_rigid_mesh` rozdělí tentýž mesh jednou do odvozené cache (tělo + 2 nohy,
trojúhelník do nohy při ≥2 vrcholech s jejím kódem, jinak tělo). Rozšíření pilotu tedy
nemění katalog vzhledů, sezónní oblečení ani klíče cache — mění jen to, pro které páry
(look, dress) smí `pick_technique` zvolit pevné části.

## Geometrické rozpočty a odvozená cache

- Odvozená cache částí: strop 64 zdrojů FIFO (`RIGID_CACHE_LIMIT`), aktivní položky připnuté,
  uvolnění po poslední referenci (pending-release). Naměřeno na A7 ~17 kB na zdroj; strop
  18×(dress) může v extrému znamenat ~126–250 zdrojů. Návrh: strop ponechat, ale změřit míru
  znovuotevírání (rebuilds za sekundu při otáčení kamery v zaplněném světě); pokud bude třené,
  přepnout strop na bytový rozpočet (např. ≤ 4 MB) při zachování připínání. Žádné nové meshe
  per-frame/per-instance — sdílení jako dnes.
- Animovaný limit (nově konfigurovatelný 0/8/16/32, strop 32) drží draw-call cenu: pevné části
  +2 draw calls na animovanou postavu bez ohledu na vzhled.

## Automatické kontroly (předpoklad rozšíření)

Nové kontroly v `tests/character_lod_checks.gd`, počítané nad všemi unikátními páry (look, dress)
a LOD 0/1 z produkčního sestavení variant:

1. **Příslušnost geometrie:** pro každý pár součet trojúhelníků tří kyblíků `split_rigid_mesh`
   přesně rovná počtu trojúhelníků zdroje (žádný ztracený ani zdvojený trojúhelník); všechny
   UV2.x kódy ∈ {0..6}; váha UV2.y > 0 jen u kódů končetin/látkových polovin; kyblíky nohou
   neprázdné; žádné neomezené souřadnice.
2. **Průniky sezónního oblečení:** pro swing ∈ {−1; −0,5; 0; 0,5; 1} transformovat vrcholy nohou
   `Rig.limb_transform` a měřit průnik vůči plášti oděvu (sukně kódy 5/6 + sezónní lathe vrstvy
   z profilů v `person_model.gd`): hledat vrcholy nohou uvnitř poloměru pláště v dané výšce pod
   jeho lemem; práh hloubky průniku navrhnout ~2 mm nad pilotními vzhledy (ty projít musí),
   pak teprve aplikovat na zbytek katalogu. Nekontrolovat ruce (rigid je nehýbe) ani hlavu.
3. Stávající integrační kontrola kontaktu se zemí (extrémy i míjení) rozšířená na všechny páry.

Kde kontrola selže, opravuje se pečení UV2 / profil oděvu v `person_model.gd`, ne technika.

## Pořadí kroků a rizika

1. Kontroly 1–3 jako padající testy nad celým katalogem; zdokumentovat aktuálně selhávající páry.
2. Opravy pečení/profilů tak, aby kontroly prošly; pilotní vzhledy jako referenční práhy.
3. Rozšíření `rigid_pilot_ok` po dávkách vzhledů (např. po 6), každá dávka: testy + PC + A7
   spot-check (shader i rigid, kontakt a průniky na snímcích). G73 jen rigid cesta (PowerVR).
4. Měření odvozené cache (rebuilds, paměť) při plném katalogu; případný bytový strop.
5. Dokumentace (`ARCHITECTURE.md` – pilotní omezení bylo v textu fallbacku; VI přehled).

Rizika: drobné díry na kyčelním švu při dělení (dnes přijatelné, u nových vzhledů ověřit
vizuálně na snímcích); průniky dlouhých kabátů/sukní u vzhledů, které pilot neměl; thrashing
odvozené cache při rychlém otáčení kamery; regresní riziko na PowerVR zařízení, kde je rigid
jediná animace (proto dávky + A7/G73 ověření před stažením pilotního omezení pro daný vzhled).
