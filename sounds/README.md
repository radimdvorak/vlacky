# Zvuky a hudba

Nové zvuky jsou vlastní syntéza ze skriptu `tools/generate_audio.py`.
Nepoužívají stažené nahrávky, samply ani převzatou melodii. Původní
`horn.wav`, `bell.wav` a `pop.wav` zůstávají beze změny.

| Soubor | Použití | Zdrojový formát |
| --- | --- | --- |
| `effects/car-horn.wav` | Krátké měkké dvojité zatroubení při potvrzeném ťuknutí na auto | 0,48 s, mono, 22 050 Hz / 16 bitů |
| `music/little-journey.wav` | Jemný hravý podkres: drnkaná melodie, tiché akordy a nenápadný rytmus jízdy | 43,64 s, stereo, 22 050 Hz / 16 bitů |
| `music/sunny-branch.wav` | Slunečná odbočka: měkké elektrické piano, lehký swing a basové odpovědi | 83,48 s, stereo, 22 050 Hz / 16 bitů |
| `music/platform-waltz.wav` | Nástupištní valčík: hrací skříňka v tříčtvrtečním taktu | 60,00 s, stereo, 22 050 Hz / 16 bitů |
| `music/picnic-express.wav` | Výletní expres: hravá marimba, klavírní akordy a tiché štětky | 76,80 s, stereo, 22 050 Hz / 16 bitů |
| `music/evening-lights.wav` | Večerní světla: pomalejší klavírní motiv s měkkými plochami | 101,05 s, stereo, 22 050 Hz / 16 bitů |
| `music/snow-bells.wav` | Sněhové zvonky (zima): pomalá zvonkohra s klidnou odpovědí, 72 BPM | 106,67 s, stereo, 22 050 Hz / 16 bitů |
| `music/blossom-morning.wav` | Jarní ráno: hravá marimba s opakovaným motivem, 104 BPM | 73,85 s, stereo, 22 050 Hz / 16 bitů |
| `music/golden-leaves.wav` | Zlaté listí (podzim): měkké piano v g moll se světlejším středem, 84 BPM | 91,43 s, stereo, 22 050 Hz / 16 bitů |

Podkres má 16 taktů v D dur, tempo 88 BPM a krátké kruhové dozvuky. Ocasy
not i dozvuku přecházejí na začátek smyčky. Vrchol zdrojové hudby je 0,72
plného rozsahu; koncový přechod mezi posledním a prvním vzorkem má rozdíl
pod 0,0002 v obou kanálech. Klakson má náběh i doznění a nenavrstvuje se
při rychlém opakování dotyku.

Další čtyři skladby mají každá 32 taktů, vlastní motivy, odpovědi, odlehčenou
prostřední část a obměněný návrat. Tempa jsou 92, 96, 100 a 76 BPM; klidnou
náladu dopravní hry vytváří lehký jazz, swing a valčík. Všechny melodie jsou
vlastní. Nové WAV mají vrchol 0,72, RMS 0,112–0,163 a rozdíl přes okraj
smyčky pod 0,004 plného rozsahu.

Godot importuje WAV pomocí QOA komprese (`compress/mode=2`); všech pět
nahrávek dohromady zabírá přibližně 6,2 MiB. Ve hře se zvuk přehrává,
nesyntetizuje se za běhu. `scripts/soundscape.gd` každou skladbu přehraje jednou;
poslední 2,4 sekundy plynule překryje další skladbou. Začíná náhodně vybranou skladbou.
Pořadí je promíchané, zbývající skladby se vystřídají před opakováním a stejná
skladba nehraje dvakrát za sebou ani po doplnění pořadí. Současně jsou načtené
nejvýše dvě nahrávky; po přechodu se předchozí uvolní.

Pauza hry a uspání tabletu pozastaví obě nahrávky, přechod i čas do další změny.
Přepnutí okna na Windows hudbu nepřerušuje.
Vypnutí hudbu nejprve ztiší a pak pozastaví také oba přehrávače; návrat naváže
na stejném místě. Reset světa nepřeruší hudbu ani rozpracovaný přechod.
Večer zůstává hudba tišší. Zapnutí i hlasitost 0–100 % se ukládají jako samostatné preference;
ostatní zvuky neovlivňují. Výchozích 50 % zachovává dosavadní úroveň poslechu.
Nulová hlasitost přehrávání pozastaví; tlačítko Zapnout obnoví poslední nenulovou úroveň.
Rozpracovaný playlist není součást uloženého kolejiště. Horní nota otevře ovládání
ve `scripts/music_controls.gd`, včetně ručního přepnutí skladby a dočasného názvu s číslem X/Y.

Obnovení všech osmi skladeb a klaksonu ze zdroje, z kořene repozitáře:

```powershell
py -3.12 tools/generate_audio.py
```

Jen jedna vybraná skladba (parametr lze opakovat):

```powershell
py -3.12 tools/generate_audio.py --track sunny-branch
```

Skript používá jen standardní knihovnu Pythonu, nepotřebuje síť a přepíše
výhradně pojmenované WAV soubory výše. Po změně je nech znovu importovat Godotem;
jejich `.wav.import` soubory patří do Gitu společně se zdrojem. Starší zvuky
skript neupravuje.

Tři sezonní skladby mají rozepsanou melodii včetně délky not a pauz.
Úvodní téma připomene obměněná fráze, po kontrastním středu se téma vrátí
a v závěru se melodie vrací k základnímu tónu. Tichý doprovod tvoří bas,
jednotlivé tóny piana a měkké držené akordy. `scripts/soundscape.gd` při změně
ročního období plynule spustí jeho skladbu (léto má Slunečnou odbočku)
a v dalším pořadí ji dává častěji.
