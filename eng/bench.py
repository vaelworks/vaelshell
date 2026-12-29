#!/usr/bin/env python3
"""Reproducible, self-contained benchmark harness for the VaelShell (`vsh`) binary.

Standard-library-only Python 3. Run from anywhere:

    python3 eng/bench.py            # Markdown summary table on stdout
    python3 eng/bench.py --json     # same measurements as JSON on stdout
    python3 eng/bench.py --vsh ./vsh

Every timed scenario spawns a fresh `vsh` (or `bash`) subprocess, verifies the
subprocess output exactly before accepting the sample, and discards one
warm-up run. Timings are wall-clock milliseconds (``time.perf_counter``)
around the whole subprocess unless noted otherwise. Summary statistics are
median / min / p95 / max over the samples, where p95 is the nearest-rank
95th percentile (``sorted[max(0, ceil(0.95 * n) - 1)]``).

All temporary benchmark data (format fixtures, the trusted-``.vshrc``
project, isolated HOME / XDG state) lives in a single
``tempfile.TemporaryDirectory`` that is removed automatically on exit.

Scenarios (N = timed samples per scenario, warm-up excluded):
  1. Binary size: exact bytes, ``ls -lh``, ``size`` and ``readelf -S`` sections.
  2. Cold startup (N=50): ``vsh --clean -c 'println "ok"'`` vs ``bash -c 'echo ok'``.
  3. Peak RSS (median of 5, ``os.wait4`` ``ru_maxrss``): vsh cold, bash cold,
     vsh 10k loop, vsh 1k JSON parse+emit. Samples are taken by a fresh
     minimal ``python3 -S`` helper per run (see ``_RSS_HELPER``): Linux
     carries a forked child's inherited footprint into ``ru_maxrss``, so
     measuring from this long-lived harness would floor every sample at
     the harness's own grown footprint instead of the target's peak.
  4. 10,000-iteration arithmetic + string-concat loop (N=7), vsh vs bash.
  5. 1,000-record JSON/YAML/TOML/CSV parse and parse+emit (N=5 each).
  6. Pipeline + closure over ``0..1000`` keeping evens (N=10).
  7. ``std/regex`` Thompson NFA: match, find-all, and the evil ``(a+)+$``
     pattern on 30 ``a``\\ s + ``b`` (N=10).
  8. AES-256-GCM ``protect``/``unprotect`` (N=10): 100 B string and a chunked
     64 KiB binary payload, both ``--kdf hkdf --key ...``.
  9. Trusted directory ``.vshrc`` cd-in/cd-out roundtrip: 50 roundtrips per run,
     pre-trusted via ``vsh trust`` under a temp ``XDG_STATE_HOME``, reported
     net of a plain-directory cd baseline (paired differences, N=7 pairs).
 10. ``std/workers`` ``queue-work``: 20 jobs, ``--concurrency 10`` (N=5).
 11. ``vsh complete 'list-'`` latency (N=50).
"""

from __future__ import annotations

import argparse
import json
import math
import os
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path

# --------------------------------------------------------------------------
# Benchmark scripts
# --------------------------------------------------------------------------

# 10k arithmetic + string-concat loop. Appending "$i," for i in 0..10000
# yields a 48,890-character string (38,890 digits + 10,000 commas) and the
# sum 0+...+9999 = 49,995,000, identically in vsh and bash below.
VSH_LOOP = r"""
var s = 0
var t = ""
for i in 0..10000 { $s = $s + $i; $t = $t + "$i," }
let n = $t | length
println "$s $n"
""".strip()

BASH_LOOP = 's=0; t=""; for ((i=0;i<10000;i++)); do s=$((s+i)); t+="$i,"; done; echo "$s ${#t}"'

# Pipeline + closure. Note: `println ($xs | where ... | length)` does not
# parse (a pipeline is not a parenthesised expression), so the pipeline is
# bound to a variable first -- same pipeline and closure semantics.
VSH_PIPELINE = r"""
let xs = 0..1000
let evens = $xs | where { |x| $x % 2 == 0 }
let n = $evens | length
println $n
""".strip()

# regex-match (true and the evil pattern) + regex-find-all. The evil text is
# built in-language: exactly 30 "a"s followed by "b". A backtracking engine
# would hang on `(a+)+$` against it; the Thompson NFA must answer at once.
VSH_REGEX = r"""
import std/regex
var evil = ""
for i in 0..30 { $evil = $evil + "a" }
$evil = $evil + "b"
let yes = regex-match("[0-9]+", "id=42")
let no = regex-match("(a+)+$", $evil)
let all = regex-find-all("[0-9]+", "id=42 port=8080")
println "$yes $no $all"
""".strip()

# Small (100-byte) AES-256-GCM roundtrip. Note: --kdf takes a quoted string
# in function-call form (`--kdf "hkdf"`); a bare `hkdf` is read as a variable.
VSH_PROTECT_SMALL = r"""
var plain = ""
for i in 0..10 { $plain = $plain + "0123456789" }
let enc = protect($plain, --key "bench-key", --kdf "hkdf")
let dec = unprotect($enc, --key "bench-key")
println "$($dec == $plain) $(length $dec)"
""".strip()

# Chunked 64 KiB roundtrip. The payload is built by doubling (1 -> 65536
# bytes) so setup cost does not swamp the crypto; --chunk-size 4096 puts the
# envelope into chunked mode 2 (the 256 KiB default chunk would stay
# single-shot at this size). KDF is HKDF with an explicit --key.
VSH_PROTECT_BIG = r"""
import std/binary
var payload = "x"
for i in 0..16 { $payload = $payload + $payload }
let blob = protect(to-bytes($payload), --key "bench-key", --kdf "hkdf", --chunk-size 4096)
let dec = unprotect($blob, --key "bench-key")
println "$($dec == to-bytes($payload)) $(length $dec)"
""".strip()

# queue-work: 20 jobs at concurrency 10. `0..20` is the range list 0..19, so
# doubling every result sums to 2 * (0+...+19) = 380.
VSH_WORKERS = r"""
import std/workers
let items = 0..20
let q = queue-work $items { |n| $n * 2 } --concurrency 10
let n = $q | length
var s = 0
for r in $q { $s = $s + $r.result }
println "$n $s"
""".strip()


def format_script(module: str, parse_fn: str, emit_fn: str | None, path: Path, toml: bool) -> str:
    """Build a read-file | join | parse [| emit | re-parse] script for one fixture."""
    count_expr = "$back.records" if toml else "$back"
    count_parse = "$docs.records" if toml else "$docs"
    lines = [
        f"import {module}",
        f'let lines = read-file({json.dumps(str(path))})',
        r'let content = $lines | join "\n"',
        f"let docs = {parse_fn}($content)",
    ]
    if emit_fn is None:
        lines.append(f"println $(length {count_parse})")
    else:
        lines += [
            f"let out = $docs | {emit_fn}",
            f"let back = {parse_fn}($out)",
            f"println $(length {count_expr})",
        ]
    return "\n".join(lines)


# --------------------------------------------------------------------------
# Measurement helpers
# --------------------------------------------------------------------------


class BenchError(RuntimeError):
    """A benchmark subprocess failed or produced unexpected output."""


def _check(what: str, proc_stdout: str, proc_stderr: str, returncode: int, expected: str, contains: bool) -> None:
    ok = returncode == 0 and ((expected in proc_stdout) if contains else (proc_stdout.strip() == expected))
    if not ok:
        raise BenchError(
            f"{what}: expected {'output containing' if contains else 'output'} {expected!r}, "
            f"got rc={returncode} stdout={proc_stdout[:300]!r} stderr={proc_stderr[:300]!r}"
        )


def run_timed(
    what: str,
    argv: list[str],
    expected: str,
    *,
    n: int,
    env: dict[str, str],
    cwd: Path,
    contains: bool = False,
    timeout: float = 120.0,
) -> list[float]:
    """Run `argv` once (warm-up, discarded) + `n` times; return millisecond samples."""

    def one() -> float:
        start = time.perf_counter()
        proc = subprocess.run(argv, capture_output=True, text=True, timeout=timeout, env=env, cwd=str(cwd))
        elapsed_ms = (time.perf_counter() - start) * 1000.0
        _check(what, proc.stdout, proc.stderr, proc.returncode, expected, contains)
        return elapsed_ms

    one()  # warm-up: verifies output, excluded from samples
    return [one() for _ in range(n)]


# Lean per-sample RSS measurer, run as `python3 -S -c <code> -- <argv...>`.
# Linux carries a forked child's inherited resident footprint into its
# wait4 ru_maxrss, so measuring directly from this long-lived harness would
# floor every sample at the harness's own (grown) footprint. A fresh minimal
# helper per sample keeps that floor at a bare interpreter's instead.
_RSS_HELPER = r"""
import os, sys
argv = sys.argv[1:]
r, w = os.pipe()
pid = os.fork()
if pid == 0:
    os.close(r)
    os.dup2(w, 1)
    os.close(w)
    try:
        os.execvpe(argv[0], argv, os.environ)
    except BaseException:
        os._exit(127)
os.close(w)
out = b""
while True:
    d = os.read(r, 65536)
    if not d:
        break
    out += d
os.close(r)
_, status, ru = os.wait4(pid, 0)
factor = 1024 if sys.platform.startswith("linux") else 1
sys.stdout.buffer.write(out)
sys.stdout.write("\n__RSS_BYTES__=%d __RC__=%d\n" % (ru.ru_maxrss * factor, os.waitstatus_to_exitcode(status)))
""".strip()


def run_rss_once(argv: list[str], env: dict[str, str], cwd: Path) -> tuple[int, str, int]:
    """Run `argv`, returning (peak RSS bytes, stdout, exit code).

    Peak RSS comes from ``os.wait4``'s ``ru_maxrss`` (KiB on Linux, bytes on
    macOS) inside a fresh lean helper (see ``_RSS_HELPER``), which -- unlike
    ``RUSAGE_CHILDREN`` -- is per-child.
    """
    proc = subprocess.run(
        [sys.executable, "-S", "-c", _RSS_HELPER, *argv],
        capture_output=True, text=True, timeout=120, env=env, cwd=str(cwd),
    )
    marker = "\n__RSS_BYTES__="
    head, sep, tail = proc.stdout.rpartition(marker)
    if not sep or proc.returncode != 0:
        raise BenchError(
            f"{argv[0]}: RSS helper rc={proc.returncode} stdout={proc.stdout[:300]!r} stderr={proc.stderr[:300]!r}"
        )
    stdout = head[:-1] if head.endswith("\n") else head
    tokens = tail.split()
    rss_bytes = int(tokens[0])
    exit_code = int(tokens[1].split("=", 1)[1])
    if exit_code != 0:
        raise BenchError(f"{argv[0]}: rc={exit_code} stdout={stdout[:300]!r} stderr={proc.stderr[:300]!r}")
    return rss_bytes, stdout, exit_code


def run_rss(
    what: str,
    argv: list[str],
    expected: str,
    *,
    n: int,
    env: dict[str, str],
    cwd: Path,
) -> list[int]:
    """Warm-up once, then `n` RSS samples in bytes (median taken by caller)."""

    def one() -> int:
        rss, stdout, _ = run_rss_once(argv, env, cwd)
        _check(what, stdout, "", 0, expected, False)
        return rss

    one()  # warm-up
    return [one() for _ in range(n)]


def summarise(samples: list[float]) -> dict[str, float]:
    """median/min/p95/max; p95 is nearest-rank."""
    ordered = sorted(samples)
    p95_index = max(0, math.ceil(0.95 * len(ordered)) - 1)
    return {
        "median": float(statistics.median(ordered)),
        "min": float(ordered[0]),
        "p95": float(ordered[p95_index]),
        "max": float(ordered[-1]),
    }


def result_row(name: str, n: int, unit: str, samples: list[float], verified: str) -> dict:
    stats = summarise([float(s) for s in samples])
    return {"benchmark": name, "n": n, "unit": unit, **stats, "verified": verified}


# --------------------------------------------------------------------------
# Binary size (scenario 1)
# --------------------------------------------------------------------------


def binary_size_info(binary: Path) -> dict:
    size_bytes = binary.stat().st_size

    ls_human = None
    if shutil.which("ls"):
        out = subprocess.run(["ls", "-lh", str(binary)], capture_output=True, text=True, timeout=30).stdout
        fields = out.split()
        if len(fields) >= 5:
            ls_human = fields[4]

    size_info: dict[str, int] = {}
    if shutil.which("size"):
        out = subprocess.run(["size", str(binary)], capture_output=True, text=True, timeout=30).stdout.splitlines()
        if len(out) >= 2:
            keys = ["text", "data", "bss", "dec", "hex"]
            values = out[1].split()
            size_info = {k: int(v, 16) if k == "hex" else int(v) for k, v in zip(keys, values)}

    sections: list[dict] = []
    if shutil.which("readelf"):
        import re

        out = subprocess.run(["readelf", "-S", "-W", str(binary)], capture_output=True, text=True, timeout=30).stdout
        pattern = re.compile(r"^\s*\[\s*\d+\]\s+(\S+)\s+\S+\s+[0-9a-f]+\s+[0-9a-f]+\s+([0-9a-f]+)\s+", re.MULTILINE)
        for name, size_hex in pattern.findall(out):
            size = int(size_hex, 16)
            if size > 0 and name != "NULL":
                sections.append({"name": name, "size": size})
        sections.sort(key=lambda s: s["size"], reverse=True)

    return {"size_bytes": size_bytes, "ls_lh": ls_human, "size": size_info, "sections": sections}


# --------------------------------------------------------------------------
# Main
# --------------------------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Reproducible VaelShell (vsh) benchmark harness.")
    parser.add_argument("--vsh", default=None, help="Path to the vsh binary (default: ../vsh relative to this file).")
    parser.add_argument("--json", action="store_true", help="Print the full results as JSON instead of Markdown.")
    args = parser.parse_args(argv)

    repo_root = Path(__file__).resolve().parent.parent
    binary = Path(args.vsh).expanduser() if args.vsh else repo_root / "vsh"
    if not binary.is_absolute():
        binary = (Path.cwd() / binary).resolve()
    if not binary.exists():
        parser.error(f"vsh binary not found: {binary}")
    bash = shutil.which("bash") or "/bin/bash"

    version = subprocess.run([str(binary), "--version"], capture_output=True, text=True, timeout=30).stdout.strip()

    results: list[dict] = []

    with tempfile.TemporaryDirectory(prefix="vsh-bench-") as tmp:
        root = Path(tmp)
        # Isolated HOME / XDG dirs so no user rc/profile/trust state leaks in.
        home = root / "home"
        config_home = root / "xdg-config"
        state_home = root / "xdg-state"
        for d in (home, config_home, state_home):
            d.mkdir(parents=True, exist_ok=True)
        env = {
            **os.environ,
            "HOME": str(home),
            "XDG_CONFIG_HOME": str(config_home),
            "XDG_STATE_HOME": str(state_home),
        }

        def vsh_cmd(script: str) -> list[str]:
            return [str(binary), "--clean", "-c", script]

        def bash_cmd(script: str) -> list[str]:
            return [bash, "-c", script]

        # -- 1. Binary size -------------------------------------------------
        size_info = binary_size_info(binary)
        size_row_data = {
            "benchmark": "Binary size (vsh)",
            "n": 1,
            "unit": "bytes",
            "median": float(size_info["size_bytes"]),
            "min": float(size_info["size_bytes"]),
            "p95": float(size_info["size_bytes"]),
            "max": float(size_info["size_bytes"]),
            "verified": f"ls -lh {size_info['ls_lh'] or 'n/a'}; size text/data/bss "
            f"{size_info['size'].get('text', '?')}/{size_info['size'].get('data', '?')}/{size_info['size'].get('bss', '?')}",
        }
        results.append(size_row_data)

        # -- 2. Cold startup (N=50) ------------------------------------------
        results.append(result_row(
            "Cold startup: vsh --clean -c 'println \"ok\"'",
            50, "ms",
            run_timed("vsh cold startup", vsh_cmd('println "ok"'), "ok", n=50, env=env, cwd=root),
            "stdout == 'ok'",
        ))
        results.append(result_row(
            "Cold startup: bash -c 'echo ok'",
            50, "ms",
            run_timed("bash cold startup", bash_cmd("echo ok"), "ok", n=50, env=env, cwd=root),
            "stdout == 'ok'",
        ))

        # -- Fixtures for scenarios 3 (JSON) and 5 (all formats) -------------
        records = [{"id": i, "name": f"user{i}", "value": i * 2} for i in range(1000)]
        json_path = root / "data.json"
        json_path.write_text(json.dumps(records))
        yaml_path = root / "data.yaml"
        yaml_path.write_text("".join(f"- id: {i}\n  name: user{i}\n  value: {i * 2}\n" for i in range(1000)))
        toml_path = root / "data.toml"
        toml_path.write_text("".join(f'[[records]]\nid = {i}\nname = "user{i}"\nvalue = {i * 2}\n' for i in range(1000)))
        csv_path = root / "data.csv"
        csv_path.write_text("id,name,value\n" + "".join(f"{i},user{i},{i * 2}\n" for i in range(1000)))

        json_parse_emit = format_script("std/json", "parse-json", "emit-json", json_path, toml=False)

        # -- 3. Peak RSS (median of 5 via os.wait4 ru_maxrss) ----------------
        results.append(result_row(
            "Peak RSS: vsh cold startup",
            5, "MiB",
            [b / 1048576 for b in run_rss("vsh RSS cold", vsh_cmd('println "ok"'), "ok", n=5, env=env, cwd=root)],
            "stdout == 'ok'; ru_maxrss (wait4)",
        ))
        results.append(result_row(
            "Peak RSS: bash cold startup",
            5, "MiB",
            [b / 1048576 for b in run_rss("bash RSS cold", bash_cmd("echo ok"), "ok", n=5, env=env, cwd=root)],
            "stdout == 'ok'; ru_maxrss (wait4)",
        ))
        results.append(result_row(
            "Peak RSS: vsh 10k loop",
            5, "MiB",
            [b / 1048576 for b in run_rss("vsh RSS 10k loop", vsh_cmd(VSH_LOOP), "49995000 48890", n=5, env=env, cwd=root)],
            "stdout == '49995000 48890'; ru_maxrss (wait4)",
        ))
        results.append(result_row(
            "Peak RSS: vsh 1k JSON parse+emit",
            5, "MiB",
            [b / 1048576 for b in run_rss("vsh RSS JSON", vsh_cmd(json_parse_emit), "1000", n=5, env=env, cwd=root)],
            "record count == 1000; ru_maxrss (wait4)",
        ))

        # -- 4. 10k loop (N=7): vsh vs bash ----------------------------------
        results.append(result_row(
            "10k arithmetic+string loop: vsh",
            7, "ms",
            run_timed("vsh 10k loop", vsh_cmd(VSH_LOOP), "49995000 48890", n=7, env=env, cwd=root),
            "stdout == '49995000 48890'",
        ))
        results.append(result_row(
            "10k arithmetic+string loop: bash",
            7, "ms",
            run_timed("bash 10k loop", bash_cmd(BASH_LOOP), "49995000 48890", n=7, env=env, cwd=root),
            "stdout == '49995000 48890'",
        ))

        # -- 5. 1,000-record formats (N=5 each): parse, parse+emit ----------
        formats = [
            ("JSON", "std/json", "parse-json", "emit-json", json_path, False),
            ("YAML", "std/yaml", "parse-yaml", "emit-yaml", yaml_path, False),
            ("TOML", "std/toml", "parse-toml", "emit-toml", toml_path, True),
            ("CSV", "std/csv", "parse-csv", "emit-csv", csv_path, False),
        ]
        for label, module, parse_fn, emit_fn, path, is_toml in formats:
            results.append(result_row(
                f"1k {label} parse ({parse_fn})",
                5, "ms",
                run_timed(f"{label} parse", vsh_cmd(format_script(module, parse_fn, None, path, is_toml)),
                          "1000", n=5, env=env, cwd=root),
                "record count == 1000",
            ))
            results.append(result_row(
                f"1k {label} parse+emit ({parse_fn}+{emit_fn})",
                5, "ms",
                run_timed(f"{label} parse+emit", vsh_cmd(format_script(module, parse_fn, emit_fn, path, is_toml)),
                          "1000", n=5, env=env, cwd=root),
                "re-parsed record count == 1000",
            ))

        # -- 6. Pipeline & closure (N=10) ------------------------------------
        results.append(result_row(
            "Pipeline+closure: 0..1000 evens | length (vsh)",
            10, "ms",
            run_timed("pipeline closure", vsh_cmd(VSH_PIPELINE), "500", n=10, env=env, cwd=root),
            "stdout == '500'",
        ))

        # -- 7. std/regex Thompson NFA (N=10) --------------------------------
        results.append(result_row(
            "std/regex: match + find-all + evil (a+)+$ (vsh)",
            10, "ms",
            run_timed("regex", vsh_cmd(VSH_REGEX), "true false [42, 8080]", n=10, env=env, cwd=root),
            "stdout == 'true false [42, 8080]' (evil rejected, linear time)",
        ))

        # -- 8. AES-256-GCM protect/unprotect (N=10) -------------------------
        results.append(result_row(
            "AES-256-GCM protect/unprotect: 100B string (--kdf hkdf)",
            10, "ms",
            run_timed("protect small", vsh_cmd(VSH_PROTECT_SMALL), "true 100", n=10, env=env, cwd=root),
            "roundtrip == plaintext, 100 bytes",
        ))
        results.append(result_row(
            "AES-256-GCM protect/unprotect: chunked 64 KiB (--kdf hkdf)",
            10, "ms",
            run_timed("protect 64KiB chunked", vsh_cmd(VSH_PROTECT_BIG), "true 65536", n=10, env=env, cwd=root),
            "roundtrip == plaintext, 65536 bytes, --chunk-size 4096",
        ))

        # -- 9. Trusted .vshrc cd roundtrip (50 roundtrips, paired net)------
        # Note: --clean suppresses directory .vshrc sync entirely, so this
        # scenario runs plain `vsh -c` under the isolated XDG_STATE_HOME
        # above, pre-trusted with `vsh trust` (directory argument).
        proj = root / "proj"
        proj.mkdir()
        (proj / ".vshrc").write_text('export BENCH_MARKER := "from-rc"\nlet bench_var := "rc-loaded"\n')
        plain = root / "plain"
        plain.mkdir()
        trust = subprocess.run([str(binary), "trust", str(proj)], capture_output=True, text=True, timeout=30, env=env, cwd=str(root))
        if trust.returncode != 0:
            raise BenchError(f"vsh trust {proj}: rc={trust.returncode} stdout={trust.stdout!r} stderr={trust.stderr!r}")

        trusted_script = (
            f'for i in 0..50 {{ cd {json.dumps(str(proj))}; cd {json.dumps(str(root))} }}\n'
            f"cd {json.dumps(str(proj))}\nprintln $bench_var\n"
            f"cd {json.dumps(str(root))}\nprintln $bench_var"
        )
        plain_script = (
            f'for i in 0..50 {{ cd {json.dumps(str(plain))}; cd {json.dumps(str(root))} }}\n'
            'println "done"'
        )

        def timed_once(argv: list[str], expected: str, what: str) -> float:
            start = time.perf_counter()
            proc = subprocess.run(argv, capture_output=True, text=True, timeout=120, env=env, cwd=str(root))
            elapsed = (time.perf_counter() - start) * 1000.0
            _check(what, proc.stdout, proc.stderr, proc.returncode, expected, False)
            return elapsed

        trusted_argv = [str(binary), "-c", trusted_script]
        plain_argv = [str(binary), "-c", plain_script]
        # Warm-up pair (discarded), verifying both scripts end to end.
        timed_once(trusted_argv, "rc-loaded\nundefined", "trusted cd warmup")
        timed_once(plain_argv, "done", "plain cd warmup")

        trusted_samples: list[float] = []
        plain_samples: list[float] = []
        net_samples: list[float] = []
        for _ in range(7):
            t_ms = timed_once(trusted_argv, "rc-loaded\nundefined", "trusted cd roundtrip")
            p_ms = timed_once(plain_argv, "done", "plain cd roundtrip")
            trusted_samples.append(t_ms)
            plain_samples.append(p_ms)
            net_samples.append(t_ms - p_ms)

        results.append(result_row(
            "Trusted .vshrc cd-in/out x50, gross (vsh)",
            7, "ms", trusted_samples,
            "loaded 'rc-loaded', unloaded 'undefined'",
        ))
        results.append(result_row(
            "Plain-dir cd-in/out x50 baseline (vsh)",
            7, "ms", plain_samples,
            "stdout == 'done'",
        ))
        results.append(result_row(
            "Trusted .vshrc cd overhead, net of plain baseline (vsh)",
            7, "ms", net_samples,
            "paired trusted - plain per repetition",
        ))

        # -- 10. std/workers queue-work (20 jobs, N=5) -----------------------
        results.append(result_row(
            "std/workers queue-work: 20 jobs --concurrency 10 (vsh)",
            5, "ms",
            run_timed("queue-work", vsh_cmd(VSH_WORKERS), "20 380", n=5, env=env, cwd=root),
            "20 results, sum == 380",
        ))

        # -- 11. vsh complete 'list-' (N=50) ---------------------------------
        complete_samples = run_timed(
            "complete list-", [str(binary), "complete", "list-"], "list-functions",
            n=50, env=env, cwd=root, contains=True,
        )
        # The contains-check above only proves the first candidate; re-verify
        # the second candidate once so the row's claim is fully checked.
        probe = subprocess.run([str(binary), "complete", "list-"], capture_output=True, text=True, timeout=30, env=env, cwd=str(root))
        _check("complete list- (both candidates)", probe.stdout, probe.stderr, probe.returncode, "list-modules", True)
        results.append(result_row(
            "vsh complete 'list-' (vsh)",
            50, "ms", complete_samples,
            "candidates include list-functions + list-modules",
        ))

    generated_at = datetime.now(timezone.utc).isoformat()

    if args.json:
        document = {
            "binary": {
                "path": str(binary),
                "version": version,
                "size_bytes": size_info["size_bytes"],
                "ls_lh": size_info["ls_lh"],
                "size": size_info["size"],
                "sections": size_info["sections"],
            },
            "platform": platform.platform(),
            "generated_at": generated_at,
            "method": "Fresh subprocess per sample; 1 warm-up discarded; p95 = nearest-rank.",
            "results": results,
        }
        print(json.dumps(document, indent=2))
        return 0

    def fmt(value: float, unit: str) -> str:
        if unit == "bytes":
            return f"{value:,.0f}"
        return f"{value:.2f}"

    print("# VaelShell (`vsh`) benchmark")
    print()
    print(f"- Binary: `{binary}` -- {size_info['size_bytes']:,} bytes (`ls -lh`: {size_info['ls_lh'] or 'n/a'})")
    print(f"- Version: `{version or 'unknown'}`")
    print(f"- Platform: {platform.platform()}")
    print(f"- Generated: {generated_at}")
    print("- Method: fresh subprocess per sample, 1 warm-up discarded, p95 = nearest-rank; every sample's output verified before acceptance.")
    print()
    print("| Benchmark | N | median | min | p95 | max | Unit | Verified |")
    print("|---|---:|---:|---:|---:|---:|---|---|")
    for row in results:
        print(
            f"| {row['benchmark']} | {row['n']} | {fmt(row['median'], row['unit'])} | {fmt(row['min'], row['unit'])} "
            f"| {fmt(row['p95'], row['unit'])} | {fmt(row['max'], row['unit'])} | {row['unit']} | {row['verified']} |"
        )
    print()
    print("## Binary size details")
    print()
    print(f"- Exact size: {size_info['size_bytes']:,} bytes")
    if size_info["size"]:
        s = size_info["size"]
        print(f"- `size`: text={s.get('text'):,} data={s.get('data'):,} bss={s.get('bss'):,} dec={s.get('dec'):,} hex={s.get('hex'):#x}")
    if size_info["sections"]:
        top = ", ".join(f"`{s['name']}` {s['size']:,} B" for s in size_info["sections"][:8])
        print(f"- Largest ELF sections (`readelf -S`): {top}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
