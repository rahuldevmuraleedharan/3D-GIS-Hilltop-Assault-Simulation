# 3D GIS Hilltop Assault Simulation

An interactive **3D tactical simulation** built in pure base MATLAB (no paid toolboxes required). It models a **30-troop Blue platoon** assaulting a fortified hilltop defended by a **10-troop Red section** over real-world elevation data (`Imported_GeoTIFF.mat`).

## Features

- **Real 3D Terrain:** Loads real GIS elevation data (`600 m × 600 m` area around a `2432.7 m` peak) with 4 summit bunkers, barbed wire, and a minefield belt.
- **7 Tactical Scenarios:** Compare frontal assaults, multi-axis coordination, Grey Wolf Optimizer (GWO) encirclement, Adaptive Squadron (DSO) pathfinding, and randomized 360° deployments.
- **Terrain-Aware Physics:** Movement speed and stamina react dynamically to uphill slope, fatigue, and obstacles.
- **3D Line-of-Sight & Combat:** Terrain-masked ray-casting, indirect artillery support with friendly-fire safety lift, suppression, and bunker cover.
- **Interactive Dark-Mode UI:** Live 3D terrain view, force-strength graph, per-unit inspector, playback speed controls (`1x`–`8x`), and a tactical event log.
- **Reproducible Runs:** Fixed random seed support for repeatable scenario testing.

## Scenarios Included

- **DSO Adaptive Squadron + Arty** — Local terrain-aware steering that balances progress, slope, and spacing.
- **GWO Wolf-Pack Encirclement + Arty** — Grey Wolf Optimizer converging on top leaders to flank the summit.
- **Coordinated Multi-Axis (With / Without Arty)** — Overwatch, Main Assault, Flanking, and Reserve elements working together.
- **Frontal Single-Axis (With / Without Arty)** — Direct uphill assault along a single bearing.
- **Randomized 360° Blue Placement** — Full-perimeter randomized deployment.

**Win Condition:** Blue wins by clearing all 10 Red defenders while keeping at least **18 of 30 Blue troops (60%)** alive.
