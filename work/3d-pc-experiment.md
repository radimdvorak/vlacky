# 3D experiment — současné ověření na PC

2026-11-10, větev `experiment/3d-pc`, Godot 4.7.2 / Compatibility, NVIDIA RTX 4060 Laptop GPU. [Spuštění](../experiments/view3d/README.md), [poslední tabletové měření](3d-tablet-experiment.md).

- Jeden WorldState a JSON v22, jedna simulace. Hra i experiment používají `scripts/view3d/view_mode.gd`; experiment přidává lištu a synchronní přípravu před měřením. Nová metoda benchmarku je `shared-view-controller-v5`.
- Úplná regrese hry: 1 980 kontrol, žádné selhání. Experiment: 102 kontrol; pokrývá mosty, tunely, oba větší světy, přepínání pohledů, gesta, výběr vozidel přes skutečnou geometrii, světlo, sezony, počasí a zachování světa.
- Nativní snímky jara, podzimu, zimy, večera se sněhem, deště, mlhy a kabin ověřeny. Srážky mají stejný omezený počet částic jako 2D; večer a počasí nemění statickou geometrii. Dopad efektů je nyní změřený na tabletu, viz aktuální tabletový report.
- Výběr používá průsečíky zobrazovaných meshů bez nové fyziky. Budovy, tunely i stromy mohou vozidlo zakrýt. [TriangleMesh](https://docs.godotengine.org/en/stable/classes/class_trianglemesh.html), [Environment](https://docs.godotengine.org/en/stable/classes/class_environment.html).
- Běžný a zátěžový svět mají oblast 2496 × 1728 a stejnou krajinu; liší se provozem 3 vlaky / 10 silničních vozidel a 5 / 32.
- [Mřížka mezer aut](benchmarks/traffic-grid.json): v PC sondě shodné uložené polohy, nulové překryvy a zaseknutí. Malé snížení silničního CPU času 1,55 → 1,47 ms/krok není měřením FPS.
- Starší PC FPS zůstávají vyřazené (`3d-pc-comparison.json`): používaly stojící auta a pevný krok. Dřívější čekání měřicího spouštěče v pozadí nemá potvrzenou příčinu ani opravu; v tomto kroku se nezopakovalo nové srovnání FPS.

Navazující tabletové měření ověřilo sdruženou 2D kresbu, integrované 3D a počasí; odstranilo také přípravu skrytých večerních světel. Výsledky jsou v `work/3d-tablet-experiment.md`. Další ladění zahrnuje uživatelskou zkoušku dotykového ovládání, delší hraní a zbývající kolísání při posunu 3D kamery.
