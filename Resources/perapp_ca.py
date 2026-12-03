#!/usr/bin/python3
"""Catalan adaptation of perapp-zh, repackaged for Mac en català beta.
Modified 2026-11-23. Source: SkyBlue997/enableMacosAI; Apache-2.0.
System UI only; isolated backups. No kext, global language or Siri changes.
"""
import datetime
import fcntl
import json
import os
from pathlib import Path
import plistlib
import subprocess
import sys
from xml.parsers.expat import ExpatError

HOME = Path.home()
STATE = HOME / 'Library/Application Support/Mac en català/Beta/Interfície'
MANIFEST = STATE / 'state.json'
KEY = 'AppleLanguages'
LANGS = ['ca', 'en']
PILOT = [
    ('com.apple.finder', '/System/Library/CoreServices/Finder.app', False),
    ('com.apple.dock', '/System/Library/CoreServices/Dock.app', False),
    ('com.apple.controlcenter', '/System/Library/CoreServices/ControlCenter.app', False),
    ('com.apple.systemuiserver', '/System/Library/CoreServices/SystemUIServer.app', False),
]
SHELL = [
    ('com.apple.Spotlight', '/System/Library/CoreServices/Spotlight.app', False),
    ('com.apple.notificationcenterui', '/System/Library/CoreServices/NotificationCenter.app', True),
]

class Failure(RuntimeError):
    pass

def run(args, required=True):
    result = subprocess.run([str(a) for a in args], capture_output=True, env={**os.environ, 'LC_ALL': 'C'})
    if required and result.returncode:
        error = result.stderr.decode('utf-8', 'replace').strip()
        raise Failure(error or 'Ha fallat: ' + str(args[0]))
    return result

def read_pref(domain, key):
    result = run(['/usr/bin/defaults', 'export', domain, '-'], required=False)
    if result.returncode:
        message = (result.stderr + result.stdout).decode('utf-8', 'replace')
        if 'does not exist' in message or 'not found' in message:
            return {'exists': False}
        raise Failure('No es pot llegir ' + domain + ': ' + message.strip())
    try:
        data = plistlib.loads(result.stdout)
    except Exception as error:
        raise Failure('Preferències il·legibles: ' + domain) from error
    if key not in data:
        return {'exists': False}
    value = data[key]
    if key == KEY and (not isinstance(value, list) or any(not isinstance(x, str) for x in value)):
        raise Failure('AppleLanguages té un format inesperat a ' + domain)
    return {'exists': True, 'value': value}

def write_pref(domain, snapshot):
    if snapshot['exists']:
        run(['/usr/bin/defaults', 'write', domain, KEY, '-array'] + snapshot['value'])
    elif read_pref(domain, KEY)['exists']:
        run(['/usr/bin/defaults', 'delete', domain, KEY])
    if read_pref(domain, KEY) != snapshot:
        raise Failure('No s’ha pogut verificar l’escriptura: ' + domain)

def load_state():
    if not MANIFEST.exists():
        return {'version': 1, 'entries': {}, 'agent': None}
    try:
        data = json.loads(MANIFEST.read_text())
        if data['version'] != 1 or not isinstance(data['entries'], dict):
            raise ValueError('format')
        return data
    except Exception as error:
        raise Failure('No es pot llegir la còpia de seguretat; no es modifica res.') from error

def save_state(data):
    STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
    temp = STATE / 'state.json.tmp'
    temp.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n')
    temp.chmod(0o600)
    temp.replace(MANIFEST)

def plist(path):
    try:
        with open(path, 'rb') as stream:
            return plistlib.load(stream)
    except (OSError, ValueError, plistlib.InvalidFileException, ExpatError):
        # Some system plists are accepted by plutil but not Python's XML parser.
        result = run(['/usr/bin/plutil', '-convert', 'binary1', '-o', '-', path], required=False)
        if result.returncode == 0:
            try:
                return plistlib.loads(result.stdout)
            except (ValueError, plistlib.InvalidFileException):
                pass
        return {}

def catalan(bundle):
    resources = Path(bundle) / 'Contents/Resources'
    return any((resources / x).is_dir() for x in ('ca.lproj', 'ca_ES.lproj', 'ca-ES.lproj'))

def domain_for(bid, sandbox):
    if not sandbox:
        return bid
    container = HOME / 'Library/Containers' / bid
    if not container.is_dir():
        return None
    return str(container / 'Data/Library/Preferences' / bid)

def blocked(bid):
    return any(x in bid.lower() for x in ('siri', 'campo', 'intelligence', 'generative'))

def discover(stage):
    if stage in ('pilot', 'shell'):
        return PILOT if stage == 'pilot' else SHELL
    results = []
    if stage == 'widgets':
        # System widgets only; installed third-party apps retain their languages.
        for start in ('/System/Applications', '/System/Library/CoreServices'):
            for parent, dirs, _ in os.walk(start):
                if len(Path(parent).relative_to(start).parts) > 7:
                    dirs[:] = []
                    continue
                for name in list(dirs):
                    if not name.endswith('.appex'):
                        continue
                    path = Path(parent) / name
                    dirs.remove(name)
                    info = plist(path / 'Contents/Info.plist')
                    extension = info.get('NSExtension', {}).get('NSExtensionPointIdentifier')
                    bid = info.get('CFBundleIdentifier', '')
                    if extension == 'com.apple.widgetkit-extension' and bid and not blocked(bid):
                        results.append((bid, str(path), True))
    return list({item[0]: item for item in results}.values())

def global_languages():
    return read_pref('-g', KEY).get('value', [])

def show_status():
    print('Idioma global:', ', '.join(global_languages()) or '(no disponible)')
    siri = read_pref('com.apple.assistant.backedup', 'Session Language')
    print('Idioma de Siri:', siri.get('value', '(no disponible)'))
    print('Preferències amb còpia:', len(load_state()['entries']))

def dry_run(stages):
    print('Inspecció: no s’escriuen preferències ni s’instal·len agents.')
    print('Idioma global actual:', ', '.join(global_languages()))
    for stage in stages:
        supported, skipped = [], []
        for bid, path, sandbox in discover(stage):
            reason = 'sense recursos catalans' if not catalan(path) else None
            if not reason and domain_for(bid, sandbox) is None:
                reason = 'contenidor encara no creat'
            (skipped if reason else supported).append((bid, reason))
        print('\n' + stage + ': ' + str(len(supported)) + ' components candidats')
        for bid, _ in supported:
            print('  ' + bid)
        for bid, reason in skipped:
            print('  omès: ' + bid + ' (' + reason + ')')
    print('\nConfigurar candidats no garanteix que tots els avisos canviïn d’idioma.')

def set_language(data, stage, item):
    bid, path, sandbox = item
    if blocked(bid) or not catalan(path):
        return False
    domain = domain_for(bid, sandbox)
    if domain is None:
        print('Omès (contenidor encara no creat):', bid)
        return False
    current = read_pref(domain, KEY)
    if domain in data['entries'] and current.get('value') == LANGS:
        return False
    if current['exists']:
        print('Conservat (idioma explícit):', bid)
        return False
    if domain not in data['entries']:
        data['entries'][domain] = {'original': current, 'bundle': bid, 'stage': stage}
        save_state(data)
    if sandbox:
        Path(domain).parent.mkdir(parents=True, exist_ok=True)
    write_pref(domain, {'exists': True, 'value': LANGS})
    print('Català:', bid)
    return True

def apply(stages):
    languages = global_languages()
    primary = languages[0] if languages else ''
    siri = read_pref('com.apple.assistant.backedup', 'Session Language').get('value', '')
    if not primary.startswith('es-') or siri != primary:
        raise Failure('Ajusta el sistema i Siri a la mateixa variant del castellà abans d’aplicar-ho.')
    data = load_state()
    count = 0
    for stage in stages:
        for item in discover(stage):
            count += int(set_language(data, stage, item))
    print('Preferències escrites i rellegides:', count)
    print('Tanca la sessió quan hagis desat la feina per veure els canvis. Prova Apple Intelligence manualment.')

def revert():
    data = load_state()
    errors = []
    for domain, entry in list(data['entries'].items()):
        try:
            current = read_pref(domain, KEY)
            if current.get('value') == LANGS:
                write_pref(domain, entry['original'])
            elif current != entry['original']:
                raise Failure('El valor ha canviat després d’aplicar el pedaç, es conserva: ' + entry['bundle'])

            del data['entries'][domain]
            save_state(data)
            print('Restaurat:', entry['bundle'])
        except Failure as error:
            errors.append(str(error))
    if errors:
        raise Failure('\n'.join(errors) + '\nEs conserven les còpies pendents. Torna a executar revert després de resoldre els errors.')
    if MANIFEST.exists():
        stamp = datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f')
        MANIFEST.replace(STATE / ('reverted-' + stamp + '.json'))
    print('Reversió completada. Pot caldre tancar la sessió per actualitzar els processos oberts.')

def main():
    command = sys.argv[1] if len(sys.argv) == 2 else 'help'
    allowed = ('dry-run', 'all', 'status', 'revert', 'help')
    if command not in allowed:
        raise Failure('Ordre desconeguda: ' + command)
    if command == 'help':
        print('Ús: ./perapp-ca.sh ' + '|'.join(allowed[:-1]))
        print('all inclou només interfície del sistema; conserva la llengua de les aplicacions de treball.')
        return
    if sys.platform != 'darwin' or os.uname().machine != 'arm64':
        raise Failure('Cal un Mac amb Apple Silicon.')
    if os.geteuid() == 0:
        raise Failure('Executa aquesta eina amb el teu usuari, sense sudo.')
    if command == 'dry-run':
        dry_run(['pilot', 'shell', 'widgets'])
    elif command == 'status':
        show_status()
    else:
        STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
        with open(STATE / '.lock', 'a') as lock:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise Failure('Ja hi ha una operació en curs.')
            if command == 'revert':
                revert()
            else:
                apply(['pilot', 'shell', 'widgets'])

if __name__ == '__main__':
    try:
        main()
    except (Failure, OSError) as error:
        print('Error:', error, file=sys.stderr)
        sys.exit(1)
