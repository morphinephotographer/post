<p align="center"><img src="docs/images/icon.png" width="128" alt="post."></p>

<h1 align="center">post.</h1>
<p align="center">Фото, готові до публікації. Дбайливе стиснення перед Instagram просто на твоєму Mac.</p>
<p align="center"><a href="README.md">English</a> · <strong>Українська</strong> · <a href="README.ru.md">Русский</a></p>

<p align="center">
  <a href="https://github.com/morphinephotographer/post/releases/latest/download/post-0.2.0-macOS-arm64.dmg"><strong>Завантажити DMG</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/morphinephotographer/post/releases/latest/download/post-0.2.0-macOS-arm64.zip"><strong>Завантажити ZIP</strong></a>
</p>
<p align="center"><sub>Apple Silicon · macOS 14 або новіша · версія 0.2.0</sub></p>

<p align="center"><img src="docs/images/demo-uk.png" width="835" alt="Демо: post. стискає серію фотографій"></p>

## Що вміє

- Перетягни одразу всю серію: JPEG, TIFF (8/16 біт), PNG і SDR HEIC, до 102 Мп.
- Три ширини: **1080**, **1440** та експериментальні **3072** px.
- Зберігає JPEG у папку `post.` поруч з оригіналами або туди, куди вкажеш. Оригінали не змінюються й не перезаписуються.
- Якість, кадрування, поля та різкість, коли вони потрібні.
- Показує прогрес і розмір до та після. Значок у рядку меню та запуск під час входу.
- Інтерфейс українською, російською та англійською: мова береться з macOS.
- Значок у Dock можна сховати: правий клік на значку в рядку меню, вимкни **Показувати значок у Dock**.

## Як стискає

Декодування у Float32 → профіль ICC в sRGB → Lanczos3 у лінійному світлі → JPEG 4:4:4 (libjpeg-turbo). EXIF і GPS видаляються. Застосунок не звертається до мережі: фото залишаються на твоєму Mac.

## Встановлення

1. Відкрий DMG і перетягни **post.** у **Програми** або розпакуй ZIP і перенеси застосунок туди.
2. Застосунок підписано ad-hoc і не нотаризовано Apple. Якщо macOS не дає його відкрити: **Системні параметри → Приватність і безпека → Усе одно відкрити**.

## Збірка з вихідного коду

Потрібні Mac на Apple Silicon, Xcode Command Line Tools (перевірено на Swift 6.4.2 і SDK 26.5) та CMake 3.15+. Якщо SDK лежить в іншому місці, задай `POST_SDK`.

```sh
git clone https://github.com/morphinephotographer/post.git
cd post
export POST_CMAKE="$(command -v cmake)"
bash macos/build.command
bash Tools/test.command
```

## Обмеження

RAW, PSD і HDR поки не підтримуються. Перевірено на macOS 27.2; запуск на macOS 14 не перевірявся. Instagram може стиснути завантажене ще раз.

## Ліцензія

[MIT](LICENSE). libjpeg-turbo використовується на власних умовах: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Сайт: [morphineapp.pages.dev](https://morphineapp.pages.dev).
