# Nepravidelné hájky a měkčí denní světlo

14. 11. 2026. Do běžného rendereru převedena pouze schválená kompozice lesa, jemné odstíny vegetace a měkčí světlo. Dodatečná textura, hloubkový opar, occlusion ani experimentální HLOD se nezapínají.

## Chování

- Stejný počet a druhy rostlin, deterministické nepravidelné skupiny. Cílová poloha zůstává v lese a prochází původní kontrolou odstupu od cest, vody a staveb.
- Sezonní paleta se zachovává; mimo zimu se jen nepatrně mění světlost. Sněhová čepice se přesouvá společně se stromem. Původní modely a tři úrovně LOD zůstávají stejné.
- Za jasného dne okolní světlo 0,41 → 0,49 a slunce 0,36 → 0,27. Večer, déšť, sníh a mlha používají dosavadní hodnoty. Diagnostický příznak `soft_daylight` dovoluje v měřicích nástrojích zachovat starou referenci.
- Herní stav, ukládání a 2D kresba se nemění. Změna sousedního lesa až čtyři buňky za hranicí oblasti zneplatní příslušnou mezipaměť 3D; vzdálenější les ji neovlivní.

## Výkon a ověření

Na Moto G73 při normální jízdě přidalo samotné měkčí světlo v průměru −0,39 až +0,14 ms vůči stejným nepravidelným hájkům. Jde o běžné kolísání dvou opakování, nikoli o prokázané zrychlení. Profil `scenic_atmosphere`, 3 vlaky a 10 silničních vozidel, 2 s zahřátí při pauze a 8 s jízdy na případ, uzamčené rozlišení a vypnutá pojistka kvality. Kabina při plném rozlišení překračuje limit P95 už v referenci. Plynulost na tabletu tato měření nenahrazují.

[Úplná data měřené varianty v experimentální větvi](https://github.com/radimdvorak/vlacky/blob/3081910/work/benchmarks/3d-atmosphere-moto-g73-2026-11-14.json), [metoda, omezení a náklad nepřevzatých efektů](https://github.com/radimdvorak/vlacky/blob/3081910/work/3d-atmosphere-phone.md).

Před převodem pořízena schválená experimentální varianta bez dodatečné textury a oparu. Po převodu skutečně vykreslen tentýž zastavený svět a shodné kamery: kabina, silnice, vesnice a celek ve čtyřech obdobích. **Všech 16 výsledných PNG 3D a čtyři PNG 2D jsou souborově totožné s referencí.** Jaro, léto, podzim i zima byly prohlédnuté ve 2D a 3D. Snímky a logy zůstávají v systémovém temp.

Cílená sada `view` prošla (212 kontrol), včetně sousedních oblastí lesa, determinismu, odstupu od překážek a jasného dne bez oparu. Sdílený herní stav ani společné testovací pomocníky tento krok neupravuje.
