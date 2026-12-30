# zmk-config

Прошивка [ZMK](https://zmk.dev) для клавиатуры Mriya (сплит на nRF52840).
`mriya_left` — центральная половина (в неё вставляется USB-кабель), `mriya_right` — периферийная.

## Что где лежит

| Путь | Зачем |
| --- | --- |
| `config/mriya.keymap` | Слои, клавиши, макросы. Обычно правится только он. |
| `config/mriya_left.conf` | Настройки прошивки левой половины (сейчас — эмуляция мыши). |
| `config/mriya.json` | Рисунок клавиатуры для онлайн-редактора [Keymap Editor](https://nickcoutsos.github.io/keymap-editor/). Прошивка этот файл не читает, слоёв в нём нет. |
| `config/west.yml` | Версия ZMK. Должна совпадать с веткой в `.github/workflows/build.yml`. |
| `boards/arm/mriya/` | Железо: пины, разделы флеша, имя Bluetooth-устройства (`ZMK_KEYBOARD_NAME` в `Kconfig.defconfig`). Файлы `*.keymap` внутри — пустые заглушки, раскладка берётся из `config/mriya.keymap`. |
| `boards/shield/mriya/` | Остаток попытки включить ZMK Studio. Сборкой не используется. |
| `build.yaml` | Что собирает GitHub Actions. |

## Как собрать

### Локально

Нужны Docker (на Mac — OrbStack) и [Task](https://taskfile.dev) (`brew install go-task`). Первый запуск скачивает образ ZMK (около 700 МБ) и исходники ZMK и Zephyr, это несколько минут. Всё кэшируется в Docker-томе `zmk-config-mriya-build`, повторные сборки проходят без загрузок.

```sh
task                # обе половины
task left           # только левая (центральная)
task right          # только правая
task settings-reset # сброс настроек
task fast           # инкрементальная сборка обеих половин
task update         # обновить образ и исходники ZMK и собрать
task offline        # собрать обе половины без сети
task --list         # все задачи
```

Задачи в `Taskfile.yml` вызывают `./build.sh` с теми же аргументами, его можно запускать и напрямую.

Готовые файлы лежат в `firmware/` с теми же именами, что в артефакте CI: `mriya_left-zmk.uf2`, `mriya_right-zmk.uf2`, `settings_reset-nice_nano_v2-zmk.uf2`.

Опции: `--update` (обновить образ и исходники ZMK), `--offline` (не лезть в сеть), `--fast` (инкрементальная сборка вместо чистой).

### Через GitHub Actions

`git push` в ветку `mriya44` запускает сборку сам. Без изменений — Actions → `.github/workflows/build.yml` → «Run workflow». Артефакт `firmware` живёт 90 дней.

## Как прошить

1. Двойное нажатие reset на половине — она появляется как USB-диск.
2. Перетащить на него файл: в левую — `mriya_left-zmk.uf2`, в правую — `mriya_right-zmk.uf2`. Половина перезагрузится сама.

Раскладку обрабатывает только левая половина, так что при изменении `config/mriya.keymap` достаточно прошить её. Правую нужно прошивать при изменении файлов в `boards/`. `settings_reset` нужен только для сброса настроек и Bluetooth-пар.

## Клавиши мыши

Клавиши мыши лежат в слое `arrow+numbers` (№1). Вход: зажать клавишу под правым большим пальцем, соседнюю с Backspace.

```
левая рука                          правая рука
      E                             M     ,     .
   S  D  F                        левый   средний   правый
 влево вниз вправо                (в нижнем ряду, под J/K/L)
```

Движение: E — вверх, S — влево, D — вниз, F — вправо. Клики в нижнем ряду правой руки, прямо под J, K, L. Стрелки I/J/K/L в этом слое на своих местах; буквы E, S, D, F при зажатой клавише слоя не печатаются.

Эмуляция мыши включена в `config/mriya_left.conf` (`CONFIG_ZMK_POINTING=y`). Без этой настройки клавиши мыши работать не будут.

Доступные привязки:

| Действие | Привязка |
| --- | --- |
| Движение | `&mmv MOVE_UP`, `&mmv MOVE_DOWN`, `&mmv MOVE_LEFT`, `&mmv MOVE_RIGHT` |
| Клик | `&mkp LCLK` (левый), `&mkp RCLK` (правый), `&mkp MCLK` (центральный) |
| Прокрутка | `&msc SCRL_UP`, `&msc SCRL_DOWN`, `&msc SCRL_LEFT`, `&msc SCRL_RIGHT` |

Скорость движения задаётся в блоке `&mmv { ... }` (по умолчанию `time-to-max-speed-ms = <300>`, `acceleration-exponent = <1>`). Подробности: [Mouse Emulation](https://v0-3-branch.zmk.dev/docs/keymaps/behaviors/mouse-emulation).

После первой прошивки с мышью Bluetooth-хост нужно переподключить заново: удалить клавиатуру в настройках хоста, очистить профиль на клавиатуре (`BT_CLR` в слое `bluetooth`) и снова спарить. По USB достаточно переподключить кабель.
