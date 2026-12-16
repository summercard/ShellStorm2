"""Synthetic preflight tests, not evidence that an image service or a game was run."""
from copy import deepcopy
import json
from pathlib import Path
import tempfile
import unittest
import sys

from PIL import Image
sys.path.insert(0, str(Path(__file__).resolve().parent))
import level_scene as scene


class ScenePreflight(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        base = scene.wp.work_path('verification/scene_tests/fixture').parent
        cls.tmp = tempfile.TemporaryDirectory(dir=base)
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.job = Path(cls.tmp.name) / 'demo' / 'trial'
        cls.job.mkdir(parents=True)
        for folder in ('source', 'runtime', 'evidence'):
            (cls.job / folder).mkdir()
        cls.atlas = scene.layout(scene.TEMPLATE)
        cls.review = dict(schema=scene.SCHEMA, level='demo', run='trial', maps={},
                          rooms=[{'id': 'hall', 'variants': ['north']}],
                          runtime_bindings=[], bindings_evidence='evidence/bindings.txt',
                          samples_evidence='evidence/sample_log.txt',
                          samples=[dict(room='hall', variant='north', view=str(n), triangles=150000) for n in range(12)],
                          accents=[dict(room='hall', variant='north', count=2, longest_run=2)])
        for field in ('bindings_evidence', 'samples_evidence'):
            (cls.job / cls.review[field]).write_text('synthetic test', encoding='utf8')
        for i, (key, spec) in enumerate(cls.atlas['maps'].items()):
            row = cls.review['maps'][key] = dict(model='Nano Banana 3', receipt=f'synthetic-{i}',
                                                raw=f'evidence/{key}.png', layout_sha256=scene.digest(cls.atlas))
            for area in ('source', 'runtime'):
                path = cls.job / area / spec['filename']
                color = [(90, 73, 41), (128, 128, 255), 212][i]
                Image.new(spec['mode'], cls.atlas[area + '_size'], color).save(path)
                row[area + '_sha256'] = scene.file_digest(path)
            raw = cls.job / row['raw']
            raw.write_bytes((cls.job / 'source' / spec['filename']).read_bytes())
            row['raw_sha256'] = scene.file_digest(raw)
            cls.review['runtime_bindings'].append({'path': 'res://assets/art/test/' + spec['filename'],
                                                    'sha256': row['runtime_sha256']})

    def setUp(self):
        self.config = deepcopy(self.review)
        self.write('atlas.json', self.atlas)

    def write(self, name, content):
        (self.job / name).write_text(json.dumps(content), encoding='utf8')

    def inspect(self):
        self.write('review.json', self.config)
        return scene.check(self.job)

    def test_records_only(self):
        self.assertEqual(self.inspect()['result'], 'PREFLIGHT_ONLY')
        self.assertEqual(self.inspect()['warnings'], [])

    def test_fixed_area_direction_and_ownership(self):
        for name in self.atlas['fixed']:
            for attr in ['cell', 'area']:
                manifest = deepcopy(self.atlas)
                manifest['fixed'][name][attr][0] += 1
                self.write('atlas.json', manifest)
                with self.assertRaisesRegex(ValueError, '固定'):
                    scene.layout(self.job / 'atlas.json')
        manifest = deepcopy(self.atlas)
        manifest['fixed']['wall_L']['ccw_deg'] = 0
        self.write('atlas.json', manifest)
        with self.assertRaisesRegex(ValueError, '固定'):
            scene.layout(self.job / 'atlas.json')

    def test_rename_only_preserves_original_gutter(self):
        m = deepcopy(self.atlas)
        m['decor']['warehouse_crate'] = m['decor'].pop('crate')
        self.write('atlas.json', m)
        self.assertEqual(scene.layout(self.job / 'atlas.json'), m)

    def test_empty_job_starts_at_whitebox(self):
        self.config.update(rooms=[], maps={}, samples_evidence='', bindings_evidence='')
        self.assertIn('房表', self.inspect()['errors'][0])

    def test_decor_can_change_without_repacking_structure(self):
        m = deepcopy(self.atlas)
        del m['decor']['locker'], m['decor']['lockerb']
        m['decor']['pump'] = dict(cell=[448, 1024, 352, 512], area=[456, 1032, 336, 496], ccw_deg=0)
        self.write('atlas.json', m)
        self.assertEqual(scene.layout(self.job / 'atlas.json'), m)
        self.assertIn('版面', str(self.inspect()['errors']))
        m['decor']['second'] = m['decor']['pump']
        self.write('atlas.json', m)
        with self.assertRaisesRegex(ValueError, '相交'):
            scene.layout(self.job / 'atlas.json')

    def test_no_gap_or_bleed(self):
        m = deepcopy(self.atlas)
        del m['decor']['pipe']
        self.write('atlas.json', m)
        with self.assertRaisesRegex(ValueError, '覆盖'):
            scene.layout(self.job / 'atlas.json')
        m = deepcopy(self.atlas)
        m['decor']['pipe']['area'] = m['decor']['pipe']['cell']
        self.write('atlas.json', m)
        with self.assertRaisesRegex(ValueError, '保护带'):
            scene.layout(self.job / 'atlas.json')

    def test_reject_wrong_model_and_repeated_receipt(self):
        self.config['maps']['normal_gl'].update(model='local', receipt='synthetic-0')
        result = str(self.inspect()['errors'])
        self.assertIn('Nano Banana', result)
        self.assertIn('可区分', result)

    def test_missing_fourth_and_wrong_hash(self):
        name = self.job / 'runtime' / 'metallic.png'
        bad = name.with_name('orm.png')
        bad.write_bytes(name.read_bytes())
        try:
            self.assertIn('恰好', str(self.inspect()['errors']))
            name.rename(name.with_suffix('.tmp'))
            self.assertIn('文件缺失', str(self.inspect()['errors']))
        finally:
            if not name.exists():
                name.with_suffix('.tmp').rename(name)
            bad.unlink()
        self.config['maps']['metallic']['runtime_sha256'] = 'not-the-file'
        self.assertIn('SHA', str(self.inspect()['errors']))

    def test_wrong_image_size_and_channels(self):
        path = self.job / 'runtime/metallic.png'
        original = path.read_bytes()
        try:
            for mode, size in [('RGB', (1024, 1024)), ('L', (1024, 512))]:
                Image.new(mode, size).save(path)
                self.config['maps']['metallic']['runtime_sha256'] = scene.file_digest(path)
                self.assertIn('格式或通道', str(self.inspect()['errors']))
        finally:
            path.write_bytes(original)

    def test_hidden_extra_dependency(self):
        self.config['runtime_bindings'].append(dict(path='res://assets/art/palette.png', sha256='x'))
        self.assertIn('额外贴图', str(self.inspect()['errors']))

    def test_reject_incomplete_coverage(self):
        self.config['samples'][-1]['view'] = '0'
        self.assertIn('不足 12', str(self.inspect()['errors']))
        self.config['rooms'][0]['variants'].append('south')
        self.assertIn('箱架记录', str(self.inspect()['errors']))
        self.config['rooms'] = []
        self.assertIn('零样本', str(self.inspect()['errors']))

    def test_peak_instead_of_average(self):
        for value in [150001, 200000]:
            self.config['samples'][-1]['triangles'] = value
            report = self.inspect()
            self.assertTrue(report['warnings'])
            self.assertFalse(report['errors'])
        self.config['samples'][-1]['triangles'] = 200001
        self.assertIn('超过 200000', str(self.inspect()['errors']))

    def test_mixed_rack_run_and_review(self):
        self.config['accents'][0].update(count=7, longest_run=2)
        self.assertTrue(self.inspect()['warnings'])
        self.config['accents'][0].update(longest_run=3)
        self.assertIn('连续上限', str(self.inspect()['errors']))

    def test_no_path_escape(self):
        with self.assertRaises(ValueError):
            scene.validate_name('../bad')
        with self.assertRaises(ValueError):
            scene.evidence(self.job, 'evidence/../atlas.json')


if __name__ == '__main__':
    unittest.main()
