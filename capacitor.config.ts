import type { CapacitorConfig } from '@capacitor/cli';

// Bundle ID: jp.odimai.saboran（2026-12-21 決定）
// appId は App Store Connect にアプリを作る前なら変更可。作った後は変更不可。
const config: CapacitorConfig = {
  appId: 'jp.odimai.saboran',
  appName: 'サボらん',
  webDir: 'www',
  backgroundColor: '#fcf8ec',
  ios: {
    contentInset: 'automatic',
  },
};

export default config;
