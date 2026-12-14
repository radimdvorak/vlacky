# Etapa IV-A/B – data, licence a import souhvězdí (pracovní záznam)

Pracovní agent: Muse Ember 1.1 Max. Větev: `relay/add-constellations-and-constellation-art`
nad `origin/experiment/astronomical-sky-iv` (`47bcc3f`). Tento soubor je podklad pro
vedoucího (Claude Opus 5.5); dokumentaci projektu (`ARCHITECTURE.md`, `CHANGELOG.md`,
`work/astronomical-sky.md`) píše vedoucí.

## 1. Licenční a datový audit (Krok 1)

### 1.1 Zdroj a jeho přesná revize

- Repo: `Stellarium/stellarium-skycultures`, kultura `western`.
- Pevný commit: **`2d80ce70984c14bba7da2d31a0f9b27e292861c9`** (HEAD při auditu;
  `Fix broken markdown links in 7 Arabic and Chinese translations`, 2026-11-03).
- Hlavní repo `Stellarium/stellarium` na revizi `577633ce9dca9fd5eb70a519eb81b0dde0d89558`
  už `data/skycultures/` neobsahuje (ověřeno `git ls-tree HEAD data/`) – skykultury
  žijí jen v dedikovaném repu výše. Licence aplikace Stellarium (GPL-2.0 v `COPYING`)
  se na data/ilustrace nepřenáší; platí licence kultury samotné (níže).
- Struktura `western/index.json` (ověřeno na této revizi):
  - `constellations[]`: 88 záznamů; každý má `id` (`"CON western Aql"`), `iau`
    (zkratka, např. `"Aql"`), `lines` (pole polylinií HIP čísel; občas prvek
    `"thin"` jako první v linii), `common_name` (`english` + `native` = latina),
    85 ze 88 má `image` (`file`, `size` [128/256/512], `anchors` = právě 3 body
    `{pos:[x,y], hip}`); bez obrázku jsou **Pup, Ser, Vel**.
  - `asterisms[]`: 84 záznamy vč. **„Big Dipper (Plough)“ (`AST western BDr`)**,
    linie `[67301, 65378, 62956, 59774, 54061, 53910, 58001, 59774]`.
  - `edges` (781 hranic IAU B1875) se pro hru nepoužije.
  - Ilustrace: `western/illustrations/*.webp`, 85 souborů, celkem 650 976 B;
    formát WebP RGB, rozměry 128² (8), 256² (46), 512² (30), 1024² (Andromeda);
    pixely jsou **kresba stupni šedi na černém pozadí** (rohy černé; kanály se
    liší nejvýš o 8/255 – ztrátový chroma šum WebP, měřeno Pillowem) – proto
    stačí luminance jako alfa při aditivním míchání a build rozdíl kanálů
    nad 16/255 odmítne.
  - `image.size` nemusí odpovídat skutečným pixelům souboru (README kultury:
    „only used as a reference when converting anchors pixel position to relative
    position“); kotvy se proto převádějí jako `pos / size` (normalizovaná pozice
    v obrázku), což je nezávislé na rozlišení.

### 1.2 licence spojnic, kotev a jmen (text/data)

Citace z `western/description.md`, sekce *License* (revize výše):

> Text and data: CC BY-SA
> Illustrations: Free Art License

a z `README.md` repa, sekce *Credits and License*:

> Each sky culture should explicitely specify the authors and license for all
> text, lines, images and illustrations. Ideally the license for text, lines and
> graphic content should be CC BY-SA (the one used by wikipedia) or similar or
> more permissive.

Závěr: spojnice, kotvy, anglické/latinské názvy a ostatní data kultury `western`
jsou CC BY-SA. **Verze není v repu uvedena.** Licenci odvozeného datového souboru
volíme **CC BY-SA 4.0** (aktuální verze „the one used by Wikipedia“; stejná verze
jako u HYG v Etapě I) se stejným oddělením od MIT kódu: CC BY-SA platí jen pro
derived data soubory (`constellations.json`, `constellations_kids.json`,
`constellation_stars.bin` – souřadnice v něm pocházejí z HYG, rovněž CC BY-SA 4.0),
kód hry zůstává MIT. Úplné znění CC BY-SA 4.0 už je v repozitáři
(`data/astronomy/LICENSE`, rozsah HYG); nový scope soubor
`data/astronomy/CONSTELLATIONS_LICENSE.txt` na něj odkazuje a vymezuje rozsah
i pro nové soubory (viz §2). Riziko: neudaná verze CC BY-SA u zdroje – 4.0 je
konzervativní a běžně takto interpretovaná (viz i §1.3, nezávislé projekty citují
pro skykultury „CC BY-SA 4.0“); vedoucí může před integrací potvrdit.

### 1.3 Licence ilustrací (Johan Meuris) – Free Art License 1.3

- `western/description.md`: *Authors: „Stellarium's team. Illustrations by Johan
  Meuris.“* a *License: „Illustrations: Free Art License“* (bez verze).
- Autorova stránka https://johanmeuris.eu/work/stellarium-constellation-art/ :
  „All images are released under the Free Art License“ s odkazem na
  `artlibre.org/licence/lal/en/`, což je aktuálně **FAL 1.3**.
- Kredity Stellaria (`CREDITS.md` v hlavním repu): „Constellation art … created by
  Johan Meuris … License: released under the Free Art License
  (http://artlibre.org/licence.php/lalgb.html)“.
- FAL 1.3, čl. 9: uživatel si může zvolit verzi, pod kterou mu byla kopie
  distribuována, *nebo některou pozdější* – volba 1.3 je tedy přípustná
  i tam, kde zdroj verzi explicitně nejmenuje.
- Nezávislá corroborace (projekty, které stejné ilustrace distribuují):
  starmondo.app („Constellation drawings: Stellarium, Johan Meuris (Free Art
  License 1.3) … scaled down … publicly available under the Free Art License 1.3“),
  Starlit Atlas, Luminism, Gravity Weaver, Night Atlas – shodně FAL 1.3.

Podmínky FAL 1.3 relevantní pro nás (z plného znění https://artlibre.org/licence/lal/en/):

- čl. 2.1/2.2: volné kopírování a distribuce jakoukoli technikou, i za úplatu,
  pokud kopie nesou licenci bez úprav (nebo přesný odkaz, kde ji najít), jména
  autorů originálů a místo, kde jsou originály přístupné;
- čl. 2.3: úpravy dovoleny; upravené kopie se distribuují pod toutéž licencí
  (nebo kompatibilní) a je třeba uvést, že dílo bylo upraveno a pokud možno jak;
- čl. 4 (zapracování do většího díla): pokud dílo nelze dále získat odděleně od
  většího díla, zapracování je dovoleno jen, když větší dílo podléhá FAL nebo
  kompatibilní licenci. **Opatření:** odvozené soubory ilustrací zůstávají
  samostatně přístupné v repozitáři (PNG atlas + `LICENSE-FAL-1.3.txt` +
  atribuce s URL originálů na pevné SHA) a v distribuci (PCK) je doprovází
  licenční/atribuční soubor; kód hry zůstává MIT (stejný vzor oddělení jako
  HYG/CC BY-SA v Etapě I). Zbytkové riziko čl. 4 u vestavěných textur v APK
  zůstává vědomě na rozhodnutí vedoucího před vydáním (viz §5).
- čl. 10: sublicencování není povoleno – uživatelé jsou vázáni přímo autory;
  proto distribuujeme plné znění FAL 1.3 (`data/astronomy/LICENSE-FAL-1.3.txt`,
  v `include_filter`) a atribuci u dat.

**Závěr auditu:** ilustrace lze použít pod FAL 1.3 za splnění výše uvedených
podmínek (atribuce, licence v distribuci, poznámka o úpravách: zmenšení Lanczos,
převod šedi na jas/alfu beze změny kresby, atlasové balení, komprese při importu).
Nejedná se o nejasnou/neslučitelnou licenci ve smyslu zadání; přesto vedoucímu
hlásím dvě residualní rizika k rozhodnutí před integrací: (1) repo skykultury
verzi FAL neuvádí (1.3 plyne z autorovy stránky + čl. 9 FAL + shodné praxe
dalších projektů), (2) čl. 4 FAL u díla zapracovaného do APK. Pokud by vedoucí
vyhodnotil riziko jako nepřijatelné, stačí vypnout art větev (`--no-art` v buildu
a `constellation_art_mode=off`); spojnice tím nejsou dotčeny.

### 1.4 Mapování HIP → HR/HYG a chybějící hvězdy

- Zdroj souřadnic: `hygdata_v41.csv` (HYG v4.1, SHA-256
  `d9f69fd86bbf90a4e4d52b4c5c53eacfa6dfc0bfdef85bfd94f095e0bebe4ebd`, shodné
  s `data/astronomy/MANIFEST.json`); sloupce `hip`, `hr`, `id`, `ra` (h), `dec` (°).
- Potřebných unikátních HIP ze spojnic + kotev + asterismu BDr: **711**.
  Všech 711 má v HYG právě jeden řádek (žádné chybějící, žádné duplicity).
- Runtime katalog (`hyg_stars.bin`, mag ≤ 6,0) pokrývá všechny kromě **3 hvězd**
  (HIP 102805 mag 6,01 HR 7973; HIP 10826 Mira mag 6,47 HR 681; HIP 91589 mag 6,8
  bez HR) – ty jdou do `constellation_stars.bin` (jen geometrie; viditelnost bodů
  hvězd v `starfield` se nemění).
- Kontrolní mapování HIP→HR (ověřeno v HYG i v buildu tvrdě asertováno):
  Regulus 49669→3982, Betelgeuse 27989→2061, Rigel 24436→1713, Deneb 102098→7924,
  Vega 91262→7001, Altair 97649→7557, Polaris 11767→424, Sirius 32349→2491,
  Aldebaran **21421**→1457, Dubhe **54061**→4301 (pozor: HIP 116771 není
  Aldebaran a HIP 53910 je Merak – oba omyly se v přípravě objevily a testy
  používají správné hodnoty).

### 1.5 České názvy

České názvy 88 souhvězdí podle `cs.wikipedia.org/wiki/Seznam_souhvězdí`
(tab. „IAU název / Český název“, staženo 2026-12-14 do TEMP; např. Velká
medvědice, Malý medvěd, Kasiopeja, Labuť, Lištička, Velký pes, Pastýř, Cefeus,
Koníček (Equuleus), Lodní kýl/záď, Plachty, Had (Serpens – skupina bez jedné
zkratky), Honící psi). Staré české názvosloví (zvláště „Malý vůz“ pro UMi) je
asterismus; konstelační název je „Malý medvěd“. Seznam je zakódován v buildu
jako konstanta s uvedeným zdrojem a build tvrdě vyžaduje všech 88 klíčů.

## 2. Import (Krok 2) – `tools/astronomy/build_constellations.py`

Čistý Python 3 stdlib + Pillow (Pillow používá i `build_milky_way.py`).
Stahuje podle pevného SHA (skykultury) a pevného SHA-256 (HYG); offline replay
přes `--western-dir` / `--hyg-csv`; zdroje se ukládají jen do
`%TEMP%\vlacky-iv-constellations-src\`, nikdy do repa. Výstupy do
`data/astronomy/`:

| Soubor | Obsah | Licence |
|---|---|---|
| `constellations.json` | 88 souhvězdí + asterismus BDr (Velký vůz): ID (IAU zkratka), latinský/anglický/český název, `voice_key`, hvězdy (`hip`, `hr`), spojnice jako páry indexů (+ `thin`), ilustrace (atlas rect, 3 kotvy: index hvězdy + normalizovaná pixel pozice), `fact_cs` (prázdné) | CC BY-SA 4.0 (data) |
| `constellations_kids.json` | dětský výběr (20 ID, viz §3) | CC BY-SA 4.0 (data) |
| `constellation_stars.bin` | CST1: 3 chybějící hvězdy (HIP, RA/Dec J2000 jako v AST1) | CC BY-SA 4.0 (souřadnice HYG) |
| `constellations/<IAU>.png` (85 souborů) | jednotlivé ilustrace (šedá na černé), načítané vrstvou líně jen pro zobrazená souhvězdí, viz §4 | FAL 1.3 (odvozenina díla J. Meurise) |
| `CONSTELLATIONS_MANIFEST.json` | provenience, SHA-256 vstupů i výstupů, počty, velikosti, licence | – |
| `CONSTELLATIONS_ATTRIBUTION.txt` | atribuce Stellarium-western + HYG + Meuris | – |
| `CONSTELLATIONS_LICENSE.txt` | scope: které soubory pod kterou licencí | – |
| `LICENSE-FAL-1.3.txt` | plné znění FAL 1.3 (bez úprav), odvozované artefakty | FAL 1.3 |

Formát katalogu JSON (ne binár) je zvolen pro průhlednost ruční kontroly
(88 souhvězdí, ~711 hvězd, ~1 100 spojnic; soubor má desítky KB a načítá se
líně jednorázově). Referenční bod (střed hvězd na sféře) se počítá v modelu,
neukládá se.

Všechny nové soubory v `data/astronomy/` pokrývají existující globální vzory
`include_filter` (`*.bin`, `*.json`, `*.txt`, `*.png`, `LICENSE`) ve všech třech
presetech (Android/Windows/Linux); do presetů byl přidán explicitní
`data/astronomy/constellations/*.png` pro čitelnost (glob `*.png` by nestačil,
protože `*` nepřekračuje adresáře). Korekce vedoucího k rozlišení (2026-12-14):
dětský výběr v nativním rozlišení až 1024 px delší strana, zbytek až 512 px,
textury líně po souhvězdích (viz §4) – atlas byl měřením zamítnut.

## 3. Dětský výběr (20 z 22 kandidátů)

Kritéria: rozpoznatelnost spojnic/obrázku pro předškoláka, jasnost hvězd
(výstup z HYG, níže), viditelnost z 49° s. š. (max. výška ≈ 90 − |49 − dec|),
pokrytí ročních období. **Vyřazeni: Sco a Vul.**

| ID | CZ | Nejjasn. | 5. hvězda | Dec rozsah | Max výška středu ~ | Sezóna (večer) | Verdikt |
|---|---|---|---|---|---|---|---|
| UMa | Velká medvědice | 1,8 | 2,3 | +41…+63 | 86° | celoročně | ano – Velký vůz |
| UMi | Malý medvěd | 2,0 (Polárka) | 4,3 | +72…+89 | 59° | celoročně | ano – Polárka |
| Leo | Lev | 1,4 | 3,0 | +12…+26 | 60° | jaro | ano – srp |
| Cnc | Rak | 3,5 | 4,7 | +9…+29 | 60° | pozdní zima/jaro | ano – slabý, ale úplný obrazec na jaře u Lva |
| Tau | Býk | 0,9 | 3,4 | +9…+29 | 59° | zima | ano – Hyády + Aldebaran |
| Ari | Beran | 2,0 | – (4 hv.) | +19…+27 | 64° | podzim | ano – malý jednoduchý trojúhelník |
| Gem | Blíženci | 1,2 | 3,1 | +13…+34 | 65° | zima | ano – dvě postavy |
| Cyg | Labuť | 1,3 | 3,1 | +28…+53 | 80° | léto | ano – Severní kříž |
| Aql | Orel | 0,8 | 3,4 | −5…+15 | 47° | léto | ano – Altair |
| Peg | Pegas | 2,1 | 2,8 | +6…+33 | 62° | podzim | ano – Velký čtverec |
| Del | Delfín | 3,6 | 4,4 | +11…+16 | 56° | léto/podzim | ano – kompaktní diamant, úplný obrazec |
| Dra | Drak | 2,2 | 3,2 | +52…+73 | 76° | celoročně | ano – klikatý drak kolem pólu |
| Lep | Zajíc | 2,6 | 3,6 | −22…−12 | 25° | zima (nízko) | ano – pod Orionem |
| CMa | Velký pes | −1,4 | 2,5 | −30…−12 | 18° | zima (nízko) | ano – Sirius |
| CMi | Malý pes | 0,4 | – (2 hv.) | +5…+8 | 48° | zima/jaro | ano – Procyon (jen čára, přesto jasný orientační bod) |
| Psc | Ryby | 3,6 | 4,1 | +1…+32 | 51° | podzim | ano – řetěz od Velkého čtverce |
| Ori | Orion | 0,2 | 1,7 | −10…+20 | 47° | zima | ano |
| Cas | Kasiopeja | 2,2 | 3,4 | +57…+64 | 79° | celoročně | ano – W |
| Lyr | Lyra | 0,0 | 4,3 | +33…+39 | 77° | léto | ano – Vega |
| And | Andromeda | 2,1 | 3,9 | +29…+42 | 77° | podzim | ano – řetěz od Pegasu |
| Sco | Štír | 1,1 | 2,3 | −43…−20 | **7°** | léto (velmi nízko) | **ne** – z 49° s. š. vrcholí ocas pod obzorem; obrazec neúplný |
| Vul | Lištička | 4,4 | – (2 hv. ve spojnicích) | +25…+28 | 67° | léto | **ne** – spojnice mají jen 2 hvězdy o mag 4,4/4,7; obrázek lišky nemá v obloze oporu |

Pokrytí: zima (Tau, Gem, Ori, CMa, CMi, Lep), jaro (Leo, Cnc), léto
(Lyr, Cyg, Aql, Del), podzim (Peg, And, Psc, Ari) + celoroční (UMa, UMi, Cas, Dra).

## 4. Velikosti ilustrací, rozlišení a lazy textury

Korekce vedoucího (2026-12-14): vybrané souhvězdí se při zoomu (FOV ~25–40°)
zobrazí přes 500–900 px obrazovky tabletu, proto je 256 px málo. Cíl:
**dětský výběr až 1024 px delší strana (nativně, bez upscalu), zbytek až
512 px**; textury se načítají líně jen pro skutečně zobrazená souhvězdí
(vybrané / viditelná v režimu „všechny“) a uvolňují; atlas jen pokud ho
zdůvodní měření. Zdrojové rozměry: děti mají 512² (11×), 256² (8×),
Andromeda 1024² – strop 1024 tedy pro děti znamená „nativní“, strop 512 pro
zbytek rovněž (zdroje ≥512² jsou jen 31 souborů).

Zdroj (85 webp celkem): 650 976 B. Naměřeno Pillowem (Lanczos downscale jen
nad strop, PNG `optimize=True`); VRAM/APK odhady z rozměrů: ETC2 4 bpp,
ASTC 4×4 / BPTC 8 bpp, vždy včetně mip řetězu (4/3 plochy; přesněji spočteno
v `CONSTELLATIONS_MANIFEST.json`):

| Úroveň | Repo PNG celkem | Zdroj WebP | ETC2+mipy (≈APK/VRAM) | ASTC/BPTC+mipy |
|---|---|---|---|---|
| **A: děti ≤1024 (nativní), zbytek ≤512** | **2 043 502 B** (děti 636 177 + zbytek 1 407 325) | 650 976 B | 8 039 026 B při načtení všeho; 1 souhvězdí ≤ ~0,70 MB | 16 078 137 B; 1 souhvězdí ≤ ~1,40 MB |
| B: děti ≤512, zbytek ≤256 (srovnávací) | 1 439 939 B (děti 573 306 + zbytek 866 633) | 650 976 B | 5 024 370 B při načtení všeho | 10 048 825 B |
| atlas vše-256 (zamítnut) | 1 156 870 B | – | ~3,88 MB najednou | ~7,8 MB najednou |

Čísla pro A/B počítá build do `CONSTELLATIONS_MANIFEST.json`
(`artwork.tiers`, vč. per-soubor SHA-256 a rozměrů). Rozdíl A vs B v repu je
+0,6 MB PNG; v APK/VRAM při lazy načítání rozhoduje jen právě zobrazená
sada (vybrané souhvězdí: v A typicky 512² ETC2 ≈ 0,18 MB, Andromeda 1024²
≈ 0,70 MB). Build má obě úrovně jako parametry (`--kids-cap`/`--rest-cap`,
výchozí A dle korekce vedoucího). **Atlas zamítnut měřením:** jeden atlas by musel
rezidovat celý (vše-256 už ~3,9 MB ETC2; v úrovni A řádově víc), zatímco
jednotlivé textury se načítají líně: vybrané souhvězdí = 1 textura
(1024² ETC2+mipy ~0,7 MB, 512² ~0,18 MB), režim „všechny“ = jen viditelná
souhvězdí (v noci nad obzorem je najednou nejvýš ~10 dětských). Cena je
několik draw callů navíc (jeden MeshInstance na zobrazené souhvězdí, v praxi
1–10) – přijatelná proti trvalé paměti atlasu na Galaxy Tab A7; vrstva
textury neuvolněných souhvězdí z cache odstraňuje (reference se zahazuje,
Godot texturu může uvolnit). Úpravy vůči originálu (dokumentovány dle FAL
čl. 2.3): případné zmenšení Lanczosem nad strop, převedení na 1 kanál šedi
(originály jsou šedé na černé – jas slouží jako alfa při aditivním míchání),
PNG komprese; kresba se nepřekresluje, nic se neupscaluje.

## 5. Otevřená rizika a neověřené body

1. FAL verze u zdroje neuvedena – přijata 1.3 (autorův web + čl. 9 FAL). K potvrzení vedoucím.
2. FAL čl. 4 a zapracování do APK – opatření viz §1.3; právní posouzení je na vedoucím.
3. CC BY-SA verze u `western` neuvedena – přijata 4.0 (jako HYG).
4. Ilustrace Pup/Ser/Vel ve zdroji chybí (85/88) – vrstva art pro ně nezobrazí nic; spojnice fungují.
5. Orientace ilustrací (zrcadlení) a přesnost kotev ověřují testy matematicky
   (determinant afinního zobrazení, ≤0,05°) a vizuálně rendery; výsledek viz §14 reportu etapy.
6. Velikost APK/VRAM na tabletu Galaxy Tab A7 nezměřena (etapa IV benchmark dle §14.9 plánu) –
   zde jen odhady ETC2 z rozměrů.

## 6. Výsledky implementace (vrstvy, testy, rendery)

- Model `scripts/astronomy/constellation_catalog.gd`: líné načtení,
  711 rozřešených HIP (3 přes CST1), referenční směr = normalizovaný
  průměr hvězd, afinní umístění z 3 kotev přes gnomonickou tečnou rovinu;
  determinant kladný u všech 85 obrázků (bez zrcadlení – oba směry obrazu
  se při pohledu zevnitř sféry obracejí), nejhorší kotvení chyba
  v nezávislém Python přepočtu 1,2·10⁻⁶ ° (test GDScriptu toleruje 0,05°).
- Vrstva `scripts/view3d/constellation_layer.gd` (+ 2 shadery): spojnice
  1 mesh / 1 draw call (681 segmentů = 2 724 vrcholů shader cestou);
  ilustrace 1 instance na zobrazené souhvězdí (vybrané = 1, „všechny“
  v noci typicky ≤ 12 dětských nad prahem), patch 8×8 buněk (81 vrcholů);
  standardní fallback bez shaderu (světové pásy seříznuté horizontem
  0,012R, extinkce v barvách vrcholů, rebuildy throttle 250 ms).
  Ustálený snímek: 0 rebuildů, 0 zápisů uniformů (shader cesta otáčí
  transformací). Nulová režie při vypnutí je ověřena testem na třech
  úrovních: čerstvé nebe vrstvu ani nevytvoří; zapnutá vrstva ve dne
  (viditelnost 0) nenačte katalog ani nevytvoří uzel; vypnutí uvolní
  všechny textury ilustrací.
- Testy: `tests/constellation_checks.gd` (katalog, HIP→HR kontrola
  10 hvězd proti HYG hodnotám, geometrie spojnic po rotaci ve 3 časech/
  šířkách ≤0,01°, kotvy, determinanty, preference/CLI/GraphicsSettings,
  nula-režie, shader+standard, in-tree rodič/top_level/škála/úklid),
  voláno z `tests/view_test.gd`. View sada: **PASS, 10 037 kontrol**
  (viz závěrečný report k cestě `results.json`); Full profil předán
  zvlášť v reportu vedoucímu.
- Rendery: skupina `constellations` v `tools/asky3_capture.gd`
  (rozšíření minimální: póza z referenčního směru katalogu, konfigurace
  přes SkyState API, snapshot konfigurace v metadatech), výstup
  `%TEMP%\vlacky-asky4-renders\iv-ab\` (`metadata.json` + `runs/<id>/`,
  17 snímků, `model_lod_enabled` dle nástroje): Lev a Orion v řadě
  hvězdy/spojnice/styl A/B/C, Velká medvědice, Labuť, Pegas, Velký pes,
  Drak (hero B), společný pohled Pegas+Andromeda (dětský scope,
  art all), Lev standard fallback. Vizuálně ověřeno: hlava Lva u srpu
  (Regulus), Orionův pás/kyj na hvězdách, standardní fallback
  k nerozeznání od shaderu v klidovém snímku; UMa v zenitu vzhůru
  nohama je správná orientace pro daný okamžik/kameru.
- Známé limity: kvalita stylu C při velkém zoomu je měkká (zdroje
  512²; děti s nativním 512² Andromeda 1024²) – nastavení stropů je
  parametr buildu; `fact_cs` je všude prázdné (doplní IV-D/vedoucí);
  Pup/Ser/Vel bez obrázku ve zdroji (spojnice ano);
  `constellation_selected` se neukládá do preferencí (stav sezení IV-C).

## 7. Review opravy (Gemini 4 Neon High) a exportní kontrola #15

Opravy P1 #2 (standard fallback: env×počasí v `albedo_color` čar
i ilustrací přes `TRANSPARENCY_ALPHA` jako `planet_layer`, rebuild
stampy oddělené pro čáry i ilustrace a rozhodování před
`_sync_art_instances` bez snímkového skluzu), P2 #6 (boost vybraného
i v módu `all`, nové `set_highlighted` = jen čáry, `selected_id`
v klíči standard rebuildů), P2 #7 (jediný `SELECTED_BOOST`, tint
nezvýšený – shader a standard dávají stejný jas), P2 #9 (dedup
segmentů podle neuspořádané dvojice HIP; 7 segmentů Velkého vozu je
přímo podmnožinou UMa, 674 unikátních párů místo 681; obrys vozu
uvnitř zvýrazněné UMa jemně ×1,3), P2 #10 (uvolnění instance nuluje
texturu materiálu i uniform cache; `hide_layer` totéž pro celý pool),
P2 #11 (standard poloměry odvozené od měsíčních 0,98/Slunce 0,985 –
souhvězdí 0,995/0,993 vždy za oběma disky; segmenty >10° děleny po
sféře v obou rendererech, nejdelší 21,9°), P3 #14 (cache
`filtered(scope)` v katalogu, dirty-flag místo klíčového řetězce
každý snímek, cache sady ilustrací po minutách JD; ustálený snímek
0 rebuildů / 0 zápisů uniformů / 0 stavby klíčů – čítač `key_builds`)
a P1 #4 (NOTICES: záznam Stellarium western + Meuris s úpravami;
VOICE_LICENSE + build_voice: CC BY 4.0 URL, poznámka o úpravách,
„Vláčky“ opraveno, `--check` bez ONNX modelu; atribuce souhvězdí
označuje upravovatele dle FAL 2.2; `--no-art` build bez ilustrací
opraven) jsou pokryté `tests/constellation_checks.gd` (nová sekce
`_review_checks`).

Exportní kontrola (P3 #15): `godot --headless --path . --export-pack
"Windows" %TEMP%\vlacky-asky4-export\windows.pck` (Godot 4.7.2,
38 397 876 B, 972 položek, adresář parsován v Pythonu – končí přesně
na konci souboru, 0 duplicitních cest). Výsledek: **`include_filter`
nepřibaluje surové soubory importovaných typů.** Pro
`data/astronomy/constellations/*.png` je v packu jen 85 deskriptorů
`*.png.import` (21 148 B celkem) a importované `.ctex` pod
`.godot/imported/` – **0 raw PNG**; pro `data/voice/cs/*.ogg` jen
importované `.oggvorbisstr` + `.import` – **0 raw OGG** (stejně
`moon_surface_512.png`/`milky_way.png`: jen `.ctex` + `.import`).
Neimportovaná data jsou v packu jednou: `constellations.json`
175 303 B, `constellation_stars.bin` 52 B, `LICENSE-FAL-1.3.txt`
7 476 B, `THIRD_PARTY_NOTICES.txt` 4 609 B, `VOICE_LICENSE.txt`
2 106 B. Vzory `constellations/*.png` a `voice/cs/*.ogg` v presetách
proto zůstávají (jsou neškodné a drží záměr explicitně); podmínka
„odeber, pokud ano“ nenastala.
