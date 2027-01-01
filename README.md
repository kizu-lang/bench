# bench

Kizu の compiler と生成コードの性能・build cache サイズ・コード品質を Rust・C・Zig・Go と比べます。
すべての公開数値は **Google Colab Linux x86_64 の決定論計測（`valgrind --tool=cachegrind --cache-sim=no` 実行命令数 `Ir` + 正確な build cache MB + `.text` バイト数 + レジスタ spill 数）** の単一トラックに統一しています。

- ダッシュボード: [https://kizu-lang.github.io/bench/](https://kizu-lang.github.io/bench/)
- Discussions: [https://github.com/kizu-lang/bench/discussions](https://github.com/kizu-lang/bench/discussions)（質問・不具合報告・アイデアはこちらへ。外部からの PR・issue は受け付けていません）
- スナップショット生データ: `results/colab/*.json`

## 測るもの（0%-Noise 単一トラック）

| | 内容 |
|---|---|
| Runtime `Ir` | `runtime/` の All 17（Classic 6、Medium 3、Systems 8）の Valgrind 実行命令数 `Ir` と C 比の幾何平均 |
| Compile `Ir` | `compile/gen.py` が作る同形プロジェクト（既定 `m40` ≈ 28k LOC）の `cold` / `1-fn edit` / `noop` / `check` 実行命令数 `Ir` |
| Build Cache | `m40` の cold build 直後の正確な inode 重複排除バイト数（`KIZU_CACHE_DIR`、Rust `target/`、C `.o`、Zig cache、`GOCACHE`） |
| Codegen (`.text` / Spills) | 実行バイナリの ELF `.text` バイト数、総バイナリサイズ、逆アセンブルに基づくベンチマーク関数内の静的スタック spill 数 |

## 公平性とトレードオフ

- **0.00% ノイズとトレードオフの明示。** 共有クラウド VM 上の壁時計時間（wall-clock）は CPU 世代差・ターボブースト・近隣負荷で数%〜数十%ぶれます。Valgrind の実行命令数 `Ir` を使うことでノイズを完全に排除し、コミット間の差分を 100% 再現可能にしています。一方で、IPC・分岐予測・キャッシュレイテンシ・SIMD スループットといったマイクロアーキテクチャ効果は `Ir` 単独では捉えられない点をダッシュボードの Method にも明記しています。
- **道具の版を固定。** `kizu`、`zig`、`go`、`hyperfine`、`just` は `kugi.toml` + `kugi.lock` に SHA-256 ごと固定し、システム `clang`・`rustc`/`cargo`・`valgrind` の厳密な版を各スナップショット JSON の `meta.tools` に記録します。
- **問題の大きさは実行時に決まる。** Classic 6 と Medium 3 は `argc - 1` を問題サイズに加算します。Systems 8 は固定サイズの入力を実行時に構築します。全言語の出力一致を `scripts/check.sh` で検証します。
- **汎用 CPU ターゲットかつ同一最適化帯域で揃える。** Runtime は最適化ビルド同士（`kizu-direct --opt`、`kizu-llvm --opt`、`rust -O3`（`--edition 2021 -C opt-level=3`）、`c-O3`（`clang -O3`、`-march=native` なし）、`c-O2`（`clang -O2`）、`zig-fast`（`ReleaseFast -mcpu=baseline`）、`go`）を比較します。Compile・Cache・History は `Debug` 帯（`kizu-direct (debug)`、`kizu-llvm (debug)`、`rust-debug`、`zig-debug`、`go-noopt`、`c-O0`）と `Opt` 帯（`kizu-direct --opt`、`kizu-llvm --opt`、`rust-release`、`zig-fast`、`go`、`c-O2`、`c-O3`）を明確に分離して比較します。Kizu v0.17.0 以降は direct backend のみを採取し、履歴ではそれ以前に記録した LLVM 系列も表示します。Go 等のランタイムが Valgrind 下で失敗する場合はスナップショット全体を中断せず `ir: null` として正直に記録し、cache / `.text` / spill は引き続き計測します。

## Classic 6

`fib`、`sieve`、`matmul`、`collatz`、`nbody`、`binarytrees`。

### Jot を含むローカル比較

AVX2 対応の x86-64-v3 環境で Jot の Stage 0 CLI（検証版 8dd1074）、Clang、Rust を PATH に置きます。Linux は kugi sync 後に just compare-jot を実行します。Windows は Kizu、Go、Zig も PATH に置き、Visual Studio の開発者用プロンプトで実行します。

```sh
python scripts/compare-jot.py
```

Classic 6 と Systems の sobel_hist、bytecode_vm を C・Rust・Go・Zig・Kizu・Jot でビルドし、各出力を C と照合します。Classic 6 は引数 2 個の結果も照合します。引数なしで順番をずらしながら 6 周し、プロセス起動を含む所要時間と中央値を target/jot/results.json に保存します。--cpu で論理 CPU 番号、--cases で対象を指定できます。公開用の Colab 集計には含めません。

Jot は AVX2 用のオブジェクトを C の起動処理とリンクします。fib は再帰と同じ計算木を明示スタックで処理し、binarytrees は 2 個の子インデックスを 64 ビットに格納して木ごとに領域を再利用します。この 2 本は呼び出しやメモリ確保の方式が異なるため参考値です。

## Medium 3

| ベンチマーク | 同一入力・アルゴリズム |
|---|---|
| `raytrace` | 145 球を中心座標の最長軸で中央値分割し、AABB 付き BVH を再帰走査。160×120 ピクセルを 16 サンプルずつ、最大 6 バウンスで描画。拡散、ファズ付き鏡面、誘電体の散乱を使い、量子化した RGB を FNV-1a で集約。 |
| `json_parse` | 75,000 商品のカタログを生成し、7 回の再帰下降パースで文字列を UTF-8 に復号。子・兄弟をプール内の添字で参照する AST を走査し、キー数、深さ、在庫、タグで絞った価格を集約。再シリアライズした要約を FNV-1a で集約し、チェックサムと要約のバイト数を出力。 |
| `logagg` | 300 局、125 万行の温度ストリームを生成し、同じ集計表に 7 回走査。FNV-1a、1,024 スロット、線形探索で局を同定。温度を整数の 0.1 度単位で集計し、局名順の最小・平均・最大を FNV-1a で集約。 |

5 言語で同じ固定シードの LCG と作業量を使います。追加のコマンドライン引数 1 個ごとに、ピクセル当たりのサンプル数、商品数、または行数が 1 増えます。JSON は入力・AST ノード・復号済み文字列・要約用の連続バッファを各 1 回確保し、パースごとにカーソルを初期化して再利用します。ノードや文字列単位のヒープ確保はありません。C は固定容量のヒープ配列、Rust は `Vec`、Zig は確保済みスライス、Go は標準スライス、Kizu は単一の `Region` から得たスライスを使います。

## Systems 8

| ベンチマーク | 同一入力・アルゴリズム |
|---|---|
| `sobel_hist` | 1,024×1,024 画素を 40 回更新する 3×3 Sobel フィルターと 256 ビンのヒストグラム。 |
| `quicksort_bsearch` | 100 万個の整数をイントロソートし、200 万件の下限位置を二分探索。 |
| `sha3_keccak` | 136 バイトのブロック 2,048 個を 200 周吸収し、Keccak-f[1600] と SHA3-256 のパディングを適用。 |
| `expr_eval` | 16 個の正常・異常な式を 18,000 周トークン化し、再帰下降で構築した AST を評価。 |
| `lz77_codec` | 2 MiB の入力を 8 回生成し、ハッシュチェーンで圧縮。伸長した結果を入力と照合。 |
| `bytecode_vm` | 分岐、関数呼び出し、整数演算、メモリアクセスを含むバイトコードを 400 万周実行。 |
| `dijkstra_heap` | 12 万頂点・96 万有向辺のグラフを生成し、二分ヒープを用いた Dijkstra 法を 5 始点から実行。 |
| `hashmap_mix` | 線形探索の整数表で挿入・参照・削除を混在させ、可変長の文字列キーを別表で挿入・参照。 |

乱数を使う Systems 8 ワークロードは 5 言語で同じシードと xorshift を使います。

公式スナップショット採取は All 17 が既定です。過去のスナップショットでは採取済みのベンチマークだけを表示します。履歴の Runtime Ir は全期間を同じ 6 本で比較します。`deterministic collect` と `colab-loop.sh` は旧コンパイラでも A/B 比較できるよう、既定で従来の 6 本を使います。どの採取コマンドでも `--benchmarks` で対象を指定できます。

## 走らせる

```sh
kugi sync
just doctor
just check                                     # runtime 出力一致・comment-lint・docs/data.json 検証
just site                                      # results/colab/*.json から docs/data.json を再生成
```

Google Colab の使い捨て CPU VM（1 セッションで複数 ref まとめ取り対応・自動破棄）で公式スナップショットを採取する:

```sh
just record-colab --ref v0.26.0 --scale m40 --rebuild-site
```

`--reuse-non-kizu` を指定すると、計測ツールの版が一致した場合に Kizu 以外の計測値を再利用し、出典を記録します。Runtime はベンチマークの集合も一致する場合に再利用します。

2 つの `kizu` リビジョンを同じ Linux x86_64 環境で決定論 A/B 比較する:

```sh
scripts/colab-loop.sh --baseline main --candidate <rev> --scale m40
```

## 結果

最新の [Kizu v0.26.0 スナップショット](results/colab/2026-12-07-v0.26.0.json) は All 17 の全 102 件を Google Colab の CPU VM で計測しています。Clang 18.1.3 `-O3` に対する Kizu の Runtime Ir の幾何平均は Classic 6 が 0.8249 倍、Medium 3 が 1.0097 倍、Systems 8 が 1.2990 倍、All 17 が 1.0585 倍です。

- `results/colab/<YYYY-MM-DD>-<label>.json`: 単一トラックの自己完結スナップショット JSON
- `docs/`: GitHub Pages（[https://kizu-lang.github.io/bench/](https://kizu-lang.github.io/bench/)）向けの静的ダッシュボード（外部 CDN なし）

## License

[MIT](LICENSE)
