// web本体（site-mimamoru）を www/ へコピーする。
// アプリ版では AdSense スクリプトを外す（アプリ内広告は AdMob。AdSense のアプリ内利用は規約違反）。
import { cpSync, rmSync, readFileSync, writeFileSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const src = join(root, '..', '..', 'pomodoro-app', 'site-mimamoru');
const dst = join(root, 'www');
if (!existsSync(join(src, 'index.html'))) throw new Error('site-mimamoru が見つかりません: ' + src);
rmSync(dst, { recursive: true, force: true });
cpSync(src, dst, { recursive: true });
const indexPath = join(dst, 'index.html');
let html = readFileSync(indexPath, 'utf8');
const before = html;
html = html.replace(/<script[^>]*pagead2\.googlesyndication\.com[^>]*><\/script>\n?/, '');
if (html === before) console.warn('注意: AdSense スクリプトが見つかりませんでした（既に無い？）');
writeFileSync(indexPath, html);
console.log('www/ へ同期完了（AdSense 除去済み）');
