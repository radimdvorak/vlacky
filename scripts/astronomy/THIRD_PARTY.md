# Třetí strany – astronomický model (`scripts/astronomy/`)

## Astronomy Engine – Měsíc (`CalcMoon` v `sun_moon.gd`)

Algoritmus geocentrické polohy Měsíce v `sun_moon.gd` (trigonometrická řada
s fundamentálními argumenty L, L′, F, D) je port části knihovny
[Astronomy Engine](https://github.com/cosinekitty/astronomy) od Dona Crosse
(MIT License, níže). Převzata je pouze malá část pro polohu Měsíce
(koeficienty a postup řady `CalcMoon`); zatmění a hvězdy nejsou součástí
projektu (planety viz sekce níže).

MIT License

Copyright (c) 2019-2025 Don Cross <cosinekitty@gmail.com>

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## Astronomy Engine – planety (`planets.gd`: VSOP87 + magnitudy)

Heliocentrické polohy planet v `planets.gd` jsou portem zkrácené
trigonometrické řady VSOP87 z knihovny
[Astronomy Engine](https://github.com/cosinekitty/astronomy) od Dona Crosse
(MIT License – plný text je uveden v předchozí sekci pro Měsíc; zde platí
stejný text a copyright `Copyright (c) 2019-2025 Don Cross
<cosinekitty@gmail.com>`). Přejaty jsou tabulky koeficientů řad
(heliocentrické délky/šířky/radius pro Merkur až Neptun včetně Země jako
počátku), postup vyhodnocení řady (`VsopCoords`) včetně pevné rotace
ekliptika VSOP87A/FK5 do rovníkové soustavy J2000 (`VsopRotate`) a port
funkce zdánlivé vizuální magnitudy `VisualMagnitude` z Astronomy Engine:
fázové křivky Mallama & Hiltona (2018) (polynom ve fázovém úhlu plus
5*log10(součin helio- a geocentrické vzdálenosti); větev pro Venuši nad
163,6° fázového úhlu) včetně Schlyterovy aproximace náklonu prstenců
Saturnu (`SaturnMagnitude`). V `planets.gd` odpovídá funkci `_visual_mag`.
Jediná záměrná odchylka od portu: konstanta V1(0) Neptunu je časově
závislá podle Mallama & Hilton (2018) Eq. 16 (−6,89 před rokem 1980,
−6,89 − 0,0054·(rok − 1980) v letech 1980–2000, −7,00 po roce 2000),
nikoli pevná −6,87 z Astronomy Engine; proti Horizons APmag tím chyba
klesá z ~0,13 mag na setiny magnitudy.
Iterativní korekce světelného času
dolní větve je v `planets.gd` provedena tříprůchodovou aproximací
stejného principu jako `Astronomy_CorrectLightTravel` v originálu.
Zbytek knihovny (Měsíc, zatmění, hvězdy, vyhledávání událostí) není
součástí tohoto portu u planet (Měsíc má vlastní sekci výše).

## Astronomy Engine – Jupiterovy měsíce (`jupiter_moons.gd`: Io–Callisto)

Polohy Galileových měsíců v `jupiter_moons.gd` jsou GDScript portem funkce
`JupiterMoons` z knihovny [Astronomy Engine](https://github.com/cosinekitty/astronomy)
od Dona Crosse (MIT License – plný text je uveden v první sekci pro Měsíc;
revize `865d3da7d8112bbc7911238052c6af4aaf877181`). Převzaty jsou harmonické
řady IMCCE analytické teorie L1 (Duriez, Lainey, Vienne; původní FORTRAN
ELEM2PV na ftp.imcce.fr), převod elementů na jovicentrické polohy
(`JupiterMoon_elem2pv`) a pevná rotace JUP→EQJ (`Rotation_JUP_EQJ`, aplikovaná
v konvenci sloupcového násobení upstream `RotateState`). Korekce světelného
času dolní větve je provedena iterativně na rozsahu systému Jupiter–pozemský
pozorovatel, jak upstream dokumentace pro `JupiterMoons` vyžaduje.

## NASA SVS CGI Moon Kit – povrchová mapa Měsíce (`data/astronomy/moon_surface_512.png`)

Zmenšená odvozenina (512×256 px, Lanczos z 1024×512) barevné mapy
`lroc_color_poles_1k.jpg` ze sady [CGI Moon Kit](https://svs.gsfc.nasa.gov/4720)
(NASA Scientific Visualization Studio, Ernie Wright; data Lunar
Reconnaissance Orbiter Camera / LOLA, NASA/GSFC). Práce vlády USA –
**public domain**; uvádět se má kredit „NASA/GSFC Scientific
Visualization Studio“. Původní SHA-256 staženého JPEG:
`b246064f217f8d799df78c49c7c8595a8f5fbda008a72fd539978d2e121e0109`;
odvozený PNG: `46ef8d026f46650a48e11c91155ade867efead9a735a617ec4e26b4d69796d7f`.
Mapa je centrovaná na 0° zeměpisné délky; hra ji používá jen jako
povrchové albedo kotouče Měsíce (Etapa II-B) ve shaderu i v CPU fallback
textuře. Licenční podstata je zachycena i v přiloženém
`data/astronomy/` – soubor je Godot zdroj (importovaná textura) a je
výslovně v `include_filter` exportních presetů.

## NASA SVS Deep Star Maps 2020 – Mléčná dráha (`data/astronomy/milky_way.png`)

Stylizovaná odvozenina (2048×1024 px, potlačené bodové hvězdné špičky,
cyklické vyhlazení švu) galaktické vrstvy Mléčné dráhy bez jasných hvězd
`milkyway_2020_4k_gal.exr` ze sady [Deep Star Maps 2020](https://svs.gsfc.nasa.gov/4851/)
(NASA Scientific Visualization Studio, Ernie Wright, Laurence Schuler, Ian Jones;
data Gaia DR2: ESA/Gaia/DPAC; verze aktualizovaná 4. 1. 2021 s přesnou
transformací ICRS→Galactic). Práce vlády USA – **public domain**; kredit
„NASA/GSFC Scientific Visualization Studio“ a „ESA/Gaia/DPAC“.
Původní SHA-256 EXR:
`fad63b36aa632c691d521cd9d8b828de9d29b4c2784276eec44e54c6cb159a49`;
odvozený PNG:
`2838c2bf13f0415ee9ce9ea743b916367d5f0f95cf7e67975d861e4b2df92301`.
Podrobnosti zpracování: `data/astronomy/MILKY_WAY_MANIFEST.json`,
reprodukovatelný import: `tools/astronomy/build_milky_way.py`.

## Solar System Scope – textury planet a prstenců (`data/astronomy/telescope/`)

Mapy planet a radiální pás Saturnových prstenců v `data/astronomy/telescope/`
jsou odvozeniny textur **Solar System Scope (INOVE)** ze stránky
[Solar Textures](https://www.solarsystemscope.com/textures/) (soubory
`2k_mercury.jpg`, `2k_venus_atmosphere.jpg`, `2k_mars.jpg`, `2k_jupiter.jpg`,
`2k_saturn.jpg`, `2k_uranus.jpg`, `2k_neptune.jpg`,
`2k_saturn_ring_alpha.png`). Stránka textur uvádí
„Distributed under Attribution 4.0 International license: You may use,
adapt, and share these textures for any purpose, even commercially“ s odkazem
na [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) (ověřeno
2026-12-19 na primární stránce). Úpravy pro hru Vláčky jsou pouze technické:
zmenšení Lanczosovým filtrem a překódování do PNG (podrobnosti a SHA-256
vstupů i výstupů: `data/astronomy/telescope/TELESCOPE_MANIFEST.json`,
reprodukovatelný build `tools/astronomy/build_telescope_assets.py`).

## NASA SVS CGI Moon Kit – mapa Měsíce pro dalekohled (`data/astronomy/telescope/moon.png`)

Odvozenina (2048×1024 PNG, překódování bez změny rozměrů) mapy
`lroc_color_poles_2k.tif` ze sady [CGI Moon Kit](https://svs.gsfc.nasa.gov/4720)
(NASA Scientific Visualization Studio, Ernie Wright) – sesterský soubor
k výše uvedené `lroc_color_poles_1k.jpg`. Práce vlády USA – **public domain**;
kredit „NASA/GSFC Scientific Visualization Studio“. SHA-256 vstupu i výstupu
a licence: `data/astronomy/telescope/TELESCOPE_MANIFEST.json`.

## Vědecké formulace (bez přejímaného kódu)

- Slunce a střední šikmost ekliptiky: Jean Meeus, *Astronomical Algorithms*,
  2. vyd., kap. 25 a 22 (nízkopřesné zdánlivé místo Slunce).
- ΔT (TT−UTC): polynomy Espenak–Meeus (tabulka NASA pro zatmění), použité
  jako uzavřené vzorce podle let.
- Refrakce: Bennett (1982) / Saemundsson, R(h) = 1,02 / tan(h + 10,3/(h+5,11))
  [arcminuty], standardní publikovaná aproximace.
- Topocentrická paralaxa Měsíce: přesný vektorový odečet geocentrické polohy
  pozorovatele (Meeus kap. 40, geometrie elipsoidu Země); žádný přejímaný kód.

## Referenční data (pouze vývoj, nejsou součástí runtime)

- NASA JPL Horizons API (DE441, veřejná doména USA) přes
  `tools/astronomy/fetch_sun_moon_references.py`; výsledek
  `tools/astronomy/sun_moon_references.json` slouží jen jako nezávislé
  zkušební hodnoty pro `tests/sun_moon_checks.gd`. Hra síť nikdy nepoužívá.
- NASA JPL Horizons API (DE441) přes
  `tools/astronomy/fetch_planet_references.py`; výsledek
  `tools/astronomy/planet_references.json` (topocentické tabulky
  Merkur–Neptun a Slunce, efemerida DE441, veřejná doména USA) slouží jen
  jako nezávislé zkušební hodnoty pro `tests/planet_checks.gd`. Hra síť
  nikdy nepoužívá.
- NASA JPL Horizons API (DE441) přes
  `tools/astronomy/fetch_planet_references.py --telescope`; výsledek
  `tools/astronomy/telescope_references.json` (Jupiter a Galileovy měsíce
  501–504, Saturnovy prstence a poziční úhly, Venuše/Merkur/Mars) slouží jen
  jako nezávislé zkušební hodnoty pro telescope sekci `tests/planet_checks.gd`.
  Hra síť nikdy nepoužívá.
- Póly a poloměry planet v `planet_disc.gd`: hodnoty IAU WGCCRE podle
  generického PCK NAIF `pck00010.tpc` (modely rotace IAU 2009, stejné, jaké
  Horizons používá pro sub-latitude a NP.ang).
