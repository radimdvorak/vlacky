# Časy skupin `view` – revize `53a7f57d`

Měřeno jedním během `.\tests\run.ps1 -Suite view -Jobs 1` s `VLACKY_VIEW_TIMING=1` bez manifestu na tomto PC (celkový čas procesu sady 202,4 s). Součet řádků je 179,8 s; rozdíl ~22,6 s jsou start Godotu a načtení skriptů před `_run()` a úklid `_finish()` mimo měřené úseky.

Celkem 69 řádků (skupiny + inline `_run`): **179831.5 ms**, **10648 kontrol** (součet přes skupiny).

Sloupec *fixtura na začátku* porovnává podpis `group-start` s `suite-start` (statický svět, nastavení, kamera, počty entit). Sloupec *během skupiny* ukazuje, které položky se změnily mezi `group-start` a `group-end`. Skupiny, které startují nad mutovaným `_world` nebo ho mění, jsou na pořadí závislé.

| Skupina | ms | kontrol | Fixtura na začátku vs výchozí | Během skupiny | Závislost na fixtuře / sdílený `_world` |
|---|---:|---:|---|---|---|
| `character_lod_checks.run` | 77164.3 | 4521 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `boat_view_checks.run` | 10630.5 | 65 | změněný svět (counts, world) | změna: camera, chase_camera, counts, view, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `painted_view_checks.run` | 10219.7 | 174 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `cull_render_checks.run` | 7830.9 | 57 | změněný svět (counts, world) | změna: cars, counts, tool, trains, view, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `_time_sky_fix_checks` | 7689.7 | 15 | změněný svět (counts, world) | změna: season | startuje nad mutovaným _world (závisí na pořadí); mění nastavení/pohled |
| `_pointer_stick_checks` | 5038.0 | 69 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `bridge_height_view_checks.run_quick` | 4436.5 | 156 | před vytvořením _world (world none) | změna: appearance, battery_saver, camera, cars, chase_camera, christmas, counts, day_phase, grid, magnet, paused, performance_info, season, season_auto, shadows, tool, trains, weather, world | běží před fixturou _world (vlastní rychlé kontroly) |
| `_input_stress_checks` | 4281.9 | 320 | změněný svět (counts, world) | změna: camera, cars, counts, day_phase, view, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `_day_clock_3d_checks` | 3886.0 | 97 | změněn jen pohled/nastavení (shadows, tool, view) | změna: counts, view, world | startuje s pozměněným pohledem/nastavením; mění _world (ovlivňuje další skupiny) |
| `planet_checks.run` | 3636.1 | 1891 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `astronomy_checks.run` | 3280.0 | 616 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `walkway_crossing_view_checks.run` | 2834.6 | 36 | změněný svět (counts, world) | změna: cars, counts, season, tool, view, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `sun_moon_checks.run` | 2677.9 | 701 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `_auto_off_window_edge_checks` | 2472.4 | 64 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_run` | 2264.2 | 63 | inline (bez vlastního group-start) | - | inline kód _run() mezi skupinami (staví svět, kameru, nástroj) |
| `playground_view_checks.run` | 2248.7 | 55 | změněný svět (counts, world) | změna: camera, counts, season, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `_telescope_checks` | 1997.4 | 121 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `christmas_view_checks.run` | 1993.1 | 29 | změněný svět (counts, world) | změna: cars, counts, season, view, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `_culled_figure_checks` | 1968.3 | 15 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_env_panel_3d_checks` | 1603.5 | 27 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `lamp_checks.view` | 1586.4 | 76 | změněný svět (world) | změna: chase_camera, counts, day_phase, tool, view, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `smoke_variants_checks.run` | 1528.5 | 77 | změněný svět (counts, world) | změna: counts, season, trains, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `bus_terminal_view_checks.run` | 1501.5 | 15 | změněný svět (counts, world) | změna: camera, cars, counts, season, trains, view, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `constellation_checks.run` | 1453.0 | 295 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `garden_view_checks.run` | 1414.6 | 31 | změněný svět (counts, world) | změna: camera, cars, counts, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `_render_options_checks` | 1249.0 | 13 | změněný svět (counts, world) | změna: counts, season, trains, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `snowman_checks.view` | 1023.8 | 18 | změněný svět (counts, world) | změna: day_phase, season, view, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `_dst_panel_modes_checks` | 960.5 | 16 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `deep_sky_integration_checks.run` | 954.8 | 183 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `_day_clock_checks` | 883.7 | 20 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `shadow_compatibility_checks.run` | 769.3 | 20 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_season_auto_view_checks` | 726.1 | 5 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_sky_explorer_checks` | 722.2 | 106 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_day_events_prefetch_checks` | 685.1 | 18 | změněný svět (counts, world) | změna: day_phase | startuje nad mutovaným _world (závisí na pořadí); mění nastavení/pohled |
| `_modal_input_lock_checks` | 624.2 | 46 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_standard_renderer_tree_checks` | 621.7 | 4 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_crossing_gate_checks` | 595.0 | 14 | změněný svět (counts, world) | změna: camera, cars, counts, shadows, tool, view, world | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `_cold_rebuild_cache_checks` | 485.5 | 8 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_sky_explorer_cab_checks` | 444.6 | 50 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_figure_camera_checks` | 437.7 | 47 | změněný svět (counts, world) | změna: tool | startuje nad mutovaným _world (závisí na pořadí); mění nastavení/pohled |
| `_lamp_lod_checks` | 418.0 | 4 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `milky_way_checks.run` | 376.6 | 76 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `_landscape_bridge_cache_checks` | 347.0 | 3 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_finished_feature_veil_checks` | 298.2 | 4 | změněn jen pohled/nastavení (tool) | beze změny | startuje s pozměněným pohledem/nastavením |
| `_sky_panel_3d_checks` | 222.9 | 5 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_hud_touch_checks` | 211.5 | 38 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_infrastructure_cache_checks` | 211.1 | 26 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `deep_sky_integration_checks.run_in_tree` | 153.9 | 10 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `_cab_picker_checks` | 132.8 | 15 | změněný svět (counts, world) | změna: cars, counts | startuje nad mutovaným _world (závisí na pořadí); mění _world (ovlivňuje další skupiny) |
| `constellation_checks.run_in_tree` | 123.8 | 6 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `_overview_focus_checks` | 108.5 | 7 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_vehicle_drive_checks` | 88.2 | 23 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_sync_cache_checks` | 70.0 | 33 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_moving_car_checks` | 57.0 | 3 | změněný svět (counts, world) | změna: view | startuje nad mutovaným _world (závisí na pořadí); mění nastavení/pohled |
| `_chase_and_turn_checks` | 55.5 | 11 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_picking_checks` | 30.8 | 7 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_graphics_settings_checks` | 28.3 | 5 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `_snow_motion_checks` | 24.7 | 8 | změněný svět (counts, world) | změna: weather | startuje nad mutovaným _world (závisí na pořadí); mění nastavení/pohled |
| `ballast_bed_checks.run` | 15.6 | 20 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `_guard_checks` | 15.0 | 30 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_palette_layer_checks` | 7.6 | 7 | výchozí (shodná se suite-start) | změna: tool | mění nastavení/pohled |
| `visibility_checks.run` | 4.4 | 78 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `rail_strip_checks.run` | 3.0 | 36 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `road_surface_checks.run` | 2.0 | 16 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `_grove_cache_checks` | 1.5 | 4 | změněn jen pohled/nastavení (tool) | beze změny | startuje s pozměněným pohledem/nastavením |
| `_shared_constant_checks` | 1.4 | 5 | výchozí (shodná se suite-start) | beze změny | bez mutace sdíleného stavu |
| `_cab_heading_checks` | 1.0 | 11 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `_house_variant_checks` | 0.3 | 3 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |
| `cull_render_checks.cleanup` | 0.0 | 0 | změněný svět (counts, world) | beze změny | startuje nad mutovaným _world (závisí na pořadí) |

## Skupiny, které mění sdílený `_world` (ovlivňují pořadí)

- `_day_clock_3d_checks` (3886.0 ms, 97 kontrol): změna: counts, view, world
- `_cab_picker_checks` (132.8 ms, 15 kontrol): změna: cars, counts
- `_crossing_gate_checks` (595.0 ms, 14 kontrol): změna: camera, cars, counts, shadows, tool, view, world
- `cull_render_checks.run` (7830.9 ms, 57 kontrol): změna: cars, counts, tool, trains, view, world
- `bus_terminal_view_checks.run` (1501.5 ms, 15 kontrol): změna: camera, cars, counts, season, trains, view, world
- `garden_view_checks.run` (1414.6 ms, 31 kontrol): změna: camera, cars, counts, world
- `playground_view_checks.run` (2248.7 ms, 55 kontrol): změna: camera, counts, season, world
- `boat_view_checks.run` (10630.5 ms, 65 kontrol): změna: camera, chase_camera, counts, view, world
- `lamp_checks.view` (1586.4 ms, 76 kontrol): změna: chase_camera, counts, day_phase, tool, view, world
- `snowman_checks.view` (1023.8 ms, 18 kontrol): změna: day_phase, season, view, world
- `walkway_crossing_view_checks.run` (2834.6 ms, 36 kontrol): změna: cars, counts, season, tool, view, world
- `christmas_view_checks.run` (1993.1 ms, 29 kontrol): změna: cars, counts, season, view, world
- `smoke_variants_checks.run` (1528.5 ms, 77 kontrol): změna: counts, season, trains, world
- `_render_options_checks` (1249.0 ms, 13 kontrol): změna: counts, season, trains, world
- `_input_stress_checks` (4281.9 ms, 320 kontrol): změna: camera, cars, counts, day_phase, view, world

## Skupiny, které startují nad mutovaným `_world` (závislé na pořadí)

- `_sky_panel_3d_checks` (222.9 ms, 5 kontrol): změněný svět (counts, world)
- `_sky_explorer_checks` (722.2 ms, 106 kontrol): změněný svět (counts, world)
- `_telescope_checks` (1997.4 ms, 121 kontrol): změněný svět (counts, world)
- `_standard_renderer_tree_checks` (621.7 ms, 4 kontrol): změněný svět (counts, world)
- `shadow_compatibility_checks.run` (769.3 ms, 20 kontrol): změněný svět (counts, world)
- `_sync_cache_checks` (70.0 ms, 33 kontrol): změněný svět (counts, world)
- `_infrastructure_cache_checks` (211.1 ms, 26 kontrol): změněný svět (counts, world)
- `_landscape_bridge_cache_checks` (347.0 ms, 3 kontrol): změněný svět (counts, world)
- `_cold_rebuild_cache_checks` (485.5 ms, 8 kontrol): změněný svět (counts, world)
- `_overview_focus_checks` (108.5 ms, 7 kontrol): změněný svět (counts, world)
- `_picking_checks` (30.8 ms, 7 kontrol): změněný svět (counts, world)
- `_guard_checks` (15.0 ms, 30 kontrol): změněný svět (counts, world)
- `_house_variant_checks` (0.3 ms, 3 kontrol): změněný svět (counts, world)
- `_moving_car_checks` (57.0 ms, 3 kontrol): změněný svět (counts, world)
- `_cab_heading_checks` (1.0 ms, 11 kontrol): změněný svět (counts, world)
- `_env_panel_3d_checks` (1603.5 ms, 27 kontrol): změněný svět (counts, world)
- `_modal_input_lock_checks` (624.2 ms, 46 kontrol): změněný svět (counts, world)
- `_sky_explorer_cab_checks` (444.6 ms, 50 kontrol): změněný svět (counts, world)
- `_hud_touch_checks` (211.5 ms, 38 kontrol): změněný svět (counts, world)
- `_pointer_stick_checks` (5038.0 ms, 69 kontrol): změněný svět (counts, world)
- `_vehicle_drive_checks` (88.2 ms, 23 kontrol): změněný svět (counts, world)
- `_lamp_lod_checks` (418.0 ms, 4 kontrol): změněný svět (counts, world)
- `_cab_picker_checks` (132.8 ms, 15 kontrol): změněný svět (counts, world)
- `_chase_and_turn_checks` (55.5 ms, 11 kontrol): změněný svět (counts, world)
- `_figure_camera_checks` (437.7 ms, 47 kontrol): změněný svět (counts, world)
- `_snow_motion_checks` (24.7 ms, 8 kontrol): změněný svět (counts, world)
- `painted_view_checks.run` (10219.7 ms, 174 kontrol): změněný svět (counts, world)
- `_culled_figure_checks` (1968.3 ms, 15 kontrol): změněný svět (counts, world)
- `_season_auto_view_checks` (726.1 ms, 5 kontrol): změněný svět (counts, world)
- `_crossing_gate_checks` (595.0 ms, 14 kontrol): změněný svět (counts, world)
- `cull_render_checks.run` (7830.9 ms, 57 kontrol): změněný svět (counts, world)
- `cull_render_checks.cleanup` (0.0 ms, 0 kontrol): změněný svět (counts, world)
- `character_lod_checks.run` (77164.3 ms, 4521 kontrol): změněný svět (counts, world)
- `bus_terminal_view_checks.run` (1501.5 ms, 15 kontrol): změněný svět (counts, world)
- `garden_view_checks.run` (1414.6 ms, 31 kontrol): změněný svět (counts, world)
- `playground_view_checks.run` (2248.7 ms, 55 kontrol): změněný svět (counts, world)
- `boat_view_checks.run` (10630.5 ms, 65 kontrol): změněný svět (counts, world)
- `lamp_checks.view` (1586.4 ms, 76 kontrol): změněný svět (world)
- `snowman_checks.view` (1023.8 ms, 18 kontrol): změněný svět (counts, world)
- `walkway_crossing_view_checks.run` (2834.6 ms, 36 kontrol): změněný svět (counts, world)
- `christmas_view_checks.run` (1993.1 ms, 29 kontrol): změněný svět (counts, world)
- `smoke_variants_checks.run` (1528.5 ms, 77 kontrol): změněný svět (counts, world)
- `_render_options_checks` (1249.0 ms, 13 kontrol): změněný svět (counts, world)
- `_time_sky_fix_checks` (7689.7 ms, 15 kontrol): změněný svět (counts, world)
- `_dst_panel_modes_checks` (960.5 ms, 16 kontrol): změněný svět (counts, world)
- `_auto_off_window_edge_checks` (2472.4 ms, 64 kontrol): změněný svět (counts, world)
- `_day_events_prefetch_checks` (685.1 ms, 18 kontrol): změněný svět (counts, world)
- `_input_stress_checks` (4281.9 ms, 320 kontrol): změněný svět (counts, world)

## Nejdelších 10 skupin

| Pořadí | Skupina | ms | kontrol | podíl času |
|---:|---|---:|---:|---:|
| 1 | `character_lod_checks.run` | 77164.3 | 4521 | 42.9 % |
| 2 | `boat_view_checks.run` | 10630.5 | 65 | 5.9 % |
| 3 | `painted_view_checks.run` | 10219.7 | 174 | 5.7 % |
| 4 | `cull_render_checks.run` | 7830.9 | 57 | 4.4 % |
| 5 | `_time_sky_fix_checks` | 7689.7 | 15 | 4.3 % |
| 6 | `_pointer_stick_checks` | 5038.0 | 69 | 2.8 % |
| 7 | `bridge_height_view_checks.run_quick` | 4436.5 | 156 | 2.5 % |
| 8 | `_input_stress_checks` | 4281.9 | 320 | 2.4 % |
| 9 | `_day_clock_3d_checks` | 3886.0 | 97 | 2.2 % |
| 10 | `planet_checks.run` | 3636.1 | 1891 | 2.0 % |
