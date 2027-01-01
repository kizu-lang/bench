import argparse
import ctypes
import hashlib
import json
import os
import platform
import shutil
import statistics
import subprocess
import time
from pathlib import Path

from benchmarks import CLASSIC

CASES = CLASSIC + ("sobel_hist", "bytecode_vm")
LANGUAGES = ("c", "rust", "go", "zig", "kizu", "jot")
WINDOWS = os.name == "nt"
BIN = Path("target/jot")
KIZU = os.environ.get("KIZU", "kizu")
JOT = os.environ.get("JOT", "jot")


def executable(case, lang):
    return BIN / (f"{case}-{lang}" + (".exe" if WINDOWS else ""))


def build(case):
    def compile_lang(lang, *cmd):
        print(f"build {case} {lang}", flush=True)
        subprocess.run(cmd, check=True, timeout=300)

    src = Path("runtime")
    clang = ["clang", "-O3", "-march=x86-64-v3", "-ffp-contract=off"]
    compile_lang("c", *clang, src / "c" / f"{case}.c", "-lm", "-o", executable(case, "c"))
    compile_lang("rust", "rustc", "--edition", "2021", "-C", "opt-level=3", "-C", "target-cpu=x86-64-v3",
                 src / "rust" / f"{case}.rs", "-o", executable(case, "rust"))
    compile_lang("go", "go", "build", "-o", executable(case, "go"), src / "go" / f"{case}.go")
    compile_lang("zig", "zig", "build-exe", "-O", "ReleaseFast", "-mcpu=x86_64_v3", "-lc",
                 src / "zig" / f"{case}.zig", f"-femit-bin={executable(case, 'zig')}")
    stack = ["--stack-size", "16777216"] if WINDOWS else []
    compile_lang("kizu", KIZU, "build", "--target", "native", "--opt", "--cpu", "x86-64-v3",
                 *stack, "-o", executable(case, "kizu"), src / "kizu" / f"{case}.kizu")
    obj = BIN / (case + (".obj" if WINDOWS else ".o"))
    compile_lang("jot", JOT, "build", "--no-cache", "--format", "coff" if WINDOWS else "elf-obj",
                 "-o", obj, src / "jot" / f"{case}.jots", "--emit-c-header", BIN / f"{case}.h")
    compile_lang("driver", *clang, "-std=c23", "-I", BIN, src / "jot" / f"{case}.c", obj,
                 "-o", executable(case, "jot"))


def pin(cpu):
    if WINDOWS:
        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.GetCurrentProcess.restype = ctypes.c_void_p
        kernel.SetProcessAffinityMask.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
        if cpu < 0 or cpu >= 64 or not kernel.SetProcessAffinityMask(kernel.GetCurrentProcess(), 1 << cpu):
            raise SystemExit(f"cannot pin to CPU {cpu}")
    else:
        os.sched_setaffinity(0, {cpu})


def measure(case, rounds):
    reference = {}
    samples = {lang: [] for lang in LANGUAGES}

    def run(lang, extra):
        cmd = [executable(case, lang)] + ["x"] * extra
        start = time.perf_counter_ns()
        result = subprocess.run(cmd, stdout=subprocess.PIPE, check=True, timeout=120)
        elapsed = time.perf_counter_ns() - start
        value = result.stdout.replace(b"\r\n", b"\n").decode("ascii")
        if not value.endswith("\n") or str(int(value)) + "\n" != value:
            raise ValueError(f"{case} {lang} invalid output {value!r}")
        if value != reference.setdefault(extra, value):
            raise ValueError(f"{case} +{extra} {lang} got {value!r}, C expected {reference[extra]!r}")
        return elapsed / 1e6

    for extra in ((2, 0) if case in CLASSIC else (0,)):
        for lang in LANGUAGES:
            run(lang, extra)
        print(f"verified {case} +{extra} {reference[extra].strip()}", flush=True)
    for turn in range(rounds):
        offset = turn % len(LANGUAGES)
        for lang in LANGUAGES[offset:] + LANGUAGES[:offset]:
            samples[lang].append(run(lang, 0))
    medians = {lang: statistics.median(times) for lang, times in samples.items()}
    print(case, " ".join(f"{lang} {ms:.2f}ms" for lang, ms in medians.items()), flush=True)
    return {"outputs": reference, "samples_ms": samples, "median_ms": medians}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--rounds", type=int, default=len(LANGUAGES))
    parser.add_argument("--cpu", type=int)
    parser.add_argument("--cases", choices=CASES, nargs="+", default=CASES)
    parser.add_argument("--out", type=Path, default=BIN / "results.json")
    args = parser.parse_args()
    if args.rounds < 1 or len(set(args.cases)) != len(args.cases):
        parser.error("use a positive round count and distinct cases")
    if platform.machine().lower() not in ("x86_64", "amd64") or platform.system() not in ("Windows", "Linux"):
        parser.error("requires Linux or Windows x86-64-v3")
    os.chdir(Path(__file__).resolve().parents[1])
    os.environ["GOAMD64"] = "v3"
    BIN.mkdir(parents=True, exist_ok=True)
    versions = {}
    for tool in ("clang", "rustc", "go", "zig", KIZU, JOT):
        if not shutil.which(tool):
            parser.error(f"executable not found: {tool}")
    for tool, flag in (("clang", "--version"), ("rustc", "--version"), ("go", "version"),
                       ("zig", "version"), (KIZU, "version")):
        versions["kizu" if tool == KIZU else tool] = subprocess.check_output([tool, flag], text=True).splitlines()[0]
    for name, tool in (("kizu", KIZU), ("jot", JOT)):
        versions[name + "_sha256"] = hashlib.sha256(Path(shutil.which(tool)).read_bytes()).hexdigest()
    for case in args.cases:
        build(case)
    if args.cpu is not None:
        pin(args.cpu)
    results = {"os": platform.system(), "cpu": args.cpu, "tools": versions, "rounds": args.rounds,
               "target": "x86-64-v3", "jot_target": "x86_64.avx2_golden_cove",
               "order": LANGUAGES, "cases": {}}
    args.out.parent.mkdir(parents=True, exist_ok=True)
    for case in args.cases:
        results["cases"][case] = measure(case, args.rounds)
        args.out.write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
