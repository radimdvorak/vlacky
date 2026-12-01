# Konsolidace testů — 2026-11-07

## Výsledek

Full zachovává všech **1066 kontrol v deseti sadách**. Dlouhé sady `zoom`,
`advanced_play` a `world_store` začínají souběžně, takže jejich skutečná čekání
neprodlužují konec fronty. Počet pracovníků zůstává tři, lze změnit přes `-Jobs`.

Quick používá **380 kontrol**. Integrační část obsahuje původní úvodní scénář
opravy/vlaku/stanice/nákladu a stávající scénáře více stanic, sestavování
souprav, větvení a Resetu. Nepřibyla druhá kopie scénářů; vybírají se existující
funkce z `advanced_play`. Full, Play i výslovné `-Suite advanced_play` nadále
spouštějí celých 415 integračních kontrol. Rychlý profil je průřez, ne úplné
pokrytí všech funkcí. Skutečné ukládání v dočasném adresáři zůstává i v Quick.

## Měření

Windows, stejný Godot 4.7.2 console, headless, výchozí tři procesy. Běhy byly
sekvenční. Pro srovnání plánování je původní runner z commitu `855c25e` spuštěný
z dočasného souboru proti stejné nynější sadě scénářů a společným pomocníkům;
liší se pořadí fronty, u Quick také výběr integračních scénářů.

| Profil | Původní runner, zahřátý | Upravený runner | Kontroly původně / nyní |
| --- | ---: | ---: | ---: |
| Full | 12,68 s | 10,01 s | 1066 / 1066 |
| Quick | 9,04 s | 4,81 s | 707 / 380 |

V tomto páru je Full přibližně o **21 %** rychlejší se stejným pokrytím.
Quick přibližně o **47 %**, část úspory pochází z jeho užšího výběru. První
výchozí Full před úpravami trval 23,42 s; nepoužíváme ho k tvrzení o dvojnásobném
zrychlení, protože zahřátí/import/cache a zatížení stroje ovlivňují časy.
Jde o jednotlivé běhy, nikoli statistickou záruku budoucího trvání.

Ověřen také `-Profile Quick -Suite advanced_play -Jobs 1`: běží všech 415
kontrol, v reportu má režim `full`, nikoli `smoke`. `-List` výběr Quick jasně
označuje. Při souběžném grafickém preview může být běh výrazně pomalejší.

## Co je sjednocené a co zůstává skutečné

- Pět sad sdílí `TestSupport.fresh_world`: izolovaný svět, vypnuté ukládání,
  příslušné volby historie a dvousnímkové dokončení nativního rozložení UI.
- Příprava ukládací sady zůstává samostatná: vlastní dočasný adresář, časovače
  a skutečné zavření samostatného procesu. Nikdy skutečný `user://world.json`.
- Přerušení krátkého mizení zoomu se posouvá přes `advance_animations` místo
  0,1 + 0,2 s čekání. Skutečná čekání 3,1 + 3,35 s na zoom a 3,05 s na zprávu
  kapacity vlaku v úplné sadě zůstala. Zachovány také ukládací časovače a audio.
- Runner nadále kontroluje exit kód, souhrn selhání, chyby skriptů i timeout.
  Do temp složky nově zapisuje `results.json`: profil, režim každé sady,
  počet kontrol, trvání, timeout, chyby a návratový kód. Cestu vypisuje i po
  úspěchu, není potřeba znovu pouštět sadu kvůli zjištění trvání.

## Reprodukce

```powershell
$engine = 'C:\cesta\Godot_console.exe'
.\tests\run.ps1 -Profile Full -Godot $engine
.\tests\run.ps1 -Profile Quick -Godot $engine
.\tests\run.ps1 -Profile Quick -Suite advanced_play -Jobs 1 -Godot $engine
.\tests\run.ps1 -List
```

Každý běh vytvoří vlastní `%TEMP%\vlacky-tests-<id>\results.json` a logy.
Referenční reporty této relace jsou v temp složkách s koncovkami
`89312f8952594d7ca59f02b808f80bf4` (Full),
`2312c23f8a114cd4b21f6a6be9b1735e` (Quick) a
`79cee9b4925946bea40beabd541549e3` (výslovný výběr). Temp je průběžně čistitelný;
trvalým záznamem výsledku je tato poznámka. Při dalším srovnání střídat pořadí
variant, zachovat stejný engine/pracovníky a měřit bez souběžných náročných úloh.
