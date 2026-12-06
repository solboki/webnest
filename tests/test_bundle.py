import hashlib
import importlib.util
from pathlib import Path
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('assemble_bundle', ROOT/'tools/assemble_bundle.py')
b=importlib.util.module_from_spec(spec)
spec.loader.exec_module(b)

class BundleTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name)
        self.engine=self.root/'engine'; self.engine.mkdir()
        self.manifest=self.root/'approved.sha256'
        self.app=self.root/'harbour-webnest-0.3.1-1.aarch64.rpm'
        self.app.write_bytes(b'test app')
        self.out=self.root/'kit.zip'
        self.rows=[('harbour-webnest', b.VERSION, '1', b.ARCH)]
        manifest=[]
        for name, version in b.FLOORS.items():
            if name=='xulrunner-qt5-next153': version=b.CURRENT_ESR
            filename=f'{name}-{version}-1.{b.ARCH}.rpm'
            payload=filename.encode()
            (self.engine/filename).write_bytes(payload)
            manifest.append(hashlib.sha256(payload).hexdigest()+'  '+filename)
            self.rows.append((name,version,'1',b.ARCH))
        self.manifest.write_text('\n'.join(manifest)+'\n')

    def assemble(self, older=False):
        b.assemble(self.app,self.engine,self.manifest,self.out,older,lambda d,p:self.rows)

    def test_complete_kit(self):
        self.assemble()
        with zipfile.ZipFile(self.out) as z:
            self.assertEqual(len([n for n in z.namelist() if n.endswith('.rpm')]),7)
            self.assertIsNone(z.testzip())
            for line in z.read('SHA256SUMS').decode().splitlines():
                digest,name=line.split('  ')
                self.assertEqual(digest,hashlib.sha256(z.read(name)).hexdigest())
        with self.assertRaises(ValueError): self.assemble()

    def test_tampered_dependency(self):
        next(self.engine.iterdir()).write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError,'checksum mismatch'): self.assemble()
        self.assertFalse(self.out.exists())

    def test_wrong_arch_or_duplicate_rejected(self):
        self.rows[-1]=(*self.rows[-1][:3],'armv7hl')
        with self.assertRaises(ValueError): self.assemble()
        self.rows[-1]=self.rows[-2]
        with self.assertRaises(ValueError): self.assemble()

    def test_older_engine_explicit_private_opt_in(self):
        self.rows=[(n,'153.2.0' if n=='xulrunner-qt5-next153' else v,r,a) for n,v,r,a in self.rows]
        with self.assertRaisesRegex(ValueError,'predates'): self.assemble()
        self.assemble(True)
        with zipfile.ZipFile(self.out) as z: self.assertIn(b'WARNING: older engine',z.read('README.txt'))

    def test_manifest_traversal_rejected(self):
        with self.assertRaises(ValueError): b.approved_files('0'*64+'  ../foo.rpm')

    def test_spec_covers_dependencies(self):
        spec=(ROOT/'rpm/harbour-webnest.spec').read_text()
        for name,version in b.FLOORS.items(): self.assertIn(f'Requires: {name} >= {version}\n',spec)
        self.assertIn(f'Version: {b.VERSION}\n',spec)
        self.assertNotIn('Requires: sailfish-browser-next153',spec)
