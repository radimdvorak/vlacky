# Malovaná louka v 3D

První krok z [malebného vzhledu](../PLAN.md): velké barevné plochy na zemi, jako záplavy na obrázku. Cíl byl zjistit, kolik to stojí na tabletu, a zda to nepokazí plynulost.

## Jak to vypadá

`scripts/view3d/scenery.gd`, funkce `_wash`. Na louce se rozkládají velké ploché disky mírně jiného odstínu, než má okolní tráva:

- **Odstín se pomalu mění po mapě** – pomalá vlna barvy, takže sousední plochy souhlasí a louka nepůsobí jako patchwork.
- **U lesa je plocha chladnější a tmavší** – hledá se les do okolí plochy a barva se k němu přiblíží.
- **V zimě a na podzimu jsou plochy slabší**, stejně jako stávající malé skvrny.
- Každá plocha je **jeden plochý disk** (trojúhelníkový věnec) – žádný nový objekt ve scéně, žádný nový draw call.

Disky mají **čtyři výškové úrovně**, takže se nepřekrývají ve stejné rovině, a **nemají boční stěnu**, takže jejich hrana nebliká. Dřívější verze měla válcový disk s boční stěnou a v zimě byly na plochách tečkované hrany.

## Měření na Galaxy Tab A7

Profil `gameplay`, fixture `regular`, 9 tratí, 3 vlaky a 10 silničních vozidel, léto a jasno, 18 s měřeného intervalu v každém pohledu při běžícím provozu. Limit pro tablet je **P95 ≤ 40 ms**.

Měřeny byly tři sady se stejnou scénou: **bez ploch** (`WASH_CHANCE = 0`), **původní verze** (šance 0,6, velké disky) a **menší plochy** (šance 0,45, ploché disky o 0,9–1,5 buňky). Sloupce jsou průměr, P95 a maximum snímku v milisekundách.

| Pohled | Bez ploch | Původní verze | Menší plochy | Přírůstek P95 |
| --- | --- | --- | --- | --- |
| 2D mapa | 16,8 / 18,0 / 38,1 | 16,9 / 18,2 / 39,4 | 16,9 / 18,3 / 32,1 | +0,3 |
| Parkoviště | 20,7 / 24,0 / 39,8 | 21,7 / 25,0 / 39,9 | 21,2 / 24,2 / 33,6 | +0,3 |
| Depo | 23,2 / 27,3 / 34,7 | 24,5 / 29,9 / 44,0 | 23,6 / 27,8 / 38,4 | +0,6 |
| 3D zblízka | 26,2 / 32,2 / 47,6 | 28,2 / 36,5 / 65,2 | 26,5 / 33,7 / 46,0 | +1,5 |
| Kabina auta | 24,5 / 29,9 / 56,1 | 25,0 / 32,0 / 57,0 | 24,8 / 31,1 / 61,2 | +1,2 |
| Kabina vlaku | 22,3 / 26,5 / 37,6 | 23,0 / 27,5 / 44,3 | 22,5 / 26,8 / 42,9 | +0,4 |
| Kabina vlaku v mlze | 29,6 / 40,5 / 60,8 | 31,3 / 43,0 / 63,9 | 30,1 / 41,2 / 65,8 | +0,7 |

Původní verze stála 2,1–4,4 ms na snímek; menší plochy stojí 0,3–1,5 ms. Cíl byl přírůstek do 1 ms: plně ho plní mapa, parkoviště, depo a kabina vlaku, zblízka (+1,5) a kabina auta (+1,2) jsou mírně nad. Nejblíže limitu je mlha: 40,5 ms před změnou, tedy už před plochami nad limitem, po nich 41,2 ms.

Draw calls se nezměnily (265,0 → 264,9 ve 3D zblízka) a renderovací fáze na CPU zůstala stejná (5,80 → 5,83 ms). Přírůstek jde do čekání na GPU, ne do kreslení.

## Deska světa

Při porovnávání snímků bylo vidět, že zelená deska, na níž svět stojí, má viditelný okraj: z kabiny vypadal jako hrana stolu a z nadhledu jako rovná čára, která prozrazovala, že svět leží na desce. Na tabletu to byla výrazná světlejší pás kolem celého světa. Příčina: deska je **osvětlený** povrch, ale pás zeminy za ní (obor) byl **neosvětlený** a jeho barva byla ručně odhadnutá. Oba povrchy pak u hranice měly trochu jinou barvu a hranice se projevila jako šev. Ruční odhad se na různých zařízeních liší, takže šev nikdy neseděl přesně.

Oprava má části:

- **Obor je osvětlený jako deska** – stejný materiál, stejná barva. U hrany desky tak obor ukazuje přesně stejnou barvu jako deska a šev zmizí; není potřeba nic odhadovat.
- **Deska je tenká** (0,03 místo 0,12 jednotky) a **nehází stín** – její bok se z kabiny nečte jako stěna a stín desky by jinak zdarknul obor kolem.
- **Přechod do dálky je pozvolnější** – pásy dálky mají víc kroků a první je sotva znatelný, takže okraj desky není začátek strmého přechodu.

Poslední kousek: u obzoru dopadá na zem víc světlej oblohy než na desku pod nohama, a tak se obor u obzoru vysvětlil. Barva vrcholů se proto dělí tímto světlem (odhad `_ground_lit` na desce, `_ground_far_lit` u obzoru), takže obor u obzoru končí přesně barvou oblohy. **Rozdíl je ale mezi zařízeními**: kompatibilní renderer na počítači oblohu u obzoru do světla země započítává, ten na Androidu ne (na tabletu byl obor u obzoru o třetinu tmavší). Proto má `_far_light_scale` na Androidu jinou hodnotu.

Cena: obor se kreslí osvětleně, tedy na každý pixel navíc jedno světlo a stín. Na A7 to stojí v nejbližším 3D pohledu asi 3 ms na snímek (P95 32,9 → 35,7 ms, limit je 40 ms), v ostatních pohledech necelý milisekund (např. kabina 31,2 → 30,4 ms, mapa 19,5 → 20,3 ms). Pokud by to vadilo, lze obor vrátit neosvětlený – vrátí se tím i šev, tedy viditelná deska.

## Co zůstalo otevřené

- **Kabina snímku** – v 3D nadhledu se plochy ukázaly, snímek z kabiny ne.
- **Jaro a podzim** – vykresleny byly jen léto a zima.
- **Les** – zkušební scéna les nemá, takže chladnější plochy u lesa nejsou ve snímku.
- **Večer a zataženo** – odhad světla u obzoru je zde dopočítaný, ne změřený.
- **Nejbližší 3D pohled** stojí o 0,5 ms víc, než byl cíl. Kdyby to vadilo, půjde zmenšit počet ploch ještě víc, nebo je zanikat podle vzdálenosti kamery.

## Použití

```powershell
.\tools\experiment-3d-android.ps1 -Device <sériové číslo> -Profile gameplay -Fixture regular -KeepInstalled
```

Snímky pro porovnání jsou v systémovém tempu: `vlacky-meadow-before` (bez ploch), `vlacky-meadow-after` (původní verze), `vlacky-meadow-after3` (menší plochy, ploché disky) a `vlacky-plate-lit` (malovaná louka i s opravenou deskou). Výsledky měření: `meadow-before-a7.txt`, `meadow-after-a7.txt`, `meadow-after2-a7.txt`, `meadow-lit-a7.txt` a `meadow-lit2-a7.txt` ve stejném tempu.
