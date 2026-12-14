# Etapa IV-D – české namluvené názvy (volitelný hlas) + lehký přehrávač

Stav: hotovo k převzetí. Základ 5538a75 (`origin/experiment/astronomical-sky-iv`),
vlastní větev `relay/p-idat-esk-hlasov-n-zvy-souhv-zd`. Hlas je podle §14.6 jen
volitelný doplněk: **ve výchozím nastavení vypnutý** (`voice_enabled = false`),
zapíná se až v ☰ → Pro rodiče → Obloha. Bez zapnutí přehrávač nic nepřehrává
ani nenačítá. Zvuky zvířat se nedělají.

## 1. Licenční brána: prošla pro přetrénovaného jirku, kasandra odmítnuta

Kandidát `cs_CZ-jirka-medium` existuje ve dvou verzích pod týmž jménem.
Použitelná je jen přetrénovaná z podzimu 2026 bez základu lessac; ověřeno na
primárních zdrojích 2026-12-14:

| Článek řetězce | Doložení (primární zdroj) |
|---|---|
| Přetrénování bez lessac | `docs/COMMERCIAL_USE.md` v https://github.com/OHF-Voice/piper1-gpl uvádí `cs_CZ-jirka-medium` v tabulce „Voices fine-tuned from hifi_tts_92“ s licencí vlastního datasetu CC0 a poznámkou, že `cs_CZ-jirka-low` dál pochází z lessac. Dokument výslovně varuje: hlasy byly přetrénovány koncem 2026, jméno zůstalo, stará kopie modelu **nekvalifikuje**; rozhoduje `MODEL_CARD` stažené kopie. |
| Konkrétní model | https://huggingface.co/rhasspy/piper-voices , revize `58a8b9408e89ae616f72cdef2df05ebce43aa58d` (hlavní větev 2026-12-14), cesta `cs/cs_CZ/jirka/medium/`. Stažený `cs_CZ-jirka-medium.onnx` (63 221 984 B) má SHA-256 `9bc0b76bb8f26e1d542bf7ed2ce8a6c764605a5f6edcc7663bd637d0b684c5d9` – shodný s LFS oid v HF API téže revize i s revizí přetrénování `2f358b6a560e3a913ebf509b2f3344f20b367f94` („Retrain dmitri, faber and jirka; … finetuned from hifi_tts_92“, 2026-11-12). Konfigurace `…onnx.json` SHA-256 `0f3e02a631b1c17b4d6bb2fda7f113d5d52788c6494884f4e376b4b6f50cea1e`. |
| Vlastní dataset a trénink | `MODEL_CARD` stažené kopie: dataset https://github.com/OHF-Voice/voice-datasets , licence CC0; „Finetuned from the U.S. English hifi_tts_92 base model … (the voice of Cori Samuel, Hi-Fi TTS reader 92)“. Žádný lessac. Hlasitostní výchozí nastavení karty: noise_scale 0.5, noise_w 0.333; vyžaduje Piper 1.5+. |
| Báze bez lessac | `MODEL_CARD` hlasy `en_US-hifi_tts_92-medium` (stejný repozitář): „Trained from scratch“; dataset Hi-Fi Multi-Speaker English TTS (NVIDIA), čtenářka 92 Cori Samuel, licence **CC BY 4.0** (https://www.openslr.org/109/). `docs/LICENSING.md` téhož projektu potvrzuje pravidlo celého řetězce (vlastní dataset + každý předek až k tréninku od základu) a že CC BY báze nese atribuční povinnost do každého odvozeného hlasu. |
| Licence výstupu | Projekt Piper modelům licenci neuděluje („rights come from its training data and from the person who trained it“) a k odvozenosti modelu od nahrávek se nevyjadřuje. Oba datasety v řetězci výslovně povolují komerční použití i redistribuci; hra je svobodný MIT projekt. Engine piper1-gpl (GPL-3.0-or-later) se do hry nedistribuuje, běžel jen offline při výrobě assetů. Atribuce CC BY je v `data/voice/cs/VOICE_LICENSE.txt` a v `data/astronomy/THIRD_PARTY_NOTICES.txt`. Nejde o právní posouzení, jen o doložení řetězce podle pravidel projektu Piper. |

`cs_CZ-kasandra-medium` **odmítnuta**: tentýž dokument ji řadí do
„Not on this list“ mezi hlasy, jejichž bázi karta nedokládá („Ask the person
who trained them“). Bez doloženého řetězce se nepoužívá. Z lessac-derived
nebo NC hlasů (XTTS/CPML, MMS, F5) se nic nepoužilo.

Bezpečnostní pojistka ve `tools/astronomy/build_voice.py`: výroba selže,
když stažená karta neobsahuje `hifi_tts_92` nebo obsahuje lessac, a když
SHA-256 modelu či konfigurace nesedí s pevně danými hodnotami výše.

## 2. Výroba nahrávek

Nástroj `tools/astronomy/build_voice.py` (engine `piper-tts==1.9.1`
v prostředí jen v `%TEMP%\vlacky-asky4-voice\venv`, model tamtéž;
v repozitáři engine ani model nejsou). Parametry: `length_scale=1.15`
(klidnější tempo pro děti), `noise_scale=0.5`, `noise_w_scale=0.35`
(hodnoty karty hlasu), vlastní normalizace místo syntetické:
ořez ticha pod −50 dBFS s 30 ms polštářem, náběhy 10 ms, špička −1 dBFS.
Výstup OGG Vorbis mono 22 050 Hz, `ffmpeg libvorbis -q:a 3`.
Ověřeno nezávisle: `ffprobe` (vorbis, 22050, 1 kanál) a `volumedetect`
na Polárce (špička po enkódování −0,5 dB, průměr −14,1 dB).

Počty a velikosti:

- 88 souhvězdí + asterismus Velký vůz (`asterism.big_dipper`) = 89,
  názvy a `voice_key` z `data/astronomy/constellations.json`;
- 5 planet, Měsíc, 16 hvězd, věta `safety.sun`
  („Na Slunce se obyčejným dalekohledem nikdy nedíváme.“);
- **112 souborů, 1 334 241 B celkem** (typicky 9–17 KB, bezpečnostní věta 30 KB),
  v `data/voice/cs/<voice_key>.ogg`, Godot je importuje jako
  `AudioStreamOggVorbis` (112× `.ogg.import`, stejný vzor jako hudba
  v `sounds/music/`; zdroj i import se v PCK nedublují).
- `data/voice/cs/VOICE_MANIFEST.json` (zdroj, revize, SHA vstupů i výstupů,
  věty, délky), `data/voice/cs/VOICE_LICENSE.txt`, záznam v
  `data/astronomy/THIRD_PARTY_NOTICES.txt`; vše v `include_filter`
  všech tří exportních presetů (`data/voice/cs/*.ogg|*.json`, licence).
- Kontrola `--check` nástroje: 112 záznamů, 0 selhání.

Fonetické úpravy textu pro syntézu (manifest drží obojí `text_cs` i `tts_text`),
ověřené sondou fonémů espeak-ng:

- Betelgeuze se syntetizuje jako „Betelge-u-ze“ – bez pomlček čte espeak
  „eu“ jako dvojhlásku [ɔɪ] („betelgoize“); s pomlčkami vycházejí fonémy
  [betelgeuze] správně.
- Procyon se syntetizuje jako „Prokyon“ (běžná česká výslovnost); přímé
  „Procyon“ dává nesprávné [protsion].
- Ostatní z kontrolovaných jmen (Kasiopeja, Polárka, Sirius, Velká medvědice,
  Andromeda, Altair, Kapela, Arktur, Aldebaran, Venuše, Měsíc, bezpečnostní
  věta) mají věrohodné české fonémy.

Poslechové vzorky (12) pro uživatele:
`%TEMP%\vlacky-asky4-voice-samples\` – Lev, Kasiopeja, Velká medvědice,
Velký vůz, Jupiter, Saturn, Měsíc, Polárka, Betelgeuze, Sirius, Orion,
bezpečnostní věta.

**Hodnocení kvality (poctivě):** pracovník nahrávky nemůže slyšet; hodnocení
je z fonémové sondy, délek (1,0–2,6 s na větu, bezpečnostní 4,9 s) a úrovní.
Krátké české fráze typu „To je Lev.“ umí Piper medium věrohodně, ale prozódie
zůstane mírně strojová a cizí jména (Altair, Antares, Regulus) znějí po
česku. U „Velká medvědice“ espeak vnitřně skládá „mě…di“ způsobem, jehož
výsledek je třeba poslechem ověřit. Doporučení: nechat výchozí vypnutí,
zapnutí jen přepínačem pro rodiče, a po poslechu vzorků případně přegenerovat
jednotlivé soubory (nástroj to dovolí smazáním konkrétního OGG a novým během;
manifest se přepíše celý). Pokud vzorky znějí špatně, je to důvod hlas
nezapínat, ne důvod sahat na výchozí chování.

## 3. Mapování deskriptor → voice_key (pro napojení vedoucím)

Soubor `scripts/astronomy/sky_picker.gd` na 5538a75 ještě neexistuje
(vzniká v paralelní větvi); tvary níže jsou z `visible_sky_objects()`
v `scripts/view3d/astronomical_sky.gd:978` a
`constellation_descriptors()` v `scripts/view3d/constellation_layer.gd:973`.

| Deskriptor | voice_key nahrávky |
|---|---|
| souhvězdí / asterismus (`name_key` == `voice_key`, např. `constellation.leo`, `asterism.big_dipper`) | beze změny |
| planeta (`name_key` == body_key) | `planet.` + name_key (`jupiter` → `planet.jupiter`) |
| Měsíc (`name_key` = `moon`) | `moon` |
| Slunce (`name_key` = `sun`) | `safety.sun` (jen varovná věta) |
| hvězda (`name_key` = `hr<HR>`) | tabulka níže |

HR čísla ověřena proti `data/astronomy/hyg_stars.bin` a seznamům hvězd
v `constellations.json`: každá hvězda je v katalogu hry nejjasnější hvězdou
svého souhvězdí (výjimky astronomicky správné: Betelgeuze je po Rigelu
druhá v Orionu, Kastor po Polluxovi druhý v Blížencích).

| voice_key | jméno | HR | voice_key | jméno | HR |
|---|---|--:|---|---|--:|
| `star.polaris` | Polárka | 424 | `star.aldebaran` | Aldebaran | 1457 |
| `star.sirius` | Sirius | 2491 | `star.altair` | Altair | 7557 |
| `star.vega` | Vega | 7001 | `star.deneb` | Deneb | 7924 |
| `star.arcturus` | Arktur | 5340 | `star.regulus` | Regulus | 3982 |
| `star.capella` | Kapela | 1708 | `star.spica` | Spika | 5056 |
| `star.rigel` | Rigel | 1713 | `star.antares` | Antares | 6134 |
| `star.betelgeuse` | Betelgeuze | 2061 | `star.castor` | Kastor | 2891 |
| `star.procyon` | Procyon | 2943 | `star.pollux` | Pollux | 2990 |

## 4. Přehrávač `scripts/sky_voice.gd`

API: `play(voice_key) -> bool`, `stop()`, `has_voice(voice_key) -> bool`,
`is_playing()`, `playing_key()`, property `language` (výchozí `cs`),
`voice_enabled` (**výchozí false**), `settings_path`, veřejný `player`.

- Jediný `AudioStreamPlayer` (sběrnice SFX přes `AudioSettings.sfx_player()`,
  tedy respektuje `sfx_volume` z `audio.cfg`) vzniká lazy až při prvním
  skutečném přehrání; nová věta předchozí okamžitě zastaví.
- Debounce 150 ms na opakování téhož klíče; jiný klíč přepíná hned;
  `stop()` debounce ruší.
- Stream se načítá až při potřebě, LRU cache max. 8; chybějící soubor nebo
  neplatný klíč = tiché `false` bez načtení a bez chyb v logu; při vypnutém
  hlasu či ztlumené sběrnici se nic nenačítá (případné hraní se zastaví).
- Zapnutí: property, nebo `settings_path` ukazující na `graphics.cfg` –
  pak se při každém `play()` jen pro čtení vezme platný `[sky] voice_enabled`
  a má přednost. Vedoucí tak bez úprav tohoto souboru doplní klíč
  `voice_enabled` do `sky_defaults()` a přepínač v panelu Obloha;
  existující API `load_sky`/`save_sky` beze změny stačí.

Navržené napojení ve `main.gd` (vedoucí, paralelní soubory jsem needitoval):

```gdscript
const SkyVoice := preload("res://scripts/sky_voice.gd")
var _sky_voice = SkyVoice.new()
# v _ready / inicializaci vedle _sky_panel:
add_child(_sky_voice)
_sky_voice.settings_path = graphics_settings_path  # user://graphics.cfg
# při výběru objektu: _sky_voice.play("<voice_key dle tabulky výše>")
```

## 5. Testy a ověření

Nové kontroly v `tests/sky_voice_checks.gd`, volané ze sady `advanced_play`
(nová funkce `_sky_voice` v `tests/advanced_play_test.gd`); `view_test.gd`
nedotčen. Krytí: výchozí vypnutí = žádné přehrání, žádný přehrávač, žádný
načtený stream; chybějící/neplatný klíč tiše; zapnutí přes `[sky]` i property;
rychlé opakování = 1 start; přepnutí jiného klíče na témže přehrávači;
ztlumená SFX = nic nehraje/nečte; LRU strop 8; všech 89 klíčů katalogu
(vč. 20 dětských), 5 planet, Měsíc, 16 hvězd a bezpečnostní věta mají soubor
a manifest sedí se soubory (velikost, SHA-256, mono 22 050 Hz, délka > 0,3 s).
Žádná síť se nepoužívá.

- `Godot --headless --path . --import` proběhl; `.uid` pro nové skripty
  a 112× `.ogg.import` jsou součástí commitu.
- Cílený běh: `tests/run.ps1 -Suite advanced_play -Jobs 1` →
  **PASS, 1165 kontrol, 0 selhaných sad**, 30,1 s;
  `results.json` v `%TEMP%\vlacky-tests-15e83d0ab2e74c1da913519ec1132615\`.
  Z toho nové kontroly hlasu tvoří 391 kontrol (359 pokrytí + manifest,
  32 chování přehrávače). Full běh nebyl nutný: změna se nedotýká sdílených
  pomocníků ani existujícího chování (jen přidaný scénář v `advanced_play`).

## 6. Rizika a otevřené body

- Kvalitu hlasu musí poslechem potvrdit uživatel na vzorcích v
  `%TEMP%\vlacky-asky4-voice-samples\`; středně pravděpodobné je mírně
  strojové znění a drobné nepřesnosti u cizích jmen. Výchozí vypnutí riziko
  drží mimo běžné hraní.
- Klíč `voice_enabled` v `GraphicsSettings [sky]` a přepínač v panelu
  Obloha doplňuje vedoucí v paralelní větvi; přehrávač je na něj připraven
  čtením z `graphics.cfg` i property.
- Mapování hvězd HR → `star.*` předpokládá, že picker předá deskriptor
  s `name_key = "hr<HR>"` tak jako `visible_sky_objects()` na 5538a75;
  po vzniku `sky_picker.gd` má vedoucí tabulku výše k přímému použití.
- Piper syntéza není bitově deterministická; reprodukovatelné jsou vstupy,
  parametry a postup, výstupní SHA nese manifest konkrétního běhu.
- Velikost APK vzroste zhruba o 1,3 MB (112 OGG) – vědomá cena volitelného
  hlasu; bez zapnutí se při hraní nic nenačítá.

Změněné soubory: `scripts/sky_voice.gd` (+uid), `tools/astronomy/build_voice.py`,
`data/voice/cs/*` (112 OGG + `.import`, manifest, licence),
`export_presets.cfg`, `data/astronomy/THIRD_PARTY_NOTICES.txt`,
`tests/sky_voice_checks.gd` (+uid), `tests/advanced_play_test.gd`,
tento dokument. Nedotčeny zůstaly soubory paralelní větve, CHANGELOG, PLAN,
README, `docs/hrani.md`, ARCHITECTURE a `work/astronomical-sky.md`.
