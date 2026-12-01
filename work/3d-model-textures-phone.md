# Modely a textury: profil telefonu

## Metoda

Izolovaný profil `models` porovnává tři varianty v jednom APK a nad jedním snímkem světa:

1. `current`: současné herní modely.
2. `plain`: návrhové auto, vagon a listnáč v pevném LOD 0, pouze barvy.
3. `textured`: stejné návrhové modely s malým atlasem textur.

Pohledy: přiblížený nadhled (vzdálenost 20), kabina lokomotivy a řidič auta. Každý dvakrát; pořadí variant je poprvé current → plain → textured, podruhé opačné. Každý případ obnoví nový svět ze stejného snímku, zahřeje jej dvě sekundy v pauze a měří 12 sekund skutečně jedoucí silniční a železniční dopravy s běžnou herní lištou. Kontrola vyžaduje skutečně ujetou vzdálenost v obou druzích dopravy. Pevný krok simulace se nepoužívá.

Rozlišení je vynucené na faktor 1,25 (telefon 2000 × 900), pojistka i ostření při stání jsou vyřazené. Cena textury se posuzuje mezi `plain` a `textured`; rozdíl oproti `current` zahrnuje také jinou geometrii. Dva průchody omezují vliv pořadí a zahřívání, nevyjadřují přesnost laboratorního měření. Časy jsou intervaly celého snímku včetně čekání, nikoli čistý čas GPU. P95 ≤ 33,3 ms je kritérium telefonu; maximum a průměr se uvádějí zvlášť.

Modely mají přesně stejný zdroj jako galerie (`model_prototypes.gd`), sdílené meshe a materiály. Nová auta a vagony se ve svých uzlech přizpůsobí obálce původního modelu a dál dostávají skutečnou polohu ze simulace; kabina skryje vlastní vozidlo původní kamerovou vrstvou. Lokomotivy, autobusy a cestující se nemění. Listnáče nahrazují koruny v původních prostorových MultiMesh dávkách, zachovají jejich polohy a přibližné rozměry. Jehličnany, keře, tráva a ostatní krajina zůstávají původní.

**Omezení prototypu:** všechny nahrazené listnáče používají nejdražší LOD 0 bez ohledu na vzdálenost. Původní dávky kmenů zůstávají ve všech variantách; návrhový kmen je většinou obklopuje. Vagon má vestavěnou ukázkovou bednu a původní herní náklad může zůstat navíc. Barevnost návrhových modelů odpovídá galerii, nikoli původním jednotlivým vozidlům. Přizpůsobení celé obálce může změnit proporce auta; při skutečné integraci je nutné zachovat přirozený poměr stran a samostatně doladit umístění kabiny. To je srovnávací experiment, ne hotová integrace: neověřuje výběr, nastupování, náklad ani sezonní přepínání. Jeho hlavním účelem je oddělit cenu geometrie a textur před implementací LOD. Celkový výkon budoucí hry se z něj nedá přímo převzít.

Po prvním texturovaném nadhledu a řidiči se měření zastaví, simulace se pozastaví a deset sekund je vyhrazeno skutečnému snímku displeje přes adb. Zachycení není součástí měřených intervalů. Snímky a logy zůstávají v systémovém temp; benchmark se neodinstalovává a běžná hra ani její svět se nemění.

## Opakování

```powershell
./tools/experiment-3d-android.ps1 -Device <adresa:port> -KeepInstalled -Fixture regular -Profile models -TimeoutSeconds 600
# Se stejným APK bez exportu a instalace:
./tools/experiment-3d-android.ps1 -Device <adresa:port> -KeepInstalled -Fixture stress -Profile models -Apk <view3d.apk> -ReuseInstalled -TimeoutSeconds 600
```

Krátká PC kontrola: `benchmark.gd -- --fixture=regular --models --seconds=0.4 --report=<temp.json>`. Ověřila všech 18 případů, normální obraz i pohyb dopravy; krátké PC časy nejsou mobilní výsledek. Samostatný render texturované galerie po přesunu modelů do sdíleného zdroje také prošel.

## Výsledky

Moto G73 (PowerVR BXM-8-256), 12. 11. 2026, na USB nabíjení; před začátkem 92 % a 27 °C podle služby baterie. Nejde o měření teploty GPU. Výsledky scén níže používají pevný faktor 1,25 a skutečný provoz. U P95 je uvedené rozmezí dvou průchodů, průměr je aritmetický průměr dvou průměrných časů, maximum nejhorší jednotlivý snímek z obou průchodů.

### Regular

Tři vlaky, osm aut a dva autobusy; nahrazeno osm aut, devět vagonů a 379 listnáčů (celkem je ve scéně 699 stromů/keřů). Všech 18 případů doběhlo. Skutečný snímek nadhledu i řidiče byl přímo prohlédnutý: úplná scéna a viditelné návrhové modely, žádná jednobarevná obrazovka.

| Pohled | Varianta | P95 ms | Průměr ms | Maximum ms |
| --- | --- | ---: | ---: | ---: |
| Nadhled 20 | současná | 30,42–30,85 | 27,05 | 52,45 |
| Nadhled 20 | nová bez textur | 52,34–52,44 | 43,08 | 75,09 |
| Nadhled 20 | nová s texturami | 50,51–52,95 | 43,36 | 70,16 |
| Kabina vlaku | současná | 21,73–22,00 | 17,48 | 53,16 |
| Kabina vlaku | nová bez textur | 34,53–35,57 | 22,98 | 61,45 |
| Kabina vlaku | nová s texturami | 35,36–36,32 | 22,91 | 59,12 |
| Řidič auta | současná | 26,80–27,66 | 21,88 | 42,61 |
| Řidič auta | nová bez textur | 32,52–33,10 | 27,53 | 51,49 |
| Řidič auta | nová s texturami | 32,39–33,28 | 27,38 | 51,22 |

Atlas proti shodným návrhovým modelům mění průměr o +0,28 / −0,07 / −0,15 ms. Záporná čísla nejsou důkaz zrychlení texturami; rozdíl je malý proti kolísání běhů. P95 se liší až o přibližně 1,8 ms v jednotlivém páru kabiny. Počet volání je prakticky stejný (nadhled ~342 v obou nových variantách), údaj enginu o videopaměti je u texturované varianty asi o 0,41 MB vyšší. To není měření špičky celé paměti aplikace.

### Stress

Pět vlaků, třicet aut a dva autobusy; nahrazeno třicet aut, patnáct vagonů a stejných 379 listnáčů. Všech 18 případů doběhlo. Snímky texturovaného nadhledu i řidiče byly přímo prohlédnuté; normální úplný obraz.

| Pohled | Varianta | P95 ms | Průměr ms | Maximum ms |
| --- | --- | ---: | ---: | ---: |
| Nadhled 20 | současná | 33,19–33,22 | 28,33 | 56,20 |
| Nadhled 20 | nová bez textur | 52,81–53,39 | 45,49 | 77,61 |
| Nadhled 20 | nová s texturami | 51,90–51,98 | 45,00 | 76,98 |
| Kabina vlaku | současná | 23,12–23,29 | 19,46 | 47,04 |
| Kabina vlaku | nová bez textur | 35,31–36,05 | 24,49 | 61,97 |
| Kabina vlaku | nová s texturami | 36,09–36,36 | 23,98 | 70,66 |
| Řidič auta | současná | 25,98–26,77 | 21,97 | 46,54 |
| Řidič auta | nová bez textur | 34,19–34,65 | 28,83 | 53,36 |
| Řidič auta | nová s texturami | 34,26–36,87 | 28,81 | 52,68 |

Průměr s texturou proti stejné geometrii bez textury: −0,49 / −0,51 / −0,02 ms. Opět se nedá tvrdit, že textura zrychluje: krátké průchody obsahují běžné kolísání a čekání. V jednotlivých párech P95 je například u řidiče rozdíl +2,22 ms, takže závěr není „nulová cena za všech okolností“.

## Závěr a další krok

Ve všech šesti kombinacích pohledu a světa je rozdíl průměrů atlasu proti stejným modelům bez atlasu mezi −0,51 a +0,28 ms. V tomto pokusu se neprokázal velký trvalý náklad samotných jemných textur. Největší propad přináší detailnější modely vynucené ve všech vzdálenostech (nadhled přibližně +16 až 17 ms průměru). P95 nového nadhledu a kabiny vlaku překračuje 33,3 ms; v zátěži překračuje limit i řidič. Takovou konfiguraci nezapínat jako výchozí hru.

Navázat třemi skutečnými LOD a prostorovými dávkami stromů: detailní geometrii udržet jen tam, kde je na obrazovce vidět. Další pilot musí zachovat ovládání, proporce, kabiny, náklad, cestující a sezony. Pak zopakovat srovnání a teprve nakonec zapnout pojistku. [Navazující tabletový experiment](3d-model-lod-tablet.md) už ověřuje přepínání při jeho vlastním základním rozlišení; telefonní čísla se mu nepřisuzují.

Po dokončení měl telefon stále 92 % a služba baterie hlásila 31 °C. To nenahrazuje dlouhé hraní a není důkaz absence tepelného omezení GPU. Benchmark byl zastaven, zůstal nainstalovaný; běžná hra a její data se neměnily.

Platná data: [souhrny obou scén](benchmarks/3d-model-textures-moto-g73-2026-11-12.json). APK SHA-256 `22DDB769028ACB7CFFCE71B73AFE9F571FD727DAE9076743937CC52EF621891B`. Logy a čtyři skutečné snímky jsou v systémovém temp `vlacky-tablet-3d-33faab397c9b45329ac5a6351dbca6fd/` (regular) a `vlacky-tablet-3d-33856b72f432436a959bc0451981d73a/` (stress). Druhý běh použil totožné APK bez exportu a instalace.

První export byl vyřazen: výraz `assert(merged.add(...))` se v release sestavení vůbec nevyhodnocoval a texturované modely neměly geometrii. Oprava vždy provede sloučení mimo assert. Profil navíc za běhu v release kontroluje jeden mesh a očekávaný počet trojúhelníků každého prototypu; chyba zastaví měření. Prázdné či neúplné modely nelze započítat jako úsporu FPS. Neplatný běh zůstává jen v temp `vlacky-tablet-3d-83d9942eb6614e308a5331f125f28aba/`; žádné jeho hodnoty textur nejsou výsledkem.
