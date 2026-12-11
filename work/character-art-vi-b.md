# Character Art VI-B – animace všech človíčků

Větev `experiment/character-art-vi-b-people` ze schválené revize `683ed67` (VI-A4).
Animace zůstávají ve výchozí konfiguraci **vypnuté** (požadavek `off`); vypnutý stav
je shodný s dosavadním chováním. Profil švihu `cubic`, krok 3D animace 0,35 m,
bez naklánění trupu, LOD 0/1 animované, LOD 2 statické, stíny nohou zapnuté.

## Etapa A – audit (všech 18 vzhledů × sezónní varianty × LOD × technika)

Auditní sonda `tools/vi_b_audit.gd` (headless, skutečné tvary přes
`CharacterModels.person_shape` s pečeným UV2) prošla **324 kombinacemi**
(18 vzhledů × normalizované oděvy 0/1/2/3/4/5/6 × LOD 0/1/2):

- **Příslušnost částí:** každý vrchol LOD 0/1 nese kód 0–6; žádné neoznačené vrcholy
  v oblasti bot (pod y = 0,085), žádné vrcholy na špatné straně (z znaménko vs. kód),
  nohy i ruce přítomny ve všech kombinacích. Štítky se dědí z lathe staveb:
  boty+nohy (včetně vysokých bot a punčocháčů) 1/2, rukávy 3/4, sukně šatů a lem
  zimního kabátu 5/6 (dělení podle znaménka z až ve `_walk_uv`), zbytek tělo.
  Batoh, zástěra, šála, čepice, uniforma, vesta, lacl a detaily jsou správně
  v těle (statické v obou technikách, mimo rozsah chůze rukou u pevných částí).
- **Rozpočty:** maximum trojúhelníků LOD 0 = 2494 (limit 2500), LOD 1 = 498 (500),
  LOD 2 = 100 (100) – beze změny geometrie.
- **Determinismus:** dvojí sestavení každého tvaru je bitově shodné (pole).
- **Rozdělení pro pevné části:** `split_rigid_mesh` je úplné ve všech
  kombinacích (tělo+obě nohy = zdroj, žádné prázdné přihrádky).
- **Kontakt se zemí:** přepočet deformace (shader vahami, pevné části plným
  úhlem) nad skutečným meshem v rozsahu švihu −1…1: nejnižší bod drží neutrál
  v obou technikách ve všech kombinacích (žádné proniknutí ani drift nad tolerancí).
- **Průniky nohou do lemu:** číselná sonda (průřezová elipsa trupu po 1 cm) hlásí
  u LOD 0 s úzkým lemem (oděvy 0/1/3/6 u vzhledů 0, 1, 3, 5, 7, 9, 10, 11, 13, 14, 15,
  16, 17) špičku nohy mimo elipsu lemu při extrémech. Cílené rendery
  (`--vi-b-pierce`, vzhledy 0, 1, 2, 6, 8, 9 × oděv 0/4 × obě techniky × pohledy
  zepředu/zezadu/z boku/ze tří čtvrtin, fáze extrém a míjení) ale žádný viditelný
  průnik neukazují: překrytí leží v pásu lemu pod okrajem pásku (y < 0,15), který
  má barvu kalhot stejnou jako nohy, takže v klidu ani v kroku nevystoupí jiná
  barva ani hrana. Široké lemy (sukně šatů, zimní kabát) sondu splňují beze zbytku.
- **Hlavní mezera:** pevné části byly omezeny pilotem na 3 konfigurace
  (`PersonWalk.rigid_pilot_ok`: vzhled 0 oděv 0, vzhled 2 oděv 0, vzhled 0 oděv 4/5).
  Geometrie i štítky jsou přitom univerzální (viz výše), takže rozšíření je
  odstranění brány, ne nový katalog. Shaderová cesta pilot omezený nemá a na
  všech vzhledech už běží.

Rozhodnutí k sukni a kabátu (podrobně v etapě B): sukně/kabát se v pevném režimu
neanimuje jako nohy – zůstává v těle a nohy pod ním švihají plnou amplitudou
(široký lem je pojme, viz měření výše); ve shaderu lem následuje svou nohu
vahou ≤ 0,45 (stávající chování pilotu beze změny).

Limity animace: jediná produkční konstanta je `PersonWalk.MAX_ANIMATED = 32`
(`scripts/view3d/person_walk.gd`), čtená na jediném místě volby slotů ve
`WorldView._refresh_walk_slots`. Nový kód (testy, nástroje) ji čte jen odtud,
aby ji VI-A5 mohl nahradit nastavitelnou hodnotou bez zásahu sem – viz
„Společná rozšíření pro pozdější integraci“ v závěrečné části.
