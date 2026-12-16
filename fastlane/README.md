fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

### doctor

```sh
[bundle exec] fastlane doctor
```

Локальная проверка настроек без сборки и загрузки

### apple_apps

```sh
[bundle exec] fastlane apple_apps
```

Список приложений, доступных Apple-ключу

### verify_apple

```sh
[bundle exec] fastlane verify_apple
```

Проверить доступ Apple к приложению без загрузки

### verify_access

```sh
[bundle exec] fastlane verify_access
```

Проверка доступа и последних номеров сборок в магазинах

### build

```sh
[bundle exec] fastlane build
```

Проверить код и собрать AAB + IPA с текущей версией

### release

```sh
[bundle exec] fastlane release
```

Повысить версию, проверить, собрать и отправить. destination:testing|production

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
