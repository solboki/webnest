#!/usr/bin/python3 -I
"""On-demand, narrowly scoped system registrar. No arbitrary commands or paths."""
import hmac
import importlib.machinery
import importlib.util
import os
import pwd
import syslog
import time
import uuid

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

NAME = 'org.webnest.Registrar1'
PATH = '/org/webnest/Registrar1'
ACTION = 'org.webnest.manage-webapps'
BUS_NAME = 'org.freedesktop.DBus'
BUS_PATH = '/org/freedesktop/DBus'
POLKIT_NAME = 'org.freedesktop.PolicyKit1'
POLKIT_PATH = '/org/freedesktop/PolicyKit1/Authority'
POLKIT_INTERFACE = POLKIT_NAME + '.Authority'
AUTH_TIMEOUT = 10


def log_stage(message):
    # Do not log credentials, URLs, registration names, IDs or capability keys.
    syslog.syslog(syslog.LOG_INFO, 'webnest registrar: ' + message)


def error_name(exc):
    value = str(exc.get_dbus_name() or 'UnknownDBusError')
    return value[:160] if all(c.isascii() and (c.isalnum() or c in '._-') for c in value) else 'UnknownDBusError'


# Never search a caller-controlled module path.
loader = importlib.machinery.SourceFileLoader('webnest_registry', '/usr/bin/webnestctl')
spec = importlib.util.spec_from_loader(loader.name, loader)
w = importlib.util.module_from_spec(spec)
loader.exec_module(w)


class Denied(dbus.DBusException):
    _dbus_error_name = NAME + '.Denied'


class Failed(dbus.DBusException):
    _dbus_error_name = NAME + '.Failed'


class Registrar(dbus.service.Object):
    def __init__(self, bus, name, loop):
        super().__init__(name, PATH)
        self.bus = bus
        self.loop = loop
        self.last = time.monotonic()
        self.owner = pwd.getpwnam('defaultuser').pw_uid
        if self.owner == 0 or os.geteuid() != 0:
            raise RuntimeError('Wrong registrar identity')
        self.key = w.read_key()
        GLib.timeout_add_seconds(5, self.idle)

    def idle(self):
        if time.monotonic() - self.last > 20:
            self.loop.quit()
            return False
        return True

    def authorize(self, sender, key):
        self.last = time.monotonic()
        if not isinstance(sender, str) or not sender.startswith(':') or len(key) != 64 or not str(key).isascii() or not hmac.compare_digest(str(key), self.key):
            log_stage('denied: capability or sender validation')
            raise Denied('Registrar access denied.')
        connection = None
        stage = 'connect-system-bus'
        cancellation = uuid.uuid4().hex
        requested = False
        try:
            # Separate connection from the inbound service connection, and
            # explicit wire signatures: no proxy introspection or nested
            # event-loop dispatch while servicing the incoming request.
            connection = dbus.SystemBus(private=True)
            stage = 'caller-uid'
            log_stage(stage)
            def caller_uid():
                return int(connection.call_blocking(BUS_NAME, BUS_PATH, BUS_NAME,
                    'GetConnectionUnixUser', 's', (sender,), timeout=5))
            if caller_uid() != self.owner:
                raise Denied('Only the device owner may manage web apps.')
            stage = 'polkit-check'
            log_stage(stage + ': checking active-owner authorization (non-interactive)')
            subject = ('system-bus-name', {'name': dbus.String(sender, variant_level=1)})
            requested = True
            authorized, _, _ = connection.call_blocking(
                POLKIT_NAME, POLKIT_PATH, POLKIT_INTERFACE, 'CheckAuthorization',
                '(sa{sv})sa{ss}us',
                (subject, ACTION, {}, dbus.UInt32(0), cancellation), timeout=AUTH_TIMEOUT)
            requested = False
            if not authorized:
                log_stage(stage + ': not authorized')
                raise Denied('Active-owner authorisation was not approved. No changes made.')
            stage = 'caller-recheck'
            log_stage(stage)
            if caller_uid() != self.owner:
                raise Denied('Caller disconnected or changed. No changes made.')
            log_stage('authorization approved')
        except Denied:
            raise
        except dbus.DBusException as exc:
            name = error_name(exc)
            # Only trusted system bus and PolicyKit calls occur here; no key,
            # URL or app metadata is sent to either service. Bound diagnostics.
            detail = ' '.join(str(exc.get_dbus_message() or '').split())[:180]
            log_stage(stage + ': ' + name + ': ' + detail)
            raise Denied('System authorisation failed at ' + stage + ' (' + name + '): ' + detail + '. No changes made.')
        finally:
            if connection is not None:
                if requested:
                    try:
                        connection.call_blocking(POLKIT_NAME, POLKIT_PATH, POLKIT_INTERFACE,
                            'CancelCheckAuthorization', 's', (cancellation,), timeout=5)
                    except dbus.DBusException:
                        log_stage('authorization cancellation could not be delivered')
                connection.close()
            self.last = time.monotonic()

    def perform(self, sender, key, operation):
        self.authorize(sender, key)
        try:
            log_stage('authorized registry operation started')
            reg = w.Registry()
            with w.locked_registry(reg):
                result = operation(reg)
            log_stage('registry operation completed')
            return str(result)
        except Exception as exc:
            log_stage('registry operation failed: ' + type(exc).__name__)
            # Avoid echoing tokens, URLs, arbitrary paths or tracebacks.
            if isinstance(exc, (ValueError, OSError)):
                message = str(exc)[:350]
            else:
                message = 'Registration service failed (' + type(exc).__name__ + ').'
            raise Failed(message)
        finally:
            self.last = time.monotonic()

    @dbus.service.method(NAME, in_signature='sssb', out_signature='s', sender_keyword='sender')
    def Add(self, key, name, url, javascript, sender=None):
        def add(reg):
            item = w.create_with_start(reg, str(name), str(url), bool(javascript))
            return item['id']
        return self.perform(sender, key, add)

    @dbus.service.method(NAME, in_signature='sss', out_signature='s', sender_keyword='sender')
    def SetStartUrl(self, key, ident, url, sender=None):
        def update(reg):
            custom = w.set_start(reg, str(ident), str(url))
            return 'Start address saved. It applies the next time the app opens.' if custom else 'Start address reset to the registered address.'
        return self.perform(sender, key, update)

    @dbus.service.method(NAME, in_signature='ss', out_signature='s', sender_keyword='sender')
    def SetLanguage(self, key, code, sender=None):
        def update(reg):
            reg.set_language(str(code))
            return 'Interface language saved. It applies the next time WebNest and each web app are opened.'
        return self.perform(sender, key, update)

    @dbus.service.method(NAME, in_signature='sssbbbbbs', out_signature='s', sender_keyword='sender')
    def Configure(self, key, ident, name, javascript, block_all, tracking, notch, immersive, options, sender=None):
        def configure(reg):
            reg.lookup(str(ident))
            with w.close_request(reg,str(ident)):
                w.wait_closed(str(ident))
                w.run_owner_worker('_check-owner',str(ident))
                reg.configure(str(ident),str(name),bool(javascript),bool(block_all),bool(tracking),bool(notch),bool(immersive),w.parse_options(str(options)))
            return 'Settings saved. Open the app again.'
        return self.perform(sender,key,configure)

    @dbus.service.method(NAME, in_signature='ssay', out_signature='s', sender_keyword='sender', byte_arrays=True)
    def SetIcon(self,key,ident,pixels,sender=None):
        def update(reg):
            if len(pixels) not in (0,172*172*4): raise ValueError('Invalid icon dimensions')
            reg.set_icon(str(ident),bytes(pixels))
            return 'Launcher icon updated.'
        return self.perform(sender,key,update)

    @dbus.service.method(NAME, in_signature='ss', out_signature='s', sender_keyword='sender')
    def ClearData(self,key,ident,sender=None):
        def clear(reg):
            reg.lookup(str(ident)); w.ensure_closed(str(ident))
            with w.close_request(reg,str(ident)):
                w.wait_closed(str(ident))
                w.run_owner_worker('_clear-owner',str(ident))
            return 'Browsing data cleared. You will need to sign in again.'
        return self.perform(sender,key,clear)

    @dbus.service.method(NAME, in_signature='ss', out_signature='s', sender_keyword='sender')
    def Erase(self,key,ident,sender=None):
        def erase(reg):
            w.remove_registered(reg,str(ident),erase=True,refresh=False)
            try: w.run_owner_worker()
            except Exception: return 'App and private data removed. Use Repair registrations if checks need updating.'
            return 'Launcher and private app data removed.'
        return self.perform(sender,key,erase)

    @dbus.service.method(NAME, in_signature='s', out_signature='s', sender_keyword='sender')
    def Sync(self, key, sender=None):
        def sync(reg):
            running=w.upgrade_installed(reg)
            return ('Ready. Close open web apps and use Repair registrations to update them.' if running else
                    'Ready. Apps, private profiles and isolation checks updated.')
        return self.perform(sender, key, sync)

    @dbus.service.method(NAME, in_signature='ss', out_signature='s', sender_keyword='sender')
    def Remove(self, key, ident, sender=None):
        def remove(reg):
            w.remove_registered(reg,str(ident),refresh=False)
            # Existing manifests may temporarily list a removed ID. Its
            # private fixtures remain, so the checks still have a target.
            try:
                w.run_owner_worker()
            except Exception:
                return 'Launcher removed; private data retained. Repair checks from WebNest if needed.'
            return 'Launcher removed. Private browsing data retained.'
        return self.perform(sender, key, remove)


if __name__ == '__main__':
    syslog.openlog('webnest-registrar', syslog.LOG_PID, syslog.LOG_DAEMON)
    DBusGMainLoop(set_as_default=True)
    loop = GLib.MainLoop()
    bus = dbus.SystemBus()
    name = dbus.service.BusName(NAME, bus=bus, do_not_queue=True)
    registrar = Registrar(bus, name, loop)
    loop.run()
