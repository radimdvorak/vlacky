# Počasí — současný stav

Měření na PC 2026-11-08: Godot 4.7.2, Compatibility/OpenGL 3.3, NVIDIA RTX 4060 Laptop GPU, 1280 × 720. Tablet nebyl k dispozici.

Pevná stojící scéna: jedna kolej s vlakem, silnice a 20 lesních buněk. Pro každý režim 40 zahřívacích a 120 měřených snímků, VSync vypnutý, animace počasí řízená krokem 1/60 s. Zvuk vypnutý; snímky i data jsou pouze v systémovém temp.

| Počasí | Aktualizace CPU průměr / maximum (ms) | Draw calls celé scény | Renderer CPU / GPU celé scény (ms) |
| --- | ---: | ---: | ---: |
| Sucho | efekt neběží | 133 | 0,470 / 0,314 |
| Déšť | 0,098 / 0,130 | 135 | 0,471 / 0,315 |
| Sníh | 0,052 / 0,081 | 134 | 0,485 / 0,337 |
| Mlha | 0,007 / 0,014 | 135 | 0,461 / 0,318 |

Časy aktualizace měří jen skript počasí. Časy rendereru vrací Godot pro celý hlavní viewport; nejsou časem celého snímku. Malé rozdíly mezi režimy jsou v rozptylu tohoto jediného běhu a neznamenají zrychlení po zapnutí efektu. Výsledky z PC nelze převést na tablet ani použít jako potvrzení cíle 1 ms na jeho GPU.

## Omezení nákladů

- Nejvýše 160 kapek, 64 vloček a dva pásy mlhy; při přechodu mohou starý a nový efekt krátce běžet současně.
- Kapky a vločky používají dvě sdílené malé textury a [MultiMeshInstance2D](https://docs.godotengine.org/en/stable/classes/class_multimeshinstance2d.html). Počet částic se nezvyšuje s plochou světa ani s oddálením kamery.
- Mlha používá malou přechodovou texturu, bez postprocessingu a bez čtení obrazu scény.
- Efekt neprochází objekty světa, neřeší kolize, neovlivňuje provoz a ukládá pouze zvolený režim. Za sucha po doběhnutí přechodu nic nekreslí ani nezpracovává.
- Pauza zmrazí pohyb; výběr jiného počasí zůstává dostupný.

## Opakování

Z kořene repozitáře spusť Godot s `--path . --script res://tools/weather_probe.gd --audio-driver Dummy`. Probe vytváří vlastní neukládanou scénu, nikdy neotvírá skutečné kolejiště. Do systémového temp zapíše `vlacky-weather-performance.json` a obrázky `vlacky-weather-*.png`, včetně nabídky při 320 × 360 a deště večer.

Další krok: na tabletu porovnat stejnou stojící i jedoucí scénu za sucha a se všemi efekty; sledovat průměr, P95 a maximum snímku a samostatný čas GPU. Teprve podle toho případně upravit hustotu či velikost efektů.
