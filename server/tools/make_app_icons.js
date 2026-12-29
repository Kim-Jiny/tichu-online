'use strict';
/**
 * 앱 아이콘을 원본(flutter_app/assets_src/app_icons/*.png)에서 만든다.
 *
 *   cd server && node tools/make_app_icons.js
 *   cd ../flutter_app && dart run flutter_launcher_icons   # 기본 아이콘
 *
 * 기본 아이콘의 크기별 파일은 flutter_launcher_icons 가 만든다. 여기서는 그
 * 입력 두 장과, 설정에서 고르는 나머지 아이콘, 앱 안 미리보기를 만든다.
 */
const sharp = require('sharp');
const fs = require('fs');

const F = '../flutter_app/';
const SRC = F + 'assets_src/app_icons/';
const RES = F + 'android/app/src/main/res/';
const IOS = F + 'ios/Runner/Assets.xcassets/';
const ALTERNATES = ['blue', 'cream', 'gold', 'orange'];
const cap = (s) => s[0].toUpperCase() + s.slice(1);

const resize = (file, n) => sharp(file).resize(n, n, { kernel: 'lanczos3' });
const hex = ([r, g, b]) =>
  '#' + [r, g, b].map((c) => c.toString(16).padStart(2, '0')).join('').toUpperCase();

(async () => {
  const main = SRC + 'default.png';
  await resize(main, 1024).removeAlpha().png().toFile(F + 'assets/icon.png');
  await resize(main, 240).webp({ quality: 90 }).toFile(F + 'assets/icon.webp');

  // 적응형 아이콘은 108dp 중 가운데 72dp 만 보인다. 그림을 그 근처로 줄이고,
  // 바깥은 같은 그림을 흐리게 키워 채운다. 가장자리는 부드럽게 섞는다.
  const art = Math.round(1024 * 0.7);
  const mask = Buffer.from(
    `<svg width="${art}" height="${art}"><filter id="b"><feGaussianBlur stdDeviation="14"/></filter>` +
    `<rect x="28" y="28" width="${art - 56}" height="${art - 56}" rx="60" fill="#fff" filter="url(#b)"/></svg>`);
  const soft = await resize(main, art).ensureAlpha()
    .composite([{ input: mask, blend: 'dest-in' }]).png().toBuffer();
  const backdrop = await resize(main, 1024).blur(40).png().toBuffer();
  await sharp(backdrop).composite([{ input: soft, gravity: 'centre' }])
    .removeAlpha().png().toFile(F + 'assets_src/icon_foreground.png');

  fs.mkdirSync(RES + 'drawable-xxxhdpi', { recursive: true });
  const colors = [];
  for (const name of ALTERNATES) {
    const file = SRC + name + '.png';
    const { data } = await sharp(file).removeAlpha().extract({ left: 8, top: 8, width: 1, height: 1 })
      .raw().toBuffer({ resolveWithObject: true });
    colors.push(`    <color name="ic_bg_${name}">${hex(data)}</color>`);

    // 단색 바탕이라 그림을 줄여 같은 색 위에 올리면 이음매가 없다.
    const inner = await resize(file, 268).removeAlpha().png().toBuffer();
    await sharp({ create: { width: 432, height: 432, channels: 3, background: hex(data) } })
      .composite([{ input: inner, gravity: 'centre' }])
      .png({ palette: true, quality: 95 }).toFile(`${RES}drawable-xxxhdpi/ic_fg_${name}.png`);
    await resize(file, 192).png({ palette: true, quality: 95 })
      .toFile(`${RES}mipmap-xxxhdpi/ic_launcher_${name}.png`);
    fs.writeFileSync(`${RES}mipmap-anydpi-v26/ic_launcher_${name}.xml`,
      `<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
  <background android:drawable="@color/ic_bg_${name}"/>
  <foreground android:drawable="@drawable/ic_fg_${name}"/>
</adaptive-icon>
`);

    const set = `${IOS}AppIcon${cap(name)}.appiconset/`;
    fs.mkdirSync(set, { recursive: true });
    await resize(file, 1024).removeAlpha().png({ palette: true, quality: 95 }).toFile(set + 'icon.png');
    fs.writeFileSync(set + 'Contents.json', JSON.stringify({
      images: [{ filename: 'icon.png', idiom: 'universal', platform: 'ios', size: '1024x1024' }],
      info: { author: 'xcode', version: 1 },
    }, null, 2) + '\n');
  }
  fs.writeFileSync(RES + 'values/icon_colors.xml',
    `<?xml version="1.0" encoding="utf-8"?>\n<resources>\n${colors.join('\n')}\n</resources>\n`);

  for (const name of ['default', ...ALTERNATES]) {
    await resize(SRC + name + '.png', 180).webp({ quality: 90 })
      .toFile(`${F}assets/app_icons/${name}.webp`);
  }
})();
