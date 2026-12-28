# BatteryWidget

Заряд всех устройств Apple в одном месте: iPhone и iPad (приложение и виджеты), Mac (строка меню). AirPods, мышь, клавиатура и трекпад видны через Mac.

- **Синхронизация** — Google Drive, скрытая папка приложения (`drive.appdata`): каждое устройство пишет свой файл `devices/<id>.json` и читает чужие. iCloud не используется.
- **Виджеты** — «Все устройства» (маленький, средний, большой, экран блокировки) и «Одно устройство» (маленький, круглый на экране блокировки).
- **Обновления** — из GitHub Releases публичного репозитория [BatteryWidget-releases](https://github.com/shiniru02/BatteryWidget-releases) (там же сайт, политика конфиденциальности и источник для GBox `source.json`); этот репозиторий приватный: `BatteryWidget.ipa` для iPhone/iPad, `BatteryWidget.dmg` для Mac. Бета — пре-релизы, включаются в настройках.

## Сборка

Нужны Xcode и XcodeGen (`brew install xcodegen`).

```sh
Tools/build-ios.sh   # → BatteryWidget.ipa (без подписи, App Group подписан ad hoc)
Tools/build-mac.sh   # → BatteryWidget.dmg (.app + ссылка на «Программы»)
```

Версия — `MARKETING_VERSION` в `project.yml`, формат `X.Y`.

## Google Drive

Вход работает, когда в `project.yml` задан `GOOGLE_CLIENT_ID` — OAuth-клиент типа iOS из отдельного проекта Google Cloud с включённым Google Drive API и областью `drive.appdata`. Один клиент на iPhone, iPad и Mac.

## Скриншоты

Запуск с `-demo` показывает данные из макетов, `-demo -widgets` — галерею виджетов, Mac: `BatteryWidget -demo -render out.png`. Макеты — `mockups/*.png`, скриншоты сборки — `mockups/simulator/`.
