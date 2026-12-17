# GitHub Actions — Сборка Release APK и Firebase (приватный репозиторий)

Чтобы все релизные APK устанавливались обновлением поверх предыдущей версии без удаления приложения, используйте один постоянный keystore (`alias: upload`).

## 1. Создайте ключ один раз (локально)

```bash
keytool -genkey -v -keystore my-upload-key.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Закодируйте ключ в Base64:

```bash
base64 -w 0 my-upload-key.jks
```

*(На macOS: `base64 -i my-upload-key.jks | tr -d '\n'`)*

## 2. Secrets в GitHub (`Settings → Secrets and variables → Actions`)

Для приватного репозитория секрет `GOOGLE_SERVICES_JSON_BASE64` **не нужен** — файл `app/google-services.json` хранится прямо в репозитории. Достаточно только трёх секретов подписи:

- `APP_KEY` — строка Base64 файла `my-upload-key.jks`
- `STORE_PASSWORD` — пароль хранилища ключей
- `KEY_PASSWORD` — пароль ключа `upload`

## 3. Включение Google Sign-In на релизном APK

Чтобы Google Sign-In работал на APK, подписанном вашим ключом `APP_KEY`:

1. Посмотрите **SHA-1** и **SHA-256** вашего релизного ключа:

```bash
keytool -list -v -keystore my-upload-key.jks -alias upload
```

2. Добавьте эти отпечатки в **Firebase Console → Project Settings → Your apps → `com.azi.player`**.
3. При необходимости скачайте обновлённый `google-services.json` и замените им `app/google-services.json` в репозитории.

Workflow `.github/workflows/release.yml` автоматически:
1. Прогонит `cargo test` и соберёт Rust-ядро под `arm64-v8a` и `armeabi-v7a`.
2. Проверит и соберёт Flutter UI-модуль (`flutter_module/` → Android AAR).
3. Проверит `APP_KEY` и `app/google-services.json` из репозитория.
4. Соберёт подписанный `app/build/outputs/apk/release/app-release.apk`, проверит подпись через `apksigner`, загрузит в Artifacts и создаст релиз `0.0.2 beta`.
