# Custom Telegram iOS — CI-only build

Локально храним только этот репозиторий (скрипты и патчи, < 100 КБ).
Клон `TelegramMessenger/Telegram-iOS` со всеми submodule, Bazel, Xcode и сборка IPA выполняются
исключительно на GitHub Actions раннере `xcode-27` (Xcode 27.1 / macOS 27, совпадает с `versions.json` upstream).

## План по версиям iOS

1. **Этап 1 (текущий):** `minimum_os_version = 16.0` (upstream master держит 15.0, поэтому 16+ собирается без патчей API).
2. **Этап 2:** постепенное снижение `MIN_IOS_VERSION` (15 → 14 → 13 → …) с патчами API/расширений.
   Ниже ~14/15 потребуется отдельный более старый Xcode + более старый тег upstream — это отдельная работа.

## Настройка приватного репозитория

Создать **private** repo на GitHub и запушить сюда (`git init` уже сделан):

```powershell
git remote add origin https://github.com/<you>/<repo>.git
git add -A
git commit -m "Initial CI scaffold"
git branch -M main
git push -u origin main
```

### GitHub Variables (Settings → Secrets and variables → Variables)

| Variable | Обязательная | Пояснение |
|---|---|---|
| `BUNDLE_ID` | да | свой bundle id, например `com.example.customtg` |
| `TEAM_ID` | да | Team ID из Apple Developer / сертификата |
| `API_ID` | да | свой `api_id` с https://my.telegram.org/apps |
| `API_HASH` | да | свой `api_hash` |
| `MIN_IOS_VERSION` | нет | default `16.0` |
| `APP_NAME` | нет | default `CustomTG` (не используем имя/логотип Telegram) |
| `UPSTREAM_REF` | нет | default `master` (тег или коммит upstream) |
| `URL_SCHEME` | нет | default `tg` |
| `ENABLE_SIRI` / `ENABLE_ICLOUD` | нет | default `false` |
| `IS_APPSTORE_BUILD` / `APPSTORE_ID` | нет | default `false` / пусто |
| `CREATE_RELEASE` | нет | `true` — создавать prerelease с IPA в приватном репо |

### GitHub Secrets (Settings → Secrets and variables → Actions)

| Secret | Обязательная | Пояснение |
|---|---|---|
| `SIGNING_P12_BASE64` | да | base64 от `.p12` (Apple Distribution / Enterprise / Development) |
| `SIGNING_P12_PASSWORD` | нет | пароль p12; если задан, CI переэкспортирует p12 без пароля (Make.py импортирует с `-P ''`) |
| `SIGNING_PROFILES_BASE64` | да | base64 от `.zip` со всеми `.mobileprovision` |

Получить base64 на Windows (PowerShell):

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("cert.p12")) | Set-Clipboard
[Convert]::ToBase64String([IO.File]::ReadAllBytes("profiles.zip")) | Set-Clipboard
```

#### Профили подписи

`Make.py` сопоставляет профили по `application-identifier` = `<TEAM_ID>.<BUNDLE_ID><suffix>`:

| suffix | имя файла профиля | обязателен |
|---|---|---|
| `` (пусто) | `Telegram` | да |
| `.Share` | `Share` | да |
| `.NotificationContent` | `NotificationContent` | да |
| `.NotificationService` | `NotificationService` | да |
| `.Widget` | `Widget` | да |
| `.SiriIntents` | `Intents` | да |
| `.BroadcastUpload` | `BroadcastUpload` | да |
| `.watchkitapp` | `WatchApp` | нет (если не встраиваем Watch) |
| `.watchkitapp.watchkitextension` | `WatchExtension` | нет |
| `.WidgetRuntime` | `WidgetRuntime` | нет |

Главный профиль (`Telegram`) обязан содержать `aps-environment` в entitlements — иначе `Make.py` прервётся.

## Запуск

Actions → **Build custom Telegram iOS** → **Run workflow** → выбрать `release_arm64` (или `debug_arm64` для быстрой проверки).
Готовый `Telegram.ipa` и `Telegram.DSYMs.zip` появятся в артефактах запуска (или в prerelease при `CREATE_RELEASE=true`).

## Кастомизация

- `scripts/apply_customizations.sh` — `minimum_os_version` и `CFBundleDisplayName`.
- `patches/*.patch` — unified diff против `TelegramMessenger/Telegram-iOS` (`patch -p1`), применяются по порядку перед сборкой.
- Локальные патчи можно готовить по исходникам upstream, не качая их себе: смотреть файлы можно через GitHub / `raw.githubusercontent.com`.

## Требования Telegram к форкам

Согласно `README.md` upstream: нужен свой `api_id`, нельзя называть приложение `Telegram` и использовать стандартный логотип,
код форка должен быть опубликован, соблюдать [security guidelines](https://core.telegram.org/mtproto/security_guidelines).
