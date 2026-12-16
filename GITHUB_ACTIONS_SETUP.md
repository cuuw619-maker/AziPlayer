# GitHub Actions — Сборка Release APK (Rust + Flutter + Kotlin) с единым ключом

Чтобы все релизные APK устанавливались обновлением поверх предыдущей версии без удаления приложения, используйте один постоянный keystore (`alias: upload`).

## 1. Создайте ключ один раз (локально)

```bash
keytool -genkey -v -keystore my-upload-key.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Закодируйте файл в Base64:

```bash
base64 -w 0 my-upload-key.jks
```

*(Для macOS используйте `base64 -i my-upload-key.jks | tr -d '\n'`)*

## 2. Добавьте Secrets в GitHub (`Settings → Secrets and variables → Actions`)

- `APP_KEY` — строка Base64 файла `my-upload-key.jks`
- `STORE_PASSWORD` — пароль хранилища ключей
- `KEY_PASSWORD` — пароль ключа `upload`
- `GOOGLE_SERVICES_JSON_BASE64` *(опционально, если `app/google-services.json` не хранится в репозитории)*

Workflow `.github/workflows/release.yml` автоматически:
1. Прогонит тесты и скомпилирует Rust-ядро (`rust/azi_core` → `libazi_core.so` через `cargo-ndk`).
2. Проверит и соберёт Flutter UI-модуль (`flutter_module/` → Android AAR).
3. Декодирует и проверит keystore из секрета `APP_KEY` (без создания временного ключа).
4. Соберёт подписанный `app/build/outputs/apk/release/app-release.apk` и загрузит его в Artifacts.

Не забудьте добавить SHA-1 и SHA-256 этого релизного ключа в Firebase Console, чтобы Google Sign-In работал и на release-сборке.
