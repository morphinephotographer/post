<p align="center"><img src="docs/images/icon.png" width="128" alt="post."></p>

<h1 align="center">post.</h1>
<p align="center">Фото, готовые к публикации. Бережное сжатие перед Instagram прямо на твоём Mac.</p>
<p align="center"><a href="README.md">English</a> · <a href="README.uk.md">Українська</a> · <strong>Русский</strong></p>

<p align="center">
  <a href="https://github.com/morphinephotographer/post/releases/latest/download/post-0.2.0-macOS-arm64.dmg"><strong>Скачать DMG</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/morphinephotographer/post/releases/latest/download/post-0.2.0-macOS-arm64.zip"><strong>Скачать ZIP</strong></a>
</p>
<p align="center"><sub>Apple Silicon · macOS 14 или новее · версия 0.2.0</sub></p>

<p align="center"><img src="docs/images/demo-ru.png" width="835" alt="Демо: post. сжимает серию фотографий"></p>

## Что умеет

- Перетащи сразу всю серию: JPEG, TIFF (8/16 бит), PNG и SDR HEIC, до 102 Мп.
- Три ширины: **1080**, **1440** и экспериментальные **3072** px.
- Сохраняет JPEG в папку `post.` рядом с оригиналами или туда, куда укажешь. Оригиналы не меняются и не перезаписываются.
- Качество, кадрирование, поля и резкость, когда они нужны.
- Показывает прогресс и размер до и после. Значок в строке меню и запуск при входе.
- Интерфейс на русском, украинском и английском: язык берётся из macOS.
- Значок в Dock можно скрыть: правый клик по значку в строке меню, выключи **Показывать значок в Dock**.

## Как сжимает

Декодирование в Float32 → профиль ICC в sRGB → Lanczos3 в линейном свете → JPEG 4:4:4 (libjpeg-turbo). EXIF и GPS удаляются. Приложение не обращается к сети: фото остаются на твоём Mac.

## Установка

1. Открой DMG и перетащи **post.** в **Программы** либо распакуй ZIP и перенеси приложение туда.
2. Приложение подписано ad-hoc и не нотаризовано Apple. Если macOS не даёт его открыть: **Системные настройки → Конфиденциальность и безопасность → Всё равно открыть**.

## Сборка из исходников

Нужны Mac на Apple Silicon, Xcode Command Line Tools (проверено на Swift 6.4.2 и SDK 26.5) и CMake 3.15+. Если SDK лежит в другом месте, задай `POST_SDK`.

```sh
git clone https://github.com/morphinephotographer/post.git
cd post
export POST_CMAKE="$(command -v cmake)"
bash macos/build.command
bash Tools/test.command
```

## Ограничения

RAW, PSD и HDR пока не поддерживаются. Проверено на macOS 27.2; запуск на macOS 14 не проверялся. Instagram может сжать загруженное ещё раз.

## Лицензия

[MIT](LICENSE). libjpeg-turbo используется на своих условиях: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Сайт: [morphineapp.pages.dev](https://morphineapp.pages.dev).
