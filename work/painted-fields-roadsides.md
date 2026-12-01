# Malebnější pole a krajnice silnic — studie

**2026-11-21**, větev `experiment/painted-fields-roadsides` z `main` (`85c4118`; zachováno `ModelLOD.silhouette = 0.5`, `Scenery.trunk_style = 2`). Nezávislá na větvi s loukou (`experiment/painted-meadow-organic`).

## Původní stav

- **Pole** (`Scenery._terrain`): každá buňka je jeden tenký kvádr (`slab`) v barvě pole a v něm šest řádků po třech krátkých kvádrech plodin (`slab`, 0,026 × 0,08 × 0,21; v zimě nižší a bílé). Z blízka je to plochá žlutá deska s pravidelnými čárkami. Ploty a živé ploty u okrajů (`_field_border`) se tu neměnily.
- **Silnice** (`WorldView`): jeden plochý pruh asfaltu na stranu široký 28 jednotek (výška 0,008 + profil mostů a ramp), sloučený v jedné síti; přechod do louky je ostrý.

## Implementováno (`Scenery.field_style`, `WorldView.road_style`)

**Pole**

| Styl | Popis |
|---|---|
| 0 | původní kvádr a řádky |
| **A (1)** | nový sdílený mesh dlaždice `fieldtile`: horní plocha rozdělená na šest brázd po řádcích, uprostřed řádku světlejší, mezi řádky tmavší (barvy vrcholů, 34 trojúhelníků místo 12, bez textury a bez dalšího průchodu); řádek i každý kus plodiny má vlastní odstín (±7 %, v zimě ±2,5 %) |
| **B (2)** | A + nerovnost: posun kusu plodiny (±1,5 × ±2 jednotky), některé řádky končí dřív (18 % třetích kusů chybí), délka 85–115 %, výška ±25 % |

Všechny odchylky se berou z buňky, řádku a kusu (`hash`), **nikoli** z náhodné sekvence `look`, která určuje stromy: počet a poloha stromů se nemění (test). Barva dlaždice je o 5 % světlejší, aby brázdy neztmavily průměr. Pole zůstávají jasně rozpoznatelná a v zimě mají jemné šedé brázdy na sněhu.

**Krajnice**

| Styl | Popis |
|---|---|
| 0 | původní |
| **A (1)** | úzký pruh pod asfaltem, o 9 jednotek širší na každé straně, v barvě země smíchané s prachově béžovou (v zimě šedobílou), výška 0,004 (pod asfaltem 0,008, takže křižovatky a přejezdy ho překryjí); u rampy a mostu se zužuje na nulu podle výšky silnice |
| B (2) | A s pomalu se měnící šířkou po délce silnice |

Krajnice je součástí stejné sloučené silniční geometrie (další barva ve stejné sloučené síti, bez dalších objektů a bez změny profilu, trasy ani kolizí).

## Vizuální A/B (PC, `tools/fieldroad_capture.gd`; sloupce 0 / A / B)

- [fields-summer.jpg](painted-fields-roadsides/fields-summer.jpg), [field-crop.jpg](painted-fields-roadsides/field-crop.jpg) (výřez 1:1 léto a zima): pole zblízka, ve středním a vzdáleném nadhledu.
- [roads-summer.jpg](painted-fields-roadsides/roads-summer.jpg): silnice mezi loukou a lesem, křižovatka, silnice u železnice s přejezdem, pohled řidiče.
- [winter.jpg](painted-fields-roadsides/winter.jpg), [seasons.jpg](painted-fields-roadsides/seasons.jpg): zima, jaro, podzim, večer, mlha.

Hodnocení (mé, statické snímky z PC):
- **Pole zblízka:** A přidává čitelné brázdy v půdě, B navíc rozbíjí pravidelnost řádků; oba jsou jasně poznatelné jako pole a nepůsobí realisticky. **Rozdíl A vs. B je jemný, rozdíl proti původní desce je zřetelný jen v blízkém a středním nadhledu a z kabiny**; ve vzdáleném nadhledu a v mlze se ztrácí (což odpovídá, že to jsou drobné detaily).
- **Roční období:** jaro a podzim zachovávají barvu pole, večer a mlha brázdy skoro skryjí. **Zima:** brázdy jsou na sněhu šedé a trochu výrazné (připomínají zoranou půdu pod sněhem); nepůsobí jako letní půda s bílou barvou, ale jsou o stupeň zřetelnější než letní. Nezměněno 2D (2D mapa se nemění).
- **Krajnice:** je znát jako úzký prachový okraj silnice, hlavně v nadhledu a u silnice podél železnice; ve křižovatkách a u přejezdu nevznikají dvojité plochy ani praskliny (shoulder leží pod asfaltem i pod štěrkem trati). Z pohledu řidiče je okraj sotva znát. A a B se téměř neliší.
- **Mosty a nájezdy:** pruh se u rampy zužuje na nulu podle výšky silnice, takže nevisí vedle mostovky; nezkoušel jsem všechny druhy mostů zvlášť.

## Výkon na Galaxy Tab A7 (`-Profile fieldroad_cost`, herní vykreslování včetně LOD, pevných 1280 × 768, vozidla jedou, 2 s zahřátí + 8 s, A B C a potom C B A; styl pole a silnic společně)

Průměr / P95 snímku (ms), draw calls, trojúhelníky; 0 / A / B:

| Svět a pohled | Průměr / P95 | Draw calls | Trojúhelníky |
|---|---|---|---|
| `regular` nadhled | 28,6 / 36,7; 28,6 / 36,4; 28,2 / 35,7 | 269 / 275 / 275 | 151 169 / 156 845 / 155 811 |
| `regular` široký nadhled | 25,2 / 30,2; 25,3 / 30,0; 25,8 / 31,4 | 256 / 261 / 261 | 135 670 / 141 318 / 140 288 |
| `regular` kabina | 21,4 / 24,3; 21,3 / 24,2; 21,5 / 24,5 | 155 / 158 / 158 | 127 966 / 132 348 / 131 776 |
| `regular` řidič | 22,9 / 26,1; 23,0 / 26,0; 23,3 / 26,4 | 248 / 252 / 252 | 152 545 / 158 116 / 157 116 |
| `stress` nadhled | 31,0 / 35,2; 30,7 / 34,2; 30,4 / 34,2 | 301 / 307 / 307 | 158 777 / 164 450 / 163 412 |
| `stress` široký nadhled | 29,7 / 33,5; 29,7 / 33,3; 29,9 / 33,7 | 288 / 294 / 294 | 143 319 / 148 993 / 147 965 |
| `stress` kabina | 31,5 / 39,7*; 30,5 / 35,4; 30,5 / 36,1 | 179 / 178 / 178 | 134 989 / 138 507 / 137 925 |
| `stress` řidič | 31,2 / 35,2; 31,2 / 35,0; 31,3 / 35,2 | 295 / 299 / 299 | 177 964 / 183 452 / 182 636 |

\* referenční běh s ojedinělým záhytem (maximum 101 ms, jeden běh P95 44,2, druhý 35,1).

- **Draw calls +3 až +6** (nová dávka `fieldtile` na blok s poli a jedna sloučená barva krajnic), **trojúhelníků +3 až +4 %** (≈ 4 až 6 tisíc). Průměr a P95 se liší v rámci šumu (±1 ms); žádné průkazné zhoršení. Viewport 1280 × 768 ve všech případech.
- Počet instancí pole se mění jen u B (část třetích kusů chybí), nikoli nad rámec původního. **Škálování:** pole mají pevný počet kusů na buňku (18) a krajnice jeden pruh o dvou trojúhelnících na 10 jednotek délky silnice: roste lineárně s plochou polí a délkou silnic, bez objektů na kus silnice; vzdálenostní skrývání se nepřidávalo, protože pruhy jsou součástí sloučené sítě.
- **Příprava 3D světa a mezipaměť:** `trunk_style` a nově `field_style` jsou v klíči mezipaměti scenérie; zvláštní měření přípravy jsem nedělal. Dynamická pojistka se zvlášť nezkoušela (pevný profil).

## Rozhodnutí

| Prvek | Verdikt |
|---|---|
| **Pole B** | **přijato** (výchozí `field_style := 2`): čitelné brázdy a nerovnost bez měřitelné ceny |
| Pole A | zamítnuto: B přidává jen nepravidelnost za nulovou cenu |
| **Krajnice A** | **přijato** (výchozí `road_style := 1`): jednoduchá a stabilní |
| Krajnice B | zamítnuto: proměnlivá šířka je sotva znát a přidává složitost |
| Kamínky, trsy a balíky slámy | **nezkoušeno**: barevné a geometrické úpravy stávajících polí a krajnic stačily; další objekty by zvýšily počet instancí bez jasného přínosu (viz `PLAN.md`) |

**Nedostatky:** přínos je viditelný hlavně zblízka (z kabiny a při blízkém nadhledu); zimní brázdy jsou trochu zřetelnější než by bylo ideální; pohyb a skutečný dojem na tabletu jsem nepozoroval; Moto G73 neměřeno.

## Oprava po review (spojení krajnic v zatáčkách)

První verze `_shoulder_strip` skládala krajnici z nezávislých obdélníků, takže na vnější straně každé zatáčky (a ve švu uzavřeného okruhu) zůstal nepokrytý klín. Asfalt to skrývá kulatými spoji v `RoadSurface.append`, krajnice je ale širší. Opraveno obecněním stejné logiky: `RoadSurface.append_tapered(surface, vzorky, poloviční šířky)` skládá lichoběžníky mezi sousedními vzorky s rozdílnou šířkou a stejné kulaté spoje (`_join`) v šířce vzorku, včetně uzavírajícího spoje smyčky; `append` pro asfalt se nezměnil. U rampy a mostu se šířka zužuje na nulu, spoje s nulovou šířkou jsou prázdné.

- Test (`tests/painted_view_checks.gd`): pro pravý a levý úhel, vlásenku, S-oblouk, uzavřený okruh a zúžení na mostě leží všechny sondy ve vnějším klínu každého rohu uvnitř nějakého trojúhelníku (0 nepokrytých sond).
- Screenshoty ostrých zatáček před a po: [bends-before-after.jpg](painted-fields-roadsides/bends-before-after.jpg) (pravý úhel, vlásenka, S-oblouk, smyčka; nástroj `tools/road_bend_capture.gd`). Před opravou jsou na vnější straně zářezy, po opravě je okraj plynule zaoblený.
- Křižovatky, přejezd a nájezd na most ([roads-summer.jpg](painted-fields-roadsides/roads-summer.jpg)): beze změny, bez překryvů a bez prasklin.

**A7 po opravě** (`fieldroad_cost`, stejná metodika, `regular` i `stress`, 4 pohledy): draw calls beze změny proti první verzi (např. 269 / 275 / 275 v `regular` nadhledu), trojúhelníků o ≈ 200 víc (kulaté spoje: 157 051 / 156 016 proti 156 845 / 155 811), průměr a P95 v rámci šumu (`regular` nadhled P95 37,6 / 36,8 / 35,8, `stress` nadhled 37,0 / 34,9 / 35,1; ojedinělé P95 43,8 u `stress` řidič B v jednom běhu, druhý 35,7 ms). Beze změny vzhledu mimo zatáčky.
