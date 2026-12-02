#!/usr/bin/env python3
import glob
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COLAB_DIR = os.path.join(ROOT, "results", "colab")
OUT_PATH = os.path.join(ROOT, "docs", "data.json")

CLASSIC_PROGRAMS = ["fib", "sieve", "matmul", "collatz", "nbody", "binarytrees"]
PROGRAMS = CLASSIC_PROGRAMS + ["raytrace", "json_parse", "logagg"]
RUNTIME_VARIANTS = ["kizu-direct", "kizu-llvm", "rust", "c-O3", "c-O2", "zig-fast", "go"]
COMPILE_DEBUG = ["kizu-direct", "kizu-llvm", "rust-debug", "c-O0", "zig-debug", "go-noopt"]
COMPILE_OPT = ["kizu-direct-opt", "kizu-llvm-opt", "rust-release", "c-O2", "c-O3", "zig-fast", "go"]
COMPILE_CHECK = ["kizu-check", "rust-check", "c-check", "zig-check", "go-vet"]
COMPILE_BUILD = COMPILE_DEBUG + COMPILE_OPT


def round_opt(val, digits=4):
    if val is None:
        return None
    return round(val, digits)


def transform_snapshot(raw, filename):
    meta = raw.get("meta") or {}
    snap_id = meta.get("id") or os.path.splitext(filename)[0]
    rt_in = raw.get("runtime") or {}
    rt_variants = {}
    for v in RUNTIME_VARIANTS:
        if v not in rt_in:
            continue
        vdata = rt_in[v]
        benches_in = vdata.get("benchmarks") or {}
        progs = {}
        for p in PROGRAMS:
            if p not in benches_in:
                continue
            b = benches_in[p]
            progs[p] = {
                "ir": b.get("callgrind_ir"),
                "ir_ratio_vs_c": round_opt(b.get("ir_ratio_vs_c"), 4),
                "ir_ratio_vs_c_o3": round_opt(b.get("ir_ratio_vs_c_o3"), 4),
                "text_bytes": b.get("text_bytes"),
                "binary_bytes": b.get("binary_bytes"),
                "spill_count": b.get("spill_count"),
                "spill_scope": b.get("spill_scope"),
                "bench_instructions": b.get("bench_instructions"),
                "text_instructions": b.get("text_instructions"),
                "reason": b.get("callgrind_reason"),
            }
        gm = vdata.get("geomean") or {}
        rt_variants[v] = {
            "geomean_ir": round_opt(gm.get("callgrind_ir"), 2),
            "ir_ratio_vs_c": round_opt(gm.get("ir_ratio_vs_c"), 4),
            "ir_ratio_vs_c_o3": round_opt(gm.get("ir_ratio_vs_c_o3"), 4),
            "geomean_text_bytes": round_opt(gm.get("text_bytes"), 2),
            "geomean_binary_bytes": round_opt(gm.get("binary_bytes"), 2),
            "spill_total": gm.get("spill_total"),
            "geomean_spills": round_opt(gm.get("spill_count"), 2),
            "programs": progs,
        }
    comp_in = raw.get("compiler") or {}
    phases_in = comp_in.get("phases") or {}
    reused_phases = comp_in.get("reused_phases") or {}
    reuse_reasons = reused_phases.get("reasons") or {}
    phases_out = {}
    for ph in ("cold", "edit", "noop", "check"):
        p_in = phases_in.get(ph) or {}
        keys = COMPILE_CHECK if ph == "check" else COMPILE_BUILD
        row = {}
        for k in keys:
            if k in p_in:
                row[k] = {
                    "ir": p_in[k].get("ir"),
                    "reason": p_in[k].get("reason"),
                }
                if ph in reuse_reasons.get(k, {}):
                    row[k]["reused_from"] = reused_phases["source_snapshot"]
        phases_out[ph] = row
    cache_in = comp_in.get("cache") or {}
    cache_out = {}
    for k in COMPILE_BUILD:
        if k not in cache_in:
            continue
        c = cache_in[k]
        tb = c.get("total_bytes", 0)
        pb = c.get("project_bytes", 0)
        sb = c.get("seed_bytes", 0)
        cache_out[k] = {
            "total_bytes": tb,
            "project_bytes": pb,
            "seed_bytes": sb,
            "total_mb": round(tb / 2**20, 3),
            "project_mb": round(pb / 2**20, 3),
            "seed_mb": round(sb / 2**20, 3),
            "files": c.get("files", 0),
        }
    return {
        "id": snap_id,
        "recorded_at": meta.get("recorded_at") or meta.get("timestamp_utc") or "",
        "platform": meta.get("platform") or "Colab Linux x86_64 (Deterministic · Valgrind Ir)",
        "kizu_label": meta.get("kizu_label") or "",
        "kizu_version": meta.get("kizu_version") or "",
        "kizu_commit": meta.get("kizu_commit") or "",
        "kizu_source": meta.get("kizu_source") or "release",
        "scale": meta.get("scale") or comp_in.get("scale") or "m40",
        "tools": meta.get("tools") or {},
        "runtime": {
            "variants": rt_variants,
        },
        "compiler": {
            "scale": comp_in.get("scale") or meta.get("scale") or "m40",
            "phases": phases_out,
            "cache": cache_out,
        },
    }


def build_data():
    snapshots = []
    if os.path.isdir(COLAB_DIR):
        for path in sorted(glob.glob(os.path.join(COLAB_DIR, "*.json"))):
            with open(path, encoding="utf-8") as f:
                raw = json.load(f)
            snapshots.append(transform_snapshot(raw, os.path.basename(path)))
    snapshots.sort(key=lambda s: (s["recorded_at"] or s["id"], s["id"]))
    return {
        "schema_version": 2,
        "platform": "Colab Linux x86_64 · Deterministic (Valgrind Ir)",
        "programs": PROGRAMS,
        "classic_programs": CLASSIC_PROGRAMS,
        "runtime_variants": RUNTIME_VARIANTS,
        "compile_variants": {
            "debug": COMPILE_DEBUG,
            "opt": COMPILE_OPT,
            "build": COMPILE_BUILD,
            "check": COMPILE_CHECK,
        },
        "snapshots": snapshots,
    }


def main():
    check = "--check" in sys.argv[1:]
    data = build_data()
    encoded = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
    if check:
        if not os.path.exists(OUT_PATH):
            sys.stderr.write(f"build-site-data: missing {OUT_PATH}\n")
            return 1
        existing = open(OUT_PATH, encoding="utf-8").read()
        if existing != encoded:
            sys.stderr.write("build-site-data: docs/data.json is out of date; run `just site`\n")
            return 1
        print(f"build-site-data: ok ({len(data['snapshots'])} snapshots)")
        return 0
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w", encoding="utf-8") as f:
        f.write(encoded)
    print(f"wrote {OUT_PATH} ({len(data['snapshots'])} snapshots)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
