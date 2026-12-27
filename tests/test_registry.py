import importlib.machinery
import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import os
import json

src = Path(__file__).resolve().parents[1]
loader = importlib.machinery.SourceFileLoader('webnestctl', str(src / 'tools/webnestctl'))
spec = importlib.util.spec_from_loader(loader.name, loader)
w = importlib.util.module_from_spec(spec)
loader.exec_module(w)


class RegistryTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name).resolve()
        self.reg = w.Registry(self.root)
        for p in (self.reg.bin, self.reg.reg, self.reg.payload, self.reg.profiles, self.reg.share / 'applications'):
            p.mkdir(parents=True, exist_ok=True)
        (self.reg.bin/'harbour-webnest').write_bytes(b'fake binary')
        for fname, source in [('runtime.profile','permissions/runtime.profile'),('Runtime.qml','qml/Runtime.qml'),('Browser.qml','qml/Browser.qml'),('ExternalLinks.js','qml/ExternalLinks.js'),('AdBlock.js','qml/AdBlock.js')]:
            (self.reg.payload/fname).write_bytes((src/source).read_bytes())

    def test_two_unique_identities_and_exact_permissions(self):
        a=self.reg.create('The Arts Desk','https://theartsdesk.com/')
        b=self.reg.create('Bachtrack','https://bachtrack.com/',True)
        self.assertNotEqual(a['id'],b['id'])
        self.assertEqual(len(self.reg.records()),2)
        for item in (a,b):
            exe, base, binary, profile, desktop, record=self.reg.paths(item['id'])
            self.assertEqual(json.loads((base/'site.json').read_text()),item)
            self.assertEqual(binary.read_bytes(),b'fake binary')
            self.assertEqual(profile.read_bytes(),(src/'permissions/runtime.profile').read_bytes())
            text=desktop.read_text()
            self.assertIn('Exec='+exe+'\n',text)
            self.assertIn('ApplicationName='+item['id']+'\n',text)
            self.assertTrue(text.endswith('Permissions=Internet\n'))
            self.assertFalse(binary.is_symlink())
            self.assertEqual(binary.stat().st_mode & 0o777,0o755)
        self.reg.remove(a['id'])
        self.assertEqual(self.reg.records(),[b])
        self.assertTrue(all(not p.exists() for p in self.reg.paths(a['id'])[1:]))

    def test_optional_permissions_are_scoped_and_reversible(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.net/')
        opts=dict(w.OPTIONS_DEFAULTS, allowDownloads=True, allowPictures=True, allowCamera=True, allowMicrophone=True, frameRate=72,pageZoom=120,textZoom=110)
        a2=self.reg.configure(a['id'],a['name'],False,False,False,True,False,opts)
        self.assertEqual(a2['id'],a['id']); self.assertEqual(a2['url'],a['url'])
        _,base,_,profile,desktop,record=self.reg.paths(a['id'])
        self.assertEqual(json.loads(record.read_text()),a2)
        self.assertEqual(json.loads((base/'site.json').read_text()),a2)
        self.assertEqual(w.permissions_for(a2),['Internet','Downloads','Pictures','Microphone','Camera'])
        self.assertIn('Permissions=Internet;Downloads;Pictures;Microphone;Camera\n',desktop.read_text())
        self.assertIn(b'org.nemo.transferengine',profile.read_bytes())
        self.assertNotIn(b'/Desktop',profile.read_bytes())
        self.assertNotIn(b'org.webnest.Registrar1',profile.read_bytes())
        self.assertEqual(w.permissions_for(self.reg.lookup(b['id'])),['Internet'])
        self.reg.refresh()
        self.assertEqual(self.reg.lookup(a['id']),a2)
        self.reg.configure(a['id'],a['name'],False,False,False,True,False,dict(w.OPTIONS_DEFAULTS))
        self.assertTrue(desktop.read_text().endswith('Permissions=Internet\n'))
        self.assertEqual(profile.read_bytes(),(src/'permissions/runtime.profile').read_bytes())
        self.assertEqual(self.reg.lookup(b['id']),b)

    def test_options_validation_and_no_injected_permissions(self):
        self.assertEqual(w.parse_options(json.dumps(w.OPTIONS_DEFAULTS)),w.OPTIONS_DEFAULTS)
        for updates in ({'allowDownloads':'true'},{'allowCamera':1},{'allowRoot':True},{'frameRate':0},{'frameRate':241},{'frameRate':True},{'pageZoom':49},{'textZoom':201},{'textZoom':100.5},{'allowPictures':'Pictures;Contacts'},{'hideToolbar':'yes'},{'colorScheme':'blue'}):
            with self.subTest(updates=updates),self.assertRaises(ValueError):
                w.parse_options(json.dumps(dict(w.OPTIONS_DEFAULTS,**updates)))
        for raw in ('[]','null','{}','invalid','x'*2049):
            with self.subTest(raw=raw),self.assertRaises(ValueError): w.parse_options(raw)

    def test_picker_compatibility_is_opt_in_and_needs_file_access(self):
        self.assertFalse(w.OPTIONS_DEFAULTS['pickerCompatibility'])
        for options in ({'pickerCompatibility':True}, {'pickerCompatibility':True,'allowMediaIndex':True}, {'pickerCompatibility':True,'allowCamera':True}, {'pickerCompatibility':'true'}, {'pickerCompatibility':1}):
            with self.subTest(options=options), self.assertRaises(ValueError):
                w.parse_options(json.dumps(dict(w.OPTIONS_DEFAULTS,**options)))
        for grant in w.FILE_GRANTS:
            opts=dict(w.OPTIONS_DEFAULTS,**{grant:True,'pickerCompatibility':True})
            self.assertEqual(w.parse_options(json.dumps(opts)),opts)

    def test_picker_compatibility_is_scoped_and_reversible(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.net/')
        normal=dict(w.OPTIONS_DEFAULTS,allowPictures=True)
        initial=self.reg.configure(a['id'],a['name'],True,False,False,True,False,normal)
        _,base,_,profile,desktop,record=self.reg.paths(a['id'])
        previous=(profile.read_bytes(),desktop.read_bytes())
        updated=self.reg.configure(a['id'],a['name'],True,False,False,True,False,dict(normal,pickerCompatibility=True))
        self.assertTrue(updated['pickerCompatibility'])
        self.assertEqual(previous,(profile.read_bytes(),desktop.read_bytes()))
        self.assertEqual(json.loads((base/'site.json').read_text()),updated)
        self.assertEqual(w.permissions_for(updated),w.permissions_for(initial))
        self.reg.refresh()
        self.assertEqual(self.reg.lookup(a['id']),updated)
        self.assertEqual(self.reg.lookup(b['id']),b)
        self.assertFalse(b.get('pickerCompatibility',False))
        with self.assertRaises(ValueError):
            self.reg.configure(a['id'],a['name'],True,False,False,True,False,dict(w.OPTIONS_DEFAULTS,pickerCompatibility=True))
        self.assertEqual(self.reg.lookup(a['id']),updated)
        revoked=self.reg.configure(a['id'],a['name'],True,False,False,True,False,dict(w.OPTIONS_DEFAULTS))
        self.assertFalse(revoked['pickerCompatibility'])
        self.assertEqual(w.permissions_for(revoked),['Internet'])
        self.assertEqual(self.reg.lookup(b['id']),b)

    def test_external_navigation_option_scoped_and_reversible(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.net/')
        self.assertFalse(w.OPTIONS_DEFAULTS['allowExternalNavigation'])
        self.assertFalse(a.get('allowExternalNavigation',False))
        _,base,_,profile,desktop,record=self.reg.paths(a['id'])
        before=(profile.read_bytes(),desktop.read_bytes())
        for bad in ('true',1,0,None,[],{}):
            with self.subTest(bad=bad),self.assertRaises(ValueError):
                w.parse_options(json.dumps(dict(w.OPTIONS_DEFAULTS,allowExternalNavigation=bad)))
        updated=self.reg.configure(a['id'],a['name'],False,False,False,True,False,dict(w.OPTIONS_DEFAULTS,allowExternalNavigation=True))
        self.assertTrue(updated['allowExternalNavigation'])
        self.assertEqual(w.permissions_for(a),w.permissions_for(updated))
        self.assertEqual(before,(profile.read_bytes(),desktop.read_bytes()))
        self.assertEqual(json.loads((base/'site.json').read_text()),updated)
        self.assertEqual(self.reg.lookup(b['id']),b)
        # Simulate upgrading a 0.2.9 runtime with the old diagnostic script.
        # The keyboard context hook of the 0.3.1 test builds is retired too.
        for name in w.RETIRED_SCRIPTS:
            (base/'qml'/name).write_text('// retired script')
        self.reg.refresh()
        for name in w.RETIRED_SCRIPTS:
            self.assertFalse((base/'qml'/name).exists())
        (base/'qml/InputContext.js').write_text('// left before removal')
        self.assertEqual(self.reg.lookup(a['id']),updated)
        revoked=self.reg.configure(a['id'],a['name'],False,False,False,True,False,dict(w.OPTIONS_DEFAULTS))
        self.assertFalse(revoked['allowExternalNavigation'])
        self.assertEqual(self.reg.lookup(b['id']),b)
        self.reg.remove(a['id'])
        self.assertFalse(base.exists())

    def test_media_index_and_cover_are_opt_in_and_scoped(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.net/')
        opts=dict(w.OPTIONS_DEFAULTS,allowMediaIndex=True,allowPictures=True,coverMode='preview')
        updated=self.reg.configure(a['id'],a['name'],False,False,False,True,False,opts)
        self.assertEqual(w.permissions_for(updated),['Internet','Pictures','MediaIndexing'])
        self.assertEqual(w.permissions_for(b),['Internet'])
        self.assertEqual(updated['coverMode'],'preview')
        self.assertEqual(self.reg.lookup(b['id']),b)
        for bad in ('unknown',None,1,[]):
            with self.assertRaises(ValueError): w.parse_options(json.dumps(dict(w.OPTIONS_DEFAULTS,coverMode=bad)))
        updated=self.reg.configure(a['id'],a['name'],False,False,False,True,False,dict(w.OPTIONS_DEFAULTS))
        self.assertEqual(w.permissions_for(updated),['Internet'])
        self.assertEqual(updated['coverMode'],'private')

    def test_cover_icon_refresh_and_removal(self):
        a=self.reg.create('One','https://example.org/')
        _,base,_,_,_,_=self.reg.paths(a['id'])
        cover=base/'cover-icon.png'
        self.assertEqual(cover.read_bytes(),(self.reg.reg/w.icon_filename(a)).read_bytes())
        cover.unlink() # old registration did not have a cover icon
        self.reg.refresh()
        self.assertEqual(cover.read_bytes(),(self.reg.reg/w.icon_filename(a)).read_bytes())
        b=self.reg.set_icon(a['id'],bytes([12,34,56,255])*(172*172))
        self.assertEqual(cover.read_bytes(),(self.reg.reg/w.icon_filename(b)).read_bytes())
        self.reg.remove(a['id'])
        self.assertFalse(base.exists())

    def test_permission_change_rolls_back_on_io_failure(self):
        a=self.reg.create('One','https://example.org/')
        _,base,_,profile,desktop,record=self.reg.paths(a['id'])
        files=[base/'site.json',profile,desktop,record]; before=[p.read_bytes() for p in files]
        original=w.atomic_replace; failed=[False]
        def fail_once(path,data,mode):
            if path==desktop and not failed[0]: failed[0]=True; raise OSError('synthetic failure')
            return original(path,data,mode)
        with patch.object(w,'atomic_replace',side_effect=fail_once),self.assertRaises(OSError):
            self.reg.configure(a['id'],a['name'],False,False,False,True,False,dict(w.OPTIONS_DEFAULTS,allowDownloads=True))
        self.assertEqual([p.read_bytes() for p in files],before)
        self.assertEqual(self.reg.lookup(a['id']),a)

    def test_reject_invalid_input(self):
        for n,u in [('x\nPermissions=Camera','https://example.org/'),('x\\y','https://example.org/'),('x','http://example.org'),('x','file:///etc/passwd'),('x','https://a:b@example.org'),('x','https://example.org/?token=private'),('x','https://example.org/#private'),('x','https://example.org:1234'),('x','https://example.org/\nExec=bad')]:
            with self.subTest(n=n,u=u), self.assertRaises(ValueError): self.reg.create(n,u)
        self.assertEqual(self.reg.records(),[])
        with self.assertRaises(ValueError): self.reg.remove('../../passwd')

    def test_token_safe_and_strict(self):
        name="Sight & Sound; 'cinema'"
        token=w.make_token(name,'https://example.org/',True)
        self.assertRegex(token,r'^[A-Za-z0-9_-]+$')
        self.assertEqual(w.parse_token(token),{'name':name,'url':'https://example.org/','javascript':True})
        for bad in (';touch x','a/b','a'*4097,'a'):
            with self.assertRaises(ValueError): w.parse_token(bad)
        import base64
        token=base64.urlsafe_b64encode(b'{"name":"x","url":"https://example.org/","javascript":true,"permissions":"Camera"}').decode().rstrip('=')
        with self.assertRaises(ValueError): w.parse_token(token)

    def test_atomic_new_refuses_existing_and_symlink(self):
        p=self.reg.reg/'test'; p.write_bytes(b'unchanged')
        with self.assertRaises(FileExistsError): w.atomic_new(p,b'new',0o600)
        link=self.reg.reg/'link'; link.symlink_to(p)
        with self.assertRaises(FileExistsError): w.atomic_new(link,b'new',0o600)
        self.assertEqual(p.read_bytes(),b'unchanged')

    def test_rollback_before_launcher_publication(self):
        original=w.atomic_new
        def fail_desktop(path,data,mode):
            if path.suffix=='.desktop': raise OSError('synthetic failure')
            return original(path,data,mode)
        with patch.object(w,'atomic_new',side_effect=fail_desktop):
            with self.assertRaises(OSError): self.reg.create('Test','https://example.org/')
        self.assertEqual(self.reg.records(),[])
        self.assertEqual(list(self.reg.bin.glob('harbour-webnest-w*')),[])
        self.assertEqual(list(self.reg.profiles.glob('harbour-webnest-w*')),[])
        self.assertEqual(list(self.reg.share.glob('harbour-webnest-w*')),[])

    def test_fixtures(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.com/')
        home=self.root/'home/defaultuser'; home.mkdir(parents=True)
        for d in w.USER_DIRS: (home/d).mkdir(parents=True,exist_ok=True)
        with patch.object(w.Path,'home',return_value=home):
            w.prepare_tests(self.reg,'prepare-tests')
            w.prepare_tests(self.reg,'status-tests')
        p=home/'.local/share/org.webnest'/a['id']/'test-peers-011.json'
        self.assertIn(b['id'],json.loads(p.read_text())['peers'])

    def test_single_app_no_second_registration_needed(self):
        a=self.reg.create('One','https://example.org/')
        home=self.root/'home/defaultuser'; home.mkdir(parents=True)
        (home/'Documents').mkdir()
        with patch.object(w.Path,'home',return_value=home):
            w.prepare_tests(self.reg,'prepare-tests')
            w.prepare_tests(self.reg,'status-tests')
        manifest=json.loads((home/'.local/share/org.webnest'/a['id']/'test-peers-011.json').read_text())
        self.assertEqual(set(manifest['peers']),{'Manager','IsolationControl'})
        self.assertEqual(set(manifest['protectedDirs']),{'Documents',''})
        self.assertFalse((home/'Pictures').exists())
        for part in w.ROOTS:
            self.assertTrue((home/part/'org.webnest/IsolationControl'/w.MARKER_NAME).is_file())

    def test_worker_failure_rolls_back_before_publication(self):
        def failing_worker(ident):
            self.assertEqual(len(self.reg.records()),1)
            self.assertFalse(list((self.reg.share/'applications').glob('harbour-webnest-w*.desktop')))
            raise ValueError('synthetic fixture worker failure')
        with self.assertRaises(ValueError):
            self.reg.create('One','https://example.org/',before_publish=failing_worker)
        self.assertEqual(self.reg.records(),[])
        self.assertEqual(list(self.reg.bin.glob('harbour-webnest-w*')),[])

    def test_interface_language_reaches_every_app(self):
        a=self.reg.create('First','https://example.org/')
        base=self.reg.paths(a['id'])[1]
        self.assertEqual(self.reg.language(),'system')
        self.assertEqual((base/'language').read_bytes(),b'system\n')
        self.reg.set_language('pt')
        self.assertEqual((self.reg.reg/'language').read_bytes(),b'pt\n')
        self.assertEqual((base/'language').read_bytes(),b'pt\n')
        self.assertEqual((base/'language').stat().st_mode & 0o777,0o644)
        # A later app, and an app whose copy is missing, get the same choice.
        b=self.reg.create('Second','https://example.com/')
        other=self.reg.paths(b['id'])[1]
        self.assertEqual((other/'language').read_bytes(),b'pt\n')
        (base/'language').unlink()
        self.reg.refresh()
        self.assertEqual((base/'language').read_bytes(),b'pt\n')
        self.reg.set_language('en')
        self.reg.set_language('zh-Hant')
        self.assertEqual((other/'language').read_bytes(),b'zh-Hant\n')
        self.reg.set_language('system')
        self.assertEqual(self.reg.language(),'system')
        self.assertEqual(sorted(r['id'] for r in self.reg.records()),sorted([a['id'],b['id']]))
        self.reg.remove(a['id'])
        self.assertFalse(base.exists())

    def test_interface_language_rejects_unknown_values(self):
        a=self.reg.create('First','https://example.org/')
        base=self.reg.paths(a['id'])[1]
        self.reg.set_language('fr')
        for bad in ('', 'xx', 'FR', 'fr\n', '../fr', 'pt_BR', 'fr'*9, None, 3):
            with self.assertRaises(ValueError): self.reg.set_language(bad)
        self.assertEqual(self.reg.language(),'fr')
        # Unreadable or unexpected content means the system language.
        (self.reg.reg/'language').write_bytes(b'xx\n')
        self.assertEqual(self.reg.language(),'system')
        (self.reg.reg/'language').write_bytes(b'x'*40)
        self.assertEqual(self.reg.language(),'system')
        (base/'language').unlink(); (base/'language').symlink_to('/etc/passwd')
        with self.assertRaises(ValueError): self.reg.set_language('de')

    def test_advert_blocking_option_and_script(self):
        self.assertFalse(w.OPTIONS_DEFAULTS['blockAds'])
        a=self.reg.create('First','https://example.org/')
        script=self.reg.paths(a['id'])[1]/'qml/AdBlock.js'
        self.assertEqual(script.read_bytes(),(src/'qml/AdBlock.js').read_bytes())
        updated=self.reg.configure(a['id'],a['name'],True,False,False,True,False,dict(w.OPTIONS_DEFAULTS,blockAds=True))
        self.assertTrue(updated['blockAds'])
        for bad in ('true',1,None):
            with self.assertRaises(ValueError): w.validate_options({'blockAds':bad})
        # An app made by an earlier version gets the script at the next repair.
        script.unlink()
        self.reg.refresh()
        self.assertEqual(script.read_bytes(),(src/'qml/AdBlock.js').read_bytes())
        self.reg.remove(a['id'])
        self.assertFalse(script.parent.exists())

    def test_refresh_preserves_identity_and_user_profile(self):
        a=self.reg.create('Old','https://example.org/',True)
        exe,base,binary,profile,desktop,record=self.reg.paths(a['id'])
        saved_desktop=desktop.read_bytes()
        saved_record=record.read_bytes()
        home=self.root/'home/defaultuser'; home.mkdir(parents=True)
        cookie=home/'cookies.sqlite'; cookie.write_bytes(b'synthetic cookie file')
        (self.reg.bin/'harbour-webnest').write_bytes(b'new fake binary')
        self.reg.refresh()
        self.assertEqual(binary.read_bytes(),b'new fake binary')
        self.assertEqual(desktop.read_bytes(),saved_desktop)
        self.assertEqual(record.read_bytes(),saved_record)
        self.assertEqual(cookie.read_bytes(),b'synthetic cookie file')
        self.assertEqual(self.reg.records(),[a])

    def test_reject_symlink_generated_runtime(self):
        a=self.reg.create('One','https://example.org/')
        exe,base,binary,profile,desktop,record=self.reg.paths(a['id'])
        other=self.root/'other'; other.write_bytes(b'unchanged')
        binary.unlink(); binary.symlink_to(other)
        with self.assertRaises(ValueError): self.reg.refresh()
        self.assertEqual(other.read_bytes(),b'unchanged')

    def test_failed_fixture_does_not_overwrite_unrelated_file(self):
        a=self.reg.create('One','https://example.org/')
        home=self.root/'home/defaultuser'; home.mkdir(parents=True)
        folder=home/'Documents'; folder.mkdir()
        marker=folder/w.MARKER_NAME; marker.write_bytes(b'not a fixture')
        with patch.object(w.Path,'home',return_value=home):
            with self.assertRaises(ValueError): w.prepare_tests(self.reg,'prepare-tests')
        self.assertEqual(marker.read_bytes(),b'not a fixture')

    def test_monogram_and_png(self):
        import struct, zlib
        self.assertEqual(w.monogram('The Arts Desk','https://theartsdesk.com/'),'AD')
        self.assertEqual(w.monogram('Bachtrack','https://bachtrack.com/'),'B')
        self.assertEqual(w.monogram('École des Arts','https://example.org/'),'ED')
        self.assertEqual(w.monogram('电影','https://example.org/'),'EO')
        a=w.icon_png('The Arts Desk','https://theartsdesk.com/')
        b=w.icon_png('Bachtrack','https://bachtrack.com/')
        self.assertNotEqual(a,b)
        self.assertEqual(a,w.icon_png('The Arts Desk','https://theartsdesk.com/'))
        self.assertEqual(a[:8],b'\x89PNG\r\n\x1a\n')
        self.assertEqual(struct.unpack('>IIBBBBB',a[16:29]),(172,172,8,6,0,0,0))
        offset=8; compressed=b''
        while offset < len(a):
            n=struct.unpack('>I',a[offset:offset+4])[0]
            kind=a[offset+4:offset+8]; data=a[offset+8:offset+8+n]
            self.assertEqual(struct.unpack('>I',a[offset+8+n:offset+12+n])[0],zlib.crc32(kind+data)&0xffffffff)
            if kind==b'IDAT': compressed+=data
            offset+=12+n
        self.assertEqual(len(zlib.decompress(compressed)),172*(1+172*4))

    def test_icon_upgrade_legacy_launcher_and_remove(self):
        a=self.reg.create('The Arts Desk','https://theartsdesk.com/',True)
        exe,base,binary,profile,desktop,record=self.reg.paths(a['id'])
        icon=self.reg.reg/(a['id']+'.png')
        icon.unlink(); desktop.write_bytes(w.launcher_text(a,legacy=True))
        old_record=record.read_bytes(); old_profile=profile.read_bytes()
        self.reg.refresh()
        self.assertTrue(icon.is_file())
        self.assertEqual(desktop.read_bytes(),w.launcher_text(a))
        self.assertEqual(record.read_bytes(),old_record)
        self.assertEqual(profile.read_bytes(),old_profile)
        self.assertIn(('Icon=/usr/share/webnest-registry/'+a['id']+'.png\n').encode(),desktop.read_bytes())
        self.assertTrue(desktop.read_bytes().endswith(b'Permissions=Internet\n'))
        self.reg.refresh()
        self.reg.remove(a['id']); self.assertFalse(icon.exists())

    def test_refresh_refuses_icon_symlink_and_unexpected_launcher(self):
        a=self.reg.create('One','https://example.org/')
        exe,base,binary,profile,desktop,record=self.reg.paths(a['id'])
        icon=self.reg.reg/(a['id']+'.png'); other=self.root/'other'
        other.write_bytes(b'untouched'); icon.unlink(); icon.symlink_to(other)
        with self.assertRaises(ValueError): self.reg.refresh()
        self.assertEqual(other.read_bytes(),b'untouched')
        icon.unlink(); desktop.write_bytes(b'unexpected launcher')
        with self.assertRaises(ValueError): self.reg.refresh()
        self.assertEqual(desktop.read_bytes(),b'unexpected launcher')

    def test_configuration_keeps_identity_url_and_permissions(self):
        a=self.reg.create('Original','https://example.org/',False)
        exe,base,binary,profile,desktop,record=self.reg.paths(a['id'])
        original_profile=profile.read_bytes()
        original_icon=self.reg.reg/w.icon_filename(a)
        b=self.reg.configure(a['id'],'New title',True,True,True,False,True)
        self.assertEqual(b['id'],a['id']); self.assertEqual(b['url'],a['url'])
        self.assertTrue(b['javascript']); self.assertTrue(b['blockAllCookies'])
        self.assertTrue(b['trackingProtection']); self.assertFalse(b['notchCrop']); self.assertTrue(b['immersive'])
        self.assertEqual(json.loads((base/'site.json').read_text()),b)
        self.assertEqual(json.loads(record.read_text()),b)
        self.assertEqual(profile.read_bytes(),original_profile)
        self.assertIn(b'Permissions=Internet\n',desktop.read_bytes())
        self.assertIn(b'Name=New title\n',desktop.read_bytes())
        self.assertFalse(original_icon.exists()); self.assertTrue((self.reg.reg/w.icon_filename(b)).is_file())
        self.reg.refresh(); self.assertEqual(self.reg.records(),[b])

    def test_bounded_raw_website_icon_and_reset(self):
        a=self.reg.create('Test','https://example.org/')
        for payload in (b'bad',b'x'*(172*172*4+1)):
            with self.assertRaises(ValueError): self.reg.set_icon(a['id'],payload)
        self.assertEqual(self.reg.records(),[a])
        b=self.reg.set_icon(a['id'],b'\x10\x20\x30\xff'*(172*172))
        self.assertTrue(b['websiteIcon']); self.assertEqual(b['iconRevision'],1)
        self.assertEqual((self.reg.reg/w.icon_filename(b)).read_bytes(),w.raster_png(b'\x10\x20\x30\xff'*(172*172)))
        desktop=self.reg.paths(a['id'])[4]
        self.assertIn(w.icon_filename(b).encode(),desktop.read_bytes())
        c=self.reg.set_icon(a['id'],b'')
        self.assertFalse(c['websiteIcon']); self.assertEqual(c['iconRevision'],2)
        self.assertFalse((self.reg.reg/w.icon_filename(b)).exists())
        self.reg.refresh(); self.reg.remove(c['id']); self.assertFalse((self.reg.reg/w.icon_filename(c)).exists())

    def test_profile_migration_preserves_cookie_and_other_apps(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.com/')
        home=self.root/'home/defaultuser'; home.mkdir(parents=True)
        old=home/'.cache/org.webnest'/a['id']/'.mozilla'
        peer=home/'.cache/org.webnest'/b['id']/'.mozilla'
        for p in (old,peer): p.mkdir(parents=True); (p/'cookies.sqlite').write_bytes(b'synthetic cookie')
        w.migrate_private(home,a['id'])
        new=home/'.local/share/org.webnest'/a['id']/'engine-cache/org.webnest'/a['id']/'.mozilla'
        self.assertFalse(old.exists()); self.assertEqual((new/'cookies.sqlite').read_bytes(),b'synthetic cookie')
        self.assertTrue((peer/'cookies.sqlite').exists())
        w.migrate_private(home,a['id'])
        self.assertTrue((new/'cookies.sqlite').exists())
        old.mkdir(parents=True); (old/'cookies.sqlite').write_bytes(b'other cookie')
        with self.assertRaises(ValueError): w.migrate_private(home,a['id'])
        self.assertEqual((old/'cookies.sqlite').read_bytes(),b'other cookie')
        self.assertEqual((new/'cookies.sqlite').read_bytes(),b'synthetic cookie')

    def test_profile_migration_failed_rename_preserves_old(self):
        a=self.reg.create('One','https://example.org/')
        home=self.root/'home/defaultuser'; home.mkdir(parents=True)
        old=home/'.cache/org.webnest'/a['id']/'.mozilla'; old.mkdir(parents=True)
        (old/'cookies.sqlite').write_bytes(b'cookie')
        with patch.object(w.os,'rename',side_effect=OSError('synthetic cross-device error')):
            with self.assertRaises(OSError): w.migrate_private(home,a['id'])
        self.assertEqual((old/'cookies.sqlite').read_bytes(),b'cookie')

    def test_clear_and_erase_only_selected_app(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.com/')
        home=self.root/'home/defaultuser'; home.mkdir(parents=True)
        with patch.object(w.Path,'home',return_value=home): w.prepare_tests(self.reg,'prepare-tests')
        for item in (a,b):
            old=home/'.cache/org.webnest'/item['id']/'.mozilla'; old.mkdir()
            (old/'cookies.sqlite').write_bytes(b'cookie'); w.migrate_private(home,item['id'])
        a_data=home/'.local/share/org.webnest'/a['id']; b_data=home/'.local/share/org.webnest'/b['id']
        w.erase_private(home,a['id'])
        self.assertFalse((a_data/'engine-cache').exists()); self.assertTrue((a_data/w.MARKER_NAME).exists())
        self.assertTrue((b_data/'engine-cache').exists())
        w.erase_private(home,a['id'],True)
        for root in w.ROOTS: self.assertFalse((home/root/'org.webnest'/a['id']).exists())
        self.assertTrue((b_data/'engine-cache').exists())
        self.assertTrue((home/w.MARKER_NAME).exists())

    def test_storage_operations_refuse_live_session_and_symlink(self):
        import fcntl
        a=self.reg.create('One','https://example.org/')
        home=self.root/'home/defaultuser'; home.mkdir(parents=True)
        config=home/'.config/org.webnest'/a['id']; config.mkdir(parents=True)
        lock=os.open(config/'.webnest-session.lock',os.O_CREAT|os.O_RDWR,0o600)
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        try:
            with self.assertRaises(ValueError): w.migrate_private(home,a['id'])
            with self.assertRaises(ValueError): w.erase_private(home,a['id'])
        finally: os.close(lock)
        outside=home/'unrelated'; outside.mkdir(); (outside/'data').write_bytes(b'safe')
        app=home/'.local/share/org.webnest'/a['id']; app.mkdir(parents=True)
        (app/'engine-cache').symlink_to(outside)
        with self.assertRaises(ValueError): w.erase_private(home,a['id'])
        self.assertEqual((outside/'data').read_bytes(),b'safe')

    def test_refresh_skips_open_apps(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.com/')
        (self.reg.bin/'harbour-webnest').write_bytes(b'upgrade')
        self.reg.refresh(skip={a['id']})
        self.assertEqual(self.reg.paths(a['id'])[2].read_bytes(),b'fake binary')
        self.assertEqual(self.reg.paths(b['id'])[2].read_bytes(),b'upgrade')

    def test_start_url_query_stays_private(self):
        url='https://www.emploi-territorial.fr/emploi-mobilite/?search-cat=A%2B'
        self.assertEqual(w.split_start_url(url),('https://www.emploi-territorial.fr/emploi-mobilite/',url))
        self.assertEqual(w.split_start_url('https://claude.ai'),('https://claude.ai','https://claude.ai'))
        self.assertEqual(w.split_start_url('https://example.org/a#top'),('https://example.org/a','https://example.org/a#top'))
        for bad in ('http://example.org/?a=1','https://user:pw@example.org/?a','https://example.org:8443/?a','https://example.org/? a','https://example.org/?a\\b','https://example.org/?'+'a'*2100):
            with self.subTest(bad=bad),self.assertRaises(ValueError): w.split_start_url(bad)
        stored=[]
        with patch.object(w,'run_owner_worker',lambda action='_prepare-owner',ident=None,data=None: stored.append((action,ident,data))):
            item=w.create_with_start(self.reg,'Emploi',url,True)
        _,base,_,_,desktop,record=self.reg.paths(item['id'])
        # Neither the system metadata nor the launcher contain the query.
        for path in (record,base/'site.json',desktop):
            self.assertNotIn('search-cat',path.read_text())
        self.assertEqual(item['url'],'https://www.emploi-territorial.fr/emploi-mobilite/')
        self.assertTrue(item['startQuery'])
        self.assertEqual(stored,[('_prepare-owner',None,None),('_start-owner',item['id'],url)])
        home=self.root/'home/defaultuser'
        w.store_start(home,item['id'],url,item['url'])
        private=home/'.local/share/org.webnest'/item['id']/w.START_FILE
        self.assertEqual(private.read_text(),url+'\n')
        self.assertEqual(private.stat().st_mode & 0o777,0o600)
        self.assertEqual(private.parent.stat().st_mode & 0o777,0o700)
        with self.assertRaises(ValueError): w.store_start(home,item['id'],'https://evil.example/?a',item['url'])
        self.assertEqual(private.read_text(),url+'\n')
        w.store_start(home,item['id'],item['url'],item['url'])
        self.assertFalse(private.exists())
        with patch.object(w,'run_owner_worker',lambda *a,**k: None):
            self.assertFalse(w.set_start(self.reg,item['id'],item['url']))
            self.assertNotIn('startQuery',self.reg.lookup(item['id']))
            self.assertTrue(w.set_start(self.reg,item['id'],'https://emploi-territorial.fr/?x=1'.replace('://','://www.')))
            self.assertTrue(self.reg.lookup(item['id'])['startQuery'])
            with self.assertRaises(ValueError): w.set_start(self.reg,item['id'],'https://example.org/?x=1')

    def test_letter_icon_is_launcher_drop(self):
        self.assertTrue(w.in_drop(1,1,172))          # square top-left corner
        self.assertFalse(w.in_drop(171,1,172))       # rounded top-right
        self.assertFalse(w.in_drop(1,171,172))       # rounded bottom-left
        self.assertFalse(w.in_drop(171,171,172))     # rounded bottom-right
        self.assertTrue(w.in_drop(86,171,172))

    def test_registrar_scope(self):
        import xml.etree.ElementTree as ET
        runtime=(src/'permissions/runtime.profile').read_text()
        manager=(src/'permissions/harbour-webnest.profile').read_text()
        self.assertNotIn('Registrar1',runtime)
        self.assertNotIn('registrar-key',runtime)
        self.assertEqual(sum('dbus-system.call org.webnest.Registrar1=' in l for l in manager.splitlines()),9)
        policy=ET.parse(src/'registrar/org.webnest.Registrar1.conf').getroot()
        methods={e.get('send_member') for e in policy.findall('.//allow') if e.get('send_destination')=='org.webnest.Registrar1'}
        self.assertEqual(methods,{'Add','Sync','Remove','Configure','SetIcon','ClearData','Erase','SetStartUrl','SetLanguage'})
        polkit=ET.parse(src/'registrar/org.webnest.manage-webapps.policy').getroot()
        self.assertEqual(polkit.find('.//allow_any').text,'no')
        self.assertEqual(polkit.find('.//allow_inactive').text,'no')
        self.assertEqual(polkit.find('.//allow_active').text,'yes')
        self.assertEqual(polkit.find('.//action').get('id'),'org.webnest.manage-webapps')
        registrar=(src/'registrar/registrar.py').read_text()
        self.assertIn('dbus.UInt32(0)',registrar)
        self.assertNotIn('dbus.UInt32(1)',registrar)


    def test_close_only_selected_app_and_remove(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.net/')
        marker=self.reg.paths(a['id'])[1]/w.STOP_FILE
        peer=self.reg.paths(b['id'])[1]/w.STOP_FILE
        def wait(ident):
            self.assertEqual(ident,a['id'])
            self.assertEqual(marker.read_bytes(),w.STOP_CONTENT)
            self.assertFalse(peer.exists())
        with patch.object(w,'wait_closed',side_effect=wait),patch.object(w,'run_owner_worker') as worker:
            w.remove_registered(self.reg,a['id'],erase=True)
        self.assertEqual(self.reg.records(),[b])
        self.assertFalse(marker.exists())
        self.assertEqual(worker.call_args_list[0].args,('_check-owner',a['id']))
        self.assertEqual(worker.call_args_list[1].args,('_erase-owner',a['id']))

    def test_timeout_preserves_registration_and_data(self):
        a=self.reg.create('One','https://example.org/')
        marker=self.reg.paths(a['id'])[1]/w.STOP_FILE
        with patch.object(w,'wait_closed',side_effect=ValueError('busy')),patch.object(w,'run_owner_worker') as worker:
            with self.assertRaises(ValueError): w.remove_registered(self.reg,a['id'],erase=True)
        worker.assert_not_called()
        self.assertFalse(marker.exists())
        self.assertEqual(self.reg.records(),[a])

    def test_unexpected_removal_file_is_not_deleted(self):
        a=self.reg.create('One','https://example.org/')
        base=self.reg.paths(a['id'])[1]
        (base/'unrelated').write_bytes(b'keep')
        with self.assertRaises(ValueError): w.remove_registered(self.reg,a['id'])
        self.assertEqual((base/'unrelated').read_bytes(),b'keep')
        self.assertEqual(self.reg.records(),[a])
        self.assertTrue(self.reg.paths(a['id'])[4].exists())

    def test_cleanup_generated_preserves_home_and_blocks_new_operations(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.net/')
        home=self.root/'home/defaultuser'; home.mkdir(parents=True)
        data=home/'cookie'; data.write_bytes(b'keep')
        with patch.object(w,'wait_closed'),patch.object(w,'run_owner_worker') as worker:
            with w.locked_registry(self.reg,maintenance=True): w.cleanup_generated(self.reg)
        self.assertEqual(self.reg.records(),[])
        self.assertEqual(data.read_bytes(),b'keep')
        self.assertEqual([c.args[0] for c in worker.call_args_list],['_check-owner','_check-owner'])
        self.assertTrue((self.reg.reg/w.UNINSTALL_FILE).exists())
        with self.assertRaises(ValueError):
            with w.locked_registry(self.reg): pass

    def test_cleanup_aborts_if_any_app_does_not_close(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.net/')
        with patch.object(w,'wait_closed',side_effect=ValueError('busy')),patch.object(w,'run_owner_worker'):
            with self.assertRaises(ValueError): w.cleanup_generated(self.reg)
        self.assertEqual({r['id'] for r in self.reg.records()},{a['id'],b['id']})
        self.assertFalse((self.reg.reg/w.UNINSTALL_FILE).exists())
        for item in (a,b): self.assertFalse((self.reg.paths(item['id'])[1]/w.STOP_FILE).exists())

    def test_session_check_refuses_locked_profile(self):
        a=self.reg.create('One','https://example.org/')
        home=self.root/'home/defaultuser'; config=home/'.config/org.webnest'/a['id']; config.mkdir(parents=True)
        fd=os.open(config/'.webnest-session.lock',os.O_CREAT|os.O_RDWR,0o600)
        w.fcntl.flock(fd,w.fcntl.LOCK_EX|w.fcntl.LOCK_NB)
        try:
            with self.assertRaises(ValueError): w.check_owner_session(home,a['id'])
        finally: os.close(fd)
        w.check_owner_session(home,a['id'])

    def test_upgrade_refresh_preserves_active_peer(self):
        a=self.reg.create('One','https://example.org/')
        b=self.reg.create('Two','https://example.net/')
        (self.reg.bin/'harbour-webnest').write_bytes(b'upgrade')
        def closed(ident):
            if ident==a['id']: raise ValueError('busy')
        with patch.object(w,'ensure_closed',side_effect=closed),patch.object(w,'run_owner_worker'):
            self.assertEqual(w.upgrade_installed(self.reg),{a['id']})
        self.assertEqual(self.reg.paths(a['id'])[2].read_bytes(),b'fake binary')
        self.assertEqual(self.reg.paths(b['id'])[2].read_bytes(),b'upgrade')
        self.assertFalse((self.reg.paths(b['id'])[1]/w.STOP_FILE).exists())

if __name__=='__main__': unittest.main()
