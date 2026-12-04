# `CoreGlyphsPrivate.bundle` からプライベート SF Symbols を抽出する

[`ExtractPrivateSymbols.swift`](./ExtractPrivateSymbols.swift) は、macOS の `CoreGlyphsPrivate.bundle` に含まれるプライベート SF Symbols を **SVG** および **PNG** として書き出す Swift CLI スクリプトです。

## ディレクトリ構成

| ファイル / フォルダ | 用途 |
| --- | --- |
| [`ExtractPrivateSymbols.swift`](./ExtractPrivateSymbols.swift) | シンボルをベクター SVG および/またはラスター PNG として一括・選択エクスポートする macOS 用 Swift CLI スクリプト。 |
| `extracted_symbols/svg/` | 抽出された `.svg` ファイル（シンボル名ごとに 1 ファイル）。 |
| `extracted_symbols/png/` | 抽出された `.png` ファイル（シンボル名ごとに 1 ファイル）。 |

---

## 参照バンドルの概要

このスクリプトはフレームワーク内のバンドルを直接読み込みます：

```text
/System/Library/PrivateFrameworks/SFSymbols.framework/Versions/A/Resources/CoreGlyphsPrivate.bundle
```

（macOS 上では `/System/Library/CoreServices/CoreGlyphsPrivate.bundle` からもシンボリックリンクされています。）

`Contents/Resources/` 内の主なファイル：

- **`Assets.car`** — `Image` と `Vector Glyph` の両方のレンディションを格納するコンパイル済みアセットカタログ。
- **`name_availability.plist`** — `symbols`（シンボル名とリリースバージョン例 `'2025'`、`'2026.1'` のマッピング辞書）および `year_to_release` をトップレベルキーに持つプロパティリスト。
- **`symbol_order.plist`** — シンボル名が並んだ配列。
- その他のメタデータ plist / strings（`container_recipes.plist`、`name_aliases.strings`、`nofill_to_fill.strings`、`semantic_to_descriptive_name.strings`、`symbol_categories.plist`、`symbol_search.plist`）。

> [!NOTE]
> `name_availability.plist` には `apple.silicon` や `apple.books` のような可読な名前のほか、UUID のような難読化されたシンボル識別子（例: `0828E54B965E418AB42353CA91BFBBEE`）も含まれています。

---

## 前提条件

- **macOS**（`swift` CLI および **AppKit** が利用可能であること：Xcode または Xcode Command Line Tools）
- `/System/Library/PrivateFrameworks/SFSymbols.framework/Versions/A/Resources/CoreGlyphsPrivate.bundle` への読み取り権限
- `ExtractPrivateSymbols.swift` が置かれたディレクトリ（または指定した出力先）への書き込み権限

---

## 抽出スクリプトの実行方法

`swift` コマンドで直接実行します：

```bash
swift ExtractPrivateSymbols.swift
```

または実行権限を付与して実行します：

```bash
chmod +x ExtractPrivateSymbols.swift
./ExtractPrivateSymbols.swift
```

起動すると、対話形式で以下を順番に質問します：

1. **エクスポート形式**（`1: SVG`、`2: PNG`、`3: Both`、デフォルト: `1`）
2. **ポイントサイズ**（正の数値、デフォルト: `1024`）
3. **シンボルのウェイト**（`1: ultraLight` 〜 `9: black`、`1`〜`9` またはウェイト名で指定可能、デフォルト: `4: regular`）
4. **出力先ディレクトリ**（`~` や相対パスに対応、デフォルト: `<スクリプトのディレクトリ>/extracted_symbols`）
5. **エクスポート対象のシンボル選択**：
   - **Enter** のみで、利用可能な全シンボルをエクスポート
   - **`list`**（または `?`）を入力すると、利用可能な全シンボル名を一覧表示
   - **`save`** を入力すると、利用可能な全シンボル名を `<output_dir>/available_symbols.txt` に保存
   - **検索クエリ**を入力すると、一致するシンボル名を番号付きで表示し、単一指定（`1`）、複数指定（`1,3`）、完全一致名、または `all` でエクスポート

出力ファイルは指定した出力先ディレクトリ配下のサブディレクトリに保存されます：

- `<output_dir>/svg/<symbol.name>.svg`
- `<output_dir>/png/<symbol.name>.png`

### 実行例

```text
Export format [1: SVG, 2: PNG, 3: Both] (default: 1): 1
Point size (default: 1024): 512
Symbol weight [1: ultraLight, 2: thin, 3: light, 4: regular, 5: medium, 6: semibold, 7: bold, 8: heavy, 9: black] (default: 4: regular): bold
Output directory (default: .../extracted_symbols): ./out
Symbols to export (1902 available):
  [Enter]  Export all available symbols
  list     Print all available symbol names
  save     Save all available symbol names to available_symbols.txt
  <query>  Search symbols by name and pick matches to export
Selection: apple.silicon
Found 2 matching symbols:
  [1] apple.silicon
  [2] apple.silicon.fill
Enter number(s) (e.g. 1 or 1,3), exact name, 'all' (default), or 'r' to search again: 1
Exporting 1 symbol(s) as SVG at 512.0pt (bold) to .../out...
Extracted SVG: 1
Failed: 0
```

> [!TIP]
> 高解像度（`1024pt`、`@2x`）の PNG をすべてエンコードする場合、シングルスレッド処理のため数分かかります。SVG のみの出力であれば数秒で完了します。

---

## `ExtractPrivateSymbols.swift` の仕組み

### 1. 起動時プロンプトとバンドル読み込み

1. `Bundle(path: "/System/Library/PrivateFrameworks/SFSymbols.framework/Versions/A/Resources/CoreGlyphsPrivate.bundle")` でバンドルを読み込みます。
2. `Contents/Resources/name_availability.plist` を読み込み、`plist["symbols"]` のキーをアルファベット順にソートして `allSymbolNames` を作成します。
3. エクスポート形式（`promptExportFormat()`）、ポイントサイズ（`promptPointSize()`）、ウェイト（`promptSymbolWeight()`）、出力先ディレクトリ（`promptOutputDirectory(defaultURL:)`）、シンボルの一覧表示・検索・選択（`promptSymbolSelection(availableNames:outputBaseURL:)`）を対話的に受け付けます。
4. 選択された形式に応じて、出力先ディレクトリ配下に `svg/` や `png/` サブディレクトリを作成します。
5. `NSImage.SymbolConfiguration(pointSize: pointSize, weight: symbolWeight.nsWeight)` を構築します。

### 2. シンボルの読み込みと設定適用

選択された各シンボル名について、バンドルから画像を読み込み、指定した設定を適用します：

```swift
guard let baseImage = bundle.image(forResource: name) else { ... }
let configured = baseImage.withSymbolConfiguration(config) ?? baseImage
```

`bundle.image(forResource:)` は `NSSymbolImageRep` を保持する `NSImage` を返します。`NSImage.SymbolConfiguration(pointSize: pointSize, weight: symbolWeight.nsWeight)` を適用することで、抽出前にベクターシンボルのサイズとウェイトを反映できます。

### 3. `vectorGlyph.monochromeLayers` を使ったベクター SVG 抽出

標準の AppKit PDF 出力（`NSImageView.dataWithPDF(inside:)` や `CGPDFContext` への描画）では、`NSSymbolImageRep` がベクターパスではなく埋め込みビットマップ画像（`/Im1 Do`）としてラスター化されます。また `outlinePath` 単体では透過マスク用のイレースレイヤー（`isEraserLayer == true` かつ `opacity == 0.0`）も塗りつぶしパスとして連結されてしまうため、本スクリプトでは次の処理を行います：

1. `configured.representations.first`（`NSSymbolImageRep`）の `vectorGlyph` から `monochromeLayers` を取得し、`composeMonochromePath(from:)` でペインターズオーダー（背面から前面）に `CGPath` を合成します（`monochromeLayers` が取得できない場合のみ `outlinePath` にフォールバックします）。
   - サブレイヤーを持つグループレイヤーは再帰的に合成します。
   - `isEraserLayer == true` のレイヤーは `subtracting(_:using: .winding)` で背景パスをくり抜きます。
   - `opacity > 0` のレイヤーは `union(_:using: .winding)` でパスを結合します（そのため `opacity == 0.0` のイレースレイヤーは純粋な透過マスクとして機能します）。
2. **座標の正規化（`svgString(from:fillRule:)`）**:
   - `bounds = cgPath.boundingBoxOfPath` を取得します。
   - グリフが `viewBox="0 0 <width> <height>"` 内の `(0, 0)` から始まるよう、すべての座標を `(-bounds.minX, -bounds.minY)` だけ平行移動します。
   - **Y 軸の反転は行いません**：`CUIVectorGlyphLayer.shape` および `outlinePath` はすでに上から下（`+y` が下向き）の座標系を使用しているため、SVG の座標系とそのまま一致します（反転すると上下逆になります）。
   - `CGPathElementType` の各要素を SVG パスコマンドへ変換します：
     - `.moveToPoint` → `M x y`
     - `.addLineToPoint` → `L x y`
     - `.addCurveToPoint` → `C x1 y1 x2 y2 x y`
     - `.addQuadCurveToPoint` → `Q x1 y1 x y`
     - `.closeSubpath` → `Z`
   - `<path fill="#000000" fill-rule="..." d="..."/>` として出力します。
   - 座標値は `formatNumber(_:)` で小数点以下最大 3 桁に丸め、末尾の不要な `0` を除去します。

### 4. ラスター PNG 抽出

`pngData(from:)` は設定済みの `NSImage` を透過背景の PNG に変換します：

1. `image.cgImage(forProposedRect: &rect, context: nil, hints: nil)` を呼び出します。
2. 得られた `CGImage` を `NSBitmapImageRep(cgImage:)` でラップします。
3. `.representation(using: .png, properties: [:])` で PNG データへシリアライズします。

---

## スケールファクターと出力サイズ

`backingScaleFactor == 2.0` の標準的なデスクトップ環境で `pointSize = 1024` として実行すると、`NSSymbolImageRep` にディスプレイのスケールファクターが適用されます：

- **`apple.silicon.svg`**: `width="2011.72" height="2011.72" viewBox="0 0 2011.72 2011.72"`（1x 環境では `outlinePath` のバウンズは `1005.86 × 1005.86`）。SVG はベクター形式のため、`viewBox` に基づき任意のサイズへ劣化なく拡大・縮小できます。
- **`apple.silicon.png`**: `2522 × 2370` px（1x 環境では `1262 × 1184` px）。アラインメント余白を含むシンボル全体のフレームサイズと一致します。

---

## カスタマイズ

必要に応じて [`ExtractPrivateSymbols.swift`](./ExtractPrivateSymbols.swift) を直接編集できます：

- **`name_availability.plist` の代わりに `symbol_order.plist` を使う**: `symbol_order.plist`に含まれるシンボルを対象にしたい場合は、`symbol_order.plist` を `[String]` として読み込みます。
- **SVG の `fill` カラーを固定しない**: Web アプリで CSS の `color` に追従させたい場合は、`svgString(from:)` 内の `fill="#000000"` を `fill="currentColor"` に変更します。

---

## 検証結果の概要

macOS 27.2 で生成された出力に対して以下を確認済みです：

- **抽出件数**: `.svg` ファイル `1,902` 件および `.png` ファイル `1,902` 件（失敗 `0` 件）。
- **SVG 妥当性**: 全 `1,902` 件の `.svg` ファイルが XML として正常に解析でき、空でない `<path d="..."/>` を持つことを確認。
- **PNG 整合性**: 全 `1,902` 件の `.png` ファイルが空でないことを確認（例: `apple.silicon.png` は `2522 × 2370` px）。
- **描画確認**: `apple.silicon` や `apple.books` などのレンダリング結果から、上下の向き・切り抜き・バウンズが正常であることを確認。

---

## 制限事項・注意点

> [!WARNING]
>- **非公開アセットおよび非公開セレクタ**: `CoreGlyphsPrivate.bundle` および `NSSymbolImageRep` の `vectorGlyph` / `outlinePath` セレクタは Apple の非公開実装であり、今後の macOS アップデートでパスや動作が変更される可能性があります。
>- **モノクロ単一パスへの展開**: `composeMonochromePath(from:)` はシンボルのモノクロレイヤー（透過イレースマスク適用後）を単一の `<path>` として出力します。`Assets.car` 内のマルチカラーや階層（Hierarchical）レイヤー情報は色別・不透明度別の `<path>` には分割されません。
>- **ライセンス・利用規約**: `CoreGlyphsPrivate.bundle` 内のシンボルは Apple の著作物です。ご自身の配布物にプライベート SF Symbolsを組み込むと、 Apple の知的財産権を侵害する可能性があります。利用にあたっては自己責任で、 Apple の規約・ガイドラインに従ってください。このスクリプトは教育および研究目的でのみ使用することを意図しています。
