<div align="center">

<img src="docs/assets/modiv-icon.png" alt="Modiv アプリアイコン" width="112" height="112" />

# Modiv (モディブ)

**100% 無料オープンソース macOS ネイティブプラットフォーム · 26種フラッグシップ · 削除残留 0 Byte**

*年間 $1,228 相当の有料・無料 Mac ユーティリティ 36種を、超軽量な Swift + Rust 単一アプリに統合しました。*

**[English](README.md)** &nbsp;|&nbsp; **[한국어](README.ko.md)** &nbsp;|&nbsp; **日本語** &nbsp;|&nbsp; **[简体中文](README.zh-CN.md)**

<br />

[![GitHub Stars](https://img.shields.io/github/stars/ezBuilder/modiv?style=for-the-badge&color=F59E0B&label=GitHub%20Star)](https://github.com/ezBuilder/modiv/stargazers)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-0EA5E9?style=for-the-badge)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B_Apple_Silicon_%2F_Intel-0F172A?style=for-the-badge)](https://github.com/ezBuilder/modiv/releases)
[![Swift & Rust](https://img.shields.io/badge/Swift_5.10_+_Rust-2563EB?style=for-the-badge)](Package.swift)
[![Flagships](https://img.shields.io/badge/公式ストア-26種スタジオ-0284C7?style=for-the-badge)](#主なフラッグシップ機能-26種)
[![Languages](https://img.shields.io/badge/多言語対応-8言語-334155?style=for-the-badge)](#8言語ネイティブ対応)
[![Sponsors](https://img.shields.io/badge/支援-GitHub_Sponsors-DB2777?style=for-the-badge)](https://github.com/sponsors/ezBuilder)

<br />

[最新リリースをダウンロード](https://github.com/ezBuilder/modiv/releases) &nbsp;&middot;&nbsp;
[GitHub で Star する](https://github.com/ezBuilder/modiv) &nbsp;&middot;&nbsp;
[新規モジュール申請](https://github.com/ezBuilder/modiv/issues/new?template=module-request.yml) &nbsp;&middot;&nbsp;
[バグ報告](https://github.com/ezBuilder/modiv/issues/new?template=bug-report.yml) &nbsp;&middot;&nbsp;
[機能要望](https://github.com/ezBuilder/modiv/issues/new?template=feature-request.yml)

<br />

> **Modiv が有料アプリの節約やメモリ削減に役立ったら、ぜひ右上の `Star` を 1 クリックしてください — 完全無料オープンソースを続ける最大の原動力になります。**

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-home-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-home-light.png" />
  <img src="docs/assets/hero-home-dark.png" alt="Modiv Bento ダッシュボード" width="100%" />
</picture>

</div>

---

## なぜ Modiv なのか？

多くの Mac ユーザーはクリップボード履歴、ウィンドウ配置、外部モニター DDC、MX Master マウス調整、バッテリー充電制限、ディスク整理のために **10〜20個の常駐アプリ**を導入しています。結果として数 GB のメモリを消費し、削除しても `~/Library` に設定ファイルが残ります。

**Modiv** はこれらを **GPL-3.0 ライセンスの完全無料オープンソース・単一ネイティブアプリ**に統合しました。

| 比較項目 | 個別アプリ 20〜36種導入 | **Modiv** |
|---|---:|---:|
| **常駐プロセス** | 12〜20個以上 (Logi Options+ 単体 829 MB) | **選択式コアエンジン 1個** (画面を閉じても動作) |
| **実測メモリ (`phys_footprint`)** | 1.5 GB 〜 3.0 GB+ | **約 47 MB** |
| **モジュール削除後の残留** | `~/Library/Preferences` 等に散乱 | **0 Bytes** (単一 Vault 完全隔離) |
| **プライバシー** | アカウント必須・クラウド送信 | **100% ローカル・透明なオープンソース** |
| **年間コスト** | **$1,228 / 年** | **$0 永久無料 (GPL-3.0)** |

---

## 主なフラッグシップ機能 (26種)

公式キュレーションストアから必要なツールだけ 1 クリック導入、または **Mac 必須パック / 開発者パック / ハードウェアパック / クリエイターパック**を一括導入できます。

- **ハードウェア & 入力**: **MX マウス Pro** (Logi Options+ 代替 HID++ 2.0)、**ディスプレイ DDC Pro** (Apple Silicon IOAVService 実測同期・RGB・HDR・回転・工場リセット)、**オーディオミキサー Pro** (ProcessTap・10バンド EQ)、**バッテリーガード** (80%上限・スリープ防止)、**入力・ポインタ Pro**
- **生産性 & ウィンドウ**: **クリップボード Pro** (FTS5・Vision OCR)、**ウィンドウスタジオ** (画面端ドラッグスナップ・17種ショートカット・AltTab)、**ファイル棚・ノッチ**、**オートフォルダ**、**テキスト拡張**、**スマート計算ノート**、**自動タイムトラッカー**、**スマートリンクルーター**、**ポップアップアクション**、**ダイアログ高速ジャンプ**
- **システム & メディア**: **システムモニター Pro** (P/Eコア・IOReport電力)、**Mac クリーナー** (Sunburst マップ・エージェント完全削除)、**ローカルポート・Docker**、**ネットガード Pro**、**キャプチャ・OCR**、**カレンダー・集中**、**プレゼンター**、**ウェルネス**、**PDF スタジオ**、**メディア変換・クリーンZIP**、**音声文字起こし・字幕**

---

## 8言語ネイティブ対応

macOS のシステム言語を自動検出し、タイトルバーまたは設定から即座に切替できます:
**한국어** · **English** · **日本語** · **简体中文** · **繁體中文** · **Español** · **Deutsch** · **Français**

---

## ビルド方法

```bash
swift test
bash scripts/build.sh
```

---

## コミュニティ · Star 応援 · リクエスト

- **GitHub Star で応援**: 右上の **Star** をクリックすると、より多くの Mac ユーザーに届きます。
- **新規モジュール申請**: [Module Request フォーム](https://github.com/ezBuilder/modiv/issues/new?template=module-request.yml)
- **バグ報告**: [Bug Report フォーム](https://github.com/ezBuilder/modiv/issues/new?template=bug-report.yml)
- **スポンサー支援**: [GitHub Sponsors](https://github.com/sponsors/ezBuilder)
- **お問い合わせ**: `builder.ez+modiv@gmail.com`

---

## Star History

<div align="center">
<a href="https://star-history.com/#ezBuilder/modiv&Date">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date" />
   <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=ezBuilder/modiv&type=Date" width="100%" />
 </picture>
</a>
</div>
