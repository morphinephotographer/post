<p align="center"><img src="docs/images/icon.png" width="128" alt="post."></p>

<h1 align="center">post.</h1>
<p align="center">Photos, ready to post. Careful compression before they go to Instagram, right on your Mac.</p>
<p align="center"><strong>English</strong> · <a href="README.uk.md">Українська</a> · <a href="README.ru.md">Русский</a></p>

<p align="center">
  <a href="https://github.com/morphinephotographer/post/releases/latest/download/post-0.2.0-macOS-arm64.dmg"><strong>Download DMG</strong></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/morphinephotographer/post/releases/latest/download/post-0.2.0-macOS-arm64.zip"><strong>Download ZIP</strong></a>
</p>
<p align="center"><sub>Apple Silicon · macOS 14 or later · version 0.2.0</sub></p>

<p align="center"><img src="docs/images/demo-en.png" width="835" alt="Demo of post. compressing a batch of photos"></p>

## What it does

- Drag in a whole batch: JPEG, TIFF (8/16-bit), PNG and SDR HEIC, up to 102 MP.
- Three widths: **1080**, **1440** and an experimental **3072** px.
- Saves JPEGs to a `post.` folder next to your originals, or to a folder you choose. Originals are never changed or overwritten.
- Quality, crop, borders and sharpening when you need them.
- Shows progress and size before and after. Menu bar icon and launch at login.
- English, Ukrainian and Russian interface: follows your macOS language.
- Hide the Dock icon: right-click the menu bar icon and turn off **Show Dock icon**.

## How it compresses

Float32 decode → ICC profile to sRGB → Lanczos3 in linear light → JPEG 4:4:4 (libjpeg-turbo). EXIF and GPS are removed. No network access: photos stay on your Mac.

## Install

1. Open the DMG and drag **post.** to **Applications**, or unzip the ZIP and move the app there.
2. The app is ad-hoc signed and not notarized by Apple. If macOS blocks the first launch: **System Settings → Privacy & Security → Open Anyway**.

## Build from source

Needs an Apple Silicon Mac, Xcode Command Line Tools (checked with Swift 6.4.2 and SDK 26.5) and CMake 3.15+. Set `POST_SDK` if your SDK is in another place. Some messages and code notes are in Russian.

```sh
git clone https://github.com/morphinephotographer/post.git
cd post
export POST_CMAKE="$(command -v cmake)"
bash macos/build.command
bash Tools/test.command
```

## Limits

No RAW, PSD or HDR yet. Run on macOS 27.2; launching on macOS 14 has not been tested. Instagram may recompress what you upload.

## License

[MIT](LICENSE). Uses libjpeg-turbo under its own terms: see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Site: [morphineapp.pages.dev](https://morphineapp.pages.dev).
