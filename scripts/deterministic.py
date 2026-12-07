#!/usr/bin/env python3
import argparse
import concurrent.futures
import datetime
import hashlib
import glob
import json
import os
import pathlib
import platform
import re
import resource
import shutil
import statistics
import subprocess
import sys
import tempfile

from benchmarks import ALL as ALL_BENCHMARKS, CLASSIC as CLASSIC_BENCHMARKS, SYSTEMS

ROOT = pathlib.Path(__file__).resolve().parent.parent
BENCH_FUNCS = {
    "fib": ("fib", "main"),
    "sieve": ("sieve", "main"),
    "matmul": ("matmul", "main"),
    "collatz": ("collatz", "main"),
    "nbody": ("body", "advance", "energy", "main"),
    "binarytrees": ("make", "check", "deinit", "main"),
    "logagg": (
        "next_random", "fnv_offset", "hash_byte", "make_station_names", "generate",
        "same_name", "lookup", "parse_temperature", "aggregate", "less_name",
        "sort_stations", "hash_temperature", "render_summary",
        "main",
    ),
    "json_parse": (
        "next_random", "put", "append_text", "append_key", "append_int", "generate",
        "peek", "take", "expect", "whitespace", "keyword",
        "digit", "hex_digit", "hex_quad", "escape_scalar", "utf8_scalar",
        "store_utf8", "parse_string", "decimal_scale", "parse_number", "parse_value",
        "equals", "query", "append_escaped", "summarize", "hash_summary",
        "main",
    ),
    "raytrace": (
        "add", "sub", "scale", "multiply", "dot",
        "unit", "axis", "minimum", "maximum", "random_unit",
        "random_ball", "build_scene", "sphere_box", "enclose", "split_axis",
        "sort_centers", "build_bvh", "hits_box", "hit_sphere", "traverse",
        "inverse_component", "reflection", "reflectance", "refraction", "sky",
        "scatter_diffuse", "scatter_metal", "scatter_glass", "scatter_material", "trace_ray",
        "quantize", "hash_byte", "render",
        "main",
    ),
    "sobel_hist": (
        "sobel_and_hist", "main",
    ),
    "quicksort_bsearch": (
        "next_rng", "insertion_sort", "sift_down", "heap_sort", "median3", "introsort", "lower_bound",
        "main",
    ),
    "sha3_keccak": (
        "rol64", "keccak_f1600", "load_u64_le", "sha3_256_hash", "u64_hl", "main",
    ),
    "expr_eval": (
        "arena_alloc", "tok_push", "node_push", "tokenize", "parse_ternary", "parse_or", "parse_and",
        "parse_eq", "parse_cmp", "parse_add", "parse_mul", "parse_unary", "parse_primary",
        "eval_node", "compile_and_eval", "add_node", "expr_at", "main",
    ),
    "lz77_codec": (
        "next_rng", "fill_input", "hash3", "lz77_compress", "lz77_decompress", "fnv1a", "main",
    ),
    "bytecode_vm": (
        "run_vm", "push_op", "main",
    ),
    "dijkstra_heap": (
        "next_rng", "heap_push", "heap_pop", "run_dijkstra", "main",
    ),
    "hashmap_mix": (
        "next_rng", "hash_u64", "int_table_new", "int_table_free", "int_table_rehash",
        "int_table_put", "int_table_get", "int_table_del", "hash_bytes", "bytes_eq", "str_table_new",
        "str_table_put", "str_table_get", "main",
    ),
}
ARM64_MEM_PREFIXES = ("ldr", "str", "ldp", "stp", "ldur", "stur")
RUNTIME_SYMBOL_PREFIXES = (
    "kz_std",
    "std__",
    "kizu_",
    "std::",
    "core::",
    "alloc::",
    "__",
    "dyld",
    "frame_dummy",
    "register_tm",
    "deregister_tm",
    "start",
    "runtime.",
    "internal/",
    "syscall.",
    "fmt.",
    "os.",
    "strconv.",
    "sync.",
    "reflect.",
)
PATH_LEAK_RE = re.compile(r"(?:/home/|/Users/|/Volumes/|/content/|/tmp/|/var/folders/)[^\s'\"]*")


def log_progress(msg):
    sys.stderr.write(f"[det] {msg}\n")
    sys.stderr.flush()


def sanitize_text(val):
    if val is None:
        return None
    s = PATH_LEAK_RE.sub("<path>", str(val))
    return s.strip()


def norm_arch():
    m = platform.machine().lower()
    if m in ("arm64", "aarch64"):
        return "arm64"
    if m in ("x86_64", "amd64"):
        return "x86_64"
    return m


def parse_kizu_label(version_str):
    m = re.search(r"kizu\s+([^\s]+)\s+\(([0-9a-f]+)", version_str)
    if m:
        ver, sha = m.group(1), m.group(2)
        return f"devel ({sha[:12]})" if ver == "devel" else ver
    m2 = re.search(r"kizu\s+([^\s]+)", version_str)
    if m2:
        return m2.group(1)
    return version_str.strip() or "unknown"


def parse_kizu_commit(version_str):
    m = re.search(r"\(([0-9a-f]{7,40})", version_str)
    return m.group(1)[:12] if m else ""


def clamp_nofile():
    try:
        soft, hard = resource.getrlimit(resource.RLIMIT_NOFILE)
        target = 65536
        if soft > target or soft == resource.RLIM_INFINITY:
            new_soft = target if hard == resource.RLIM_INFINITY else min(target, hard)
            resource.setrlimit(resource.RLIMIT_NOFILE, (new_soft, hard))
    except (ValueError, OSError):
        pass


def run_cmd(cmd, cwd=None, env=None, input_text=None, clamp_fd=False, timeout=None):
    preexec = clamp_nofile if clamp_fd else None
    return subprocess.run(
        cmd,
        cwd=cwd,
        env=env,
        input=input_text,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        preexec_fn=preexec,
        timeout=timeout,
    )


def first_line_version(cmd, env=None):
    if not shutil.which(cmd[0], path=(env or os.environ).get("PATH")):
        return None
    try:
        res = run_cmd(cmd, env=env, timeout=15)
    except (OSError, subprocess.TimeoutExpired):
        return None
    out = (res.stdout or res.stderr or "").strip()
    if not out:
        return None
    return sanitize_text(out.splitlines()[0])


def measure_paths(patterns):
    seen = set()
    total = 0
    files = 0
    for pat in patterns:
        matches = glob.glob(pat) if any(ch in pat for ch in "*?[") else [pat]
        for path in matches:
            if not os.path.exists(path):
                continue
            if os.path.isfile(path) and not os.path.islink(path):
                st = os.lstat(path)
                key = (st.st_dev, st.st_ino)
                if key not in seen:
                    seen.add(key)
                    total += st.st_size
                    files += 1
            elif os.path.isdir(path):
                for root, _, names in os.walk(path):
                    for name in names:
                        fp = os.path.join(root, name)
                        if os.path.islink(fp):
                            continue
                        try:
                            st = os.lstat(fp)
                        except OSError:
                            continue
                        key = (st.st_dev, st.st_ino)
                        if key not in seen:
                            seen.add(key)
                            total += st.st_size
                            files += 1
    return total, files


def find_objdump():
    for name in ("llvm-objdump", "objdump"):
        p = shutil.which(name)
        if p:
            return p, name
    return None, None


def get_text_size(bin_path, objdump_path):
    if objdump_path:
        res = run_cmd([objdump_path, "-h", bin_path])
        if res.returncode == 0:
            for line in res.stdout.splitlines():
                m = re.match(r"^\s*\d+\s+(?:\.text|__text)\s+([0-9a-fA-F]+)\b", line)
                if m:
                    return int(m.group(1), 16)
    if platform.system() == "Darwin":
        if shutil.which("size"):
            res = run_cmd(["size", "-m", bin_path])
            if res.returncode == 0:
                m = re.search(r"Section __text:\s*(\d+)", res.stdout)
                if m:
                    return int(m.group(1))
        if shutil.which("otool"):
            res = run_cmd(["otool", "-l", bin_path])
            if res.returncode == 0:
                in_text = False
                for line in res.stdout.splitlines():
                    s = line.strip()
                    if s.startswith("sectname "):
                        in_text = s.split()[-1] == "__text"
                    elif in_text and s.startswith("size "):
                        return int(s.split()[-1], 16)
    else:
        if shutil.which("size"):
            res = run_cmd(["size", "-A", bin_path])
            if res.returncode == 0:
                for line in res.stdout.splitlines():
                    m = re.match(r"^\.text\s+(\d+)\b", line.strip())
                    if m:
                        return int(m.group(1))
        if shutil.which("readelf"):
            res = run_cmd(["readelf", "-S", "-W", bin_path])
            if res.returncode == 0:
                for line in res.stdout.splitlines():
                    m = re.search(r"\.text\s+\S+\s+[0-9a-fA-F]+\s+[0-9a-fA-F]+\s+([0-9a-fA-F]+)", line)
                    if m:
                        return int(m.group(1), 16)
    return None


def is_bench_symbol(raw_sym, bench):
    sym = raw_sym.lstrip("_")
    if not sym:
        return False
    if sym == "start.main" and bench in SYSTEMS:
        return True
    for prefix in RUNTIME_SYMBOL_PREFIXES:
        if sym.startswith(prefix):
            return False
    names = BENCH_FUNCS.get(bench, (bench, "main"))
    if sym in names:
        return True
    for n in names:
        if sym == f"kz_{n}":
            return True
        head, *tail = n.split("_")
        go_name = head + "".join(word.title() for word in tail)
        if sym in (f"main.{n}", f"main.{go_name}", f"{bench}.{n}"):
            return True
        if sym.startswith("kz_") and (sym.endswith(f"_{n}") or sym.endswith(f"${n}") or sym.endswith(f"::{n}")):
            return True
        if f"{bench}::{n}" in sym:
            return True
        if f"{len(bench)}{bench}{len(n)}{n}" in sym:
            return True
    return False


def is_spill_insn(mnemonic, operands, arch):
    mn = mnemonic.lower()
    op = operands.split(";", 1)[0].split("#", 1)[0] if arch == "x86_64" else operands.split(";", 1)[0]
    op_low = op.lower()
    if arch == "arm64":
        if any(mn.startswith(p) for p in ARM64_MEM_PREFIXES):
            if re.search(r"\[sp(?:\s*[,\]])", op_low):
                return True
        return False
    if arch == "x86_64":
        if mn.startswith("lea"):
            return False
        if re.search(r"\(%rsp\b", op_low) or re.search(r"\[rsp\b", op_low):
            return True
        return False
    return False


def disassemble_text(bin_path, objdump_path):
    is_darwin = platform.system() == "Darwin"
    if objdump_path:
        attempts = (
            [[objdump_path, "-d", "--section=__text", bin_path], [objdump_path, "-d", bin_path]]
            if is_darwin
            else [[objdump_path, "-d", "-j", ".text", bin_path], [objdump_path, "-d", bin_path]]
        )
        for cmd in attempts:
            res = run_cmd(cmd)
            if res.returncode == 0 and res.stdout.strip():
                return res.stdout, "objdump"
    if is_darwin and shutil.which("otool"):
        res = run_cmd(["otool", "-tV", bin_path])
        if res.returncode == 0 and res.stdout.strip():
            return res.stdout, "otool"
    return "", None


def analyze_disassembly(bin_path, bench, arch, objdump_path):
    text, fmt = disassemble_text(bin_path, objdump_path)
    if not text:
        return {
            "text_instructions": 0,
            "text_spills": 0,
            "bench_instructions": 0,
            "spill_count": 0,
            "spill_scope": "unavailable",
            "matched_symbols": [],
            "bench_asm_lines": [],
        }
    in_text = True
    current_sym = None
    text_insns = 0
    text_spills = 0
    bench_insns = 0
    bench_spills = 0
    matched_syms = []
    matched_set = set()
    bench_asm = []
    sym_re_obj = re.compile(r"^[0-9a-fA-F]+\s+<([^>]+)>:\s*$")
    insn_re_obj = re.compile(
        r"^\s*[0-9a-fA-F]+:\s+(?:[0-9a-fA-F]{2}(?:\s+[0-9a-fA-F]{2})*|[0-9a-fA-F]{8})\s+([a-zA-Z][a-zA-Z0-9_.]*)(?:\s+(.*))?$"
    )
    sym_re_otool = re.compile(r"^([A-Za-z0-9_.$@]+):\s*$")
    insn_re_otool = re.compile(r"^[0-9a-fA-F]+\s+([a-zA-Z][a-zA-Z0-9_.]*)(?:\s+(.*))?$")
    for line in text.splitlines():
        if line.startswith("Disassembly of section "):
            sec = line[len("Disassembly of section ") :].strip().rstrip(":")
            in_text = sec in (".text", "__TEXT,__text", "__text")
            current_sym = None
            continue
        if not in_text:
            continue
        if fmt == "objdump":
            ms = sym_re_obj.match(line)
            if ms:
                current_sym = ms.group(1)
                if is_bench_symbol(current_sym, bench) and current_sym not in matched_set:
                    matched_set.add(current_sym)
                    matched_syms.append(current_sym)
                continue
            mi = insn_re_obj.match(line)
        else:
            ms = sym_re_otool.match(line)
            if ms:
                current_sym = ms.group(1)
                if is_bench_symbol(current_sym, bench) and current_sym not in matched_set:
                    matched_set.add(current_sym)
                    matched_syms.append(current_sym)
                continue
            mi = insn_re_otool.match(line)
        if not mi:
            continue
        mn = mi.group(1)
        ops = (mi.group(2) or "").strip()
        text_insns += 1
        sp = is_spill_insn(mn, ops, arch)
        if sp:
            text_spills += 1
        if current_sym and current_sym in matched_set:
            bench_insns += 1
            if sp:
                bench_spills += 1
            clean_ops = ops.split(";", 1)[0].strip()
            clean_ops = re.sub(r"\s*<[^>]+>", "", clean_ops).strip()
            bench_asm.append(f"\t{mn}\t{clean_ops}" if clean_ops else f"\t{mn}")
    if matched_syms and bench_insns > 0:
        return {
            "text_instructions": text_insns,
            "text_spills": text_spills,
            "bench_instructions": bench_insns,
            "spill_count": bench_spills,
            "spill_scope": "bench_funcs",
            "matched_symbols": matched_syms,
            "bench_asm_lines": bench_asm,
        }
    return {
        "text_instructions": text_insns,
        "text_spills": text_spills,
        "bench_instructions": text_insns,
        "spill_count": text_spills,
        "spill_scope": "text",
        "matched_symbols": [],
        "bench_asm_lines": bench_asm,
    }


def parse_callgrind_summary(path):
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            if line.startswith("summary:"):
                parts = line.split()
                if len(parts) >= 2:
                    return int(parts[1])
    return None


def detect_valgrind_mode(env=None):
    if not shutil.which("valgrind", path=(env or os.environ).get("PATH")):
        return None
    try:
        res = run_cmd(
            ["valgrind", "--tool=cachegrind", "--cache-sim=no", "--cachegrind-out-file=/dev/null", "/bin/true"],
            env=env,
            clamp_fd=True,
            timeout=30,
        )
        if res.returncode == 0:
            return "cachegrind-nosim"
    except (OSError, subprocess.TimeoutExpired):
        pass
    return "callgrind"


def run_callgrind(cmd, cwd=None, env=None, trace_children=False, timeout=600, vg_mode="callgrind", valgrind_args=()):
    if vg_mode == "cachegrind-nosim":
        tool_args = ["--tool=cachegrind", "--cache-sim=no"]
        out_flag = "--cachegrind-out-file"
    else:
        tool_args = ["--tool=callgrind", "--cache-sim=no"]
        out_flag = "--callgrind-out-file"
    tool_args.extend(valgrind_args)
    if trace_children:
        cg_dir = tempfile.mkdtemp(prefix="cg-tree-")
        try:
            out_pat = os.path.join(cg_dir, "cg.%p.out")
            full_cmd = [
                "valgrind",
                *tool_args,
                "--trace-children=yes",
                f"{out_flag}={out_pat}",
                *cmd,
            ]
            try:
                res = run_cmd(full_cmd, cwd=cwd, env=env, clamp_fd=True, timeout=timeout)
            except subprocess.TimeoutExpired:
                return None, f"valgrind timeout ({timeout}s)"
            except OSError as exc:
                return None, sanitize_text(f"valgrind os error: {exc}")
            if res.returncode != 0:
                return None, f"valgrind exit {res.returncode}"
            total = 0
            found = 0
            for path in sorted(glob.glob(os.path.join(cg_dir, "cg.*.out"))):
                val = parse_callgrind_summary(path)
                if val is not None:
                    total += val
                    found += 1
            if found > 0:
                return total, None
            matches = re.findall(r"I\s+refs:\s+([\d,]+)", res.stderr)
            if matches:
                return sum(int(m.replace(",", "")) for m in matches), None
            return None, "callgrind summary missing"
        finally:
            shutil.rmtree(cg_dir, ignore_errors=True)
    with tempfile.NamedTemporaryFile(prefix="cg-", suffix=".out", delete=False) as tf:
        cg_path = tf.name
    try:
        full_cmd = ["valgrind", *tool_args, f"{out_flag}={cg_path}", *cmd]
        try:
            res = run_cmd(full_cmd, cwd=cwd, env=env, clamp_fd=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            return None, f"valgrind timeout ({timeout}s)"
        except OSError as exc:
            return None, sanitize_text(f"valgrind os error: {exc}")
        if res.returncode != 0:
            return None, f"valgrind exit {res.returncode}"
        val = parse_callgrind_summary(cg_path)
        if val is not None:
            return val, None
        m = re.search(r"I\s+refs:\s+([\d,]+)", res.stderr)
        if m:
            return int(m.group(1).replace(",", "")), None
        return None, "callgrind summary missing"
    finally:
        if os.path.exists(cg_path):
            os.remove(cg_path)


def run_llvm_mca(asm_lines, arch, mca_cpu):
    mca_bin = shutil.which("llvm-mca")
    if not mca_bin:
        return {"total_cycles": None, "reason": "llvm-mca unavailable"}
    if not mca_cpu and arch != "arm64":
        return {"total_cycles": None, "reason": "target not arm64"}
    if not asm_lines:
        return {"total_cycles": None, "reason": "no benchmark instructions"}
    filtered = []
    for line in asm_lines:
        parts = line.strip().split(None, 1)
        if not parts:
            continue
        mn = parts[0].lower()
        if mn in ("b", "bl", "blr", "br", "ret", "cbz", "cbnz", "tbz", "tbnz") or mn.startswith("b."):
            continue
        filtered.append(line)
    if not filtered:
        return {"total_cycles": None, "reason": "no analyzable instructions"}
    cpus = [mca_cpu] if mca_cpu else ["apple-m4", "apple-m1"]
    triple = "aarch64-apple-darwin" if arch == "arm64" else "x86_64-unknown-linux-gnu"
    payload = "\n".join(filtered) + "\n"
    for cpu in cpus:
        cmd = [
            mca_bin,
            f"-mtriple={triple}",
            f"-mcpu={cpu}",
            "-iterations=1",
            "-skip-unsupported-instructions=parse-failure",
        ]
        res = run_cmd(cmd, input_text=payload)
        if res.returncode == 0:
            mc = re.search(r"Total Cycles:\s*(\d+)", res.stdout)
            mr = re.search(r"Block RThroughput:\s*([\d.]+)", res.stdout)
            if mc:
                return {
                    "cpu": cpu,
                    "total_cycles": int(mc.group(1)),
                    "rthroughput": float(mr.group(1)) if mr else None,
                    "instructions": len(filtered),
                    "reason": None,
                }
    return {"total_cycles": None, "reason": "llvm-mca execution failed"}


def safe_geomean(values, digits=2):
    nums = [v for v in values if v is not None and v > 0]
    if not nums or len(nums) != len(values):
        return None
    return round(statistics.geometric_mean(nums), digits)


def build_runtime_variant(variant, bench, out_bin, kizu_bin, kizu_direct, env):
    src_dir = ROOT / "runtime"
    build_env = dict(env)
    if variant == "kizu-direct":
        cmd = [kizu_bin, "build", "--target", "native", "--opt", "--backend", "direct", "-o", out_bin, str(src_dir / "kizu" / f"{bench}.kizu")]
    elif variant == "kizu-llvm":
        cmd = [kizu_bin, "build", "--target", "native", "--opt"]
        if kizu_direct:
            cmd.extend(["--backend", "llvm"])
        cmd.extend(["-o", out_bin, str(src_dir / "kizu" / f"{bench}.kizu")])
    elif variant == "rust":
        cmd = ["rustc", "--edition", "2021", "-C", "opt-level=3", "-o", out_bin, str(src_dir / "rust" / f"{bench}.rs")]
    elif variant == "c-O2":
        cmd = ["clang", "-O2", "-o", out_bin, str(src_dir / "c" / f"{bench}.c"), "-lm"]
    elif variant == "c-O3":
        cmd = ["clang", "-O3", "-o", out_bin, str(src_dir / "c" / f"{bench}.c"), "-lm"]
    elif variant == "zig-fast":
        cmd = ["zig", "build-exe", "-O", "ReleaseFast", "-mcpu=baseline", "-lc", str(src_dir / "zig" / f"{bench}.zig"), f"-femit-bin={out_bin}"]
    elif variant == "go":
        build_env["GOFLAGS"] = "-buildvcs=false"
        cmd = ["go", "build", "-o", out_bin, str(src_dir / "go" / f"{bench}.go")]
    else:
        raise ValueError(f"unknown variant: {variant}")
    res = run_cmd(cmd, env=build_env)
    if res.returncode != 0:
        raise RuntimeError(f"build failed for {bench} ({variant}): {sanitize_text(res.stderr or res.stdout)}")


def bump_source_file(path):
    res = run_cmd([sys.executable, str(ROOT / "compile" / "bump.py"), path])
    if res.returncode != 0:
        raise RuntimeError(f"bump.py failed on {path}: {sanitize_text(res.stderr)}")
    st = os.stat(path)
    new_mtime = max(st.st_mtime, datetime.datetime.now(datetime.timezone.utc).timestamp()) + 2.0
    os.utime(path, (new_mtime, new_mtime))


def measure_build_variant(
    name,
    cwd,
    cmd,
    prep_fn,
    cache_paths,
    seed_bytes,
    bump_path,
    env,
    use_valgrind,
    valgrind_reason,
    full_phases,
    timeout=300,
    vg_mode="callgrind",
    cold_cmd=None,
    binary_metrics=None,
):
    prep_fn()
    run_cold = cold_cmd or cmd
    cold_entry = {"ir": None, "reason": valgrind_reason}
    noop_entry = {"ir": None, "reason": valgrind_reason}
    edit_entry = {"ir": None, "reason": valgrind_reason}
    cold_vg_ok = False
    if use_valgrind:
        log_progress(f"compile {name} cold ({vg_mode})")
        ir, err = run_callgrind(run_cold, cwd=cwd, env=env, trace_children=True, timeout=timeout, vg_mode=vg_mode)
        log_progress(f"compile {name} cold ir={ir} err={err}")
        cold_entry = {"ir": ir, "reason": err}
        if err is None:
            cold_vg_ok = True
        else:
            log_progress(f"compile {name} cold valgrind failed ({err}); retrying native for cache")
            prep_fn()
            res = run_cmd(run_cold, cwd=cwd, env=env, timeout=timeout)
            if res.returncode != 0:
                raise RuntimeError(f"{name} cold build failed: {sanitize_text(res.stderr or res.stdout)}")
    else:
        res = run_cmd(run_cold, cwd=cwd, env=env, timeout=timeout)
        if res.returncode != 0:
            raise RuntimeError(f"{name} cold build failed: {sanitize_text(res.stderr or res.stdout)}")
    tot, files = measure_paths(cache_paths)
    cache_entry = {
        "total_bytes": tot,
        "seed_bytes": seed_bytes,
        "project_bytes": max(0, tot - seed_bytes),
        "files": files,
    }
    if binary_metrics and os.path.isfile(os.path.join(cwd, binary_metrics[0])):
        binary, arch, objdump_path = binary_metrics
        binary = os.path.join(cwd, binary)
        disassembly = analyze_disassembly(binary, "", arch, objdump_path)
        cache_entry.update({
            "binary_bytes": os.path.getsize(binary),
            "text_bytes": get_text_size(binary, objdump_path),
            "text_instructions": disassembly["text_instructions"],
            "text_spills": disassembly["text_spills"],
        })
    if full_phases and use_valgrind:
        if cold_vg_ok:
            log_progress(f"compile {name} noop ({vg_mode})")
            ir, err = run_callgrind(cmd, cwd=cwd, env=env, trace_children=True, timeout=timeout, vg_mode=vg_mode)
            log_progress(f"compile {name} noop ir={ir} err={err}")
            noop_entry = {"ir": ir, "reason": err}
            orig_bytes = pathlib.Path(bump_path).read_bytes()
            try:
                bump_source_file(bump_path)
                log_progress(f"compile {name} edit ({vg_mode})")
                ir, err = run_callgrind(cmd, cwd=cwd, env=env, trace_children=True, timeout=timeout, vg_mode=vg_mode)
                log_progress(f"compile {name} edit ir={ir} err={err}")
                edit_entry = {"ir": ir, "reason": err}
            finally:
                pathlib.Path(bump_path).write_bytes(orig_bytes)
        else:
            noop_entry = {"ir": None, "reason": cold_entry["reason"]}
            edit_entry = {"ir": None, "reason": cold_entry["reason"]}
    return cold_entry, noop_entry, edit_entry, cache_entry


def collect_compiler_metrics(
    work_dir,
    scale,
    kizu_bin,
    kizu_direct,
    env,
    with_rust,
    with_c,
    with_zig,
    with_go,
    full_compile,
    use_valgrind,
    valgrind_reason,
    reuse_compiler=None,
    vg_mode="callgrind",
    kizu_llvm=True,
    binary_metrics=None,
):
    m_match = re.fullmatch(r"m(\d+)", scale)
    if not m_match:
        raise ValueError(f"invalid scale '{scale}': expected e.g. m10 or m40")
    m_count = int(m_match.group(1))
    proj_dir = os.path.join(work_dir, f"proj-{scale}")
    gen_res = run_cmd([sys.executable, str(ROOT / "compile" / "gen.py"), proj_dir, str(m_count), "50"], env=env)
    if gen_res.returncode != 0:
        raise RuntimeError(f"gen.py failed: {sanitize_text(gen_res.stderr)}")
    seeds_dir = os.path.join(work_dir, "seeds")
    hello_dir = os.path.join(seeds_dir, "h")
    os.makedirs(hello_dir, exist_ok=True)
    hello_src = os.path.join(hello_dir, "h.kizu")
    with open(hello_src, "w", encoding="utf-8") as f:
        f.write("fn main() -> void {\n    print(1);\n    return;\n}\n")
    kizu_proj = os.path.join(proj_dir, "kizu")
    local_cache = os.path.join(kizu_proj, ".kizu-cache")
    kizu_m0 = os.path.join(kizu_proj, "src", "m0", "m0.kizu")
    cache_out = {}
    phases = {"cold": {}, "edit": {}, "noop": {}, "check": {}}
    callgrind_out = {
        "direct_cold": {"ir": None, "reason": valgrind_reason},
        "check": {"ir": None, "reason": valgrind_reason},
    }

    if kizu_direct:
        seed_direct = os.path.join(seeds_dir, "kc-direct")
        s_env = dict(env, KIZU_CACHE_DIR=seed_direct)
        res = run_cmd([kizu_bin, "build", "--target", "native", "--backend", "direct", "-o", os.path.join(hello_dir, "hk-d"), hello_src], env=s_env)
        if res.returncode != 0:
            raise RuntimeError(f"kizu-direct seed failed: {sanitize_text(res.stderr)}")
        seed_d_bytes, _ = measure_paths([seed_direct])
        kc_direct = os.path.join(work_dir, "kc-direct")
        b_env = dict(env, KIZU_CACHE_DIR=kc_direct)
        build_cmd = [kizu_bin, "build", "--target", "native", "--backend", "direct", "-o", "app-direct", "."]

        def prep_kd():
            shutil.rmtree(kc_direct, ignore_errors=True)
            shutil.rmtree(local_cache, ignore_errors=True)
            shutil.copytree(seed_direct, kc_direct)

        cold_e, noop_e, edit_e, cache_e = measure_build_variant(
            "kizu-direct",
            kizu_proj,
            build_cmd,
            prep_kd,
            [kc_direct, local_cache],
            seed_d_bytes,
            kizu_m0,
            b_env,
            use_valgrind,
            valgrind_reason,
            full_compile,
            timeout=300,
            vg_mode=vg_mode,
            binary_metrics=("app-direct", *binary_metrics) if binary_metrics else None,
        )
        callgrind_out["direct_cold"] = cold_e
        phases["cold"]["kizu-direct"] = cold_e
        if full_compile:
            phases["noop"]["kizu-direct"] = noop_e
            phases["edit"]["kizu-direct"] = edit_e
        cache_out["kizu-direct"] = cache_e

        if full_compile:
            seed_direct_opt = os.path.join(seeds_dir, "kc-direct-opt")
            s_env_opt = dict(env, KIZU_CACHE_DIR=seed_direct_opt)
            res = run_cmd([kizu_bin, "build", "--target", "native", "--opt", "--backend", "direct", "-o", os.path.join(hello_dir, "hk-do"), hello_src], env=s_env_opt)
            if res.returncode != 0:
                raise RuntimeError(f"kizu-direct-opt seed failed: {sanitize_text(res.stderr)}")
            seed_do_bytes, _ = measure_paths([seed_direct_opt])
            kc_direct_opt = os.path.join(work_dir, "kc-direct-opt")
            b_env_opt = dict(env, KIZU_CACHE_DIR=kc_direct_opt)
            build_cmd_opt = [kizu_bin, "build", "--target", "native", "--opt", "--backend", "direct", "-o", "app-direct-opt", "."]

            def prep_kdo():
                shutil.rmtree(kc_direct_opt, ignore_errors=True)
                shutil.rmtree(local_cache, ignore_errors=True)
                shutil.copytree(seed_direct_opt, kc_direct_opt)

            cold_e, noop_e, edit_e, cache_e = measure_build_variant(
                "kizu-direct-opt",
                kizu_proj,
                build_cmd_opt,
                prep_kdo,
                [kc_direct_opt, local_cache],
                seed_do_bytes,
                kizu_m0,
                b_env_opt,
                use_valgrind,
                valgrind_reason,
                True,
                timeout=300,
                vg_mode=vg_mode,
                binary_metrics=("app-direct-opt", *binary_metrics) if binary_metrics else None,
            )
            phases["cold"]["kizu-direct-opt"] = cold_e
            phases["noop"]["kizu-direct-opt"] = noop_e
            phases["edit"]["kizu-direct-opt"] = edit_e
            cache_out["kizu-direct-opt"] = cache_e
    else:
        callgrind_out["direct_cold"] = {"ir": None, "reason": "direct backend unsupported"}

    if kizu_llvm:
        seed_llvm = os.path.join(seeds_dir, "kc-llvm")
        s_env = dict(env, KIZU_CACHE_DIR=seed_llvm)
        seed_llvm_cmd = [kizu_bin, "build", "--target", "native"]
        if kizu_direct:
            seed_llvm_cmd.extend(["--backend", "llvm"])
        seed_llvm_cmd.extend(["-o", os.path.join(hello_dir, "hk-l"), hello_src])
        res = run_cmd(seed_llvm_cmd, env=s_env)
        if res.returncode != 0:
            raise RuntimeError(f"kizu-llvm seed failed: {sanitize_text(res.stderr)}")
        seed_l_bytes, _ = measure_paths([seed_llvm])
        kc_llvm = os.path.join(work_dir, "kc-llvm")
        b_env = dict(env, KIZU_CACHE_DIR=kc_llvm)
        llvm_cmd = [kizu_bin, "build", "--target", "native"]
        if kizu_direct:
            llvm_cmd.extend(["--backend", "llvm"])
        llvm_cmd.extend(["-o", "app-llvm", "."])

        def prep_kl():
            shutil.rmtree(kc_llvm, ignore_errors=True)
            shutil.rmtree(local_cache, ignore_errors=True)
            shutil.copytree(seed_llvm, kc_llvm)

        cold_e, noop_e, edit_e, cache_e = measure_build_variant(
            "kizu-llvm",
            kizu_proj,
            llvm_cmd,
            prep_kl,
            [kc_llvm, local_cache],
            seed_l_bytes,
            kizu_m0,
            b_env,
            use_valgrind and full_compile,
            valgrind_reason if full_compile else "skipped (non-full compile)",
            full_compile,
            timeout=600,
            vg_mode=vg_mode,
        )
        if full_compile:
            phases["cold"]["kizu-llvm"] = cold_e
            phases["noop"]["kizu-llvm"] = noop_e
            phases["edit"]["kizu-llvm"] = edit_e
        cache_out["kizu-llvm"] = cache_e

        if full_compile:
            seed_llvm_opt = os.path.join(seeds_dir, "kc-llvm-opt")
            s_env_lo = dict(env, KIZU_CACHE_DIR=seed_llvm_opt)
            seed_lo_cmd = [kizu_bin, "build", "--target", "native", "--opt"]
            if kizu_direct:
                seed_lo_cmd.extend(["--backend", "llvm"])
            seed_lo_cmd.extend(["-o", os.path.join(hello_dir, "hk-lo"), hello_src])
            res = run_cmd(seed_lo_cmd, env=s_env_lo)
            if res.returncode != 0:
                raise RuntimeError(f"kizu-llvm-opt seed failed: {sanitize_text(res.stderr)}")
            seed_lo_bytes, _ = measure_paths([seed_llvm_opt])
            kc_llvm_opt = os.path.join(work_dir, "kc-llvm-opt")
            b_env_lo = dict(env, KIZU_CACHE_DIR=kc_llvm_opt)
            lo_cmd = [kizu_bin, "build", "--target", "native", "--opt"]
            if kizu_direct:
                lo_cmd.extend(["--backend", "llvm"])
            lo_cmd.extend(["-o", "app-llvm-opt", "."])

            def prep_klo():
                shutil.rmtree(kc_llvm_opt, ignore_errors=True)
                shutil.rmtree(local_cache, ignore_errors=True)
                shutil.copytree(seed_llvm_opt, kc_llvm_opt)

            cold_e, noop_e, edit_e, cache_e = measure_build_variant(
                "kizu-llvm-opt",
                kizu_proj,
                lo_cmd,
                prep_klo,
                [kc_llvm_opt, local_cache],
                seed_lo_bytes,
                kizu_m0,
                b_env_lo,
                use_valgrind,
                valgrind_reason,
                True,
                timeout=480,
                vg_mode=vg_mode,
            )
            phases["cold"]["kizu-llvm-opt"] = cold_e
            phases["noop"]["kizu-llvm-opt"] = noop_e
            phases["edit"]["kizu-llvm-opt"] = edit_e
            cache_out["kizu-llvm-opt"] = cache_e

    if use_valgrind:
        kc_chk = os.path.join(work_dir, "kc-check")
        shutil.rmtree(kc_chk, ignore_errors=True)
        os.makedirs(kc_chk, exist_ok=True)
        shutil.rmtree(local_cache, ignore_errors=True)
        c_env = dict(env, KIZU_CACHE_DIR=kc_chk)
        log_progress(f"compile kizu-check ({vg_mode})")
        ir, err = run_callgrind([kizu_bin, "check", "."], cwd=kizu_proj, env=c_env, trace_children=True, timeout=300, vg_mode=vg_mode)
        log_progress(f"compile kizu-check ir={ir} err={err}")
        callgrind_out["check"] = {"ir": ir, "reason": err}
        phases["check"]["kizu-check"] = {"ir": ir, "reason": err}
    else:
        phases["check"]["kizu-check"] = {"ir": None, "reason": valgrind_reason}

    if reuse_compiler and reuse_compiler.get("scale") == scale:
        r_phases = reuse_compiler.get("phases") or {}
        r_cache = reuse_compiler.get("cache") or {}
        for ph in ("cold", "edit", "noop", "check"):
            for k, v in (r_phases.get(ph) or {}).items():
                if not k.startswith("kizu"):
                    phases[ph][k] = v
        for k, v in r_cache.items():
            if not k.startswith("kizu"):
                cache_out[k] = v
        return {
            "scale": scale,
            "callgrind": callgrind_out,
            "phases": phases,
            "cache": cache_out,
        }

    def run_rust_compile():
        out_p = {"cold": {}, "edit": {}, "noop": {}, "check": {}}
        out_c = {}
        rust_proj = os.path.join(proj_dir, "rust")
        rust_target = os.path.join(rust_proj, "target")
        rust_m0 = os.path.join(rust_proj, "src", "m0.rs")

        def prep_rust():
            shutil.rmtree(rust_target, ignore_errors=True)

        cold_e, noop_e, edit_e, cache_e = measure_build_variant(
            "rust-debug",
            rust_proj,
            ["cargo", "build", "--offline", "-j", "1"],
            prep_rust,
            [rust_target],
            0,
            rust_m0,
            env,
            use_valgrind and full_compile,
            valgrind_reason if full_compile else "skipped (non-full compile)",
            full_compile,
            timeout=480,
            vg_mode=vg_mode,
        )
        out_c["rust-debug"] = cache_e
        if full_compile:
            out_p["cold"]["rust-debug"] = cold_e
            out_p["noop"]["rust-debug"] = noop_e
            out_p["edit"]["rust-debug"] = edit_e
            cold_e, noop_e, edit_e, cache_e = measure_build_variant(
                "rust-release",
                rust_proj,
                ["cargo", "build", "--release", "--offline", "-j", "1"],
                prep_rust,
                [rust_target],
                0,
                rust_m0,
                env,
                use_valgrind,
                valgrind_reason,
                True,
                timeout=1500,
                vg_mode=vg_mode,
            )
            out_p["cold"]["rust-release"] = cold_e
            out_p["noop"]["rust-release"] = noop_e
            out_p["edit"]["rust-release"] = edit_e
            out_c["rust-release"] = cache_e
            if use_valgrind:
                prep_rust()
                log_progress(f"compile rust-check ({vg_mode})")
                ir, err = run_callgrind(["cargo", "check", "--offline", "-j", "1"], cwd=rust_proj, env=env, trace_children=True, timeout=300, vg_mode=vg_mode)
                log_progress(f"compile rust-check ir={ir} err={err}")
                out_p["check"]["rust-check"] = {"ir": ir, "reason": err}
            else:
                out_p["check"]["rust-check"] = {"ir": None, "reason": valgrind_reason}
        return out_p, out_c

    def run_zig_compile():
        out_p = {"cold": {}, "edit": {}, "noop": {}, "check": {}}
        out_c = {}
        zig_proj = os.path.join(proj_dir, "zig")
        zig_m0 = os.path.join(zig_proj, "m0.zig")
        hello_zig = os.path.join(hello_dir, "h.zig")
        with open(hello_zig, "w", encoding="utf-8") as f:
            f.write('const std = @import("std");\npub fn main() void { std.debug.print("1\\n", .{}); }\n')
        seed_zg = os.path.join(seeds_dir, "zg-debug")
        seed_zl = os.path.join(hello_dir, "zl-debug")
        s_env = dict(env, ZIG_GLOBAL_CACHE_DIR=seed_zg, ZIG_LOCAL_CACHE_DIR=seed_zl)
        res = run_cmd(["zig", "build-exe", "-O", "Debug", hello_zig, "-femit-bin=hz-d"], cwd=hello_dir, env=s_env)
        if res.returncode != 0:
            raise RuntimeError(f"zig-debug seed failed: {sanitize_text(res.stderr)}")
        seed_z_bytes, _ = measure_paths([seed_zg])
        work_zg = os.path.join(work_dir, "zg-debug")
        work_zl = os.path.join(work_dir, "zl-debug")
        z_env = dict(env, ZIG_GLOBAL_CACHE_DIR=work_zg, ZIG_LOCAL_CACHE_DIR=work_zl)

        def prep_zig():
            shutil.rmtree(work_zg, ignore_errors=True)
            shutil.rmtree(work_zl, ignore_errors=True)
            shutil.copytree(seed_zg, work_zg)

        cold_e, noop_e, edit_e, cache_e = measure_build_variant(
            "zig-debug",
            zig_proj,
            ["zig", "build-exe", "main.zig", "-femit-bin=app"],
            prep_zig,
            [work_zl, work_zg],
            seed_z_bytes,
            zig_m0,
            z_env,
            use_valgrind,
            valgrind_reason,
            True,
            timeout=300,
            vg_mode=vg_mode,
        )
        out_p["cold"]["zig-debug"] = cold_e
        out_p["noop"]["zig-debug"] = noop_e
        out_p["edit"]["zig-debug"] = edit_e
        out_c["zig-debug"] = cache_e

        seed_zg_f = os.path.join(seeds_dir, "zg-fast")
        seed_zl_f = os.path.join(hello_dir, "zl-fast")
        sf_env = dict(env, ZIG_GLOBAL_CACHE_DIR=seed_zg_f, ZIG_LOCAL_CACHE_DIR=seed_zl_f)
        res = run_cmd(["zig", "build-exe", "-O", "ReleaseFast", hello_zig, "-femit-bin=hz-f"], cwd=hello_dir, env=sf_env)
        if res.returncode != 0:
            raise RuntimeError(f"zig-fast seed failed: {sanitize_text(res.stderr)}")
        seed_zf_bytes, _ = measure_paths([seed_zg_f])
        work_zg_f = os.path.join(work_dir, "zg-fast")
        work_zl_f = os.path.join(work_dir, "zl-fast")
        zf_env = dict(env, ZIG_GLOBAL_CACHE_DIR=work_zg_f, ZIG_LOCAL_CACHE_DIR=work_zl_f)

        def prep_zig_fast():
            shutil.rmtree(work_zg_f, ignore_errors=True)
            shutil.rmtree(work_zl_f, ignore_errors=True)
            shutil.copytree(seed_zg_f, work_zg_f)

        cold_e, noop_e, edit_e, cache_e = measure_build_variant(
            "zig-fast",
            zig_proj,
            ["zig", "build-exe", "-O", "ReleaseFast", "main.zig", "-femit-bin=app-fast"],
            prep_zig_fast,
            [work_zl_f, work_zg_f],
            seed_zf_bytes,
            zig_m0,
            zf_env,
            use_valgrind,
            valgrind_reason,
            True,
            timeout=1500,
            vg_mode=vg_mode,
        )
        out_p["cold"]["zig-fast"] = cold_e
        out_p["noop"]["zig-fast"] = noop_e
        out_p["edit"]["zig-fast"] = edit_e
        out_c["zig-fast"] = cache_e

        if use_valgrind:
            chk_zg = os.path.join(work_dir, "zg-check")
            chk_zl = os.path.join(work_dir, "zl-check")
            shutil.rmtree(chk_zg, ignore_errors=True)
            shutil.rmtree(chk_zl, ignore_errors=True)
            shutil.copytree(seed_zg, chk_zg)
            zc_env = dict(env, ZIG_GLOBAL_CACHE_DIR=chk_zg, ZIG_LOCAL_CACHE_DIR=chk_zl)
            log_progress(f"compile zig-check ({vg_mode})")
            ir, err = run_callgrind(["zig", "build-exe", "main.zig", "-fno-emit-bin"], cwd=zig_proj, env=zc_env, trace_children=True, timeout=240, vg_mode=vg_mode)
            log_progress(f"compile zig-check ir={ir} err={err}")
            out_p["check"]["zig-check"] = {"ir": ir, "reason": err}
        else:
            out_p["check"]["zig-check"] = {"ir": None, "reason": valgrind_reason}
        return out_p, out_c

    def run_go_compile():
        out_p = {"cold": {}, "edit": {}, "noop": {}, "check": {}}
        out_c = {}
        go_proj = os.path.join(proj_dir, "go")
        go_m0 = os.path.join(go_proj, "m0", "m0.go")
        hello_go = os.path.join(hello_dir, "h.go")
        with open(hello_go, "w", encoding="utf-8") as f:
            f.write('package main\nimport "fmt"\nfunc main() { fmt.Println(1) }\n')
        seed_gc = os.path.join(seeds_dir, "gc-noopt")
        s_env = dict(env, GOCACHE=seed_gc, GOFLAGS="-buildvcs=false")
        res = run_cmd(["go", "build", "-gcflags=all=-N -l", "-o", "hg-n", "h.go"], cwd=hello_dir, env=s_env)
        if res.returncode != 0:
            raise RuntimeError(f"go-noopt seed failed: {sanitize_text(res.stderr)}")
        seed_g_bytes, _ = measure_paths([seed_gc])
        work_gc = os.path.join(work_dir, "gc-noopt")
        g_env = dict(env, GOCACHE=work_gc, GOFLAGS="-buildvcs=false")

        def prep_go():
            shutil.rmtree(work_gc, ignore_errors=True)
            shutil.copytree(seed_gc, work_gc)

        cold_e, noop_e, edit_e, cache_e = measure_build_variant(
            "go-noopt",
            go_proj,
            ["go", "build", "-gcflags=all=-N -l", "-o", "app-noopt", "."],
            prep_go,
            [work_gc],
            seed_g_bytes,
            go_m0,
            g_env,
            use_valgrind,
            valgrind_reason,
            True,
            timeout=240,
            vg_mode=vg_mode,
        )
        out_p["cold"]["go-noopt"] = cold_e
        out_p["noop"]["go-noopt"] = noop_e
        out_p["edit"]["go-noopt"] = edit_e
        out_c["go-noopt"] = cache_e

        seed_gc_o = os.path.join(seeds_dir, "gc-opt")
        so_env = dict(env, GOCACHE=seed_gc_o, GOFLAGS="-buildvcs=false")
        res = run_cmd(["go", "build", "-o", "hg-o", "h.go"], cwd=hello_dir, env=so_env)
        if res.returncode != 0:
            raise RuntimeError(f"go seed failed: {sanitize_text(res.stderr)}")
        seed_go_bytes, _ = measure_paths([seed_gc_o])
        work_gc_o = os.path.join(work_dir, "gc-opt")
        go_env = dict(env, GOCACHE=work_gc_o, GOFLAGS="-buildvcs=false")

        def prep_go_opt():
            shutil.rmtree(work_gc_o, ignore_errors=True)
            shutil.copytree(seed_gc_o, work_gc_o)

        cold_e, noop_e, edit_e, cache_e = measure_build_variant(
            "go",
            go_proj,
            ["go", "build", "-o", "app", "."],
            prep_go_opt,
            [work_gc_o],
            seed_go_bytes,
            go_m0,
            go_env,
            use_valgrind,
            valgrind_reason,
            True,
            timeout=240,
            vg_mode=vg_mode,
        )
        out_p["cold"]["go"] = cold_e
        out_p["noop"]["go"] = noop_e
        out_p["edit"]["go"] = edit_e
        out_c["go"] = cache_e

        if use_valgrind:
            vet_gc = os.path.join(work_dir, "gc-vet")
            shutil.rmtree(vet_gc, ignore_errors=True)
            shutil.copytree(seed_gc_o, vet_gc)
            gv_env = dict(env, GOCACHE=vet_gc, GOFLAGS="-buildvcs=false")
            log_progress(f"compile go-vet ({vg_mode})")
            ir, err = run_callgrind(["go", "vet", "./..."], cwd=go_proj, env=gv_env, trace_children=True, timeout=240, vg_mode=vg_mode)
            log_progress(f"compile go-vet ir={ir} err={err}")
            out_p["check"]["go-vet"] = {"ir": ir, "reason": err}
        else:
            out_p["check"]["go-vet"] = {"ir": None, "reason": valgrind_reason}
        return out_p, out_c

    def run_c_compile():
        out_p = {"cold": {}, "edit": {}, "noop": {}, "check": {}}
        out_c = {}
        c_proj = os.path.join(proj_dir, "c")
        c_m0 = os.path.join(c_proj, "m0.c")

        def prep_c():
            for fp in glob.glob(os.path.join(c_proj, "*.o")):
                os.remove(fp)
            app_p = os.path.join(c_proj, "app")
            if os.path.exists(app_p):
                os.remove(app_p)

        c_files = sorted(os.path.basename(p) for p in glob.glob(os.path.join(c_proj, "*.c")))
        for cname, cflag in (("c-O0", "CFLAGS=-O0"), ("c-O2", "CFLAGS=-O2"), ("c-O3", "CFLAGS=-O3")):
            cold_e, noop_e, edit_e, cache_e = measure_build_variant(
                cname,
                c_proj,
                ["make", "-s", "-j1", "CC=clang", cflag],
                prep_c,
                [os.path.join(c_proj, "*.o")],
                0,
                c_m0,
                env,
                use_valgrind,
                valgrind_reason,
                True,
                timeout=1200,
                vg_mode=vg_mode,
                cold_cmd=["make", "-s", "-j2", "CC=clang", cflag],
            )
            out_p["cold"][cname] = cold_e
            out_p["noop"][cname] = noop_e
            out_p["edit"][cname] = edit_e
            out_c[cname] = cache_e

        if use_valgrind:
            log_progress(f"compile c-check ({vg_mode})")
            ir, err = run_callgrind(["clang", "-fsyntax-only", *c_files], cwd=c_proj, env=env, trace_children=True, timeout=300, vg_mode=vg_mode)
            log_progress(f"compile c-check ir={ir} err={err}")
            out_p["check"]["c-check"] = {"ir": ir, "reason": err}
        else:
            out_p["check"]["c-check"] = {"ir": None, "reason": valgrind_reason}
        return out_p, out_c

    lang_tasks = []
    if with_rust:
        lang_tasks.append(run_rust_compile)
    if with_c and full_compile:
        lang_tasks.append(run_c_compile)
    if with_zig and full_compile:
        lang_tasks.append(run_zig_compile)
    if with_go and full_compile:
        lang_tasks.append(run_go_compile)

    for fn in lang_tasks:
        out_p, out_c = fn()
        for ph in ("cold", "edit", "noop", "check"):
            phases[ph].update(out_p[ph])
        cache_out.update(out_c)

    return {
        "scale": scale,
        "callgrind": callgrind_out,
        "phases": phases,
        "cache": cache_out,
    }


def render_collect_summary(data):
    meta = data["meta"]
    vg_status = meta["tools"].get("valgrind") or "unavailable/skipped"
    lines = [
        "# Deterministic Metrics Summary",
        "",
        f"- Kizu: `{meta['kizu_version']}` (`{meta['kizu_label']}`)",
        f"- Platform: `{meta.get('platform', meta['os'] + ' ' + meta['arch'])}`",
        f"- Scale: `{meta['scale']}`",
        f"- Valgrind: `{vg_status}`",
        "",
        "## Runtime Static & Dynamic Metrics",
        "",
        "| Variant | Benchmark | Binary (B) | .text (B) | Spills | Scope | Callgrind Ir | vs C -O2 |",
        "|---|---|---:|---:|---:|---|---:|---:|",
    ]
    for variant, vdata in data["runtime"].items():
        for bench, m in vdata["benchmarks"].items():
            bb = f"{m['binary_bytes']:,}" if m.get("binary_bytes") is not None else "—"
            tb = f"{m['text_bytes']:,}" if m["text_bytes"] is not None else "—"
            sp = f"{m['spill_count']:,}"
            ir = f"{m['callgrind_ir']:,}" if m["callgrind_ir"] is not None else "—"
            rt = f"{m['ir_ratio_vs_c']:.2f}x" if m.get("ir_ratio_vs_c") is not None else "—"
            lines.append(f"| {variant} | {bench} | {bb} | {tb} | {sp} | {m['spill_scope']} | {ir} | {rt} |")
    lines.extend(
        [
            "",
            f"## Compiler Build Cache (`{data['compiler']['scale']}`)",
            "",
            "| Variant | Total (B) | Project Delta (B) | Seed (B) | Files |",
            "|---|---:|---:|---:|---:|",
        ]
    )
    for variant, c in data["compiler"]["cache"].items():
        lines.append(
            f"| {variant} | {c['total_bytes']:,} | {c['project_bytes']:,} | {c['seed_bytes']:,} | {c['files']:,} |"
        )
    phases = data["compiler"].get("phases") or {}
    phase_rows = []
    for ph in ("cold", "edit", "noop", "check"):
        for tool, info in (phases.get(ph) or {}).items():
            val = f"{info['ir']:,}" if info.get("ir") is not None else f"— ({info.get('reason')})"
            phase_rows.append(f"| {ph} | {tool} | {val} |")
    if phase_rows:
        lines.extend(
            [
                "",
                f"## Compiler Callgrind Ir (`{data['compiler']['scale']}`)",
                "",
                "| Phase | Toolchain | Ir |",
                "|---|---|---:|",
            ]
        )
        lines.extend(phase_rows)
    lines.append("")
    return "\n".join(lines)


def cmd_collect(args):
    kizu_bin = args.kizu_bin or os.environ.get("KIZU_OVERRIDE_BIN") or os.environ.get("KIZU") or "kizu"
    kizu_lib_dir = args.kizu_lib_dir or os.environ.get("KIZU_OVERRIDE_LIB_DIR") or os.environ.get("KIZU_LIB_DIR")
    env = dict(os.environ)
    if kizu_lib_dir:
        env["KIZU_LIB_DIR"] = kizu_lib_dir
    ver_res = run_cmd([kizu_bin, "version"], env=env)
    if ver_res.returncode != 0:
        sys.stderr.write(f"error: failed to run kizu version: {sanitize_text(ver_res.stderr)}\n")
        return 1
    kizu_version = sanitize_text(ver_res.stdout)
    help_res = run_cmd([kizu_bin], env=env)
    help_text = help_res.stdout + help_res.stderr
    kizu_direct = "--backend direct" in help_text
    kizu_llvm = not kizu_direct or "--backend llvm" in help_text or "--emit-llvm" in help_text
    if args.benchmarks:
        benchmarks = [b.strip() for b in args.benchmarks.split(",") if b.strip()]
        for b in benchmarks:
            if b not in ALL_BENCHMARKS:
                sys.stderr.write(f"error: unknown benchmark '{b}'\n")
                return 2
    else:
        benchmarks = list(CLASSIC_BENCHMARKS)
    with_rust = args.with_rust or args.all_langs
    with_c = args.with_c or args.all_langs
    with_zig = args.with_zig or args.all_langs
    with_go = args.with_go or args.all_langs
    full_compile = args.all_langs or args.full_compile or args.with_zig or args.with_go
    variants = []
    if kizu_direct:
        variants.append("kizu-direct")
    if kizu_llvm:
        variants.append("kizu-llvm")
    if with_rust:
        variants.append("rust")
    if with_c:
        variants.append("c-O2")
        variants.append("c-O3")
    if with_zig:
        variants.append("zig-fast")
    if with_go:
        variants.append("go")
    arch = norm_arch()
    objdump_path, objdump_name = find_objdump()
    valgrind_ver = first_line_version(["valgrind", "--version"], env=env)
    has_valgrind = valgrind_ver is not None
    if args.cachegrind_nosim and not has_valgrind:
        sys.stderr.write("error: --cachegrind-nosim requires Valgrind\n")
        return 1
    if args.no_valgrind:
        use_valgrind = False
        valgrind_reason = "skipped (--no-valgrind)"
        vg_mode = None
    elif not has_valgrind:
        use_valgrind = False
        valgrind_reason = "valgrind unavailable"
        vg_mode = None
    else:
        use_valgrind = True
        valgrind_reason = None
        vg_mode = detect_valgrind_mode(env)
        if args.cachegrind_nosim and vg_mode != "cachegrind-nosim":
            sys.stderr.write("error: Valgrind could not run Cachegrind with cache simulation disabled\n")
            return 1
        log_progress(f"valgrind mode: {vg_mode} ({valgrind_ver})")
    has_mca = shutil.which("llvm-mca") is not None
    tools_info = {
        "kizu": kizu_version,
        "rust": first_line_version(["rustc", "--version"], env=env) if with_rust else None,
        "cargo": first_line_version(["cargo", "--version"], env=env) if with_rust else None,
        "clang": first_line_version(["clang", "--version"], env=env) if with_c else None,
        "zig": first_line_version(["zig", "version"], env=env) if with_zig else None,
        "go": first_line_version(["go", "version"], env=env) if with_go else None,
        "valgrind": valgrind_ver if use_valgrind else None,
        "valgrind_mode": vg_mode,
        "valgrind_enabled": use_valgrind,
        "objdump": objdump_name,
        "llvm_mca": has_mca and (arch == "arm64" or bool(args.mca_cpu)),
    }
    reuse_data = None
    if args.reuse_non_kizu:
        with open(args.reuse_non_kizu, encoding="utf-8") as f:
            reuse_data = json.load(f)
        source_meta = reuse_data.get("meta", {})
        source_tools = source_meta.get("tools", {})
        reuse_tool_keys = ("rust", "cargo", "clang", "zig", "go", "valgrind", "valgrind_mode", "objdump", "llvm_mca")
        mismatched = [key for key in reuse_tool_keys if tools_info[key] != source_tools.get(key)]
        if mismatched:
            log_progress(f"non-Kizu tool versions differ ({', '.join(mismatched)}); measuring fresh")
            reuse_data = None
        else:
            log_progress(f"non-Kizu tool versions match {source_meta.get('id')}")
    runtime_data = {}
    stdout_sha256 = {}
    with tempfile.TemporaryDirectory(prefix="kizu-det-") as work_dir:
        bin_dir = os.path.join(work_dir, "bin")
        os.makedirs(bin_dir, exist_ok=True)
        rt_cache = os.path.join(work_dir, "rt-cache")
        os.makedirs(rt_cache, exist_ok=True)
        rt_env = dict(env, KIZU_CACHE_DIR=rt_cache)
        pending_jobs = []
        built_bins = {}
        for variant in variants:
            reused = (reuse_data or {}).get("runtime", {}).get(variant)
            if reused and not variant.startswith("kizu") and set(reused.get("benchmarks") or {}) == set(benchmarks):
                log_progress(f"runtime {variant} reused")
                runtime_data[variant] = json.loads(json.dumps(reused))
                continue
            built_bins[variant] = {}
            for bench in benchmarks:
                out_bin = os.path.join(bin_dir, f"{bench}-{variant}")
                log_progress(f"runtime {variant} {bench} build")
                build_runtime_variant(variant, bench, out_bin, kizu_bin, kizu_direct, rt_env)
                built_bins[variant][bench] = out_bin
                pending_jobs.append((variant, bench, out_bin))

        if args.verify_stdout and kizu_direct:
            for bench, direct_bin in built_bins["kizu-direct"].items():
                c_bin = built_bins.get("c-O2", {}).get(bench)
                if c_bin is None:
                    c_bin = os.path.join(bin_dir, f"{bench}-reference")
                    build_runtime_variant("c-O2", bench, c_bin, kizu_bin, kizu_direct, rt_env)
                want = subprocess.check_output([c_bin], env=env, timeout=120)
                got = subprocess.check_output([direct_bin], env=env, timeout=120)
                if got != want:
                    raise RuntimeError(f"stdout mismatch for {bench} (kizu-direct vs c-O2)")
                stdout_sha256[bench] = hashlib.sha256(got).hexdigest()
                log_progress(f"stdout byte-identical: {bench} (kizu-direct vs c-O2)")

        def measure_one(job):
            variant, bench, out_bin = job
            binary_bytes = os.path.getsize(out_bin)
            text_bytes = get_text_size(out_bin, objdump_path)
            dis = analyze_disassembly(out_bin, bench, arch, objdump_path)
            if use_valgrind:
                log_progress(f"runtime {variant} {bench} {vg_mode}")
                rt_timeout = 300 if variant == "go" else 600
                valgrind_args = ()
                if args.cachegrind_nosim:
                    rt_timeout = 1200
                    if variant == "zig-fast" and bench == "json_parse":
                        valgrind_args = ("--aspace-minaddr=0x10000000",)
                cg_ir, cg_err = run_callgrind([out_bin], env=env, timeout=rt_timeout, vg_mode=vg_mode, valgrind_args=valgrind_args)
                log_progress(f"runtime {variant} {bench} ir={cg_ir} err={cg_err}")
            else:
                cg_ir, cg_err = None, valgrind_reason
            mca_info = run_llvm_mca(dis["bench_asm_lines"], arch, args.mca_cpu)
            return variant, bench, {
                "binary_bytes": binary_bytes,
                "text_bytes": text_bytes,
                "text_instructions": dis["text_instructions"],
                "text_spills": dis["text_spills"],
                "bench_instructions": dis["bench_instructions"],
                "spill_count": dis["spill_count"],
                "spill_scope": dis["spill_scope"],
                "matched_symbols": dis["matched_symbols"],
                "callgrind_ir": cg_ir,
                "callgrind_reason": cg_err,
                "ir_ratio_vs_c": None,
                "ir_ratio_vs_c_o3": None,
                "mca": mca_info,
            }

        measured = {v: {} for v in built_bins}
        if pending_jobs:
            workers = max(1, min(4, os.cpu_count() or 1)) if use_valgrind else 1
            with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as ex:
                for variant, bench, entry in ex.map(measure_one, pending_jobs):
                    measured[variant][bench] = entry

        for variant in variants:
            if variant in runtime_data:
                continue
            benches_out = {b: measured[variant][b] for b in benchmarks}
            bin_vals = [benches_out[b]["binary_bytes"] for b in benchmarks]
            text_vals = [benches_out[b]["text_bytes"] for b in benchmarks]
            spill_vals = [benches_out[b]["spill_count"] for b in benchmarks]
            ir_vals = [benches_out[b]["callgrind_ir"] for b in benchmarks]
            runtime_data[variant] = {
                "benchmarks": benches_out,
                "geomean": {
                    "binary_bytes": safe_geomean(bin_vals),
                    "text_bytes": safe_geomean(text_vals),
                    "spill_count": safe_geomean(spill_vals),
                    "spill_total": sum(spill_vals),
                    "callgrind_ir": safe_geomean(ir_vals),
                    "ir_ratio_vs_c": None,
                    "ir_ratio_vs_c_o3": None,
                },
            }
        if "c-O2" in runtime_data:
            c_benches = runtime_data["c-O2"]["benchmarks"]
            for variant, vdata in runtime_data.items():
                ratios = []
                for bench in benchmarks:
                    v_ir = vdata["benchmarks"][bench]["callgrind_ir"]
                    c_ir = c_benches[bench]["callgrind_ir"]
                    if v_ir is not None and c_ir is not None and c_ir > 0:
                        r = round(v_ir / c_ir, 4)
                        vdata["benchmarks"][bench]["ir_ratio_vs_c"] = r
                        ratios.append(v_ir / c_ir)
                if len(ratios) == len(benchmarks):
                    vdata["geomean"]["ir_ratio_vs_c"] = round(statistics.geometric_mean(ratios), 4)
        if "c-O3" in runtime_data:
            c3_benches = runtime_data["c-O3"]["benchmarks"]
            for variant, vdata in runtime_data.items():
                ratios = []
                for bench in benchmarks:
                    v_ir = vdata["benchmarks"][bench]["callgrind_ir"]
                    c3_ir = c3_benches[bench]["callgrind_ir"]
                    if v_ir is not None and c3_ir is not None and c3_ir > 0:
                        r = round(v_ir / c3_ir, 4)
                        vdata["benchmarks"][bench]["ir_ratio_vs_c_o3"] = r
                        ratios.append(v_ir / c3_ir)
                if len(ratios) == len(benchmarks):
                    vdata["geomean"]["ir_ratio_vs_c_o3"] = round(statistics.geometric_mean(ratios), 4)
        compiler_data = collect_compiler_metrics(
            work_dir,
            args.scale,
            kizu_bin,
            kizu_direct,
            env,
            with_rust,
            with_c,
            with_zig,
            with_go,
            full_compile,
            use_valgrind,
            valgrind_reason,
            reuse_compiler=reuse_data.get("compiler") if reuse_data else None,
            vg_mode=vg_mode or "callgrind",
            kizu_llvm=kizu_llvm,
            binary_metrics=(arch, objdump_path),
        )
    now_iso = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    kizu_commit = args.kizu_commit or parse_kizu_commit(kizu_version)
    kizu_label = args.kizu_label or parse_kizu_label(kizu_version)
    kizu_source = args.kizu_source or ("main" if "devel" in kizu_version else "release")
    snap_id = args.snapshot_id or f"{now_iso[:10]}-{re.sub(r'[^a-zA-Z0-9._-]+', '-', kizu_label).strip('-')}"
    platform_str = args.platform or (
        "Colab Linux x86_64 (Deterministic · Callgrind Ir)"
        if platform.system() == "Linux" and arch == "x86_64"
        else f"{platform.system()} {arch} (Deterministic)"
    )
    result = {
        "meta": {
            "schema_version": 2,
            "id": snap_id,
            "recorded_at": now_iso,
            "timestamp_utc": now_iso,
            "os": platform.system(),
            "arch": arch,
            "platform": platform_str,
            "kizu_version": kizu_version,
            "kizu_label": kizu_label,
            "kizu_commit": kizu_commit,
            "kizu_source": kizu_source,
            "kizu_direct_supported": kizu_direct,
            "scale": args.scale,
            "benchmarks": benchmarks,
            "variants": variants,
            "tools": tools_info,
        },
        "runtime": runtime_data,
        "compiler": compiler_data,
    }
    if reuse_data:
        result["meta"]["reuse_non_kizu"] = {
            "source_snapshot": source_meta.get("id"),
            "matched_tools": {key: tools_info[key] for key in reuse_tool_keys},
            "runtime_variants": [variant for variant in variants if variant not in built_bins],
            "compiler_scale": args.scale if (reuse_data.get("compiler") or {}).get("scale") == args.scale else None,
        }
    if stdout_sha256:
        result["meta"]["stdout_verification"] = {"reference": "c-O2", "sha256": stdout_sha256}
    encoded = json.dumps(result, indent=2, ensure_ascii=False) + "\n"
    if args.snapshot_out:
        sp = pathlib.Path(args.snapshot_out)
        sp.parent.mkdir(parents=True, exist_ok=True)
        sp.write_text(encoded, encoding="utf-8")
        print(f"wrote {sp}")
    if args.out:
        out_dir = pathlib.Path(args.out)
        out_dir.mkdir(parents=True, exist_ok=True)
        json_path = out_dir / "deterministic.json"
        md_path = out_dir / "summary.md"
        json_path.write_text(encoded, encoding="utf-8")
        md_path.write_text(render_collect_summary(result), encoding="utf-8")
        print(f"wrote {json_path} and {md_path}")
    return 0


def fmt_num(val):
    if val is None:
        return "—"
    if isinstance(val, float):
        return f"{val:,.2f}"
    return f"{val:,}"


def fmt_delta(base, cand):
    diff = cand - base
    if isinstance(diff, float):
        return f"{diff:+,.2f}"
    return f"{diff:+,}"


def compare_row(label, base, cand, fail_pct, regressions):
    if base is None or cand is None:
        return None
    if base == 0:
        if cand == 0:
            pct_str = "0.00%"
            status = "SAME"
        else:
            pct_str = "n/a"
            status = "REGRESSED" if fail_pct is not None else "WORSE"
            if fail_pct is not None:
                regressions.append(f"{label}: {base} -> {cand}")
    else:
        pct = ((cand - base) / base) * 100.0
        pct_str = f"{pct:+.2f}%"
        if cand < base:
            status = "BETTER"
        elif cand == base:
            status = "SAME"
        elif fail_pct is not None and pct > fail_pct:
            status = "REGRESSED"
            regressions.append(f"{label}: {pct:+.2f}% (> {fail_pct:.2f}%)")
        else:
            status = "WORSE"
    return f"| {label} | {fmt_num(base)} | {fmt_num(cand)} | {fmt_delta(base, cand)} | {pct_str} | {status} |"


def render_table(title, rows):
    if not rows:
        return []
    out = [
        f"## {title}",
        "",
        "| Metric | Baseline | Candidate | Delta | Δ% | Status |",
        "|---|---:|---:|---:|---:|---|",
    ]
    out.extend(rows)
    out.append("")
    return out


def cmd_compare(args):
    with open(args.baseline, encoding="utf-8") as f:
        base = json.load(f)
    with open(args.candidate, encoding="utf-8") as f:
        cand = json.load(f)
    fail_pct = args.fail_on_regression
    regressions = []
    b_meta = base.get("meta", {})
    c_meta = cand.get("meta", {})
    lines = [
        "# Deterministic A/B Comparison",
        "",
        f"- Baseline: `{b_meta.get('kizu_version', 'unknown')}` (`{b_meta.get('os', '?')} {b_meta.get('arch', '?')}`, scale `{b_meta.get('scale', '?')}`)",
        f"- Candidate: `{c_meta.get('kizu_version', 'unknown')}` (`{c_meta.get('os', '?')} {c_meta.get('arch', '?')}`, scale `{c_meta.get('scale', '?')}`)",
    ]
    if fail_pct is not None:
        lines.append(f"- Regression threshold: `> +{fail_pct:.2f}%`")
    lines.append("")
    common_variants = [v for v in base.get("runtime", {}) if v in cand.get("runtime", {})]
    for variant in common_variants:
        bv = base["runtime"][variant]
        cv = cand["runtime"][variant]
        common_benches = [b for b in bv.get("benchmarks", {}) if b in cv.get("benchmarks", {})]
        text_rows = []
        spill_rows = []
        ir_rows = []
        mca_rows = []
        for b in common_benches:
            bm = bv["benchmarks"][b]
            cm = cv["benchmarks"][b]
            r = compare_row(f"{b} .text (B)", bm.get("text_bytes"), cm.get("text_bytes"), fail_pct, regressions)
            if r:
                text_rows.append(r)
            r = compare_row(f"{b} spills", bm.get("spill_count"), cm.get("spill_count"), fail_pct, regressions)
            if r:
                spill_rows.append(r)
            r = compare_row(f"{b} Ir", bm.get("callgrind_ir"), cm.get("callgrind_ir"), fail_pct, regressions)
            if r:
                ir_rows.append(r)
            bmca = (bm.get("mca") or {}).get("total_cycles")
            cmca = (cm.get("mca") or {}).get("total_cycles")
            r = compare_row(f"{b} mca cycles", bmca, cmca, fail_pct, regressions)
            if r:
                mca_rows.append(r)
        r = compare_row("geomean .text (B)", bv.get("geomean", {}).get("text_bytes"), cv.get("geomean", {}).get("text_bytes"), fail_pct, regressions)
        if r:
            text_rows.append(r)
        r = compare_row("total spills", bv.get("geomean", {}).get("spill_total"), cv.get("geomean", {}).get("spill_total"), fail_pct, regressions)
        if r:
            spill_rows.append(r)
        r = compare_row("geomean spills", bv.get("geomean", {}).get("spill_count"), cv.get("geomean", {}).get("spill_count"), fail_pct, regressions)
        if r:
            spill_rows.append(r)
        r = compare_row("geomean Ir", bv.get("geomean", {}).get("callgrind_ir"), cv.get("geomean", {}).get("callgrind_ir"), fail_pct, regressions)
        if r:
            ir_rows.append(r)
        lines.extend(render_table(f"{variant} — .text Size", text_rows))
        lines.extend(render_table(f"{variant} — Register Spills", spill_rows))
        lines.extend(render_table(f"{variant} — Dynamic Instructions (Callgrind Ir)", ir_rows))
        lines.extend(render_table(f"{variant} — Static Cycles (llvm-mca)", mca_rows))
    bc = base.get("compiler", {})
    cc = cand.get("compiler", {})
    comp_ir_rows = []
    for phase in ("direct_cold", "check"):
        b_ir = (bc.get("callgrind", {}).get(phase) or {}).get("ir")
        c_ir = (cc.get("callgrind", {}).get(phase) or {}).get("ir")
        r = compare_row(f"compiler {phase} Ir", b_ir, c_ir, fail_pct, regressions)
        if r:
            comp_ir_rows.append(r)
    lines.extend(render_table(f"Compiler Dynamic Instructions ({bc.get('scale', '?')})", comp_ir_rows))
    cache_rows = []
    b_cache = bc.get("cache", {})
    c_cache = cc.get("cache", {})
    for variant in [v for v in b_cache if v in c_cache]:
        r = compare_row(f"{variant} cache total (B)", b_cache[variant].get("total_bytes"), c_cache[variant].get("total_bytes"), fail_pct, regressions)
        if r:
            cache_rows.append(r)
        r = compare_row(f"{variant} cache project (B)", b_cache[variant].get("project_bytes"), c_cache[variant].get("project_bytes"), fail_pct, regressions)
        if r:
            cache_rows.append(r)
    lines.extend(render_table(f"Build Cache Size ({bc.get('scale', '?')})", cache_rows))
    if regressions:
        lines.append(f"**FAILED**: {len(regressions)} regression(s) exceeded +{fail_pct:.2f}% threshold:")
        for item in regressions:
            lines.append(f"- {item}")
        lines.append("")
    sys.stdout.write("\n".join(lines))
    return 1 if regressions else 0


def main():
    parser = argparse.ArgumentParser(prog="deterministic.py")
    sub = parser.add_subparsers(dest="cmd", required=True)
    p_col = sub.add_parser("collect")
    p_col.add_argument("--out", default=None)
    p_col.add_argument("--snapshot-out", default=None)
    p_col.add_argument("--kizu-bin", default=None)
    p_col.add_argument("--kizu-lib-dir", default=None)
    p_col.add_argument("--scale", default="m40")
    p_col.add_argument("--with-rust", action="store_true")
    p_col.add_argument("--with-c", action="store_true")
    p_col.add_argument("--with-zig", action="store_true")
    p_col.add_argument("--with-go", action="store_true")
    p_col.add_argument("--all-langs", action="store_true")
    p_col.add_argument("--full-compile", action="store_true")
    p_col.add_argument("--benchmarks", default=None)
    valgrind_options = p_col.add_mutually_exclusive_group()
    valgrind_options.add_argument("--no-valgrind", action="store_true")
    valgrind_options.add_argument("--cachegrind-nosim", action="store_true", help="require instruction-only Cachegrind for Ir")
    p_col.add_argument("--mca-cpu", default=None)
    p_col.add_argument("--snapshot-id", default=None)
    p_col.add_argument("--kizu-label", default=None)
    p_col.add_argument("--kizu-commit", default=None)
    p_col.add_argument("--kizu-source", choices=["release", "main"], default=None)
    p_col.add_argument("--platform", default=None)
    p_col.add_argument("--reuse-non-kizu", default=None)
    p_col.add_argument("--verify-stdout", action="store_true")
    p_col.set_defaults(func=cmd_collect)
    p_cmp = sub.add_parser("compare")
    p_cmp.add_argument("baseline")
    p_cmp.add_argument("candidate")
    p_cmp.add_argument("--fail-on-regression", type=float, default=None)
    p_cmp.set_defaults(func=cmd_compare)
    args = parser.parse_args()
    if args.cmd == "collect" and not args.out and not args.snapshot_out:
        parser.error("collect requires --out and/or --snapshot-out")
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
