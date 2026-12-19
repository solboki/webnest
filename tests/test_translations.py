"""Translation catalogues: same languages everywhere, complete, placeholders kept."""
from pathlib import Path
import re
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
CODES = ('ar eu bn bg ca zh-Hans zh-Hant zh-HK yue hr cs da nl et fi fr gl de el he hi hu id it ja ko '
         'lv lt ms nb fa pl pt ro ru sr sk sl es sw sv th tr uk ur vi').split()


def catalogue(code):
    root = ET.parse(str(ROOT / f'translations/harbour-webnest-{code}.ts')).getroot()
    return {(c.findtext('name'), m.findtext('source')): m.find('translation')
            for c in root.iter('context') for m in c.iter('message')}


class TranslationTests(unittest.TestCase):
    def test_language_lists_agree(self):
        self.assertEqual(len(CODES), 46)
        files = {p.name[len('harbour-webnest-'):-3] for p in (ROOT / 'translations').glob('*.ts')}
        self.assertEqual(files, set(CODES))
        header = (ROOT / 'src/language.h').read_text()
        listed = header.split('interfaceLanguages =', 1)[1].split(';', 1)[0]
        self.assertEqual(' '.join(re.findall(r'"([^"]*)"', listed)).split(), CODES)
        qrc = (ROOT / 'translations/translations.qrc').read_text()
        self.assertEqual(sorted(re.findall(r'<file>harbour-webnest-([\w-]+)\.qm</file>', qrc)), sorted(CODES))
        released = (ROOT / 'RELEASE-FILES.txt').read_text().split()
        documented = re.findall(r'^\| ([\w-]+) \| [^|]+ \| \d+ \|$', (ROOT / 'docs/LANGUAGES.md').read_text(), re.M)
        self.assertEqual(documented, CODES)
        for code in CODES:
            self.assertIn(f'translations/harbour-webnest-{code}.ts', released)
        # The selector: one native name per language, and the registrar
        # accepts the same codes.
        names = header.split('interfaceLanguageNames[] = {', 1)[1].split('};', 1)[0]
        self.assertEqual(len(re.findall(r'"[^"]+"', names)), len(CODES))
        tool = (ROOT / 'tools/webnestctl').read_text().split('LANGUAGES = ', 1)[1].split('.split())', 1)[0]
        self.assertEqual(' '.join(re.findall(r"'([^']*)'", tool)).split(), ['system', 'en'] + CODES)

    def test_catalogues_are_complete(self):
        keys = set(catalogue('fr'))
        for code in CODES:
            with self.subTest(code=code):
                messages = catalogue(code)
                self.assertEqual(set(messages), keys)
                for (context, source), node in messages.items():
                    text = node.text or ''
                    self.assertNotIn('type', node.attrib, source)
                    self.assertTrue(text.strip(), source)
                    self.assertEqual(sorted(re.findall(r'%\d(?!\d)', text)), sorted(re.findall(r'%\d(?!\d)', source)), source)
                    # A value follows or precedes these fragments.
                    self.assertEqual(text.endswith(' '), source.endswith(' '), source)
                    self.assertEqual(text.startswith(' '), source.startswith(' '), source)

    def test_used_texts_are_in_the_catalogues(self):
        keys = set(catalogue('fr'))
        used = set()
        for path in (ROOT / 'qml').glob('*.qml'):
            used.update(re.findall(r'qsTranslate\("(\w+)", "((?:[^"\\]|\\.)*)"\)', path.read_text()))
        used.update(re.findall(r'(?:QT_TRANSLATE_NOOP|translate)\("(\w+)",\s*"((?:[^"\\]|\\.)*)"\)',
                               (ROOT / 'src/main.cpp').read_text() + (ROOT / 'src/registrartext.h').read_text()))
        self.assertGreater(len(used), 200)
        self.assertFalse(used - keys)


if __name__ == '__main__':
    unittest.main()
