# Interface languages

WebNest follows the system language, unless another one is chosen with the **Interface language** button of the manager. The manager changes language at once; each web app uses the choice the next time it is opened. British English is the source language and the fallback; Portuguese (`pt`) is European Portuguese. The 47 locale codes are those of DeejayFish and AtlasFish.

| Code | Language | Translated texts |
| --- | --- | ---: |
| en | English | Source language |
| ar | العربية | 276 |
| eu | Euskara | 276 |
| bn | বাংলা | 276 |
| bg | Български | 276 |
| ca | Català | 276 |
| zh-Hans | 普通话（简体） | 276 |
| zh-Hant | 國語（繁體・台灣） | 276 |
| zh-HK | 中文（繁體・香港） | 276 |
| yue | 粵語 | 276 |
| hr | Hrvatski | 276 |
| cs | Čeština | 276 |
| da | Dansk | 276 |
| nl | Nederlands | 276 |
| et | Eesti | 276 |
| fi | Suomi | 276 |
| fr | Français | 276 |
| gl | Galego | 276 |
| de | Deutsch | 276 |
| el | Ελληνικά | 276 |
| he | עברית | 276 |
| hi | हिन्दी | 276 |
| hu | Magyar | 276 |
| id | Bahasa Indonesia | 276 |
| it | Italiano | 276 |
| ja | 日本語 | 276 |
| ko | 한국어 | 276 |
| lv | Latviešu | 276 |
| lt | Lietuvių | 276 |
| ms | Bahasa Melayu | 276 |
| nb | Norsk bokmål | 276 |
| fa | فارسی | 276 |
| pl | Polski | 276 |
| pt | Português | 276 |
| ro | Română | 276 |
| ru | Русский | 276 |
| sr | Српски | 276 |
| sk | Slovenčina | 276 |
| sl | Slovenščina | 276 |
| es | Español | 276 |
| sw | Kiswahili | 276 |
| sv | Svenska | 276 |
| th | ไทย | 276 |
| tr | Türkçe | 276 |
| uk | Українська | 276 |
| ur | اردو | 276 |
| vi | Tiếng Việt | 276 |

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
