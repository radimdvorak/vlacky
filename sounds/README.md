# Zvuky a hudba

Zvukové efekty a původních osm skladeb vytváří vlastní syntéza ze skriptu
`tools/generate_audio.py`. Ostatní skladby jsou převzaté nahrávky pod volnými
licencemi. Hra přehrává skladby jako Ogg Vorbis z `sounds/music/`; WAV zůstávají
jen u efektů a jako zdroj původních skladeb. `horn.wav`, `bell.wav` a `pop.wav`
zůstávají beze změny.

## Efekty

| Soubor | Použití | Zdrojový formát |
| --- | --- | --- |
| `effects/car-horn.wav` | Krátké měkké dvojité zatroubení při potvrzeném ťuknutí na auto | 0,48 s, mono, 22 050 Hz / 16 bitů |

Klakson má náběh i doznění a nenavrstvuje se při rychlém opakování dotyku.

## Hudba

Každá skladba je `sounds/music/<id>.ogg` s `.ogg.import` nastaveným na
`loop=false`, takže se přehraje jednou. Názvy, autoři, licence a seznamy jsou
v `scripts/music_catalog.gd`; přidání skladby do katalogu nevyžaduje změnu
přehrávače.

Původních osm skladeb (projekt Vláčky, licence MIT z repozitáře) pochází
z generátoru: `little-journey`, `sunny-branch`, `platform-waltz`,
`picnic-express`, `evening-lights`, `snow-bells`, `blossom-morning`,
`golden-leaves`.

Převzaté skladby (licence CC0 1.0 nebo CC BY 4.0). Původní název, autor, licence
a přímý zdroj stačí k uvedení autora podle CC BY 4.0; hra stejné údaje ukazuje v
*Zvuk → Hudba a licence*.

| Id | Původní název | Autor | Licence | Zdroj |
| --- | --- | --- | --- | --- |
| `first-light-particles` | First Light Particles | Yoiyami | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/legalcode) | [OpenGameArt](https://opengameart.org/content/first-light-particles-%E2%80%93-cc0-atmospheric-pianoambient-track) |
| `snow-theme` | Snow Theme (Through the Snow) | Cleyton Kauffman | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/legalcode) | [OpenGameArt](https://opengameart.org/content/snow-theme) |
| `emotional-piano` | Emotional Piano | Centurion_of_war | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/legalcode) | [OpenGameArt](https://opengameart.org/content/emotional-piano-0) |
| `cheerful-christmas-time` | Cheerful Christmas Time | Tarush Singhal (Faccio) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/legalcode) | [OpenGameArt](https://opengameart.org/content/cheerful-christmas-time) |
| `winter-chimes` | Winter Chimes | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100009) |
| `evening-fall-harp` | Evening Fall (Harp) | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100236) |
| `jingle-bells-calm` | Jingle Bells (Calm) | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100188) |
| `silent-night` | Silent Night | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100075) |
| `midnight-clear` | It Came Upon a Midnight Clear | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100191) |
| `oh-holy-night` | Oh Holy Night | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100127) |
| `wish-merry-christmas` | We Wish You a Merry Christmas | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100369) |
| `oh-christmas-tree` | Oh, Christmas Tree | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100366) |
| `deck-the-halls` | Deck the Halls (Christmas Song) | Dizzy Crow | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [OpenGameArt](https://opengameart.org/content/deck-the-halls-christmas-song-203) |
| `its-snowtime` | IT'S SNOWTIME: A Free Festive Music Loop | Fablefly Music | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [fablefly-music.itch.io](https://fablefly-music.itch.io/its-snowtime) |

Úpravy (u všech převzatých): převod do Ogg Vorbis a sjednocená hlasitost. U osmi souborů Kevina MacLeoda jsme navíc odstranili
nepoužitou video stopu (Theora) přebalením bez překódování zvuku. Zdroje a odkazy na licence
jsou i v katalogu `scripts/music_catalog.gd`.

Převod všech skladeb: Ogg Vorbis (`libvorbis -q:a 3`), hlasitost sjednocená
na přibližně −16 LUFS, u původních skladeb 22 050 Hz, u nových 44 100 Hz kvůli
jasným tónům harfy a zvonků. Všechny `sounds/music/*.ogg` dohromady zabírají
přibližně 22,18 MiB.

### Seznamy a přehrávání (`scripts/soundscape.gd`)

- Seznamy: automaticky, celoroční, jaro, léto, podzim, zima a advent. Automaticky
  vybere roční období; celý prosinec v zimě hraje advent.
- Sezónní skladba se hraje v každém kole dvakrát a období ji začíná.
- Advent: v každém kole deseti skladeb sedm atmosférických a tři koledy.
- Další skladba se načítá na pozadí 6 s před koncem; přechod trvá 2,4 s
  s přechodem o stejném výkonu obou stop (equal-power). Nestihne-li se načíst, hra skladbu načte
  synchronně.
- Bez prvního doteku hudba nehraje. Pauza, uspání tabletu a minimalizace okna
  na Windows hudbu pozastaví; přepnutí na jiné okno na Windows ji nepřeruší.
- Zapnutí, hlasitost, poslední nenulová hlasitost a seznam jsou v
  `user://audio.cfg`, ne ve světě. Starší hudební pole ze `world.json` se
  převezmou jen jednou, když `audio.cfg` ještě neexistuje.

### Obnovení z generátoru

Původních osm skladeb a klakson ze zdroje, z kořene repozitáře:

```powershell
py -3.12 tools/generate_audio.py
```

Jen jedna skladba (parametr lze opakovat):

```powershell
py -3.12 tools/generate_audio.py --track sunny-branch
```

Skript používá jen standardní knihovnu Pythonu, nepotřebuje síť a přepíše
výhradně pojmenované WAV soubory výše. Skladby zapíše jako WAV do
`sounds/music/`; pro hru je převeď do Ogg, WAV a jeho `.wav.import` smaž
a nech Godota znovu importovat. Pro přesné sjednocení hlasitosti použij
dvouprůchodové `loudnorm` (první průchod změří hodnoty, druhý je použije
s `linear=true`).

## Původní skladby z generátoru

Podkres `little-journey` má 16 taktů v D dur, tempo 88 BPM a krátké kruhové
dozvuky. Ocasy not i dozvuku přecházejí na začátek smyčky. Vrchol zdrojové
hudby je 0,72 plného rozsahu; koncový přechod mezi posledním a prvním vzorkem
má rozdíl pod 0,0002 v obou kanálech.

Další čtyři skladby mají každá 32 taktů, vlastní motivy, odpovědi, odlehčenou
prostřední část a obměněný návrat. Tempa jsou 92, 96, 100 a 76 BPM; klidnou
náladu dopravní hry vytváří lehký jazz, swing a valčík. Všechny melodie jsou
vlastní. Vygenerované WAV mají vrchol 0,72, RMS 0,112–0,163 a rozdíl přes
okraj smyčky pod 0,004 plného rozsahu.

Tři sezonní skladby (`snow-bells`, `blossom-morning`, `golden-leaves`) mají
rozepsanou melodii včetně délky not a pauz. Úvodní téma připomene obměněná
fráze, po kontrastním středu se téma vrátí a v závěru se melodie vrací
k základnímu tónu. Tichý doprovod tvoří bas, jednotlivé tóny piana a měkké
držené akordy.
