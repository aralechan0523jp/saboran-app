# みまもりサボらんタイマー アプリ化（Capacitor）準備

2026-12-21 作成。web本体は `../../pomodoro-app/site-mimamoru/` が正で、ここはアプリ版の土台。
**公開・push はしていない。** web版は無変更。

## できていること

- Capacitor 9 で iOS プロジェクト生成済み（`ios/App/App.xcodeproj`、SPM方式で CocoaPods 不要）
- `npm run sync-web` で web本体を `www/` へコピー（アプリ版では AdSense スクリプトを自動除去。アプリ内広告は AdMob、AdSense のアプリ内利用は規約違反のため）
- `npm run cap:sync` で同期＋iOSへ反映
- アプリ名「サボらん」、背景色 #fcf8ec、アイコン1024px 配置済み（512pxからの拡大。原本があれば差し替え推奨）
- プラグイン: @capacitor/app / splash-screen / status-bar
- **Bundle ID**: `jp.odimai.saboran`（2026-12-21 決定。`capacitor.config.ts` / Xcodeプロジェクト / `capacitor.config.json` に反映済み）。App Store Connect にアプリを作る前なら変更可、作った後は変更不可

## 要決定（のらさん）

1. **有料プランの価格**: 120円（仮表示のまま）／220円案は未決定
2. **トークン0の挙動**: サボらんのタイマーは使える／他機能は広告／みまもりの監視は0では使えない、の方向は話したが未実装・未確定

## 99ドル登録が終わったらやること

1. App Store Connect でアプリ作成（Bundle ID `jp.odimai.saboran`・名前「監視でスマホデトックス！？みまもりサボらんタイマー」※30文字制限に注意、要確認）
2. AdMob で iOS アプリ作成 → アプリID（ca-app-pub-…~…）とリワード広告ユニットIDを取得
   - `@capacitor-community/admob`（v9.1.1、Capacitor 9対応）を入れて「広告を見て +300」を本物のリワード広告に接続
   - ATT（トラッキング許可）ダイアログと `NSUserTrackingUsageDescription` が必要
3. 有料プラン: App Store Connect で自動更新サブスク作成＋課金プラグイン接続（特典=トークンが減らない）
4. トークン残高のサーバー保存＋ DeviceCheck でリセマラ対策（方針決定済み、未実装）
5. 予約通知（開始1分前・開始時刻、アプリ表示中は通知しない方針決定済み）: APNsキー＋プッシュ通知プラグイン＋サーバー側送信
6. 招待リンクをアプリで開けるようにする（Universal Links: ルートに apple-app-site-association が必要。招待リンクは現在 web のURLを共有している）
7. プライバシー表示（App Privacy）: Supabase保存データ・AdMobの収集項目を申告。プライバシーポリシーURLは公開済みのものが使える
8. スクリーンショット（6.9インチ等）、審査メモ（トークン0でも広告で即回復できる旨、みまもりはペア相手の画面である旨）
9. 実機確認・TestFlight 配布は Mac なしで可能: GitHub Actions の macOS ランナーでビルド→TestFlight アップロードするワークフローを用意済み（`.github/workflows/ios-testflight.yml`、手順は `TESTFLIGHT.md`、未 push・実ビルド未確認）。APIキーは Admin 役割で作ること（クラウド署名に必要）

## 穴・注意

- アプリ名30文字制限: 現在の正式名は25文字で収まる見込みだが、作成時に要確認
- Wake Lock は WKWebView で `navigator.wakeLock` が使えない可能性が高い → ネイティブ側で画面スリープ無効化（isIdleTimerDisabled）をタイマー中だけ有効にする実装が必要
- 終了音: バックグラウンド・画面ロック中は鳴らない可能性。コンセプト（画面表示したまま）とは合うが、休憩終了音の扱いは要確認
- localStorage はアプリ更新で残るが、削除で消える。トークン・プリセット・目標など端末保存分はサーバー保存移行が望ましい
- 匿名アカウントはアプリ削除で失われる（引き継ぎ用メール設定の案内が重要）
