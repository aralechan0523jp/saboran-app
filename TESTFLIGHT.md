# Macなしで TestFlight まで（GitHub Actions）

2026-12-21 用意。**まだ push していない。** 登録が終わったら、このフォルダを
GitHub リポジトリにして手動実行するだけで、GitHub の Mac がビルドして
TestFlight へ上げる。自分の Mac は要らない。

## 仕組み

- `.github/workflows/ios-testflight.yml`（手動実行のみ）
- web本体は公開リポジトリ `aralechan0523jp/sukiyaki-games` の `mimamoru/` から
  毎回コピーし、AdSense を外して `www/` にする（web版が正のまま）
- 署名は自動署名＋クラウド管理証明書。証明書ファイルの持ち回りなし
- ビルド番号は実行回数（`github.run_number`）で自動で増える
- 共有スキーム `App.xcscheme` を追加済み（これが無いと CI でビルドできない）

## 登録が終わったらやること（順番）

1. App Store Connect でアプリ作成
   （Bundle ID `jp.odimai.saboran`、名前は30文字制限に注意）
2. App Store Connect → ユーザーとアクセス → 統合 → App Store Connect API →
   Team Keys で APIキー生成。**役割は Admin**
   （クラウド署名で証明書を作るには Admin が要る。App Manager だと
   署名で落ちる。キーは後から役割を上げられないので最初から Admin）
   - `.p8` は1回しかダウンロードできない。大事に保管
   - Key ID と Issuer ID を控える
3. Team ID を控える（Developer アカウントのメンバーシップ詳細、10文字）
4. このフォルダを GitHub リポジトリへ push し、Settings → Secrets and
   variables → Actions に登録:
   - `ASC_API_KEY_ID` … Key ID
   - `ASC_API_ISSUER_ID` … Issuer ID
   - `ASC_API_KEY_BASE64` … `.p8` を base64 化した文字列
   - `APPLE_TEAM_ID` … Team ID
5. Actions タブ → iOS TestFlight → Run workflow
6. 数分〜十数分で TestFlight にビルドが現れる。iPhone の TestFlight
   アプリでインストールして実機確認

## 費用

- 公開リポジトリなら macOS ランナーは無料
- 非公開リポジトリは $0.062/分（無料枠 $12/月 ≒ 193分）。
  1回10分なら月19回ぶんは枠内
- アプリのコード自体は web版が公開済みなので公開でも中身はほぼ同じだが、
  Secrets は公開リポジトリでも暗号化され、フォークからは読めない。
  それでも気になるなら非公開リポジトリで枠内に収めるのが無難

## 穴・注意

- 初回は署名まわりで落ちる可能性がある（実ビルド未確認）。
  落ちたら Actions のログを見て直す。よくあるのは APIキーの役割不足
- アップロードには Xcode 26 以降が必須（2026-04-28〜）。
  `macos-latest` は Xcode 26.6 が標準なので満たす
- TestFlight の内部テストは審査なしで自分の iPhone に入れられる。
  外部テスト（他の人へ配布）は初回だけ簡易審査あり
- `.p8` や Secrets の値をリポジトリに直接書かないこと
