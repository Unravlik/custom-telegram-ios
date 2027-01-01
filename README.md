# Custom Telegram iOS — CI-only build

Локально храним только этот репозиторий (скрипты и патчи, < 100 КБ).
Клон `TelegramMessenger/Telegram-iOS` со всеми submodule, Bazel, Xcode и сборка IPA выполняются
исключительно на GitHub Actions раннере `xcode-27` (Xcode 27.1 / macOS 27, совпадает с `versions.json` upstream).

## Схема приватности и безлимита

- **Репозиторий публичный** → GitHub-hosted macOS-раннеры бесплатны и безлимитны (в приватном репо на Free было бы ~200 macOS-минут/месяц, что хватает на 1–2 сборки). Публикация кода форка к тому же требуется README upstream.
- **Все ключи и идентификаторы — только в GitHub Secrets**: `API_ID`, `API_HASH`, `.p12`, `.mobileprovision`, `IPA_PASSWORD`. Они вводятся в env раннера во время запуска и маскируются в логах; в файлах репо их нет.
- `TEAM_ID` и `BUNDLE_ID` **не нужно указывать вручную**: CI сам извлекает их из `application-identifier` твоего `.mobileprovision` и маскирует в логах.
  > Важно: обычные GitHub Variables в публичном репо видны всем, поэтому в Variables лежат только несекретные дефолты.
- **IPA не выкладывается открыто**: перед `upload-artifact` он шифруется `openssl aes-256-cbc -pbkdf2` паролем из `IPA_PASSWORD`, в артефакт попадает только `*.enc`.

## План по версиям iOS

1. **Этап 1 (текущий):** `minimum_os_version = 16.0` (upstream master держит 15.0, поэтому 16+ собирается без патчей API). Все расширения включены.
2. **Этап 2:** постепенное снижение `MIN_IOS_VERSION` (15 → 14 → 13 → …) с патчами API/расширений.
   Ниже ~14/15 потребуется отдельный более старый Xcode + более старый тег upstream.

## Настройка

### GitHub Variables (Settings → Secrets and variables → Variables) — только несекретные

| Variable | Default | Пояснение |
|---|---|---|
| `MIN_IOS_VERSION` | `16.0` | минимальная версия iOS |
| `APP_NAME` | `CustomTG` | имя приложения (не используем имя/логотип Telegram) |
| `UPSTREAM_REF` | `master` | тег/ветка/коммит upstream |
| `URL_SCHEME` | `tg` | кастомная схема URL |
| `ENABLE_SIRI` / `ENABLE_ICLOUD` | `false` | entitlements |
| `ENABLE_BAZEL_CACHE` | `false` | `true` — кэш Bazel между запусками (лимит кэша GitHub 10 ГБ) |

### GitHub Secrets (Settings → Secrets and variables → Actions) — всё чувствительное

| Secret | Пояснение |
|---|---|
| `API_ID` / `API_HASH` | свои с https://my.telegram.org/apps (уже выставлены) |
| `SIGNING_P12_BASE64` | base64 `.p12` (Apple Distribution / Enterprise / Development) |
| `SIGNING_P12_PASSWORD` | пароль p12, если есть (CI переэкспортирует без пароля) — можно задать самому, не сообщая его агенту |
| `SIGNING_PROFILES_BASE64` | base64 `.zip` со всеми `.mobileprovision` |
| `IPA_PASSWORD` | пароль шифрования артефакта (уже сгенерирован) |

Задать секреты локально, не пересылая файлы и пароль:

```powershell
$p12 = [Convert]::ToBase64String([IO.File]::ReadAllBytes("cert.p12"))
$p12 | gh secret set SIGNING_P12_BASE64
$zip = [Convert]::ToBase64String([IO.File]::ReadAllBytes("profiles.zip"))
$zip | gh secret set SIGNING_PROFILES_BASE64
"123" | gh secret set SIGNING_P12_PASSWORD
```

Получить base64 на Windows (PowerShell):

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("cert.p12")) | Set-Clipboard
[Convert]::ToBase64String([IO.File]::ReadAllBytes("profiles.zip")) | Set-Clipboard
```

#### Профили подписи (все расширения включены)

`Make.py` сопоставляет профили по `application-identifier` = `<TEAM_ID>.<BUNDLE_ID><suffix>`:

| suffix | имя | обязателен |
|---|---|---|
| `` (пусто) | `Telegram` | да (должен содержать `aps-environment`) |
| `.Share` | `Share` | да |
| `.NotificationContent` | `NotificationContent` | да |
| `.NotificationService` | `NotificationService` | да |
| `.Widget` | `Widget` | да |
| `.SiriIntents` | `Intents` | да |
| `.BroadcastUpload` | `BroadcastUpload` | да |
| `.watchkitapp` | `WatchApp` | нет (если не встраиваем Watch) |
| `.watchkitapp.watchkitextension` | `WatchExtension` | нет |
| `.WidgetRuntime` | `WidgetRuntime` | нет |

## Запуск и расшифровка

Actions → **Build custom Telegram iOS** → **Run workflow** → `release_arm64` (или `debug_arm64` для быстрой проверки).
Скачай `Telegram-ios-...-enc`, расшифруй:

```powershell
$env:IPA_PASSWORD = "<твой пароль>"
openssl enc -d -aes-256-cbc -pbkdf2 -in Telegram.ipa.enc -out Telegram.ipa -pass env:IPA_PASSWORD
```

## Кастомизация

- `scripts/apply_customizations.sh` — `minimum_os_version` и `CFBundleDisplayName`.
- `patches/*.patch` — unified diff против `TelegramMessenger/Telegram-iOS` (`patch -p1`), применяются по порядку перед сборкой.

## Требования Telegram к форкам

Согласно `README.md` upstream: нужен свой `api_id`, нельзя называть приложение `Telegram` и использовать стандартный логотип,
код форка должен быть опубликован, соблюдать [security guidelines](https://core.telegram.org/mtproto/security_guidelines).
