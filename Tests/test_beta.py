import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

root = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('engine',root/'Resources/perapp_ca.py')
engine = importlib.util.module_from_spec(spec)
spec.loader.exec_module(engine)

class StateTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        loc = Path(self.temp.name)
        for key, value in [('STATE', loc), ('MANIFEST', loc/'state.json')]:
            p = patch.object(engine,key,value)
            p.start()
            self.addCleanup(p.stop)
        self.values = {}
        def read(domain,key):
            if domain not in self.values: return {'exists': False}
            return {'exists': True, 'value':self.values[domain]}
        def write(domain,value):
            assert not value.get('exists') or isinstance(value['value'],list)
            if value['exists']: self.values[domain] = value['value']
            else: self.values.pop(domain,None)
        for key,value in [('read_pref',read),('write_pref',write),('catalan',lambda path: True)]:
            p = patch.object(engine,key,value)
            p.start(); self.addCleanup(p.stop)
        self.bundle = ('invalid.test.App','/fake/example.app',False)

    def test_roundtrip(self):
        self.assertTrue(engine.set_language(engine.load_state(),'pilot',self.bundle))
        self.assertEqual(self.values[self.bundle[0]],['ca','en'])
        self.assertFalse(engine.set_language(engine.load_state(),'pilot',self.bundle))
        engine.revert()
        self.assertNotIn(self.bundle[0],self.values)
        self.assertFalse(engine.MANIFEST.exists())

    def test_leaves_existing_preference(self):
        self.values[self.bundle[0]]=['en']
        self.assertFalse(engine.set_language(engine.load_state(),'pilot',self.bundle))
        self.assertEqual(self.values[self.bundle[0]],['en'])
        self.assertFalse(engine.MANIFEST.exists())

    def test_revert_keeps_new_user_choice(self):
        engine.set_language(engine.load_state(),'pilot',self.bundle)
        self.values[self.bundle[0]]=['fr']
        with self.assertRaises(engine.Failure): engine.revert()
        self.assertEqual(self.values[self.bundle[0]],['fr'])
        self.assertTrue(engine.MANIFEST.exists())

    def test_mismatch_refuses_to_change_anything(self):
        self.values.update({'-g':['es-ES'],'com.apple.assistant.backedup':'es-MX'})
        with self.assertRaises(engine.Failure): engine.apply(['pilot'])
        self.assertFalse(engine.MANIFEST.exists())

if __name__ == '__main__': unittest.main()
