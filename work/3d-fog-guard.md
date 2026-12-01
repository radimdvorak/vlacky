# Pojistka rozlišení v mlze — Moto G73, 2026-11-12

## Metoda a platnost

Zdroj hry `d47d839`, Compatibility/OpenGL, PowerVR BXM-8-256. Herní implementace pojistky se neměnila; přibyl pouze profil `fog_guard` a sběr časového průběhu. [Data včetně otisku APK](benchmarks/3d-fog-guard-moto-g73-2026-11-12.json).

Závěrečný úplný běh používá scénu `stress` (5 vlaků, 32 silničních vozidel) a běžné časování hry. Každý ze tří pohledů má dvě čerstvé kopie stejného světa: 30 s mlhy bez pojistky, potom 30 s mlhy s běžnou pojistkou a dalších 30 s jasna. Před každým případem jsou 2 s zahřívání v pauze; časy změn níže jsou od začátku měřeného provozu, nezahrnují tento zahřívací úsek. Doprava je výslovně rozjeta a ujetá vzdálenost ověřena. MSAA vypnuté, stíny zapnuté, normální rozpočet telefonu 33,3 ms, žádný uměle přísný rozpočet.

První `regular` průchod se dokončil, ale automatická kontrola ho odmítla jako neúplný: kruhový Android log odmazal jeho začátek. Sběr nyní uchovává všechny již načtené řádky mezi jednotlivými čteními. Následující `stress` prošel kontrolou všech 6 případů, 54 pětisekundových oken a všech záznamů změn. Závěry a tabulka níže vycházejí z tohoto úplného průchodu.

Uživatel během běhu upozornil na zelený řidičský pohled. Byly proto pořízeny snímky displeje. Okna potenciálně ovlivněná snímkováním jsou označena v JSON a pro hlavní srovnání níže nepoužita: nadhled s pojistkou 30–40 s, řidič bez pojistky 0–10 s, řidič s pojistkou 0–15 s a 30–40 s. Snímkování nemění vzhled hry, může ale ovlivnit čas konkrétního snímku.

Telefon byl odemčený a nabíjený: před měřením 99 % / 32 °C, po dokončení 100 % / 34 °C (hlášená teplota baterie). Jde o krátké kontrolované průjezdy, nikoli dlouhodobý tepelný test.

## Výsledek ve stejném úseku mlhy

P95 celého snímku v posledním pětisekundovém okně mlhy (25–30 s). Nejde o průměr percentilů ani o souhrn smíchaný s následujícím jasnem.

| Pohled | Bez pojistky: P95 ms | S pojistkou: P95 ms | Rozlišení s pojistkou v tomto okně |
| --- | ---: | ---: | --- |
| Nadhled | 33,56 | **34,23** | 2400 × 1080, po návratu na plný obraz |
| Kabina vlaku | 35,75 | 21,59 | 1680 × 756, stupeň 2 |
| Řidič auta | 40,29 | 31,17 | 1700 × 765, stupeň 1 |

Zásah pomohl kabině a autu. Nadhled po návratu na plný obraz mírně překročil cíl. Celý šedesátisekundový souhrn případu s pojistkou zahrnuje mlhu i jasno, a proto se nesmí porovnávat s třicetisekundovým souhrnem samotné mlhy bez pojistky.

## Časový průběh

- **Nadhled:** první snížení v 3,88 s na 2040 × 918; ve 24,34 s se ještě za mlhy vrátil na 2400 × 1080. V okně 25–30 s P95 34,23 ms. V 30,04 s se vyjasnilo; v posledních pěti sekundách jasna P95 25,31 ms při plném rozlišení.
- **Kabina vlaku:** snížení v 3,67 s na 2040 × 918 a v 19,66 s na 1680 × 756. Vyjasnění v 30,03 s, návrat o jeden stupeň v 57,81 s na 2040 × 918. Plného rozlišení během 30 s následného jasna nedosáhla; úplný návrat ze druhého stupně tímto průchodem není ověřený.
- **Řidič auta:** snížení v 6,61 s z 2000 × 900 na 1700 × 765. Vyjasnění v 30,04 s; plné rozlišení se vrátilo v 47,84 s. P95 okna 55–60 s je 21,71 ms. Události snížení a návratu jsou potvrzené; první část průběhu byla ovlivněna snímkováním.

Samotný mechanismus snížení a následného zvýšení tedy funguje. Přísné splnění P95 ≤ 33,3 ms ve všech úsecích ale potvrzené není. Implementace vyhodnocuje okna po 90 snímcích a snižuje až při více než 8 % snímků nad rozpočtem, zatímco cíl P95 připouští přibližně 5 %. Tento rozdíl je známou mezerou v kritériu; přesný vliv na konkrétní pětisekundové okno bez úplného profilu nelze přisoudit jen jednomu prahu. Příští úprava má sladit rozhodování s cílem a znovu ověřit návrat během mlhy i úplné obnovení ostrosti po vyjasnění.

## Přímá kontrola zeleného obrazu

Na požádání uživatele byly z telefonu staženy a vizuálně prohlédnuty snímky řidičského pohledu:

- `C:\Users\drad\AppData\Local\Temp\vlacky-driver-fog-off.png` — mlha bez pojistky, 2000 × 900.
- `C:\Users\drad\AppData\Local\Temp\vlacky-driver-fog-before-guard.png` — mlha před snížením.
- `C:\Users\drad\AppData\Local\Temp\vlacky-driver-fog-reduced.png` — po snížení na 1700 × 765; blízké auto částečně zakrývá výhled, okolní vlak a krajina jsou vykreslené.
- `C:\Users\drad\AppData\Local\Temp\vlacky-driver-fog-later.png` — další snímek sníženého obrazu s viditelnou silnicí, zastávkou a mostem.
- `C:\Users\drad\AppData\Local\Temp\vlacky-driver-clear-after-fog.png` — po vyjasnění.

V těchto okamžicích byl obraz normální, zelená jednobarevná plocha se nereprodukovala. To nevylučuje krátký výpadek při vstupu nebo přepínání; samotná koncová kontrola počtu barev takový přechod nedokáže potvrdit ani vyloučit. Zpráva uživatele zůstává otevřená pro vizuální kontrolu přechodů. Příčinu nelze bez zachycení vadného okamžiku tvrdit.

## Opakování

Následující úprava pojistky mění mez pomalých snímků z 8 % na 5 %. Návrat rozlišení vyžaduje také rezervu pro poměr počtu pixelů dalšího stupně, s 5% bezpečnostní rezervou. Jde o konzervativní odhad z času celého snímku, nikoli o měření GPU. Při explicitním stropu FPS je zachována možnost návratu i tehdy, když čas snímku tvoří čekání na strop; případný neúspěšný pokus dál prodlužuje čekání na další návrat.

Regresní sada `view` prošla 119 kontrolami: vedle dosavadního chování ověřuje pět pomalých snímků z devadesáti, odmítnutí rychlého návratu bez rezervy, povolení návratu s dostatečnou rezervou, pomalý zkušební návrat a rollback s delším čekáním i návrat z obou stupňů při stropu 30 FPS. Pro nové měření se profil prodlužuje: 45 s mlhy v obou variantách a dalších 60 s jasna ve variantě s pojistkou. Výsledky prvního průchodu výše patří původní implementaci.

```powershell
./tools/experiment-3d-android.ps1 -Device <adresa:port> -KeepInstalled -Fixture stress -Profile fog_guard -TimeoutSeconds 600
```

Opakování se stejným APK: přidat `-Apk <předchozí.apk> -ReuseInstalled`. Profil je jen pro reálné časování; výsledná varianta má 45 s mlhy a dalších 60 s jasna, starší průchod výše měl kratší okna. Globální `measure_seconds` ve společné metadatové hlavičce zůstává výchozí hodnotou ostatních profilů. Události `BENCH_3D_GUARD` a okna `BENCH_3D_WINDOW` se přenášejí odděleně od souhrnů, aby je Android neořízl.

Úplný surový log: `C:\Users\drad\AppData\Local\Temp\vlacky-tablet-3d-3c8fabf358974eb982eab9be53261d7c\`. Po doběhnutí benchmark neběží a zůstává nainstalovaný. Běžná hra ani její uložený svět se neměnily.

## Dokončení opravy a přerušené ověření

Čistě konzervativní přepočet celého snímku podle pixelů při delším průchodu držel kabinu i auto po vyjasnění na druhém stupni. Část snímku tvoří CPU práce a čekání; nejde tedy o použitelný přesný model GPU. Tato mezivarianta není výsledným řešením. Její data zůstala jen v temp `vlacky-tablet-3d-110b6f7ba45b447fac32fa4c6d294f35`.

Výsledná pojistka kombinuje rychlejší návrat po 15 s, když konzervativní odhad dovolí, a opatrný reálný pokus po nejméně 30 s klidného provozu, když odhad může být příliš přísný. Při neúspěchu rozlišení zase sníží; další pokus se odkládá. Tím nevynucuje ostrost bez ohledu na výkon a současně ji nemusí držet sníženou navždy kvůli neznámému podílu CPU práce. Prah pro snížení je 5 %, ochrana před jednotlivými záseky a ustálení po změně obrazu zůstávají.

Finální APK se úspěšně sestavilo a nainstalovalo; profil `fog_recovery` měří už jen tři varianty s pojistkou (45 s mlhy a 60 s jasna na pohled). Uživatel potřeboval telefon odpojit, takže běh byl ukončen a benchmark zastaven. **Výsledná kombinace zatím nemá dokončené ověření na telefonu.** PC regresní ověření prošlo. Na zařízení zbývá úplné obnovení ostrosti, odolnost proti opakovanému návratu do přetížení, dlouhé hraní, strop 30 FPS a tablet. Čísla z předchozích běhů se nesmí vydávat za výkon finální opravy.

Připravené APK pro příští měření: `C:\Users\drad\AppData\Local\Temp\vlacky-tablet-3d-e9c15fac99804fc99fbb518fb3f16a57\view3d.apk`. Zůstalo nainstalované jako izolovaný benchmark. Pro opakování použít `-Profile fog_recovery -Apk <uvedené.apk> -ReuseInstalled -KeepInstalled -Device <aktuální adresa:port> -TimeoutSeconds 600`.
