# Interface languages

WebNest follows the system language. British English is the source language and the fallback; Portuguese (`pt`) is European Portuguese. The 47 locale codes are those of DeejayFish and AtlasFish.

| Code | Language | Translated texts |
| --- | --- | ---: |
| en | English | Source language |
| ar | العربية | 269 |
| eu | Euskara | 269 |
| bn | বাংলা | 269 |
| bg | Български | 269 |
| ca | Català | 269 |
| zh-Hans | 普通话（简体） | 269 |
| zh-Hant | 國語（繁體・台灣） | 269 |
| zh-HK | 中文（繁體・香港） | 269 |
| yue | 粵語 | 269 |
| hr | Hrvatski | 269 |
| cs | Čeština | 269 |
| da | Dansk | 269 |
| nl | Nederlands | 269 |
| et | Eesti | 269 |
| fi | Suomi | 269 |
| fr | Français | 269 |
| gl | Galego | 269 |
| de | Deutsch | 269 |
| el | Ελληνικά | 269 |
| he | עברית | 269 |
| hi | हिन्दी | 269 |
| hu | Magyar | 269 |
| id | Bahasa Indonesia | 269 |
| it | Italiano | 269 |
| ja | 日本語 | 269 |
| ko | 한국어 | 269 |
| lv | Latviešu | 269 |
| lt | Lietuvių | 269 |
| ms | Bahasa Melayu | 269 |
| nb | Norsk bokmål | 269 |
| fa | فارسی | 269 |
| pl | Polski | 269 |
| pt | Português | 269 |
| ro | Română | 269 |
| ru | Русский | 269 |
| sr | Српски | 269 |
| sk | Slovenčina | 269 |
| sl | Slovenščina | 269 |
| es | Español | 269 |
| sw | Kiswahili | 269 |
| sv | Svenska | 269 |
| th | ไทย | 269 |
| tr | Türkçe | 269 |
| uk | Українська | 269 |
| ur | اردو | 269 |
| vi | Tiếng Việt | 269 |

## How it works

- QML texts use `qsTranslate()` with the fixed contexts `Manager`, `Browser` and `Runtime`, because the QML files are installed under other names. C++ texts use the `WebNest` context.
- The registrar replies in English. The manager translates the replies listed in [`src/registrartext.h`](../src/registrartext.h) and shows any other reply unchanged.
- [`src/language.h`](../src/language.h) chooses the translation for the system locale.
- The compiled catalogues are embedded in the executable, because each generated app runs a copy of it in its own sandbox.

## Updating the texts

1. Run `lupdate -locations none harbour-webnest.pro`. It updates every `translations/harbour-webnest-*.ts` file and marks new texts as unfinished.
2. Translate them in Qt Linguist or a text editor.
3. Run `python3 -m unittest discover -s tests`. It checks that every catalogue is complete and keeps the placeholders.

To add a language, also add its code to `src/language.h`, `translations/translations.qrc`, `RELEASE-FILES.txt` and this page.

## Limits

The translations were machine-assisted. Wording, text fitting, glyph availability and right-to-left layout need review by native speakers and on devices; corrections are welcome. Native Sailfish components, messages from the Gecko engine and website content follow their own language settings.
