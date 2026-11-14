// 生成 design-refs/theme-data.js：四套主题预览的全部色值，并打印对比度表。
// 用法：node design-refs/tools/theme-build.mjs [--dart]
//   --dart 另外生成 day_art/lib/theme/artist_palettes.g.dart（第 5 套「定稿 · 同色系」的六个艺术家主题）。
// 取色来源见 Day_Art_Settings_Theme_Plan.md §4。所有数值在此计算，预览图与规划文档均引用本文件输出。
import { writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const hex = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
const toHex = (c) => '#' + c.map((v) => Math.round(Math.max(0, Math.min(255, v))).toString(16).padStart(2, '0')).join('').toUpperCase();
const mix = (a, b, t) => toHex(hex(a).map((v, i) => v + (hex(b)[i] - v) * t));
const lin = (v) => { v /= 255; return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; };
const lum = (h) => { const [r, g, b] = hex(h).map(lin); return 0.2126 * r + 0.7152 * g + 0.0722 * b; };
export const contrast = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05); };
// 朝黑或白逐步调整，直到对所有底色的对比度达标。
// 每步四舍五入可能原地不动（例如 #F3F3F3 朝白 4% 仍是 243）；此时每个通道朝目标挪 1。
const reach = (color, grounds, min, toward) => {
  let c = color;
  for (let i = 0; i < 60 && grounds.some((g) => contrast(c, g) < min); i++) {
    const next = mix(c, toward, 0.04);
    c = next !== c ? next : toHex(hex(c).map((v, k) => v + Math.sign(hex(toward)[k] - v)));
  }
  return c;
};
const alpha = (h, a) => h + Math.round(a * 255).toString(16).padStart(2, '0').toUpperCase();

// 现有四套（day_art/lib/theme/tokens.dart），原样保留。
const BASE = {
  lime: { name: '石灰', note: '浅 · 朱砂', mode: 'light', bg: '#F1F1EF', s1: '#FFFFFF', s2: '#E9E9E7', t1: '#171717', t2: '#525252', t3: '#737373', accent: '#A8371F', onAccent: '#FFFFFF' },
  linen: { name: '亚麻', note: '浅 · 赭石', mode: 'light', bg: '#F0ECE4', s1: '#FDFBF7', s2: '#E8E2D7', t1: '#1F1B16', t2: '#5E554A', t3: '#7B7266', accent: '#7D5A12', onAccent: '#FFFFFF' },
  graphite: { name: '石墨', note: '深 · 朱砂', mode: 'dark', bg: '#141415', s1: '#19191B', s2: '#232325', t1: '#EDEDED', t2: '#A1A1A6', t3: '#85858B', accent: '#E8785D', onAccent: '#141415' },
  night: { name: '夜展', note: '深 · 金箔', mode: 'dark', bg: '#0B0D14', s1: '#11141C', s2: '#1A1E28', t1: '#EEF0F5', t2: '#A3A9B8', t3: '#7A8296', accent: '#D1AB62', onAccent: '#0B0D14' },
};
const finish = (t) => ({
  ...t,
  line: alpha(t.t1, 0.08),
  button: t.t1,
  onButton: t.mode === 'light' ? t.s1 : t.bg,
  glass: alpha(t.mode === 'light' ? t.s1 : t.s2, 0.6),
});

// 六幅画的取色（scratch 取样结果，见规划文档 §4.2）。
const ART = {
  sunrise: { name: '日出', artist: '莫奈', work: '印象·日出', year: '1872', img: 'sunrise.jpg',
    strip: ['#2A3D31', '#4E7075', '#8FA3A1', '#C98B6E', '#B8432B'],
    wallL: '#D6DEDC', inkL: '#22302E', wallD: '#1F2B2A', paperD: '#E4EBE8', accent: '#B8432B', accentD: '#E0704E', second: '#4E7075' },
  haystack: { name: '草垛', artist: '莫奈', work: '干草垛·夏末', year: '1890–91', img: 'haystack.jpg',
    strip: ['#6A90B0', '#6AA190', '#CFC197', '#B7A171', '#C36B56'],
    wallL: '#EAE4D4', inkL: '#2E2A26', wallD: '#26221F', paperD: '#EFE8DA', accent: '#C36B56', accentD: '#DB8A74', second: '#6A90B0' },
  starry: { name: '星月夜', artist: '梵高', work: '星月夜', year: '1889', img: 'starry.jpg',
    strip: ['#1D2121', '#2F438A', '#3C5795', '#547894', '#C1A61B'],
    wallL: '#DDE3EE', inkL: '#18203A', wallD: '#131A2C', paperD: '#E8ECF4', accent: '#C1A61B', accentL: '#2F438A', second: '#3C5795' },
  wave: { name: '浪', artist: '葛饰北斋', work: '神奈川冲浪里', year: '约 1831', img: 'wave.jpg',
    strip: ['#203F64', '#266B99', '#9AA19D', '#F3E3C1', '#EBB794'],
    wallL: '#F1E9D6', inkL: '#16283D', wallD: '#111E2D', paperD: '#F3EBD6', accent: '#203F64', accentD: '#7FB0D4', second: '#C98E6B' },
  pearl: { name: '珍珠', artist: '维米尔', work: '戴珍珠耳环的少女', year: '约 1665', img: 'pearl.jpg',
    strip: ['#21170B', '#40749D', '#8E7958', '#BD9A69', '#EBD3BA'],
    wallL: '#EFE7DA', inkL: '#21170B', wallD: '#1B140C', paperD: '#EBDCC6', accent: '#40749D', second: '#BD9A69' },
  jiangshan: { name: '青绿', artist: '王希孟', work: '千里江山图', year: '1113', img: 'jiangshan.jpg',
    strip: ['#3E3F20', '#316F96', '#4D756D', '#A1864E', '#E2CC9A'],
    wallL: '#EBE0C8', inkL: '#2B2A1C', wallD: '#1C1F17', paperD: '#E9DDBF', accent: '#316F96', second: '#4D756D' },
};

// k = 画作颜色进入底色的比例：1 = 直取，0 = 中性。
function tinted(id, mode, k, neutral) {
  const a = ART[id];
  const n = BASE[neutral ?? (mode === 'light' ? 'lime' : 'graphite')];
  const light = mode === 'light';
  const wall = light ? a.wallL : a.wallD;
  const bg = mix(n.bg, wall, k);
  const s1 = light ? mix('#FFFFFF', wall, k * 0.3) : mix(n.s1, mix(wall, '#FFFFFF', 0.03), k);
  const s2 = light ? mix(n.s2, mix(wall, '#000000', 0.05), k) : mix(n.s2, mix(wall, '#FFFFFF', 0.07), k);
  const t1 = light ? mix(n.t1, a.inkL, k) : mix(n.t1, a.paperD, k);
  const far = light ? '#000000' : '#FFFFFF';
  const t2 = reach(mix(t1, bg, 0.32), [bg, s1, s2], 5.5, far);
  const t3 = reach(mix(t1, bg, 0.48), [bg, s1], 4.5, far);
  const src = light ? (a.accentL ?? a.accent) : (a.accentD ?? a.accent);
  const accent = reach(src, [bg, s1, s2], 4.5, far);
  const onAccent = contrast('#FFFFFF', accent) >= 4.5 ? '#FFFFFF' : bg;
  return finish({ id, name: a.name, note: `${a.artist}《${a.work}》`, mode, bg, s1, s2, t1, t2, t3, accent, onAccent, src, art: id });
}
// 第 4 套：底色不动，只换点缀色。
function accentOnly(id, baseId) {
  const a = ART[id], b = BASE[baseId];
  const light = b.mode === 'light';
  const src = light ? (a.accentL ?? a.accent) : (a.accentD ?? a.accent);
  const accent = reach(src, [b.bg, b.s1, b.s2], 4.5, light ? '#000000' : '#FFFFFF');
  const onAccent = contrast('#FFFFFF', accent) >= 4.5 ? '#FFFFFF' : b.bg;
  return finish({ ...b, id: `${baseId}+${id}`, name: a.name, note: `${a.artist}《${a.work}》`, accent, onAccent, src, art: id, base: baseId });
}

// 定稿 v2（负责人 2026-11-13 第三轮）：界面色系 = 画作最突出的颜色，墙与侧栏同一色相，只差明度；
// 点缀 = 画里与主色形成对比的另一种特征色。要调某个主题，只改 FINAL 再重跑。
const FINAL = {
  //           明暗     主色（取自画）       点缀（取自画）
  sunrise:   { mode: 'light', hue: '#4E7075', accent: '#D4502E' }, // 晨雾与水面的青蓝 · 太阳橙红
  haystack:  { mode: 'light', hue: '#C36B56', accent: '#6A90B0' }, // 草垛的砖粉 · 阴影蓝紫
  starry:    { mode: 'dark',  hue: '#2F438A', accent: '#E3BF2E' }, // 钴蓝夜空 · 月亮黄
  wave:      { mode: 'dark',  hue: '#266B99', accent: '#EBB794' }, // 普鲁士蓝 · 天边肉粉
  pearl:     { mode: 'light', hue: '#BD9A69', accent: '#40749D' }, // 外衣赭黄 · 头巾蓝
  jiangshan: { mode: 'light', hue: '#4D756D', accent: '#B07A2E' }, // 青绿山色 · 绢本赭金
};
// 明度表：浅色主题墙 86%、侧栏 80%；深色主题墙 13%、侧栏 18%。饱和度沿用主色，浅色略提（≤ 48%）。
const L = { light: { wall: 0.87, side: 0.81, s1: 0.95, s2: 0.80, ink: 0.15 }, dark: { wall: 0.13, side: 0.18, s1: 0.17, s2: 0.23, ink: 0.93 } };
const toHsl = (h) => { const [r, g, b] = hex(h).map((v) => v / 255); const mx = Math.max(r, g, b), mn = Math.min(r, g, b), l = (mx + mn) / 2;
  if (mx === mn) return [0, 0, l]; const d = mx - mn, s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
  const hh = mx === r ? (g - b) / d + (g < b ? 6 : 0) : mx === g ? (b - r) / d + 2 : (r - g) / d + 4; return [hh * 60, s, l]; };
const hsl = (h, s, l) => { const k = (n) => (n + h / 30) % 12, a = s * Math.min(l, 1 - l);
  return toHex([0, 8, 4].map((n) => 255 * (l - a * Math.max(-1, Math.min(k(n) - 3, 9 - k(n), 1))))); };
function finalTheme(id) {
  const a = ART[id], f = FINAL[id], light = f.mode === 'light', m = L[f.mode];
  const [h, sat] = toHsl(f.hue);
  const S = light ? Math.min(sat * 1.15, 0.48) : Math.min(sat * 1.1, 0.55);
  const far = light ? '#000000' : '#FFFFFF';
  const bg = hsl(h, S, m.wall), side = hsl(h, S, m.side);
  const s1 = hsl(h, S * (light ? 0.7 : 0.9), m.s1), s2 = hsl(h, S, m.s2);
  const t1 = reach(hsl(h, light ? Math.min(S, 0.35) : 0.22, m.ink), [bg, side, s1, s2], 10, far);
  const t2 = reach(mix(t1, bg, 0.32), [bg, side, s1, s2], 5.5, far);
  const t3 = reach(mix(t1, bg, 0.46), [bg, side, s1], 4.5, far);
  const accent = reach(f.accent, [bg, side, s1], 3.0, far);          // 填色（开关、选中框、进度条），上面不放字
  const accentInk = reach(f.accent, [bg, side, s1, s2], 4.5, far);   // 文字与链接
  const base = finish({ id, name: a.name, note: `${a.artist}《${a.work}》`, mode: f.mode, bg, s1, s2, t1, t2, t3, accent, onAccent: light ? '#FFFFFF' : bg, src: f.accent, art: id });
  return { ...base, hue: f.hue, accentSrc: f.accent, accentInk, side, sideT1: t1, sideT2: t2, sideT3: t3,
    sideSel: light ? alpha('#FFFFFF', 0.55) : alpha('#FFFFFF', 0.10), sideLine: alpha(t1, 0.08) };
}
const ids = Object.keys(ART);
const bases = Object.entries(BASE).map(([id, b]) => finish({ id, ...b }));
const modes1 = { sunrise: 'light', haystack: 'light', starry: 'dark', wave: 'light', pearl: 'dark', jiangshan: 'light' };
const modes2 = { ...modes1, sunrise: 'dark', wave: 'dark' };
const SETS = [
  { id: 1, title: '直取', unslop: false, k: 1, themes: ids.map((i) => tinted(i, modes1[i], 1)) },
  { id: 2, title: '淡染', unslop: false, k: 0.5, themes: ids.map((i) => tinted(i, modes2[i], 0.5, modes2[i] === 'light' ? 'linen' : 'graphite')) },
  { id: 3, title: '中性墙', unslop: true, k: 0.14, themes: ids.map((i) => tinted(i, modes1[i], 0.14, modes1[i] === 'light' ? 'linen' : 'graphite')) },
  { id: 5, title: '定稿 · 同色系', unslop: true, k: 1, themes: Object.keys(ART).map(finalTheme) },
  { id: 4, title: '底色 × 点缀', unslop: true, k: 0, themes: ids.map((i) => accentOnly(i, 'linen')), darkThemes: ids.map((i) => accentOnly(i, 'graphite')) },
];

const here = dirname(fileURLToPath(import.meta.url));
writeFileSync(join(here, '..', 'theme-data.js'),
  '// 由 tools/theme-build.mjs 生成，勿手改。\nwindow.THEME = ' + JSON.stringify({ bases, art: ART, sets: SETS }, null, 1) + ';\n');

// --dart：把定稿（第 5 套）写成 Dart 常量。玻璃边、高光、投影浅色沿用亚麻、深色沿用石墨（tokens.dart 里的共享常量）。
if (process.argv.includes('--dart')) {
  const argb = (h) => { const v = h.slice(1).toUpperCase(); return '0x' + (v.length === 8 ? v.slice(6) + v.slice(0, 6) : 'FF' + v); };
  const col = (h) => `Color(${argb(h)})`;
  const fin = SETS.find((x) => x.id === 5).themes;
  const out = [
    '// GENERATED by design-refs/tools/theme-build.mjs --dart from its FINAL table',
    '// (set 5 「定稿 · 同色系」, Day_Art_Settings_Theme_Plan.md §4). Do not edit by',
    '// hand: change FINAL or the lightness table L, rerun with --dart (plan §4.5).',
    '',
    "import 'package:material_ui/material_ui.dart';",
    '',
    "import 'tokens.dart';",
    '',
    '/// The painting behind an artist theme.',
    'class ArtistTheme {',
    '  const ArtistTheme({required this.name, required this.artist, required this.work, required this.year, required this.image, required this.hue, required this.accentSource});',
    '  final String name;',
    '  final String artist;',
    '  final String work;',
    '  final String year;',
    '',
    '  /// Thumbnail for the appearance card (assets/themes/).',
    '  final String image;',
    '',
    '  /// Colours sampled from the painting: interface hue and accent.',
    '  final Color hue;',
    '  final Color accentSource;',
    '}',
    '',
    'const artistThemes = <DayArtPalette, ArtistTheme>{',
    ...fin.map((t) => { const a = ART[t.id]; return `  DayArtPalette.${t.id}: ArtistTheme(name: '${a.name}', artist: '${a.artist}', work: '${a.work}', year: '${a.year}', image: 'assets/themes/${a.img}', hue: ${col(t.hue)}, accentSource: ${col(t.accentSrc)}),`; }),
    '};',
    '',
    'const artistPalettes = <DayArtPalette, DayArtColors>{',
    ...fin.flatMap((t) => {
      const light = t.mode === 'light', g = light ? 'light' : 'dark';
      return [
        `  DayArtPalette.${t.id}: DayArtColors(`,
        `    brightness: Brightness.${g},`,
        ...['bg', 'side', 's1', 's2', 't1', 't2', 't3', 'line', 'accent', 'accentInk', 'onAccent', 'button', 'onButton', 'glass', 'sideSel']
          .map((k) => `    ${k}: ${col(t[k])},`),
        `    glassEdge: DayArtColors.${g}GlassEdge,`,
        `    glassHighlight: DayArtColors.${g}GlassHighlight,`,
        `    glassShadow: DayArtColors.${g}GlassShadow,`,
        '  ),',
      ];
    }),
    '};',
    '',
  ];
  const dartPath = join(here, '..', '..', 'day_art', 'lib', 'theme', 'artist_palettes.g.dart');
  writeFileSync(dartPath, out.join('\n'));
  console.log(`wrote ${dartPath}`);
}

const f = (n) => n.toFixed(1).padStart(5);
for (const set of [{ id: 0, title: '现有', themes: bases }, ...SETS]) {
  console.log(`\n第 ${set.id} 套 ${set.title}\n  主题        模式  bg      s1      s2      t1      t2      t3      accent  | t1/bg t2/bg t2/s2 t3/bg t3/s1 t3/s2 ac/bg ac/s1 ac/s2 on/ac`);
  for (const t of [...set.themes, ...(set.darkThemes ?? [])]) {
    const c = (a, b) => f(contrast(a, b));
    if (t.side) console.log(`  ${t.name.padEnd(4, '　')} 侧栏 ${t.side} 字 ${t.sideT1}/${t.sideT2}/${t.sideT3} 对比 ${c(t.sideT1, t.side)}${c(t.sideT2, t.side)}${c(t.sideT3, t.side)} | 点缀文字 ${t.accentInk} 对 bg/s1/s2 ${c(t.accentInk, t.bg)}${c(t.accentInk, t.s1)}${c(t.accentInk, t.s2)} | 按钮 ${t.button} 对 bg ${c(t.button, t.bg)} 字 ${c(t.onButton, t.button)} | 白字压点缀文字色 ${c('#FFFFFF', t.accentInk)}`);
    console.log(`  ${t.name.padEnd(4, '　')} ${t.mode.padEnd(5)} ${t.bg} ${t.s1} ${t.s2} ${t.t1} ${t.t2} ${t.t3} ${t.accent} |${c(t.t1, t.bg)} ${c(t.t2, t.bg)} ${c(t.t2, t.s2)} ${c(t.t3, t.bg)} ${c(t.t3, t.s1)} ${c(t.t3, t.s2)} ${c(t.accent, t.bg)} ${c(t.accent, t.s1)} ${c(t.accent, t.s2)} ${c(t.onAccent, t.accent)}`);
  }
}
