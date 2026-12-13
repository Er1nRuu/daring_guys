[![GitHub Stars](https://shieldcn.dev/github/stars/Er1nRuu/daring_guys.svg)](https://github.com/Er1nRuu/daring_guys/stargazers)
[![GitHub Forks](https://shieldcn.dev/github/forks/Er1nRuu/daring_guys.svg)](https://github.com/Er1nRuu/daring_guys/network/members)
[![GitHub Issues](https://shieldcn.dev/github/issues/Er1nRuu/daring_guys.svg)](https://github.com/Er1nRuu/daring_guys/issues)
[![Last Commit](https://shieldcn.dev/github/last-commit/Er1nRuu/daring_guys.svg)](https://github.com/Er1nRuu/daring_guys/commits/main)

[![Godot Engine](https://shieldcn.dev/badge/Godot-4-blue.svg)](https://godotengine.org/)
[![Status](https://shieldcn.dev/badge/status-prototype-orange.svg)]()
[![GDScript](https://shieldcn.dev/badge/GDScript-100%25-green.svg)]()

# Daring Guys

Кооперативный экстракшн-хоррор на 8 игроков, разрабатываемый на движке Godot 4.

В роли спиногрызов игрокам предстоит проникать в заброшенные локации, искать ценный лут, избегать опасных мутантов и успевать эвакуироваться до того, как локация станет слишком опасной. Найденный мусор и артефакты можно выгодно продать в ломбарде.

## Ключевые особенности

*   **Процедурная генерация:** Локации создаются на основе графового алгоритма. Коридоры, комнаты и безопасные зоны генерируются с учетом правил стыковки и без диагональных путей.
*   **Градиент риска:** Система лута распределяет предметы в зависимости от расстояния до входа. У входа валяется дешевый металлолом, а дорогие аккумуляторы и золото ждут игроков в самых глубоких и опасных комнатах.
*   **Динамическая угроза:** Спавн монстров зависит от времени, погоды, биома и действий игроков. Бег, разбитие стекол и переноска тяжелого лута повышают общий уровень угрозы, привлекая более сильных врагов.
*   **Сетевая игра:** Проект рассчитан на одновременное нахождение на карте до 8 игроков.

## Технологический стек

*   **Движок:** Godot Engine 4
*   **Язык скриптов:** GDScript
*   **3D-моделирование:** Blender (экспорт в формате glTF)

## Структура проекта

```text
daring_guys/
├── Assets/       # Текстуры, звуки и 3D-модели
├── Prefabs/      # Переиспользуемые игровые объекты и модули
├── Scenes/       # Игровые сцены (тестовые полигоны, уровни)
├── Scripts/      # Логика игры
│   ├── Generation/  # Скрипты генерации (LocationGenerator.gd, MonsterSpawner.gd)
│   └── ...          # Скрипты игрока, UI, систем
├── UI/           # Элементы интерфейса
└── project.godot # Файл конфигурации проекта Godot
