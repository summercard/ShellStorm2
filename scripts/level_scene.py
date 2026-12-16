"""ShellStorm2: start a scene art job or preflight its evidence; never touches a game asset."""
import argparse
from collections import defaultdict
from hashlib import sha256
import itertools
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import workspace_paths as wp

REF = wp.PROJECT_ROOT / 'docs/v0.1/design/refs/level_scene'
TEMPLATE = REF / 'atlas_contract.json'
SCHEMA = 'shellstorm2.scene_review.r1'
CONTRACT_HASH = 'ed44f1e5c4cad62149f434bca84e3b1e3796bbbb82f41884429cc9a1a6e240e2'
MODEL_IDS = {'nano banana 3', 'nano-banana-3', 'nanobanana3', 'gemini-nano-banana-3'}


def unique(entries):
    result = {}
    for key, value in entries:
        if key in result:
            raise ValueError(f'重复字段 {key}')
        result[key] = value
    return result


def load(path):
    return json.loads(path.read_text(encoding='utf-8-sig'), object_pairs_hook=unique)


def digest(data):
    return sha256(json.dumps(data, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()).hexdigest()


def file_digest(path):
    with path.open('rb') as src:
        signature = sha256()
        for chunk in iter(lambda: src.read(1 << 20), b''):
            signature.update(chunk)
    return signature.hexdigest()


def rect(value):
    if not isinstance(value, list) or len(value) != 4 or any(type(i) is not int for i in value):
        raise ValueError('坐标须为四个整数 [x,y,w,h]')
    x, y, w, h = value
    if min(x, y) < 0 or min(w, h) <= 0 or max(x + w, y + h) > 2048:
        raise ValueError(f'矩形越界或为空：{value}')
    return x, y, x + w, y + h


def layout(path):
    base = load(TEMPLATE)
    if digest(base) != CONTRACT_HASH:
        raise ValueError('UV r1 原始模板已漂移，请核对来源和版本')
    data = load(path)
    if not isinstance(data, dict) or set(data) != set(base):
        raise ValueError('图集顶层字段不完整')
    for key, value in base.items():
        if key != 'decor' and digest(data[key]) != digest(value):
            raise ValueError(f'固定契约发生变化：{key}')
    decor = data['decor']
    if not isinstance(decor, dict) or not decor or set(decor) & set(base['fixed']):
        raise ValueError('装饰区为空或与固定格同名')
    regions = {**data['fixed'], **decor}
    cells = {}
    for key, info in regions.items():
        if not key.strip() or not isinstance(info, dict) or set(info) != {'cell', 'area', 'ccw_deg'}:
            raise ValueError(f'格位字段异常：{key}')
        if type(info['ccw_deg']) is not int or info['ccw_deg'] not in (0, 90, 180, 270):
            raise ValueError(f'格位方向错误：{key}')
        x, y, right, bottom = cells[key] = rect(info['cell'])
        u, v, r, b = rect(info['area'])
        margin = 0 if key in data['fixed'] or info in base['decor'].values() else 8
        if min(u - x, v - y, right - r, bottom - b) < margin:
            raise ValueError(f'保护带不足或采样区跨格：{key}')
    for (k, a), (name, b) in itertools.combinations(cells.items(), 2):
        if min(a[2], b[2]) > max(a[0], b[0]) and min(a[3], b[3]) > max(a[1], b[1]):
            raise ValueError(f'两个格位相交：{k} / {name}')
    if sum((r-x)*(b-y) for x, y, r, b in cells.values()) != 2048**2:
        raise ValueError('格位未覆盖整图，未用空间也须登记')
    return data


def make_guide(job):
    from PIL import Image, ImageDraw
    data = layout(job / 'atlas.json')
    image = Image.new('L', (2048, 2048), 18)
    draw = ImageDraw.Draw(image)
    for group, color in [('fixed', 186), ('decor', 108)]:
        for info in data[group].values():
            x, y, right, bottom = rect(info['area'])
            draw.rectangle((x, y, right-1, bottom-1), fill=color)
    signature = digest(data)
    target = job / f'guide-{signature[:12]}.png'
    if target.resolve() != target:
        raise ValueError('底板路径不能是链接')
    if not target.exists():
        with target.open('xb') as out:
            image.save(out, format='PNG')
    else:
        with Image.open(target) as saved:
            if saved.size != image.size or saved.mode != 'L' or saved.tobytes() != image.tobytes():
                raise ValueError('已有底板与模板不符，拒绝覆盖')
    return {'job': str(job), 'guide': target.name, 'layout_sha256': signature}


def validate_name(name):
    if not isinstance(name, str) or not re.fullmatch(r'[a-zA-Z0-9][a-zA-Z0-9_-]{0,79}', name):
        raise ValueError('关卡 ID、批次只允许字母数字、下划线和连字符')
    return name


def initialize(level, run):
    level, run = validate_name(level), validate_name(run)
    import PIL  # Check dependencies before creating a job.
    data = layout(TEMPLATE)
    job = wp.work_path(f'sessions/level_scene/{level}/{run}')
    if job != wp.work_root() / 'sessions/level_scene' / level / run:
        raise ValueError('任务目录不能通过链接跳转')
    if job.exists():
        raise ValueError('任务目录已存在；请使用新批次名，不覆盖原件')
    job.mkdir()
    for folder in ('source', 'runtime', 'evidence'):
        (job / folder).mkdir()
    for filename in ('场景开工单.md', '出图提示词.md'):
        shutil.copyfile(REF / filename, job / filename)
    shutil.copyfile(TEMPLATE, job / 'atlas.json')
    claims = {key: dict(model='', receipt='', raw='', raw_sha256='', source_sha256='',
                        runtime_sha256='', layout_sha256='') for key in data['maps']}
    review = dict(schema=SCHEMA, level=level, run=run, rooms=[], maps=claims,
                  runtime_bindings=[], bindings_evidence='', samples=[], samples_evidence='', accents=[])
    (job / 'review.json').write_text(json.dumps(review, indent=2) + '\n', encoding='utf-8')
    return make_guide(job)


def evidence(job, relative):
    if not isinstance(relative, str) or not relative.strip():
        raise ValueError('缺 evidence/ 内的证据文件')
    path = (job / relative).resolve()
    if Path(relative).is_absolute() or not path.is_relative_to(job / 'evidence'):
        raise ValueError('证据必须位于任务的 evidence/ 目录')
    if not path.is_file() or path.stat().st_size == 0:
        raise ValueError(f'缺少证据或证据为空：{relative}')
    return path


def local_maps(job, data):
    result = {}
    for area in ('source', 'runtime'):
        folder = job / area
        if folder.resolve() != folder or not folder.is_dir():
            raise ValueError(f'需要独立的 {area} 目录')
        for path in folder.iterdir():
            if not path.is_file() or path.resolve() != path:
                raise ValueError(f'不接受子目录或链接：{path.name}')
        result[area] = {p.name: file_digest(p) for p in sorted(folder.iterdir())}
    result['layout_sha256'] = digest(data)
    return result


def hashes(job):
    data = layout(job / 'atlas.json')
    result = local_maps(job, data)
    result['raw'] = {}
    for name, claim in load(job / 'review.json')['maps'].items():
        if claim.get('raw'):
            result['raw'][name] = file_digest(evidence(job, claim['raw']))
    return result


def image_checks(job, atlas, review, errors):
    from PIL import Image
    spec = atlas['maps']
    names = {item['filename'] for item in spec.values()}
    if set(review['maps']) != set(spec):
        errors.append('必须有且仅有三张图的模型与生成记录')
        return
    actual = local_maps(job, atlas)
    for area in ('source', 'runtime'):
        if set(actual[area]) != names or len(set(actual[area].values())) != 3:
            errors.append(f'{area} 必须恰好有三张不同的规定文件')
    receipts, raw_hashes = set(), set()
    for key, entry in spec.items():
        row = review['maps'][key]
        if row['model'].strip().lower() not in MODEL_IDS or not row['receipt'].strip():
            errors.append(f'{key} 缺少 Nano Banana 3 模型或生成回执')
        receipts.add(row['receipt'].strip())
        if row['layout_sha256'] != actual['layout_sha256']:
            errors.append(f'{key} UV 版面并非本次定稿')
        try:
            raw = evidence(job, row['raw'])
            with Image.open(raw) as original:
                if original.format not in ('PNG', 'JPEG', 'WEBP'):
                    raise ValueError('不支持的原始图像格式')
                original.verify()
            signature = file_digest(raw)
            raw_hashes.add(signature)
            if signature != row['raw_sha256']:
                errors.append(f'{key} 原始图 SHA 不符')
        except (ValueError, OSError) as exc:
            errors.append(f'{key}: {exc}')
        for area in ('source', 'runtime'):
            filename = entry['filename']
            if actual[area].get(filename) != row[area + '_sha256'] or not row[area + '_sha256']:
                errors.append(f'{area}/{filename} 文件缺失或 SHA 不符')
                continue
            with Image.open(job / area / filename) as im:
                if (im.format != 'PNG' or list(im.size) != atlas[area + '_size'] or im.mode != entry['mode']
                        or im.getbands() not in (('R', 'G', 'B'), ('L',)) or im.is_animated or 'transparency' in im.info):
                    errors.append(f'{area}/{filename} 尺寸、格式或通道不符')
                    continue
                im.load()
                if key == 'normal_gl' and im.getextrema()[2][1] < 128:
                    errors.append(f'{area}/{filename} 法线蓝通道异常')
    if len(receipts) != 3 or len(raw_hashes) != 3:
        errors.append('三种通道须有可区分的输出回执和原图')
    evidence(job, review['bindings_evidence'])
    bound = review['runtime_bindings']
    paths = [item['path'] for item in bound]
    if len(paths) != 3 or len(set(paths)) != 3:
        errors.append('整关实际场景绑定必须刚好三条唯一纹理路径')
    for item in bound:
        path = item['path']
        if not path.startswith('res://assets/art/') or '\\' in path or '..' in PurePosixPath(path).parts:
            errors.append('运行贴图路径不合法')
        if not item['sha256'] or actual['runtime'].get(PurePosixPath(path).name) != item['sha256']:
            errors.append(f'未匹配到本次运行图：{path}')
    if {PurePosixPath(p).name for p in paths} != names:
        errors.append('运行绑定缺图、重名或含额外贴图')


def room_checks(job, review, errors, warnings):
    cases, ids, density = set(), set(), set()
    for row in review['rooms']:
        room = validate_name(row['id'])
        variants = row['variants']
        if room in ids or not isinstance(variants, list) or not variants or len(variants) != len(set(variants)):
            raise ValueError('房间或变体重复、为空或格式不正确')
        ids.add(room)
        cases.update((room, validate_name(key)) for key in variants)
    if not cases:
        raise ValueError('未提供房表及变体，不能按零样本通过')
    evidence(job, review['samples_evidence'])
    for item in review['accents']:
        key = item['room'], item['variant']
        n, longest = item['count'], item['longest_run']
        if (key not in cases or key in density or type(n) is not int or type(longest) is not int or
                not 0 <= longest <= min(n, 2) or bool(n) != bool(longest)):
            errors.append(f'{key} 箱架数量、连续上限或覆盖错误')
        elif n > 6:
            warnings.append(f'{key} 箱架 {n} 件，需目视复审')
        density.add(key)
    if density != cases:
        errors.append('箱架记录与房表不一致')
    positions, peaks = defaultdict(set), defaultdict(int)
    for sample in review['samples']:
        key = sample['room'], sample['variant']
        value = sample['triangles']
        if key not in cases or type(value) is not int or value <= 0 or not sample['view'].strip():
            raise ValueError('机位记录无效、房间未登记或三角面不是正整数')
        positions[key].add(sample['view'].strip())
        peaks[key] = max(value, peaks[key])
        if value > 200000:
            errors.append(f'{key} {sample["view"]}: {value} 超过 200000')
    for key in sorted(cases):
        if len(positions[key]) < 12:
            errors.append(f'{key} 不足 12 个不同机位')
        if 150000 < peaks[key] <= 200000:
            warnings.append(f'{key} 峰值 {peaks[key]}，需复核余量')
    return {'case_count': len(cases), 'samples': len(review['samples']), 'peak': max(peaks.values(), default=0)}


def check(job):
    errors, warnings, stats = [], [], {}
    data = layout(job / 'atlas.json')
    review = load(job / 'review.json')
    if review['schema'] != SCHEMA or review['level'] != job.parent.name or review['run'] != job.name:
        raise ValueError('回执版本或关卡/批次与任务目录不一致')
    if not review.get('rooms'):
        return {'result': 'BLOCKED', 'errors': ['未提供房表及变体，不能按零样本通过；先确认白盒与端口。'], 'warnings': []}
    for part in ('rooms', 'maps'):
        try:
            if part == 'maps':
                image_checks(job, data, review, errors)
            else:
                stats = room_checks(job, review, errors, warnings)
        except (ValueError, OSError, TypeError, KeyError, AttributeError, SyntaxError) as exc:
            errors.append(f'{part}: {exc}')
    return {'result': 'BLOCKED' if errors else 'PREFLIGHT_ONLY', 'errors': errors, 'warnings': warnings, **stats}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subs = parser.add_subparsers(dest='action', required=True)
    create = subs.add_parser('init')
    create.add_argument('--level', required=True)
    create.add_argument('--run', required=True)
    for name in ('guide', 'hashes', 'check'):
        subs.add_parser(name).add_argument('--job', required=True, type=Path)
    args = parser.parse_args()
    try:
        if args.action == 'init':
            result = initialize(args.level, args.run)
        else:
            job = args.job.resolve()
            base = wp.work_root() / 'sessions/level_scene'
            if not job.is_relative_to(base) or len(job.relative_to(base).parts) != 2 or not job.is_dir():
                raise ValueError('请选择 init 创建的工程外任务目录')
            result = {'guide': make_guide, 'hashes': hashes, 'check': check}[args.action](job)
    except (OSError, ValueError, KeyError, AttributeError, TypeError, ImportError, SyntaxError) as exc:
        result = {'result': 'BLOCKED', 'errors': [str(exc)]}
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 1 if result.get('errors') else 0


if __name__ == '__main__':
    sys.exit(main())
