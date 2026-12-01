# Vláčky — pokyny pro Claude

Při práci dodržuj společné pokyny v `AGENTS.md`. Úvod, instalaci a příkazy popisuje `README.md`, ovládání a herní prvky `docs/hrani.md`, odesílaná data `PRIVACY.md`, připravované kroky `PLAN.md` a novinky podle verzí `CHANGELOG.md`; role těchto souborů určuje část „Dokumentace“ v `AGENTS.md`. Čti jejich části relevantní pro aktuální úkol.

## Projekt

Klidná dětská hra inspirovaná Pok Pok: volné stavění a objevování bez bodů, prohrávání nebo povinných úkolů. Primárně Android tablet, zároveň ovládání myší na PC. Komunikace s uživatelem a texty hry jsou česky.

- Godot 4, GDScript, vlastní kresba přes `_draw()`; rozšiřuj stávající kresbu a ikony.
- `scripts/main.gd` spravuje svět, vstup a koordinaci úprav.
- `scripts/track_connections.gd` a `scripts/track_erasing.gd` řeší geometrii a její mapování pro vlaky a historii.
- `scripts/train.gd`, `scripts/station.gd` a `scripts/cargo.gd` obsahují herní objekty.
- `scripts/world_store.gd` zachovává přesné křivky, soupravy, náklad a kameru v místním uloženém světě se zálohou.
- `scripts/toolbar.gd` obsahuje velké dotykové nástroje nezávislé na posunu a zoomu kamery.

## Delegování

Před prvním zásahem do kódu si načti [`work/ai-workflow.md`](work/ai-workflow.md). Jako vedoucí agent implementaci standardně deleguj přes vlákna Relay (`start_threads` s modelem z předplatného, vlastní worktree), ne nativními subagenty Claude Code. Sám implementuj jen při splnění výjimky definované v bodě 1 workflow; změny sdílených pravidel simulace, architektury, ukládání a složitějších algoritmů deleguj vždy. Nezávislé review požaduj podle rizika změny. Pokyn uživatele „udělej nebo deleguj“ neznamená volnost mimo tato pravidla.

## Způsob práce

Postupuj po domluvených menších krocích a ponech uživateli prostor je vyzkoušet. Po dokončení kroku ho odstraň z `PLAN.md`, stručně uprav popis v `docs/hrani.md` nebo `README.md` a změnu viditelnou pro hráče zapiš do `CHANGELOG.md` (část Nevydáno). Nová rozhodnutí o budoucích krocích patří do `PLAN.md`. Při vydání verze postupuj podle části „Novinky a vydání“ v `AGENTS.md`: přesun novinek pod verzi a pročištění `README.md` a `PLAN.md`. Zachovej existující rozpracované změny.

Ověřování řiď podle `AGENTS.md`: po malé změně jen odpovídající profil `tests/run.ps1`, úplný běh pouze při odpovídajícím dopadu. Neopakuj úspěšné kontroly bez nové příčiny a nekopíruj pokrytí mezi sadami. Drobné změny vzhledu ověř jedním skutečným renderem. Společná pravidla testování udržuj v `AGENTS.md`, aby se mezi asistenty nerozcházela.

Při každém novém objektu (stavba, rostlina, vozidlo) zkontroluj a uveď roční období (zima, jaro, podzim ve 2D i 3D) a LOD ve 3D podle části „Nové objekty: roční období a LOD“ v `AGENTS.md`.

Testy nesmějí načítat ani přepisovat skutečné uložené kolejiště. Logy a screenshoty ukládej do systémového dočasného adresáře, mimo repozitář.
