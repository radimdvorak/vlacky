# Návrh modelů a tří úrovní detailu

Stav 12. 11. 2026: výtvarný prototyp mimo hru, nikoli hotová integrace. Modely se nevkládají do běžné scény a nemění uložený svět. Na původní galerii navazuje [telefonní profil vybraných modelů a textur](3d-model-textures-phone.md) s pevným LOD 0 a [přepínaný LOD na tabletu](3d-model-lod-tablet.md). Telefon zatím nemá změřené přepínání úrovní.

## Vzhled

Vybrané modely nyní sdílejí zdroj `scripts/view3d/detail_models.gd` s [herním pilotem na A7](3d-painted-tablet.md). Galerie zachovává návrhové barvy a dekorativní bednu; herní větev bere barvy ze simulace a bednu nevytváří. Ostatní návrhové modely zůstávají mimo běžnou hru.

Zachovat barevnou, klidnou krajinu hraček. Největší přínos mají oblé siluety, zkosená skla aut, skutečně kulatá kola a čitelná tvář lokomotivy. Základní návrh používá neprůhledné barvy vrcholů, bez průhledných skel, odlesků a listových kartiček. Navazující pokus s jemnými texturami je popsaný níže.

| Úroveň | Co zůstává | Co se zjednoduší |
| --- | --- | --- |
| LOD 0, zblízka | Oblé karoserie, náboje kol, zrcátka, kliky; táhla lokomotivy; prkna vagonu; větve; obličej, ruce, šála a batůžek cestujícího | Zatím bez animace táhel, chůze a samostatných prstů |
| LOD 1, střed | Stejné barvy a rozměry, okna, kola, náklad, členitá koruna a čitelné tělo člověka | Méně segmentů, bez klik, táhel, tváře a drobných větví |
| LOD 2, dálka | Rozpoznatelná silueta auta/vlaku, barva člověka a viditelný náklad | Jednoduché hranaté díly a nízký počet ploch; drobnosti mizí |

Tři úrovně stačí pro první pokus. Čtvrtá by přidala práci a přechody bez doloženého přínosu. V galerii jsou všechny úrovně schválně zobrazené stejně velké: v běžné hře by LOD 2 byl mnohem menší.

Skutečné počty trojúhelníků po sloučení prototypu:

| Model | LOD 0 | LOD 1 | LOD 2 |
| --- | ---: | ---: | ---: |
| Auto | 2316 | 852 | 192 |
| Autobus | 2952 | 1056 | 216 |
| Lokomotiva | 3168 | 1348 | 360 |
| Nákladní vagon | 2280 | 888 | 228 |
| Listnáč | 1152 | 260 | 72 |
| Cestující | 2468 | 560 | 84 |

Každý prototyp je jeden sdružený mesh. To není počet všech vykreslovacích volání ve hře: stíny a další průchody mají vlastní cenu. Zejména člověk v LOD 0 ještě potřebuje posoudit rozpočet; obličej a zaoblení nejsou důvod držet tisíce trojúhelníků na každém vzdáleném cestujícím.

## Přepínání a Godot

Godot podporuje automatický LOD importovaných scén i ručně vytvořené varianty přes visibility ranges. Současné herní modely vznikají procedurálně: změna nastavení importu jim sama další geometrii nevytvoří. Pro první pilot navrhuji připravit a sdílet tři meshe a přepínat aktivní variantu. Za jízdy žádné znovuvytváření modelů.

Počáteční prahy pro pilot: velikost objektu na logickém plátně nad přibližně 100 px → LOD 0, 25–100 px → LOD 1, pod 25 px → LOD 2. Jde o výchozí návrh k ladění, nikoli naměřené vzdálenosti. Vzdálenost a zorný úhel kamery se promítnou do velikosti objektu; velikost logického plátna zůstane nezávislá na dynamickém rozlišení. Rezerva přibližně 15 % mezi přechodem ven a zpět má bránit přeskakování. Zpočátku bez průhledného prolínání dvou modelů.

Stromy ponechat v prostorových dávkách MultiMesh, nikoli v samostatně zpracovávaných uzlech. Nativní mesh LOD vybírá jedinou úroveň pro celý MultiMesh podle jeho AABB, takže jedna dávka pro celý les by držela zbytečně vysoké detaily. Velikost regionů a počet dávek je třeba změřit; jemnější dělení může zvýšit cenu volání. Kmen a koruna musí dál umožnit zimní vzhled a sezónní barvy.

Zdroje: [Godot mesh LOD](https://docs.godotengine.org/en/stable/tutorials/3d/mesh_lod.html), [visibility ranges a hystereze](https://docs.godotengine.org/en/stable/tutorials/3d/visibility_ranges.html), [optimalizace 3D](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html). Konkrétní prahy a pořadí níže jsou návrh pro tuto hru.

## Cestující a bezpečné zapojení

Použít existující cestující ze simulace: zachovat počet, identitu, nastupování, přenášení a barvu. Nezavádět novou simulaci davu. Zblízka přidat tvář a ruce, uprostřed ponechat tělo, v dálce malou barevnou postavičku. První pilot bez složité kostry a bez plné animace chůze. Řidiče za čelním sklem posoudit až po ověření kabin, aby vlastní postava nezakrývala výhled.

Při integraci zachovat skutečné měřítko, body nákladu a cestujících, polohu kabin a skrytí vlastního vozidla v kabině. `vehicle_pick.gd` nyní prochází viditelné děti; nativní visibility range sama nemění `Node.visible`. Výběr proto musí používat aktivní variantu nebo stabilní výběrovou geometrii, včetně překrytí krajinou a zachycení pozice při stisku. Vnoření modelů musí zachovat kamerové vrstvy.

## Další postup a přijetí

1. Společně prohlédnout rendery a vybrat směr. Potom jako malý pilot auto, strom a cestující; následně autobus a vlak.
2. Porovnat současné modely, trvalý LOD 0 a přepínané tři úrovně ve stejné scéně a při stejném rozlišení, s vypnutou pojistkou. Zaznamenat celý snímek, P95, maximum, paměť, trojúhelníky a volání. Skutečně rozjet dopravu a uvést reálné časování.
3. Ověřit telefon (P95 ≤ 33,3 ms), potom tablet (≤ 40 ms), nadhled, přiblížení, kabiny, zatáčky, více cestujících, sezony a stíny. Pak vrátit pojistku a ověřit její souhru s LOD.
4. Pokud LOD 0 nemá rozpočet, nejdřív snížit segmenty a nákladné oblé díly; teprve potom zmenšit jeho dosah. Výsledek má zlepšit vzhled bez ztráty ovládání a čitelnosti.

## Zopakování renderů

```powershell
& $env:GODOT_CONSOLE --path . --audio-driver Dummy --script res://experiments/view3d/lod_proposal.gd
```

Výstupy jsou v systémovém temp `vlacky-lod-proposal/`: `models-lod0.png` až `models-lod2.png`, osmnáct samostatných obrázků a `geometry.json`. Galerie používá pevné osvětlení a PC MSAA 2× pro posouzení tvaru; není ukázkou vyhlazení na Androidu ani zárukou vzhledu při každém herním osvětlení. Všechny tři galerie byly přímo prohlédnuté; render proběhl bez chyb skriptu. Prototyp není součástí hry, proto nemá položku v hráčském changelogu.

## Výtvarný pokus s texturami

Na žádost uživatele navazuje `experiments/view3d/texture_proposal.gd`. Používá stejné modely LOD 0 jako první návrh a porovnává je ve dvojicích při shodném osvětlení, kameře a měřítku. Auto a vagon jsou pro posouzení povrchů přiblížené. Nejde o zapojení do hry ani o mobilní benchmark.

- **Auto:** jemné barevné tahy na laku, spáry dveří, tónovaný přechod a namalovaný světlý pruh na skle, členění pneumatik. Sklo zůstává neprůhledné; světlý pruh není skutečný odraz scény.
- **Vagon a bedna:** kresba dřeva, drobný suk a naznačené spoje prken. Zachované původní geometrické detaily.
- **Strom:** podélná kůra a měkká barevná kresba koruny, bez průhlednosti a dalších ploch listí.

Všechny vzory se opakovatelně generují ve sdíleném návrhovém zdroji `model_prototypes.gd` do jednoho atlasu **512 × 256 px** s osmi poli a mipmapami. Stejné modely používá galerie i [telefonní profil](3d-model-textures-phone.md). Atlas moduluje původní barvy vrcholů. Žádné externí zdroje, nové produkční obrázky ani nové shadery. UV souřadnice se připraví před sloučením, shodné vrcholy se znovu indexují; zaoblené přechody mají pro tuto studii jednoduché projekce a před herním použitím zaslouží samostatnou kontrolu švů. Okraje polí mají osmipixelovou výplň pro první úrovně mipmap; nejmenší společné mipmapy a vzdálený LOD ještě nejsou ověřené.

Po sloučení má každý model stále jeden mesh a jednu plochu se společným materiálem atlasu. Počty trojúhelníků se texturou nezměnily: auto 2316, vagon 2280, strom 1152. UV švy mohou měnit počet unikátních vrcholů; stejný počet trojúhelníků ani jeden materiál nezaručují stejnou cenu snímku. Telefonní profil porovnává pevný LOD 0 při skutečně jedoucí dopravě, tabletový navíc přepíná tři úrovně. Při integraci navázat stejným A/B postupem uvedeným výše, zejména ověřit ještě LOD na telefonu a dlouhé hraní na tabletu.

```powershell
& $env:GODOT_CONSOLE --path . --audio-driver Dummy --script res://experiments/view3d/texture_proposal.gd
```

Výstupy v systémovém temp `vlacky-texture-proposal/`: `comparison.png`, jednotlivé `car/wagon/tree-plain.png` a `car/wagon/tree-textured.png`, `surface-atlas.png` a `geometry.json`. Finální srovnávací render byl skutečně prohlédnutý a běh skončil bez chyb skriptu. Běžná hra, její uložený svět a `project.godot` zůstávají beze změny.
