# bench

Kizu の compiler と生成コードの性能・build cache サイズ・コード品質を Rust・C・Zig・Go と比べます。
すべての公開数値は **Google Colab Linux x86_64 の決定論計測（`valgrind --tool=callgrind` 実行命令数 `Ir` + 正確な build cache MB + `.text` バイト数 + レジスタ spill 数）** の単一トラックに統一しています。

- ダッシュボード: [https://kizu-lang.github.io/bench/](https://kizu-lang.github.io/bench/)
- Discussions: [https://github.com/kizu-lang/bench/discussions](https://github.com/kizu-lang/bench/discussions)（質問・不具合報告・アイデアはこちらへ。外部からの PR・issue は受け付けていません）
- スナップショット生データ: `results/colab/*.json`

## 測るもの（0%-Noise 単一トラック）

| | 内容 |
|---|---|
| Runtime `Ir` | `runtime/` の 6 本（fib、sieve、matmul、collatz、nbody、binarytrees）の Valgrind Callgrind 実行命令数 `Ir` と `c-O2` 比の幾何平均 |
| Compile `Ir` | `compile/gen.py` が作る同形プロジェクト（既定 `m40` ≈ 28k LOC）の `cold` / `1-fn edit` / `noop` / `check` 実行命令数 `Ir` |
| Build Cache | `m40` の cold build 直後の正確な inode 重複排除バイト数（`KIZU_CACHE_DIR`、Rust `target/`、C `.o`、Zig cache、`GOCACHE`） |
| Codegen (`.text` / Spills) | 実行バイナリの ELF `.text` バイト数、総バイナリサイズ、逆アセンブルに基づくベンチマーク関数内の静的スタック spill 数 |

## 公平性とトレードオフ

- **0.00% ノイズとトレードオフの明示。** 共有クラウド VM 上の壁時計時間（wall-clock）は CPU 世代差・ターボブースト・近隣負荷で数%〜数十%ぶれます。Valgrind Callgrind の実行命令数 `Ir` を使うことでノイズを完全に排除し、コミット間の差分を 100% 再現可能にしています。一方で、IPC・分岐予測・キャッシュレイテンシ・SIMD スループットといったマイクロアーキテクチャ効果は `Ir` 単独では捉えられない点をダッシュボードの Method にも明記しています。
- **道具の版を固定。** `kizu`、`zig`、`go`、`hyperfine`、`just` は `kugi.toml` + `kugi.lock` に SHA-256 ごと固定し、システム `clang`・`rustc`/`cargo`・`valgrind` の厳密な版を各スナップショット JSON の `meta.tools` に記録します。
- **問題の大きさは実行時に決まる。** 各プログラムは `argc - 1` を問題サイズに加算するため定数畳み込みできません。全言語の出力一致を `scripts/check.sh` で検証します。
- **汎用 CPU ターゲットかつ同一最適化帯域で揃える。** Runtime は最適化ビルド同士（`kizu-direct --opt`、`kizu-llvm --opt`、`rust -O3`（`--edition 2021 -C opt-level=3`）、`c-O3`（`clang -O3`、`-march=native` なし）、`c-O2`（`clang -O2`）、`zig-fast`（`ReleaseFast -mcpu=baseline`）、`go`）を比較します。Compile・Cache・History は `Debug` 帯（`kizu-direct (debug)`、`kizu-llvm (debug)`、`rust-debug`、`zig-debug`、`go-noopt`、`c-O0`）と `Opt` 帯（`kizu-direct --opt`、`kizu-llvm --opt`、`rust-release`、`zig-fast`、`go`、`c-O2`、`c-O3`）を明確に分離して比較します。Go 等のランタイムが Valgrind 下で失敗する場合はスナップショット全体を中断せず `ir: null` として正直に記録し、cache / `.text` / spill は引き続き計測します。

## 走らせる

```sh
kugi sync
just doctor
just check                                     # runtime 出力一致・comment-lint・docs/data.json 検証
just site                                      # results/colab/*.json から docs/data.json を再生成
```

Google Colab の使い捨て CPU VM（1 セッションで複数 ref まとめ取り対応・自動破棄）で公式スナップショットを採取する:

```sh
scripts/record-colab-snapshot.sh \
  --ref v0.10.0 --label v0.10.0 --source release \
  --ref main \
  --scale m40 --rebuild-site
```

2 つの `kizu` リビジョンを同じ Linux x86_64 環境で決定論 A/B 比較する:

```sh
scripts/colab-loop.sh --baseline main --candidate <rev> --scale m40
```

## 結果

- `results/colab/<YYYY-MM-DD>-<label>.json`: 単一トラックの自己完結スナップショット JSON
- `docs/`: GitHub Pages（[https://kizu-lang.github.io/bench/](https://kizu-lang.github.io/bench/)）向けの静的ダッシュボード（外部 CDN なし）

## License

[MIT](LICENSE)
