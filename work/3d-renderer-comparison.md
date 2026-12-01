# 3D — srovnání rendererů Compatibility a Mobile

**2026-11-18**, Godot 4.7.2 stable. PC: Windows, NVIDIA GeForce RTX 4060 Laptop GPU (ovladač 32.0.16.1714). Telefon: Motorola Moto G73 5G, Android 14, PowerVR BXM-8-256, displej 2400 × 1080. Dvě izolovaná sestavení ze stejného stavu repozitáře; liší se pouze `rendering/renderer/rendering_method`.

## Verdikt

**Na telefonu zůstat u Compatibility/OpenGL.** Mobile/Vulkan na tomto zařízení není rychlejší — ve čtyřech ze sedmi pohledů je pomalejší — a navíc je nestabilní: dva běhy skončily nativním SIGABRTem uvnitř ovladače Vulkanu (po 61 s a po 183 s práce) a pak už engine vůbec nenaskočil, protože systém hardwarovou úroveň Vulkanu nepotvrzuje.

**Na PC dává Mobile/Vulkan 11–19 % nižší P95** při stejném počtu pixelů, ale staví 3D krajinu 2,5–3,5krát déle, potřebuje o 70 % víc grafické paměti a dává jiný obraz. Pro hru, v níž je první vstup do 3D součástí hraní, to není výhoda.

Na tabletu Galaxy Tab A7 (Adreno 610, vlastní výrobce Vulkanu) rozhodnutí zůstává otevřené — tam by se o ovladači rozhodovalo jinak než u tohoto telefonu.

## Metoda

- `-RenderingMethod` přepíše v připravené kopii projektu `rendering/renderer/rendering_method` i `…method.mobile` a značku `config/features`. Pracovní kopie v repozitáři se nemění; sestavení jde do odděleného balíčku `cz.vlacky.hra.benchmark`.
- **Stejný obraz v obou bězích.** `-PictureFactor 1.25` (telefon) a `-FixedFactor 1.0` (PC) připnou velikost 3D viewportu, aby se nerozdílilo množství pixelů. Vyhlazování je vypnuté (MSAA 0) a pojistka rozlišení je mimo hranicí měřených případů vypnutá. Telefon kreslí 2000 × 900, PC 1280 × 720.
- Profil `gameplay` si ponechá zařízení vlastní velikost obrazu a zapnutou pojistku — tam je vidět, jak by se v praxi chovalo přepnutí.
- Renderer se do reportu zapisuje podle skutečnosti (`RenderingServer.get_current_rendering_method()` a API verze). Dřívější reporty psaly „Compatibility/OpenGL“ i u běhu, který použil jiný renderer; stejně tak i profil přípravy.
- PC běh s `-Uncapped`: bez pacingu displeje, jinak se na 120Hz PC ukáže jen 8,33 ms a oba renderery vypadají stejně. Telefon běží s pace displeje (`vsync=1`), tedy s reálným obnovovacím rytmem hry.

## PC — stejný obraz, stejný počet pixelů

Svět `regular`, viewport 1280 × 720, MSAA vypnuté, bez pacingu displeje. Časy jsou celý snímek: CPU, příprava kresby, renderer, čekání.

| Pohled | Compatibility průměr | Compatibility P95 | Mobile průměr | Mobile P95 | Rozdíl P95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2D mapa | 4,12 | 3,17 | 3,57 | 2,59 | −18 % |
| 3D nadhled | 3,27 | 3,98 | 3,37 | 3,42 | −14 % |
| Kabina vlaku | 3,32 | 4,00 | 2,87 | 3,56 | −11 % |
| Kabina auta | 3,47 | 4,15 | 4,61 | 3,66 | −12 % |
| Kabina autobusu | 3,46 | 4,17 | 2,98 | 3,68 | −12 % |
| 2D posun a zoom | 5,85 | 6,19 | 5,43 | 5,97 | −3 % |
| 3D posun kamery | 3,57 | 4,35 | 3,42 | 3,53 | −19 % |

Rozdíl není v 2D kresbě (ta je stejná) ani v 2D posunu; je to 3D vykreslování a jeho stíny.

| Ukazatel | Compatibility | Mobile |
| --- | ---: | ---: |
| Stavba 3D krajiny (`geometry_build_ms`) | 115–135 | 310–344 |
| Grafická paměť | ~71 MB | ~131 MB |
| Vykreslovací volání, nadhled | 429 | 340 |
| Vykreslovací volání, kabina vlaku | 205 | 123 |

Vulkan tedy kreslí méně částí, ale staví scénu výrazně déle a potřebuje víc paměti. Delší první vstup do 3D je pro dítě viditelný.

## Obraz

Stejné záběry z 3D experimentu (`-Capture`) pod oběma renderery. Průměrný jas (0–255) je u Mobile 80–96 % hodnoty Compatibility:

| Záběr | Compatibility | Mobile | Podíl jasu |
| --- | ---: | ---: | ---: |
| Domky detail | 151,0 | 121,3 | 80,3 % |
| Detail domku (referenční) | 151,6 | 121,9 | 80,4 % |
| Blízký zoom | 185,1 | 151,8 | 82,0 % |
| Jaro | 168,0 | 147,8 | 88,0 % |
| Podzim | 160,2 | 142,3 | 88,8 % |
| Kabina, rozhlížení | 132,7 | 116,2 | 87,5 % |
| Kabina vlaku | 157,5 | 140,2 | 89,0 % |
| Zimní večer a sníh | 125,2 | 112,6 | 90,0 % |
| Déšť | 124,1 | 112,5 | 90,6 % |
| 3D nadhled | 191,2 | 183,4 | 95,9 % |

Rozdíl je znát: v Compatibility je obraz přesvětlený, obzor prstence nevidět a večer působí jako den. Mobile dává sytější barvy, viditelný obzor a večer opravdu vypadá jako večer.

Příčina je v `scripts/view3d/world_view.gd`: barvy okolí, slunce a mlha jsou doladěné na Compatibility (komentář v kódu uvádí ~1,7× okolí a ~2,3× slunce naměřené právě na Compatibility). Pod Mobile stejné konstanty dávají jiný obraz. `UNSHADOWED_SUN_BOOST = 3.5` se při vypnutých stínech nesmí použít beze změny.

## Telefon — Moto G73 5G

Vulkan na tomto telefonu vůbec běží (Vulkan 1.1.170), ale je to **mediatekový ovladač `vulkan.mtk.so` na PowerVR GPU**: telefon hlásí `PowerVR BXM-8-256` a v `/vendor/lib64` jsou `libIMGegl.so` a `libPVR*`, zatímco `ro.hardware.vulkan=mtk` a `/vendor/lib64/hw/mt6855/vulkan.mtk.so` patří platformě MediaTek.

### Rychlost — stejný obraz 2000 × 900

| Pohled | Compatibility P95 | Mobile P95 | Rozdíl |
| --- | ---: | ---: | ---: |
| 2D mapa | 20,85 | 20,33 | −3 % |
| 3D nadhled | 22,06 | 34,02 | **+54 %** |
| Kabina vlaku | 22,50 | 20,72 | −8 % |
| Kabina auta | 27,30 | 30,66 | +12 % |
| Kabina autobusu | 24,49 | 30,45 | +24 % |
| 2D posun a zoom | 23,29 | 24,73 | +6 % |
| 3D posun kamery | 26,20 | 34,12 | **+30 %** |

Vulkan na tomto telefonu není rychlejší; v nadhledu je výrazně pomalejší. Rozdíl není jen v rendereru: `shadow_compatibility` se zapíná jen na Androidu + Compatibility + BXM8256 (workaround na pád shaderu PowerVR), takže pod Vulkanem jsou materiály jiné než dnes. To je přesně to, co by přepnutí přineslo.

### Padání aplikace

Dva běhy Mobile skončily nativním SIGABRTem:

```
signal 6 (SIGABRT), thread "WorkerThread 1"
#01-#06  /vendor/lib64/mt6855/libufwriter.so
#06      BILParseStream
#07-#08  /vendor/lib64/hw/mt6855/vulkan.mtk.so
#09-#16  libgodot_android.so
```

- 00:16:37, po 183 s (profil `environment`, jedenáctý případ po deseti nových světech s novými materiály)
- 00:44:48, po 61 s (profil `tablet`, třetí případ)

Pád je uvnitř ovladače při zpracování shaderového binárního kódu, ne v kódu hry. Stejné sestavení pod Compatibility oba profily prošlo celé. Nejde tedy o chybu měření, ale o nestabilitu Vulkanu na tomto zařízení: když hra staví krajinu znovu (každá editace, nový svět), vytváří nové materiály a nové pipeline — a ovladač v tom místě umí spadnout.

### Engine se nespustí vůbec

Po těchto pádech už sestavení Mobile na telefonu naskočí jen jako proces; engine se nespustí:

```
W/Godot: The vulkan hardware level does not meet the minimum requirement: 1
```

Zařízení deklaruje `android.hardware.vulkan.version=4198400` (Vulkan 1.1) a `android.hardware.vulkan.compute`, ale `android.hardware.vulkan.level` je prázdná — systém hardwarovou úroveň Vulkanu nepotvrzuje. Godot na této úrovni Vulkan nepoužije a inicializace zůstane viset: proces běží se 3 % CPU, žádný výstup, žádný snímek. Reprodukováno dvakrát po restartu aplikace; stejný okamžik v buildu Compatibility naskočí a běží (`OpenGL API OpenGL ES 3.2 ... Compatibility - Using Device: Imagination Technologies - PowerVR B-Series BXM-8-256`).

### Běžná hra pod Compatibility

Profil `gameplay` na telefonu: skutečné herní vykreslování, herní lišta, zapnutá pojistka rozlišení, 18 s skutečně jedoucí dopravy na případ.

| Pohled | Průměr ms | P95 ms | Maximum ms | Obraz | Pojistka |
| --- | ---: | ---: | ---: | ---: | --- |
| 2D mapa | 16,8 | 19,39 | 47,6 | 2000 × 900 | 0 |
| Parkoviště | 27,1 | 31,41 | 47,5 | 2000 × 900 | 0 |
| Depo | 27,8 | 32,13 | 53,9 | 2000 × 900 | 0 |
| Blízký nadhled | 29,2 | 34,46 | 59,3 | 2000 × 900 | 0 |
| Kabina vlaku | 20,0 | 31,40 | 68,0 | 2040 × 918 | 1 |
| Kabina auta | 22,7 | 31,28 | 42,6 | 1700 × 765 | 1 |
| Kabina auta v mlze | 22,0 | 32,74 | 50,5 | 1400 × 630 | 2 |

Pojistka funguje: v těžkých pohledech sníží obraz, aby P95 zůstalo u 31–33 ms. Blízký nadhled je na 34,5 ms, tedy mimo cíl 33,3 ms — to je stav před přepnutím, ne po něm.

## Co by přepnutí vyžadovalo

1. **Nové osvětlení pro Mobile.** Současné konstanty jsou doladěné na Compatibility.
2. **Rozhodnutí o `shadow_compatibility`.** Dnes se zapíná jen na Androidu + Compatibility + BXM8256. Pod Vulkanem by zůstala vypnutá a materiály by byly jiné.
3. **Ověření na tabletu A7** (Adreno 610) — má vlastní výrobce Vulkanu, výsledek může být jiný.
4. **Delší stavba 3D krajiny** a delší první vstup do 3D.
5. **Ověření hry samotné** (ne jen benchmarku): mapa, nabídky, návrat z 3D.
6. **Vyhlazování hran.** Compatibility neumí FXAA; pod Mobile by šlo přidat. Mobile zase neumí objemovou mlhu ani TAA.

## Omezení

- Tablet Galaxy Tab A7 nebyl při tomto měření připojen; rozhodnutí pro něj zůstává otevřené.
- Běžná hra `cz.vlacky.hra` na telefonu nebyla instalována ani spuštěna; měření proběhlo v odděleném benchmarkovém balíčku `cz.vlacky.hra.benchmark`.
- Zahřívání a baterie nebyly měřeny. Baterie telefonu během měření klesla z 48 % na 37 %.
- **Každý případ staví nový svět s novým pohledem**, a tím i nové materiály a nové pipeline. Pod Vulkanem to je ta hlavní cena (stavba světa 336 → 3 454 ms) a odpovídá to načtení uloženého kolejiště. Při hraní se pohled nepřestavuje, takže hra platí tuto cenu jen při prvním vstupu do 3D a při každé nové barvě, kterou ještě nepoužila.
- Pád Vulkanu byl zaznamenán dvakrát; nelze z toho určit přesnou podmínku (počet nových pipeline, určitá varianta materiálu).
- Visíc se nespustí ani engine, protože systém nepotvrzuje hardwarovou úroveň Vulkanu (`android.hardware.vulkan.level` je prázdná). Dřívější běhy Mobile přesto fungovaly, takže nejde o trvalý stav zařízení; po dvou pádech v ovladači se situace zhoršila.
- 2D kresba se renderery neliší; rozdíl je ve 3D obrazu.
- Telefon nakonec zamkl PINem a nešel odemknout bez dotyku, takže poslední opakované měření neproběhlo. Naměřené údaje jsou z obou otevřených oken (00:11–01:00). Telefon byl připojen přes Tailscale (`100.80.203.28:34179`), port se po restartu telefonu mění.
- [Data](benchmarks/renderer-pc-2026-11-18.json) a [telefonní data](benchmarks/renderer-phone-moto-g73-2026-11-18.json) neobsahují snímky jednotlivých snímků; souhrny ano.
