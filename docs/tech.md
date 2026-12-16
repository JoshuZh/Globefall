## 1. Tech

- Godot 4.7.x (planned 4.7.2), typed GDScript. M0 confirms GodotSteam loads on it before pinning. Godot 4.8 (released 10 Dec 2026) is not confirmed supported yet.
- Host-authoritative multiplayer from M1. ENet locally, GodotSteam at M7, behind one `net.gd`.
- Content is JSON in `data/`. New items, enemies or cities should not need new code unless behaviour is new.
- Folders: `core net actors combat run map ui data levels art_src assets tests tools`
- Seeded randomness. Versioned saves. Headless tests for damage, stacking, drop odds, Doom scaling, waves, saves.
