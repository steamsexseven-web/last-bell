# TECHNICAL ARCHITECTURE
- Godot 4.3, рендерер Mobile. Автозагрузки: Settings (настройки и профили графики), Sfx (звуки, шины с реверберацией), Net (ENet, лобби, поиск комнат).
- `school/` — Batch сливает геометрию по материалам в отдельный чанк на каждую комнату (лимит источников света на объект в Mobile), Mats — кэш PBR-материалов с мировыми triplanar-UV, SchoolBuilder — сборка школы.
- `gameplay/game.gd` — матч. Хост авторитетен: захваты, задания, двери, шкафчики, победа. Клиенты сами двигают своего персонажа и рассылают состояние 15 раз в секунду.
- `players/player.gd`, `UI/hud.gd`, `UI/main_menu.gd`, `interactions/door.gd`, `interactions/locker.gd`, `objectives/task_station.gd`.
