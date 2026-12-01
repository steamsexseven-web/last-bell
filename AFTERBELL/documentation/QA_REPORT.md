# QA REPORT — итерация 1
| # | Проблема | Статус |
|---|---|---|
| 1 | Parse errors: вывод типов (won, run, x_from, body_c, held, spd) | Исправлено |
| 2 | Batch создавал MeshInstance с пустым мешем | Исправлено |
| 3 | Тернарный оператор как инструкция в game.gd | Исправлено |
| 4 | `Parameter "m" is null` в dummy-рендерере (только headless) | Открыто: проверить в редакторе |
| 5 | Сетевой матч на устройствах | Не тестировался |
Автотест: `godot --headless --path . -s tests/test_runtime.gd` → 13 PASS, 0 FAIL.
