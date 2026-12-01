# Simulace příběhů postaviček — současný stav

Ověřeno **2026-11-19**. Simulace vyjíždí pevným krokem (1/60 s), má vypnuté ukládání a zvuk; skutečné kolejiště se nemění. Běží mimo regresní `Full`, nález vrací nenulový kód.

## Co simulace sleduje

Každou postavičku i zvířátko drží po celou dobu a hlídá, jestli její příběh pokračuje:

- chodí dlouho a nedojde na místo,
- má přání, ke kterému vede chodník, ale sama nevyjde,
- čeká na nástupišti a vlak, který pro něj přijel, odjede bez ní,
- jede ve vagonu nebo na sedadle a u cíle nemůže vystoupit,
- nástupiště je plné a cestující zůstane ve vagonu,
- bedýnka s úrodou leží na nástupišti a nikdo si ji neveme,
- dvě postavičky stojí na stejném místě,
- návštěva u vlaku nebo autobusu se nikdy neukončí a drží vozidlo,
- postavička zmizí ze světa.

## Nalezené mezery a opravy

1. **Cesta domů po chodníku neexistovala.** Přání „domů“ vzniká jen při hraní na hřišti nebo v zahradě, ale postavička s obsazeným místem (houpačka, lavička, kolotoč) nemohla vyjít — chodník vedoucí k vlastním dveřím nikdo nepoužil. Postavička nyní hřiště či zahradu opustí a dojde domů sama; bez domu, který by patřil jí, najde si volný.
2. **Postavička bez domu nemohla dojít k žádným dveřím.** Hledala výhradně dveře svého domu, ačkoliv jí `play_spots` nabízí i volné domy. Chodník k volnému domu teď funguje.
3. **Cestující na plném nástupišti zůstal ve vagonu.** Volná místa se hledala jen mezi vyznačenými místy; jakmile byla obsazená, nikdo nevystoupil a vlak odjel s cestujícím. Vedle značek se teď hledá i volné místo na samotném nástupišti.
4. **Postavička v zahradě nechtěla domů.** Po skončení zalévání zůstala bez místa na hřišti, takže jí nešel ani čas hraní, a bublinka s domečkem se nikdy neukázala.
5. **Zpět nevracel bedýnku, kterou si postavička vzala.** Vzití bedýnky nebylo zaznamenaná změna světa, takže Zpět vrátil předchozí krok místo bedýnky.
6. **Místo hracího místa nebylo tam, kde postavička stojí.** Body slotů se počítaly bez promítnutí výšky, takže chodník vedl vedle houpačky a v 3D ležely kroužky naprázdno.

7. **Dva a více postaviček skončilo na jednom bodě.** Když šlo k jednomu místu na hřišti víc postaviček a první ho zabrala, ostatním po příchodu zůstal jen bod na louce a stály v sobě. Teď si zkusí jiné volné místo téhož druhu, jinak ustoupí stranou (`figure_walks.gd`).
8. **Vzetí bedýnky přepsalo historii rozdělané akce.** Postavička došla k bedýnce za 0,3–3 s, i když dítě mezitím něco začalo; vzetí pak přepsalo záznam pro Zpět. Při zaneprázdněném dítěti se bedýnka nechá a zkusí se později (`produce_takers.gd`).
9. **Mrtvé testy.** `_produce_takers` a `_platform_to_garden` v `advanced_play_test.gd` nebyly ve výčtu scénářů a nikdy neběžely; jsou zapojené (+13 kontrol).

10. **Chůze přerušená uložením.** Postavička po načtení stála na místě bez přání, protože se ukládal jen bod, ke kterému zrovna šla. Cíl chůze se teď ukládá (svět i Zpět/Znovu) a po načtení postavička dojde dál (`figure_walks.gd`, `resume_all`); test `_walk_saved` v `advanced_play_test.gd`.

## Výsledek

Po opravách prošla celá simulace (21 situací, 80 kontrol) bez nálezu. Regresní sady `Full` prošly (2919 kontrol), z toho `advanced_play` 1654 kontrol. Nové kontroly jsou v `tests/house_door_checks.gd` (chodník domů, volný dům), `tests/garden_checks.gd` (přání domů v zahradě), `tests/advanced_play_test.gd` (plné nástupiště, vzetá bedýnka a Zpět, místo slotu).

**2026-11-22:** přání dostávají i postavičky stojící na chodníku nebo jinde na zemi. Vyberou si jen volné hřiště či zahradu, a když žádné volné není, svůj volný domek; plné místo se neopakuje. Po skluzavce uhnou stranou, aby nestály ve výjezdu; bublinka přání jim zůstává vidět i během chůze, jen bledší. Simulace při tom ignoruje krátké míjení kráčejících postaviček, počítá jen skutečné stání na jednom místě. Simulace prošla (81 kontrol, 0 nálezů), `Full` 3082 kontrol a `advanced_play` 1749.

**2026-11-22, dokončení:** volné místo teď rozhoduje u všech přání, i u postavičky před dveřmi a u cestujícího, který právě přijel. Plné hřiště bublinku nevyvolá a cestující bez volného místa nechce hned jet zpět. Obsazený domek si postavička stojící u dveří nebere za svůj a kráčející postavička si ho nevezme jen za to, že kolem něj prošla. Kontroly přibyly v `tests/house_door_checks.gd` a `tests/advanced_play_test.gd`; 3D balonek s vlaječkou cílové stanice ověřuje `tests/forest_view_checks.gd` v samostatném běhu `view_test.gd -- --forest-only`. `Full` prošel (3092 kontrol, `advanced_play` 1758), `Story` 81 kontrol bez nálezu.

## Použití

```powershell
.\tests\run.ps1 -Profile Story -TimeoutSeconds 120
```

Jednotlivou situaci lze spustit samostatně: `.\tests\run.ps1 -Suite story_simulation` (všechny) nebo přímo přes Godot s `-- --scenario=footpath_play`. Výstup (report s nálezy) jde do systémového temp; `-Profile Story` je průzkumný a zůstává mimo `Full`.
