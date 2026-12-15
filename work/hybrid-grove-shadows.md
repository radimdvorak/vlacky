# Přechod mezi dynamickými a malovanými stíny

Experiment nabízí 24 jednotek dynamického dosahu v nadhledu. Za tímto dosahem mají hájky předpočítané stíny na zemi. Maska nastupuje v pásmu, v němž Godot zeslabuje dynamický stín. Kabina používá původní dosah. Večerní maska má vlastní směr a délku stínů.

## Moto G73

Compatibility/OpenGL ES, `stress`, pevný viewport 1680 × 756, reálný čas, sedm sekund na variantu. V každém vzorku ujely vlaky asi 3 180 jednotek a auta přibližně 13 000 jednotek. Široký večerní nadhled proběhl dvakrát v opačném pořadí. P95 je v tabulce uveden za každý běh zvlášť.

| Varianta | Průměr (ms) | P95 (ms) | Draw calls | Trojúhelníky |
|---|---:|---:|---:|---:|
| Původní stíny | 23,5 | 29,8 / 29,1 | 397 | 257 430 |
| Kratší dosah | 22,1 | 27,3 / 25,8 | 270 | 157 979 |
| Kratší dosah a malované stíny hájků | 22,3 | 26,3 / 26,5 | 304 | 158 050 |

Malovaný stín vrací vzdáleným hájkům objem za přibližně 34 volání navíc oproti kratšímu dosahu. Vzdálené stavby a náspy mají světlejší vzhled. V blízkém denním nadhledu byl pouze jeden běh na variantu, 39,3 → 35,3 ms v průměru.

```powershell
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <G73 serial> -Fixture stress -Profile hybrid_shadows
```

> Historické: profil `hybrid_shadows` byl po dokončení experimentu odstraněn z menu benchmarku (nahradily ho malované stíny).

## Uložený svět z Moto G73

Přes USB byla načtena ověřená kopie světa o rozměrech 6 600 × 4 608 se 7 822 stromy. Nadhledy mají stejný záběr a uložené prostředí (léto, večer, jasno). Viewport zůstal na 1 680 × 756 a volba Šetřit baterii držela strop 30 FPS. V každém sedmisekundovém běhu ujely vlak asi 930 a auta dohromady 570 jednotek. Široký záběr byl měřen dvakrát v opačném pořadí, bližší jednou.

| Záběr | Varianta | Průměr (ms) | P95 (ms) | Draw calls | Trojúhelníky |
|---|---|---:|---:|---:|---:|
| Celý svět | Původní | 44,7 | 71,0 / 72,9 | 422 | 1 168 303 |
| Celý svět | Kratší dosah | 45,0 | 74,4 / 72,8 | 422 | 1 168 303 |
| Celý svět | Hybrid | 45,1 | 68,0 / 70,0 | 625 | 1 168 709 |
| Blíže ke kolejišti | Původní | 51,3 | 75,7 | 517 | 1 300 699 |
| Blíže ke kolejišti | Hybrid | 52,2 | 77,2 | 550 | 1 033 540 |

Hybrid ve skutečném světě nezvýšil průměrnou plynulost. U vzdáleného záběru má původní dosah už jen nepatrný viditelný efekt a masky přidávají 203 vykreslovacích volání. Pro výkon je další kandidát LOD vzdálené vegetace a polí. Živý zoom a první příprava masek se v tomto běhu neměřily.

Pro opakování lze do externí složky balíčku `cz.vlacky.hra.benchmark` dočasně předat ověřenou kopii jako `files/vlacky-benchmark-world.json`. Použití kopie potvrzuje `metadata.fixture_stats.supplied_world` v `results.json`. Soubor po měření odstraň z telefonu. Původní APK hry bylo po exportu vráceno a ověřeno SHA-256.
