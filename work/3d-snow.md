# Sněžení při jízdě ve 3D

## Příčina

`scripts/weather.gd` dosud kreslil ve 3D stejný `MultiMeshInstance2D` jako na mapě. Polohy vloček vycházely jen z času a rozměrů obrazovky. Vločky proto neměnily perspektivu při jízdě nebo rozhlížení a působily jako vrstva přilepená ke kabině.

## Oprava

- `scripts/view3d/snow.gd`: jedna dávka 64 drobných billboardů s průhlednou texturou, bez osvětlení a stínů. Vločky mají vlastní souřadnice ve světě a pomalu padají s mírným větrem.
- Kamera pouze určuje hranice okolního objemu 12 × 8 × 12 jednotek. Při jeho opuštění se vločka recykluje na protilehlé hraně; polohy ostatních vloček se neposouvají ani neotáčejí s vozidlem. Počet instancí neroste při cestování ani skoku do jiné kabiny.
- `view_mode.gd` aktualizuje sníh až po nastavení skutečné polohy a orientace kamery. Pauza zastaví pád; při rozhlížení se mění projekce pevných prostorových poloh.
- Na mapě zůstává původní 2D sníh. Přepnutí pohledu skryje druhý efekt. Za sucha se prostorový sníh nekreslí ani neaktualizuje. Déšť a mlha touto opravou nemění způsob vykreslování.
- Nejde o kolizní simulaci vloček. Efekt nic nepřidává do uloženého světa.

## Ověření 2026-11-12

- `tests/run.ps1 -Suite view`: 75 kontrol, úspěch. Nové scénáře kontrolují zachování světových poloh při posunu kamery, změnu projekce při rozhlížení, samostatný pád, pauzu, vzdálený skok, návrat na mapu a vypnutí počasí.
- `tests/run.ps1 -Suite advanced_play -TimeoutSeconds 60`: 1085 kontrol, úspěch; zachované 2D počasí, přechody, pauza a ukládání volby počasí.
- Samostatný 3D experiment: 128 kontrol chování bez selhání. První render při práci v sandboxu hlásil nemožnost zapsat shaderovou cache; opakovaný cílený render s přístupem ke cache proběhl bez těchto chyb. Zkontrolována kabina za jízdy a po rozhlédnutí, PNG i logy pouze v systémovém temp.
- Diagnostika na PC, Godot 4.7.2 / Compatibility: 2000 přímých aktualizací pevně o 1/60 s, průměr přibližně 0,023 ms na samotné `Snow.advance`. Tento údaj není čas celého snímku, GPU čas ani FPS běžného hraní.
- Telefon ani tablet nebyly připojené. Zbývá na nich porovnat stejný jedoucí svět za sucha a se sněhem, v kabinách vlaku i auta a při rozhlížení. Kritéria: telefon P95 ≤ 33,3 ms, tablet ≤ 40 ms; uvést i průměr a ojedinělé delší snímky.
