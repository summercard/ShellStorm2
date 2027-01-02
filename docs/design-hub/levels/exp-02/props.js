import * as THREE from 'three';

// W016 的碰撞段是摆件边界。所有部件都在同一个局部盒内，先缩放再按原偏航落到房间。
// 桌及柜的多段共享 source_node，仍按原段分别摆放，不能把 L 形柜台包成整块。
const steel = 0x85a5b3, rail = 0xc7d7d5, ink = 0x233e50, enamel = 0xb2c9c2;
const linen = 0xf0ead4, glass = 0x2a6271, turquoise = 0x54b7ae, faded = 0x387781;
const amber = 0xffc47c, vermilion = 0xe56755, contact = 0x112937;
const primitives = {
  box: new THREE.BoxGeometry(1, 1, 1),
  round: new THREE.CylinderGeometry(.5, .5, 1, 10),
  dome: new THREE.SphereGeometry(.5, 10, 6)
};
const sides = [-1, 1];

function parts(frame, output) {
  function shape(kind) {
    return (x, y, z, w, h, d, color, roll = 0, pitch = 0, yaw = 0) => {
      const mat = new THREE.Matrix4().makeRotationFromEuler(new THREE.Euler(pitch, yaw, roll));
      mat.scale(new THREE.Vector3(w, h, d)).setPosition(x, y, z).premultiply(frame);
      output(kind, mat, new THREE.Color(color));
    };
  }
  return { box: shape('box'), round: shape('round'), dome: shape('dome') };
}

function prop(o, frame, output) {
  const {box: b, round: c} = parts(frame, output);
  const code = o.name.split('_')[0];
  const wide = o.w > 3.5;
  const cross = (x, y, z, w, h, d) => {
    b(x, y, z, w, h * .32, d, vermilion);
    b(x, y, z, w * .32, h, d, vermilion);
  };
  b(0, .016, 0, .994, .022, .994, contact);

  if (code === 'L06' || code === 'L14') {
    // 双面导诊台。短边保留独立的台面和挡板，长边放分机和一组挂号屏。
    const front = o.name.endsWith('FrontCounter');
    const top = code === 'L06' ? .48 : .64;
    b(0, top / 2, 0, .952, top, .91, faded);
    b(0, .07, 0, .96, .09, .92, ink);
    b(0, top, 0, 1, .07, 1, linen);
    b(0, top - .085, 0, .965, .035, .93, turquoise);
    if (!front) {
      b(0, top + .057, .12, .29, .044, .16, amber);
      b(0, top + .083, .12, .24, .01, .14, linen);
      b(-.43, (top + 1) / 2, 0, .07, 1 - top, .98, steel);
      return;
    }
    for (const i of sides) b(.481 * i, (top + 1) / 2, .4, wide ? .012 : .036, 1 - top, .072, rail);
    b(0, .96, .4, 1, .08, .18, glass);
    b(0, .956, .495, .92, .024, .01, turquoise);
    const n = wide ? 4 : 1;
    for (let j = 0; j < n; j++) {
      const x = (j + .5) / n - .5;
      b(x, top + .097, -.075, .046 / n, .12, .086, ink);
      b(x, top + .183, -.075, .35 / n, .16, .1, ink);
      b(x, top + .184, -.13, .316 / n, .128, .012, turquoise);
      b(x + .21 / n, top + .047, -.16, .15 / n, .021, .32, steel);
      b(x, top - .25, .464, .27 / n, .087, .024, linen);
    }
    return;
  }
  if (code === 'M11' || code === 'L15') {
    // 多床组的长轴跨原碰撞盒宽，床头朝局部 -Z。单床的长轴沿 X。
    const n = wide ? 4 : 1;
    for (let j = 0; j < n; j++) {
      const bed = wide ? parts(frame.clone()
        .multiply(new THREE.Matrix4().makeTranslation((j + .5) / n - .5, 0, 0))
        .multiply(new THREE.Matrix4().makeRotationY(-Math.PI / 2))
        .multiply(new THREE.Matrix4().makeScale(.98, 1, .83 / n)), output).box : b;
      for (const s of sides) {
        bed(s * .37, .23, 0, .045, .4, .8, steel);
        bed(s * .47, .593, 0, .047, .76, .956, enamel);
        bed(s * .47, .97, 0, .052, .056, .968, rail);
        bed(0, .632, s * .471, .73, .12, .046, rail);
      }
      bed(0, .42, 0, .91, .12, .95, ink);
      bed(0, .539, 0, .884, .143, .89, linen);
      bed(.108, .636, 0, .647, .078, .88, j % 2 ? faded : turquoise);
      bed(-.139, .681, 0, .071, .028, .87, enamel);
      bed(-.306, .665, 0, .218, .13, .714, 0xfff9eb);
    }
    return;
  }
  if (code === 'M09' || code === 'L19') {
    const n = wide ? 11 : 3;
    for (const side of wide ? sides : [1]) {
      const z = wide ? side * .19 : 0, scale = wide ? .327 : 1;
      b(0, .332, z, 1, .096, .22 * scale, ink);
      for (const s of sides) b(.396 * s, .18, z, .106 / n, .35, .67 * scale, steel);
      for (let j = 0; j < n; j++) {
        const x = (j + .5) / n - .5;
        const blue = j % 4 === 1 ? 0x528da6 : 0x396f94;
        b(x, .458, z + side * .057 * scale, .933 / n, .117, .854 * scale, blue);
        b(x, .743, z - side * .39 * scale, .917 / n, .511, .18 * scale, blue);
        b(x, .942, z - side * .39 * scale, .932 / n, .054, .207 * scale, steel);
      }
    }
    return;
  }
  if (code === 'M10' || code === 'L17') {
    const n = wide ? 4 : 1;
    b(0, .955, 0, 1, .051, .095, rail);
    for (let i = 0; i <= n; i++) {
      const x = (i / n - .5) * (1 - .037 / n);
      b(x, .51, 0, .03 / n, .96, .107, rail);
      b(x, .069, 0, .036 / n, .07, 1, ink);
    }
    for (let j = 0; j < n; j++) {
      const x = (j + .5) / n - .5;
      b(x, .562, 0, .96 / n, .762, .068, 0x689e97);
      for (let p = -2; p <= 2; p++) b(x + p * .17 / n, .562, 0, .091 / n, .759, .14, 0x91b9a4);
      b(x, .828, 0, .964 / n, .078, .16, enamel);
    }
    return;
  }
  if (code === 'S12') {
    for (const x of sides) for (const z of sides) {
      b(x * .445, .49, z * .407, .046, .91, .082, rail);
      c(x * .445, .052, z * .407, .099, .102, .156, ink);
    }
    for (const y of [.15, .491, .85]) b(0, y, 0, .987, .043, .995, steel);
    b(.14, .935, 0, .282, .129, .571, linen);
    b(-.28, .212, 0, .3, .12, .656, amber);
    return;
  }
  if (code === 'S13') {
    c(0, .082, 0, .79, .09, .79, ink);
    c(0, .47, 0, .177, .78, .177, rail);
    c(0, .85, 0, .96, .14, .96, steel);
    c(0, .93, 0, 1, .14, 1, faded);
    return;
  }
  if (code === 'L18') {
    // 手术台及侧置监护仪。灯架高度受原盒约束，不另占步行区。
    b(0, .091, 0, .62, .114, .5, ink);
    b(0, .3, 0, .314, .47, .269, steel);
    b(0, .54, 0, .766, .12, .599, enamel);
    b(.076, .64, 0, .599, .086, .513, faded);
    b(-.299, .646, 0, .142, .108, .503, linen);
    for (const s of sides) b(.05, .59, s * .32, .394, .047, .053, rail);
    b(-.436, .434, -.25, .12, .802, .39, enamel);
    b(-.436, .87, -.25, .127, .26, .107, ink);
    b(-.436, .87, -.189, .109, .203, .017, turquoise);
    b(-.436, .86, -.178, .087, .024, .011, linen);
    b(.42, .32, .348, .133, .609, .283, steel);
    c(.42, .649, .348, .093, .067, .18, amber);
    return;
  }
  if (code === 'L07') {
    b(0, .501, -.438, .981, .994, .124, ink);
    for (const x of sides) b(x * .482, .5, 0, .036, 1, 1, steel);
    for (let j = 0; j < 5; j++) {
      const y = .053 + j * .232;
      b(0, y, 0, 1, .033, 1, enamel);
      if (j === 4) break;
      for (let i = 0; i < 4; i++) {
        if ((i + j) % 4 === 2) continue;
        const h = (i + j) % 3 === 0 ? .102 : .163;
        b((i - 1.5) * .227, y + .017 + h / 2, .035, .211, h, .749, [linen, faded, amber][(i + j) % 3]);
      }
    }
    return;
  }
  // 药柜 / 储物柜
  b(0, .5, 0, .985, .982, .922, steel);
  b(0, .975, 0, 1, .05, 1, enamel);
  b(0, .051, 0, 1, .086, .983, ink);
  const n = wide ? 6 : 3;
  for (let j = 0; j < n; j++) {
    const x = (j + .5) / n - .5;
    b(x, .53, .47, .921 / n, .817, .045, j % 2 ? enamel : rail);
    b(x, .679, .488, .769 / n, .377, .017, glass);
    b(x, .758, .499, .687 / n, .02, .002, turquoise);
    b(x + .3 / n, .398, .49, .082 / n, .117, .02, ink);
    if (j === 0) cross(x, .287, .49, .46 / n, .166, .02);
  }
}

export function furnish(rooms) {
  const group = new THREE.Group();
  group.name = 'EXP-02 · 医院陈设';
  const batches = {box: [], round: [], dome: []};
  const collect = (kind, matrix, color) => batches[kind].push({matrix, color});
  for (const r of rooms) for (const o of r.obstacles || []) {
    const frame = new THREE.Matrix4().makeRotationY(THREE.MathUtils.degToRad(o.yaw || 0));
    frame.scale(new THREE.Vector3(o.w, o.h, o.d));
    frame.setPosition(r.center_m[0] + o.pos[0], (o.y ?? o.h / 2) - o.h / 2, r.center_m[1] + o.pos[1]);
    prop(o, frame, collect);
  }
  const material = new THREE.MeshLambertMaterial();
  for (const [kind, instances] of Object.entries(batches)) {
    if (!instances.length) continue;
    const mesh = new THREE.InstancedMesh(primitives[kind], material, instances.length);
    instances.forEach(({matrix, color}, i) => {
      mesh.setMatrixAt(i, matrix);
      mesh.setColorAt(i, color);
    });
    mesh.receiveShadow = true;
    group.add(mesh);
  }
  return group;
}

// 静态棋子，+Z 指向面朝方向；不同状态只更新整枚棋子的材质颜色和位置。
// 同类共享顶点，独立材质保证一个敌人的警觉和命中不会影响其它房间。
const pawnGeometries = new Map();
function pawnGeometry(type) {
  const position = [], normal = [], color = [];
  const {box: b, dome: s, round: c} = parts(new THREE.Matrix4(), (shape, matrix, tint) => {
    const primitive = primitives[shape], v = new THREE.Vector3();
    const normalMatrix = new THREE.Matrix3().getNormalMatrix(matrix);
    for (const index of primitive.index.array) {
      v.fromBufferAttribute(primitive.attributes.position, index).applyMatrix4(matrix).toArray(position, position.length);
      v.fromBufferAttribute(primitive.attributes.normal, index).applyNormalMatrix(normalMatrix).toArray(normal, normal.length);
      tint.toArray(color, color.length);
    }
  });
  const white = 0xffffff, high = 0xe8edf4, mid = 0xa2acbe, dark = 0x3c495e;
  const mint = 0x57ffd3;
  const player = type === 'player', nurse = type === 'nurse', giant = type === 'miniboss';
  if (player) {
    for (const i of sides) {
      const z = i * .138;
      b(i * .167, .132, z + .066, .242, .264, .389, ink);
      b(i * .167, .492, z, .22, .555, .282, faded);
      b(i * .39, 1.206, .078, .239, .293, .333, mint);
      b(i * .326, 1.119, .343, .215, .227, .465, enamel, 0, .133, -i * .39);
    }
    b(0, 1.045, 0, .659, .67, .511, mint);
    b(0, .86, 0, .679, .112, .53, ink);
    b(0, 1.093, -.345, .544, .619, .239, ink);
    b(0, 1.184, -.469, .39, .099, .023, mint);
    s(0, 1.649, 0, .678, .685, .679, white);
    c(0, 1.692, 0, .754, .209, .751, ink);
    c(0, 1.644, 0, .78, .062, .776, mint);
    s(0, 1.827, -.016, .774, .503, .764, mint);
    b(0, 2.065, -.039, .113, .036, .322, white);
    b(.11, 1.258, .662, .184, .208, .758, ink);
    b(.11, 1.347, .647, .136, .084, .483, rail);
    c(.11, 1.241, 1.073, .122, .276, .122, mint, 0, Math.PI / 2);
  } else if (giant) {
    // 抢救室的临时吞噬者用大口和一侧钩爪区别于地下巨蛇。
    for (const i of sides) {
      b(.369 * i, .399, 0, .494, .798, .649, mid);
      s(.779 * i, 1.535, 0, .702, .769, .741, white);
      b(.953 * i, 1.377, .435, .416, .523, 1.007, mid);
      b(.911 * i, 1.675, .453, .483, .163, .234, high);
      s(.497 * i, 2.354, -.084, .407, .847, .57, white, -.35 * i);
    }
    s(0, 1.443, 0, 1.72, 1.88, 1.388, high);
    s(0, 1.557, .534, 1.241, 1.315, .592, dark);
    for (let i = -1; i <= 1; i++) {
      b(i * .287, 1.974, .746, .16, .271, .188, white, -.2 * i);
      b(i * .287, 1.14, .746, .16, .19, .188, white, .2 * i);
    }
    b(-.967, 1.229, 1.153, .175, .182, .673, high);
    b(-.807, 1.229, 1.438, .39, .182, .163, high);
    b(-.672, 1.229, 1.327, .14, .182, .322, white);
  } else if (nurse) {
    for (const i of sides) {
      b(.152 * i, .369, 0, .16, .738, .198, mid);
      for (const j of sides) {
        b(i * .486, 1.402, .18 * j, .688, .126, .15, high, i * .52, 0, -i * j * .468);
        b(i * .879, 1.144, .402 * j, .131, 1.06, .127, mid, i * .298, -.39 * j);
      }
    }
    c(0, .794, 0, .888, .359, .759, mid);
    b(0, 1.211, 0, .538, .55, .422, dark);
    b(0, 1.096, .016, .568, .104, .445, white);
    s(0, 1.657, .122, .61, .642, .593, high);
    b(0, 1.914, .086, .748, .28, .545, white);
    b(0, 2.064, .074, .081, .024, .341, dark);
    b(0, 2.064, .074, .349, .024, .081, dark);
    for (const i of sides) b(i * .118, 1.672, .407, .137, .093, .076, dark);
  } else {
    for (const i of sides) {
      b(i * .162, .348, i * .12, .184, .696, .228, mid);
      b(i * .162, .101, i * .12 + .087, .215, .202, .356, dark);
      b(i * .35, 1.259 + i * .103, .369, .189, .235, .875, high, 0, -.098 * i);
      b(i * .35, 1.259 + i * .128, .66, .201, .248, .114, dark);
    }
    b(0, .995, .012, .598, .831, .42, white, 0, .173);
    b(0, 1.05, .042, .602, .168, .435, mid, 0, .173);
    s(.038, 1.678, .193, .709, .764, .696, high);
    b(.038, 1.694, .503, .544, .138, .115, dark, -.08);
    for (const i of sides) b(.038 + i * .132, 1.694, .567, .128, .052, .019, white);
  }
  const geo = new THREE.BufferGeometry();
  for (const [name, values] of Object.entries({position, normal, color})) {
    geo.setAttribute(name, new THREE.Float32BufferAttribute(values, 3));
  }
  return geo;
}

export function pawn(type) {
  const role = type === 'ranged_caster' ? 'nurse' : type === 'melee_chaser' ? 'zombie' : type;
  if (!pawnGeometries.has(role)) pawnGeometries.set(role, pawnGeometry(role));
  const group = new THREE.Group();
  group.name = type;
  const material = new THREE.MeshLambertMaterial({
    color: role === 'player' ? 0xffffff : 0x85a6c1,
    vertexColors: true
  });
  group.add(new THREE.Mesh(pawnGeometries.get(role), material));
  return group;
}
