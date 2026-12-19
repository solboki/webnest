# Interface languages

WebNest follows the system language, unless another one is chosen with the **Interface language** button of the manager. The manager changes language at once; each web app uses the choice the next time it is opened. British English is the source language and the fallback; Portuguese (`pt`) is European Portuguese. The 47 locale codes are those of DeejayFish and AtlasFish.

| Code | Language | Translated texts |
| --- | --- | ---: |
| en | English | Source language |
| ar | العربية | 274 |
| eu | Euskara | 274 |
| bn | বাংলা | 274 |
| bg | Български | 274 |
| ca | Català | 274 |
| zh-Hans | 普通话（简体） | 274 |
| zh-Hant | 國語（繁體・台灣） | 274 |
| zh-HK | 中文（繁體・香港） | 274 |
| yue | 粵語 | 274 |
| hr | Hrvatski | 274 |
| cs | Čeština | 274 |
| da | Dansk | 274 |
| nl | Nederlands | 274 |
| et | Eesti | 274 |
| fi | Suomi | 274 |
| fr | Français | 274 |
| gl | Galego | 274 |
| de | Deutsch | 274 |
| el | Ελληνικά | 274 |
| he | עברית | 274 |
| hi | हिन्दी | 274 |
| hu | Magyar | 274 |
| id | Bahasa Indonesia | 274 |
| it | Italiano | 274 |
| ja | 日本語 | 274 |
| ko | 한국어 | 274 |
| lv | Latviešu | 274 |
| lt | Lietuvių | 274 |
| ms | Bahasa Melayu | 274 |
| nb | Norsk bokmål | 274 |
| fa | فارسی | 274 |
| pl | Polski | 274 |
| pt | Português | 274 |
| ro | Română | 274 |
| ru | Русский | 274 |
| sr | Српски | 274 |
| sk | Slovenčina | 274 |
| sl | Slovenščina | 274 |
| es | Español | 274 |
| sw | Kiswahili | 274 |
| sv | Svenska | 274 |
| th | ไทย | 274 |
| tr | Türkçe | 274 |
| uk | Українська | 274 |
| ur | اردو | 274 |
| vi | Tiếng Việt | 274 |

## How it works

- QML texts use `qsTranslate()` with the fixed contexts `Manager`, `Browser` and `Runtime`, because the QML files are installed under other names. C++ texts use the `WebNest` context.
- The registrar replies in English. The manager translates the replies listed in [`src/registrartext.h`](../src/registrartext.h) and shows any other reply unchanged.
- [`src/language.h`](../src/language.h) chooses the translation for the system locale, or loads the one chosen in the manager.
- The registrar keeps that choice in the root-owned file `/usr/share/webnest-registry/language` and copies it into the directory of each generated app, the only system directory its sandbox shows. The value is `system`, `en` or one of the codes above; anything else means the system language.
- The compiled catalogues are embedded in the executable, because each generated app runs a copy of it in its own sandbox.

## Updating the texts

1. Run `lupdate -locations none harbour-webnest.pro`. It updates every `translations/harbour-webnest-*.ts` file and marks new texts as unfinished.
2. Translate them in Qt Linguist or a text editor.
3. Run `python3 -m unittest discover -s tests`. It checks that every catalogue is complete and keeps the placeholders.

To add a language, also add its code and native name to `src/language.h`, and its code to `LANGUAGES` in `tools/webnestctl`, to `translations/translations.qrc`, to `RELEASE-FILES.txt` and to this page.

## Limits

The translations were machine-assisted. Wording, text fitting, glyph availability and right-to-left layout need review by native speakers and on devices; corrections are welcome. Native Sailfish components, messages from the Gecko engine and website content follow their own language settings.
