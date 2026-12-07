#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCALE="m40"
REBUILD_SITE=0
REUSE_NON_KIZU=""
COLAB_BIN="${COLAB_BIN:-colab}"
COLAB_CONFIG=""
BENCHMARKS=$(python3 "$ROOT/scripts/benchmarks.py" | tr " " ",")
KIZU_REPO="https://github.com/kizu-lang/kizu.git"

declare -a REFS=()
declare -a LABELS=()
declare -a OUTS=()
declare -a SOURCES=()

usage() {
  cat <<'EOF'
Usage: scripts/record-colab-snapshot.sh --ref <git-ref-or-tag> [options]

Options:
  --ref <git-ref-or-tag>       Kizu ref to measure (repeatable for multi-snapshot single-VM run)
  --label <name>               Display label for the preceding --ref (optional)
  --out <path.json>            Output JSON path for the preceding --ref (optional)
  --source <release|main>      Snapshot source tag for the preceding --ref (optional)
  --scale <m10|m40>            Compile benchmark scale (default: m40)
  --benchmarks <csv>           Optional benchmark subset (default: all 17)
  --kizu-repo <url>            Kizu git URL (default: https://github.com/kizu-lang/kizu.git)
  --colab-bin <path>           Path to colab CLI (default: colab)
  --colab-config <path>        Path to isolated colab session config JSON (default: temp file)
  --reuse-non-kizu <path.json> Reuse baseline rows when the runner tools match
  --rebuild-site               Run scripts/build-site-data.py after saving snapshots
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --ref)
      REFS+=("$2")
      LABELS+=("")
      OUTS+=("")
      SOURCES+=("")
      shift 2
      ;;
    --label)
      if [ "${#REFS[@]}" -eq 0 ]; then
        echo "error: --label must follow --ref" >&2
        exit 2
      fi
      LABELS[$(( ${#REFS[@]} - 1 ))]="$2"
      shift 2
      ;;
    --out)
      if [ "${#REFS[@]}" -eq 0 ]; then
        echo "error: --out must follow --ref" >&2
        exit 2
      fi
      OUTS[$(( ${#REFS[@]} - 1 ))]="$2"
      shift 2
      ;;
    --source)
      if [ "${#REFS[@]}" -eq 0 ]; then
        echo "error: --source must follow --ref" >&2
        exit 2
      fi
      SOURCES[$(( ${#REFS[@]} - 1 ))]="$2"
      shift 2
      ;;
    --scale) SCALE="$2"; shift 2 ;;
    --benchmarks) BENCHMARKS="$2"; shift 2 ;;
    --kizu-repo) KIZU_REPO="$2"; shift 2 ;;
    --colab-bin) COLAB_BIN="$2"; shift 2 ;;
    --colab-config) COLAB_CONFIG="$2"; shift 2 ;;
    --reuse-non-kizu) REUSE_NON_KIZU="$2"; shift 2 ;;
    --rebuild-site) REBUILD_SITE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [ "${#REFS[@]}" -eq 0 ]; then
  echo "error: at least one --ref is required" >&2
  usage >&2
  exit 2
fi

if ! command -v "$COLAB_BIN" > /dev/null 2>&1; then
  if [ -x "$HOME/.local/bin/colab" ]; then
    COLAB_BIN="$HOME/.local/bin/colab"
  else
    echo "error: colab CLI not found in PATH" >&2
    exit 1
  fi
fi

if [ -n "$REUSE_NON_KIZU" ] && [ ! -f "$REUSE_NON_KIZU" ]; then
  echo "error: non-Kizu baseline snapshot is missing" >&2
  exit 2
fi

WORK="$(mktemp -d)"
OWN_CONFIG=0
if [ -z "$COLAB_CONFIG" ]; then
  COLAB_CONFIG="${WORK}/colab-sessions.json"
  OWN_CONFIG=1
fi
trap 'rm -rf "$WORK"' EXIT

BUNDLE="${WORK}/bench-bundle.tar.gz"
tar -czf "$BUNDLE" -C "$ROOT" \
  kugi.toml \
  kugi.lock \
  runtime \
  compile \
  scripts/benchmarks.py \
  scripts/deterministic.py \
  scripts/check.sh \
  scripts/common.sh

SPECS_JSON="${WORK}/specs.json"
python3 - "$SPECS_JSON" "$SCALE" "$BENCHMARKS" "$KIZU_REPO" "${#REFS[@]}" "${REFS[@]}" "${LABELS[@]}" "${OUTS[@]}" "${SOURCES[@]}" <<'PYEOF'
import json
import sys

out_path = sys.argv[1]
scale = sys.argv[2]
benchmarks = sys.argv[3]
kizu_repo = sys.argv[4]
n = int(sys.argv[5])
args = sys.argv[6:]
refs = args[0:n]
labels = args[n : 2 * n]
outs = args[2 * n : 3 * n]
sources = args[3 * n : 4 * n]
specs = []
for i in range(n):
    specs.append(
        {
            "index": i,
            "ref": refs[i],
            "label": labels[i],
            "out": outs[i],
            "source": sources[i],
        }
    )
payload = {
    "scale": scale,
    "benchmarks": benchmarks,
    "kizu_repo": kizu_repo,
    "specs": specs,
}
with open(out_path, "w", encoding="utf-8") as f:
    json.dump(payload, f)
PYEOF

RUNNER="${WORK}/colab_runner.py"
python3 - "$RUNNER" "$BUNDLE" "$SPECS_JSON" "$REUSE_NON_KIZU" <<'PYEOF'
import base64
import pathlib
import sys

runner_path = pathlib.Path(sys.argv[1])
bundle_b64 = base64.b64encode(pathlib.Path(sys.argv[2]).read_bytes()).decode("ascii")
specs_b64 = base64.b64encode(pathlib.Path(sys.argv[3]).read_bytes()).decode("ascii")

reuse_b64 = base64.b64encode(pathlib.Path(sys.argv[4]).read_bytes()).decode("ascii") if sys.argv[4] else ""

template = r'''
import base64
import datetime
import gzip
import hashlib
import io
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

BUNDLE_B64 = "__BUNDLE_B64__"
SPECS_B64 = "__SPECS_B64__"
REUSE_B64 = "__REUSE_B64__"
KUGI_VERSION = "0.1.0"
KUGI_ASSET = "kugi-0.1.0-linux-x86_64.tar.gz"
KUGI_SHA256 = "be5e5a997d85300e198768a0dc2999ec2d12cd4d56bda09b393b8625f9998b01"


def log(msg):
    sys.stderr.write(f"[colab] {msg}\n")
    sys.stderr.flush()


def run(cmd, cwd=None, env=None, capture=False, stream=False):
    if capture:
        return subprocess.run(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=True)
    if stream:
        proc = subprocess.Popen(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
        assert proc.stdout is not None
        for line in proc.stdout:
            sys.stderr.write(line)
            sys.stderr.flush()
        rc = proc.wait()
        if rc != 0:
            raise subprocess.CalledProcessError(rc, cmd)
        return proc
    return subprocess.run(cmd, cwd=cwd, env=env, check=True)


def ensure_system_tools(env):
    missing = []
    for bin_name, pkg in (("clang", "clang"), ("objdump", "binutils"), ("valgrind", "valgrind"), ("make", "make")):
        if not shutil.which(bin_name, path=env.get("PATH")):
            missing.append(pkg)
    have_rust = shutil.which("rustc", path=env.get("PATH")) and shutil.which("cargo", path=env.get("PATH"))
    if not have_rust:
        missing.extend(["rustc", "cargo"])
    if missing and shutil.which("apt-get"):
        log("installing apt packages: " + " ".join(missing))
        apt_env = dict(env, DEBIAN_FRONTEND="noninteractive")
        run(["apt-get", "update", "-qq"], env=apt_env)
        run(["apt-get", "install", "-y", "-qq", "--no-install-recommends", *missing], env=apt_env)
    need_rustup = False
    if not shutil.which("rustc", path=env.get("PATH")) or not shutil.which("cargo", path=env.get("PATH")):
        need_rustup = True
    else:
        r = subprocess.run(["rustc", "--version"], env=env, stdout=subprocess.PIPE, text=True)
        m = re.search(r"rustc\s+(\d+)\.(\d+)", r.stdout or "")
        if not m or (int(m.group(1)), int(m.group(2))) < (1, 56):
            need_rustup = True
    if need_rustup:
        log("installing rustup minimal toolchain")
        rustup_init = "/tmp/rustup-init.sh"
        urllib.request.urlretrieve("https://sh.rustup.rs", rustup_init)
        run(["sh", rustup_init, "-y", "--profile", "minimal", "--default-toolchain", "stable"], env=env)
        cargo_bin = os.path.expanduser("~/.cargo/bin")
        env["PATH"] = f"{cargo_bin}:{env['PATH']}"


def ensure_kugi(work_dir, env):
    if shutil.which("kugi", path=env.get("PATH")):
        return
    archive = os.path.join(work_dir, KUGI_ASSET)
    url = f"https://github.com/soyukke/kugi/releases/download/v{KUGI_VERSION}/{KUGI_ASSET}"
    log(f"downloading {KUGI_ASSET}")
    urllib.request.urlretrieve(url, archive)
    h = hashlib.sha256(pathlib.Path(archive).read_bytes()).hexdigest()
    if h != KUGI_SHA256:
        raise RuntimeError(f"kugi sha256 mismatch: {h} != {KUGI_SHA256}")
    kugi_dir = os.path.join(work_dir, "kugi-bin")
    os.makedirs(kugi_dir, exist_ok=True)
    with tarfile.open(archive, "r:gz") as tf:
        for member in tf.getmembers():
            parts = pathlib.Path(member.name).parts
            if len(parts) <= 1:
                continue
            member.name = os.path.join(*parts[1:])
            tf.extract(member, kugi_dir)
    env["PATH"] = f"{kugi_dir}:{env['PATH']}"


def resolve_ref(mirror, ref, env):
    for candidate in (f"{ref}^{{commit}}", f"origin/{ref}^{{commit}}"):
        r = subprocess.run(["git", "-C", mirror, "rev-parse", "--verify", "--quiet", candidate], env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        if r.returncode == 0 and r.stdout.strip():
            return r.stdout.strip()
    run(["git", "-C", mirror, "fetch", "--quiet", "origin", ref], env=env)
    return run(["git", "-C", mirror, "rev-parse", "--verify", "FETCH_HEAD^{commit}"], env=env, capture=True).stdout.strip()


def read_pinned_kizu_version(bench_dir):
    text = (pathlib.Path(bench_dir) / "kugi.toml").read_text(encoding="utf-8")
    m = re.search(r"\[tools\.kizu\][^\[]*version\s*=\s*\"([^\"]+)\"", text)
    return m.group(1) if m else ""


def build_kizu_ref(bench_dir, work_dir, mirror, ref, idx, env):
    commit = resolve_ref(mirror, ref, env)
    src = os.path.join(work_dir, f"src-{idx}")
    prefix = os.path.join(work_dir, f"install-{idx}")
    seed_cache = os.path.join(work_dir, f"seed-cache-{idx}")
    run(["git", "clone", "--quiet", "--no-checkout", mirror, src], env=env)
    run(["git", "-C", src, "checkout", "--quiet", "--detach", commit], env=env)
    os.makedirs(os.path.join(prefix, "bin"), exist_ok=True)
    os.makedirs(os.path.join(prefix, "lib"), exist_ok=True)
    log(f"building kizu {ref} ({commit[:8]})")
    build_sh = """
cd "$1"
scripts/gen-selfhost-version.sh
kizu_help=$(kizu 2>&1 || true)
build_flags=(--target native --opt)
if [[ "$kizu_help" == *"--backend direct"* && "$kizu_help" == *"--emit-llvm"* ]]; then
  build_flags+=(--backend llvm)
fi
KIZU_LIB_DIR="" KIZU_CACHE_DIR="$2" kizu build "${build_flags[@]}" -o "$3" compiler
"""
    run(["kugi", "exec", "--", "bash", "-euo", "pipefail", "-c", build_sh, "_", src, seed_cache, os.path.join(prefix, "bin", "kizu")], cwd=bench_dir, env=env)
    shutil.copytree(os.path.join(src, "lib", "kizu"), os.path.join(prefix, "lib", "kizu"))
    shutil.rmtree(src, ignore_errors=True)
    shutil.rmtree(seed_cache, ignore_errors=True)
    return os.path.join(prefix, "bin", "kizu"), os.path.join(prefix, "lib", "kizu"), commit


def main():
    cfg = json.loads(base64.b64decode(SPECS_B64).decode("utf-8"))
    if sys.platform != "linux" or os.uname().machine != "x86_64":
        raise RuntimeError("canonical snapshots require Linux x86_64")
    env = dict(os.environ)
    with tempfile.TemporaryDirectory(prefix="kizu-snap-") as work_dir:
        bench_dir = os.path.join(work_dir, "bench")
        os.makedirs(bench_dir, exist_ok=True)
        with tarfile.open(fileobj=io.BytesIO(base64.b64decode(BUNDLE_B64)), mode="r:gz") as tf:
            tf.extractall(bench_dir)
        ensure_system_tools(env)
        ensure_kugi(work_dir, env)
        log("running kugi sync")
        run(["kugi", "sync"], cwd=bench_dir, env=env)
        pinned_ver = read_pinned_kizu_version(bench_dir)
        pinned_tag = f"v{pinned_ver}" if pinned_ver else ""
        mirror = None
        first_snap_file = None
        if REUSE_B64:
            first_snap_file = os.path.join(work_dir, "reuse.json")
            pathlib.Path(first_snap_file).write_bytes(base64.b64decode(REUSE_B64))
        for spec in cfg["specs"]:
            ref = spec["ref"]
            idx = spec["index"]
            is_pinned = pinned_tag and ref in (pinned_tag, pinned_ver)
            kizu_bin = None
            kizu_lib = None
            commit = ""
            if is_pinned:
                source = spec["source"] or "release"
                label = spec["label"] or pinned_tag
                r = subprocess.run(["git", "ls-remote", cfg["kizu_repo"], f"refs/tags/{pinned_tag}^{{}}", f"refs/tags/{pinned_tag}"], env=env, stdout=subprocess.PIPE, text=True)
                if r.returncode == 0 and r.stdout.strip():
                    lines = [ln.strip().split() for ln in r.stdout.strip().splitlines() if ln.strip()]
                    peeled = [parts[0] for parts in lines if len(parts) >= 2 and parts[1].endswith("^{}")]
                    commit = (peeled[0] if peeled else lines[0][0])[:12]
            else:
                if mirror is None:
                    mirror = os.path.join(work_dir, "kizu-mirror")
                    log(f"cloning {cfg['kizu_repo']}")
                    run(["git", "clone", "--quiet", cfg["kizu_repo"], mirror], env=env)
                kizu_bin, kizu_lib, full_commit = build_kizu_ref(bench_dir, work_dir, mirror, ref, idx, env)
                commit = full_commit[:12]
                source = spec["source"] or ("release" if ref.startswith("v") else "main")
                label = spec["label"] or (f"main ({full_commit[:8]})" if ref == "main" else f"{ref} ({full_commit[:8]})")
            today = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d")
            if spec["out"]:
                snap_id = pathlib.Path(spec["out"]).stem
            else:
                slug = re.sub(r"[^a-zA-Z0-9._-]+", "-", label if source == "release" else commit[:8]).strip("-")
                snap_id = f"{today}-{slug}"
            snap_file = os.path.join(work_dir, f"snap-{idx}.json")
            cmd = [
                "kugi",
                "exec",
                "--",
                "python3",
                "scripts/deterministic.py",
                "collect",
                "--all-langs",
                "--cachegrind-nosim",
                "--verify-stdout",
                "--scale",
                cfg["scale"],
                "--snapshot-out",
                snap_file,
                "--snapshot-id",
                snap_id,
                "--kizu-label",
                label,
                "--kizu-source",
                source,
                "--platform",
                "Colab Linux x86_64 (Deterministic · Cachegrind Ir)",
            ]
            if first_snap_file is not None:
                cmd.extend(["--reuse-non-kizu", first_snap_file])
            if commit:
                cmd.extend(["--kizu-commit", commit])
            if kizu_bin:
                cmd.extend(["--kizu-bin", kizu_bin])
            if kizu_lib:
                cmd.extend(["--kizu-lib-dir", kizu_lib])
            if cfg["benchmarks"]:
                cmd.extend(["--benchmarks", cfg["benchmarks"]])
            log(f"collecting snapshot {idx}: {label} (id={snap_id})")
            run(cmd, cwd=bench_dir, env=env, stream=True)
            if first_snap_file is None:
                first_snap_file = snap_file
            raw = pathlib.Path(snap_file).read_bytes()
            encoded = base64.b64encode(gzip.compress(raw)).decode("ascii")
            print(f"===SNAPSHOT_BEGIN:{idx}:{snap_id}===", flush=True)
            for pos in range(0, len(encoded), 120):
                print(encoded[pos : pos + 120], flush=True)
            print(f"===SNAPSHOT_END:{idx}===", flush=True)


if __name__ == "__main__":
    main()
'''

rendered = template.replace("__BUNDLE_B64__", bundle_b64).replace("__SPECS_B64__", specs_b64).replace("__REUSE_B64__", reuse_b64)
runner_path.write_text(rendered, encoding="utf-8")
PYEOF

LOG_FILE="${WORK}/colab.log"
"$COLAB_BIN" --config "$COLAB_CONFIG" run --timeout 0 "$RUNNER" | tee "$LOG_FILE"

python3 - "$ROOT" "$SPECS_JSON" "$LOG_FILE" <<'PYEOF'
import base64
import gzip
import json
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
cfg = json.loads(pathlib.Path(sys.argv[2]).read_text(encoding="utf-8"))
log_text = pathlib.Path(sys.argv[3]).read_text(encoding="utf-8")

found = {}
pat = re.compile(r"===SNAPSHOT_BEGIN:(\d+):([^=]+)===\s*(.*?)\s*===SNAPSHOT_END:\1===", re.S)
for m in pat.finditer(log_text):
    idx = int(m.group(1))
    snap_id = m.group(2).strip()
    b64 = re.sub(r"\s+", "", m.group(3))
    raw = gzip.decompress(base64.b64decode(b64)).decode("utf-8")
    found[idx] = (snap_id, raw)

leak_re = re.compile(r"(/home/|/Users/|/Volumes/|/content/)")
for spec in cfg["specs"]:
    idx = spec["index"]
    if idx not in found:
        sys.stderr.write(f"error: missing snapshot output for index {idx} ({spec['ref']})\n")
        sys.exit(1)
    snap_id, raw = found[idx]
    if leak_re.search(raw):
        sys.stderr.write(f"error: detected local path leak in snapshot {snap_id}\n")
        sys.exit(1)
    if spec["out"]:
        out_path = pathlib.Path(spec["out"])
        if not out_path.is_absolute():
            out_path = root / out_path
    else:
        out_path = root / "results" / "colab" / f"{snap_id}.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(raw, encoding="utf-8")
    print(f"saved {out_path} ({len(raw):,} bytes)")
PYEOF

if [ "$OWN_CONFIG" -eq 1 ]; then
  rm -f "$COLAB_CONFIG"
fi

if [ "$REBUILD_SITE" -eq 1 ]; then
  python3 "$ROOT/scripts/build-site-data.py"
fi
