# Sounds and music

The sound effects and the original eight tracks are created by their own synthesis from the script
`tools/generate_audio.py`. The other tracks are taken-over recordings under free
licences. The game plays the tracks as Ogg Vorbis from `sounds/music/`; WAV files remain
only for the effects and as the source of the original tracks. `horn.wav`, `bell.wav` and `pop.wav`
remain unchanged.

## Effects

| File | Use | Source format |
| --- | --- | --- |
| `effects/car-horn.wav` | A short, soft double honk when a tap on a car is confirmed | 0.48 s, mono, 22,050 Hz / 16 bit |

The horn has an attack and a decay and does not stack up when the touch is repeated quickly.

## Music

Each track is `sounds/music/<id>.ogg` with `.ogg.import` set to
`loop=false`, so it plays once. The titles, authors, licences and lists are
in `scripts/music_catalog.gd`; adding a track to the catalogue does not require a change of
the player.

The original eight tracks (Vláčky project, MIT licence from the repository) come
from the generator: `little-journey`, `sunny-branch`, `platform-waltz`,
`picnic-express`, `evening-lights`, `snow-bells`, `blossom-morning`,
`golden-leaves`.

Taken-over tracks (licence CC0 1.0 or CC BY 4.0). The original title, author, licence
and direct source are enough to credit the author under CC BY 4.0; the game shows the same
details in *Zvuk → Hudba a licence* (the menu path Sound → Music and licence).

| Id | Original title | Author | Licence | Source |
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
| `cherry-blossom` | Cherry Blossom | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100382) |
| `morning` | Morning | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN2300003) |
| `water-droplets` | Water Droplets on the River | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100427) |
| `ranz-des-vaches` | Ranz des Vaches | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100676) |
| `forest-and-trees` | The Forest and the Trees | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100766) |
| `somewhere-sunny` | Somewhere Sunny (ver 2) | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100567) |
| `sunflower-field` | Champ de tournesol | Komiku | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/legalcode) | [loyaltyfreakmusic.com](https://loyaltyfreakmusic.com/music/time-for-adventure-vol-1/) |
| `red-hair-blue-sky` | Red Hair, Blue Sky | Monplaisir | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/legalcode) | [loyaltyfreakmusic.com](https://loyaltyfreakmusic.com/music/relaxing-ukulele/) |
| `beach-party` | Beach Party | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100613) |
| `evening` | Evening | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN2300002) |
| `midnight-tale` | Midnight Tale | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1900004) |
| `windswept` | Windswept | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100757) |
| `autumn-day` | Autumn Day | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100765) |
| `clear-air` | Clear Air | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100626) |
| `light-thought` | Light Thought var 1 | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1200006) |
| `country-side` | Another day in the country side | Komiku | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/legalcode) | [loyaltyfreakmusic.com](https://loyaltyfreakmusic.com/music/the-adventure-goes-on-vol-2/) |
| `grand-village` | Le Grand Village | Komiku | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/legalcode) | [loyaltyfreakmusic.com](https://loyaltyfreakmusic.com/music/time-for-adventure-vol-1/) |
| `heartwarming` | Heartwarming | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100207) |
| `teddy-bear-waltz` | Teddy Bear Waltz | Kevin MacLeod (incompetech.com) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode) | [incompetech.com](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1700064) |

Edits (for all the taken-over tracks): conversion to Ogg Vorbis and unified loudness. For the eight winter and advent files by Kevin MacLeod we also removed the unused video track (Theora) by re-wrapping without re-encoding the audio. The sources and licence links are also in the catalogue `scripts/music_catalog.gd`.

Conversion: Ogg Vorbis (`libvorbis -q:a 3`; the nineteen spring, summer, autumn and all-year tracks from `cherry-blossom` down use `-q:a 2` to keep the APK small), loudness unified to about −16 LUFS; the original tracks at 22,050 Hz, the new ones at 44,100 Hz because of the bright tones of the harp and bells. All `sounds/music/*.ogg` together take about 47.28 MiB.

The nineteen newer tracks were converted with one constant gain per track and a true-peak limiter at about −1.4 dBFS, so their dynamics stay as recorded.

### Playlists and playback (`scripts/soundscape.gd`)

- Playlists: automatic, all-year, spring, summer, autumn, winter and advent. Automatic picks the season; the whole of December in winter plays advent.
- Spring, summer and autumn have 11 to 12 tracks each: the season's own pieces and calm general ones. The all-year list holds the eight original tracks and six general ones.
- The seasonal track is played twice in each round, and the season starts it.
- Advent: in each round of ten tracks, seven atmospheric and three carols.
- The next track is loaded in the background 6 s before the end; the transition lasts 2.4 s, with an equal-power crossfade of both tracks (equal-power). If it cannot be loaded in time, the game loads the track synchronously.
- Music does not play before the first touch. Pause, the tablet going to sleep and minimising the window on Windows pause the music; switching to another window on Windows does not interrupt it.
- The on/off state, the volume, the last non-zero volume and the playlist are in `user://audio.cfg`, not in the world. Older music fields from `world.json` are taken over only once, when `audio.cfg` does not exist yet.

### Regenerating from the generator

The original eight tracks and the horn from the source, from the repository root:

```powershell
py -3.12 tools/generate_audio.py
```

Only one track (the parameter can be repeated):

```powershell
py -3.12 tools/generate_audio.py --track sunny-branch
```

The script uses only the Python standard library, needs no network, and overwrites exclusively the WAV files named above. It writes the tracks as WAV to `sounds/music/`; for the game, convert them to Ogg, delete the WAV and its `.wav.import`, and let Godot import them again. For an exact loudness unification, use the two-pass `loudnorm` (the first pass measures the values, the second applies them with `linear=true`).

## Original tracks from the generator

The background part of `little-journey` has 16 bars in D major, a tempo of 88 BPM and short circular reverb tails. The note tails and the reverb tail carry over to the start of the loop. The peak of the source music is 0.72 of full scale; the end transition between the last and the first sample differs by less than 0.0002 in both channels.

The other four tracks each have 32 bars, their own motifs, answers, a lightened middle section and a varied return. The tempos are 92, 96, 100 and 76 BPM; the calm mood of the traffic game comes from light jazz, swing and waltz. All the melodies are original. The generated WAVs have a peak of 0.72, an RMS of 0.112–0.163, and a difference across the loop boundary below 0.004 of full scale.

The three seasonal tracks (`snow-bells`, `blossom-morning`, `golden-leaves`) have a fully written-out melody, including the lengths of notes and rests. The opening theme is recalled by a varied phrase; after the contrasting middle the theme returns, and at the end the melody returns to the home note. The quiet accompaniment consists of bass, single piano notes and soft sustained chords.
