# Povrch 3D tunelů: kontrola 12. 11. 2026

Uživatel popsal nesourodý povrch. Zkouška proběhla na PC v Compatibility rendereru, na existujícím ukázkovém tunelu a dvou izolovaných obloucích. Není k dispozici konkrétní uživatelův tunel ani snímek jeho vady; níže proto odlišuji ověřené nálezy od možné příčiny jeho pozorování. Hra ani uložený svět se neměnily.

## Nálezy

- **Rovný ukázkový tunel:** vnější plášť je souvislý. Ve shodných pozicích jeho vrcholů nebyla nalezena rozdílná normála (minimum skalárního součinu 0,99999982, žádná pod 0,99). Ostré napojení samostatného portálu je záměrné. Není důvod naslepo přepočítávat všechny normály.
- **Vnitřek:** při zapnutých stínech jsou z některých úhlů patrné šikmé pruhy. Při vypnutí stínů mizí. To ukazuje na stínování, nikoli na různě zbarvené materiály. Případnou úpravu biasu je nutné porovnat také na kolejích, mostech a vozidlech, aby neodlepila ostatní stíny.
- **Ostrý oblouk:** vnější poloviční šířka pláště je nyní pevná, 1,4 ve 3D, tedy 70 jednotek světa. Pokud je poloměr zatáčky menší, vnitřní strana taženého průřezu se obrací proti směru trati a skládá přes sebe. Na kontrolním půlkruhu s poloměrem 45 bylo 60 z 195 měřených podélných hran obrácených; s poloměrem 100 žádná ze 416. Render ukazuje překrytí i portálů u velmi těsného půlkruhu. To je skutečné omezení současné geometrie, ale zatím ne důkaz příčiny konkrétního uživatelova tunelu.

Výsledky nepokrývají terén složitého vlastního kolejiště, tunel u mostní rampy, šikmý portál ani mobilní ovladač GPU. Okrajové čárky na podlaze izolované scény jsou překrytí pomocné podlahy s původní zemí; netýkají se pláště tunelu.

## Navazující oprava

1. Na konkrétním problematickém tunelu porovnat stejný záběr se stíny a bez nich, případně bez osvětlení. Zachytit léto/zimu a obě ústí. Tím oddělit překryv povrchů od stínových pruhů.
2. Geometrickou opravu zkusit samostatně: určit místní křivost a vytvořit obal, který se uvnitř oblouku nepřekříží. Pouhé přidání segmentů nebo vyhlazení normál záhyb neodstraní. Pouhé zúžení vnějšího pláště nestačí při poloměru pod šířkou průjezdného otvoru (42,5 jednotky); tam je potřeba řešit společný obal vnitřní části a střet portálů. Neomezovat kvůli tomu stavění tratě bez samostatného návrhu.
3. Zachovat průjezdný profil, prodlužování, návaznost portálů, zimní barvu, viditelnost vozidla a výběr přes překážky. Geometrická regresní kontrola musí ověřit rovinu, oba směry oblouku, krátký tunel a prodloužení.
4. Teprve poté případně upravit stínování. Ověřit skutečný render a cenu na telefonu/tabletu. Nynější PC kontrola nenahrazuje mobilní ověření.

## Opakování

```powershell
& $env:GODOT_CONSOLE --path . --audio-driver Dummy --script res://experiments/view3d/tunnel_surface_probe.gd
```

Skript používá oddělenou experimentální scénu s vypnutým ukládáním a zastavenou simulací. Snímky ukládá do systémového temp jako `vlacky-tunnel-current.png`, `vlacky-tunnel-grazing.png`, `vlacky-tunnel-no-shadow.png`, `vlacky-tunnel-unshaded.png`, `vlacky-tunnel-isolated.png` a `vlacky-tunnel-radius-100/45.png`, `vlacky-tunnel-inside-100/45.png`. Log obsahuje `TUNNEL_NORMALS` a `TUNNEL_SWEEP`. Tyto snímky byly skutečně prohlédnuté; poslední render proběhl bez chyb skriptu. Diagnostika nic neopravuje v produkčním rendereru.
