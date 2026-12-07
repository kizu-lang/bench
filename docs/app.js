(function () {
  "use strict";

  const COLORS = {
    "kizu-llvm": "#e84800",
    "kizu-llvm-opt": "#e84800",
    "kizu-check": "#e84800",
    "kizu-direct": "#1d4ed8",
    "kizu-direct-opt": "#1d4ed8",
    "rust": "#b45309",
    "rust-debug": "#b45309",
    "rust-release": "#92400e",
    "rust-check": "#b45309",
    "c-O3": "#374151",
    "c-O2": "#525c6b",
    "c-O0": "#6b7280",
    "c-check": "#4b5563",
    "zig-fast": "#6d7a58",
    "zig-debug": "#6d7a58",
    "zig-check": "#6d7a58",
    "go": "#2d7a88",
    "go-noopt": "#4e96a3",
    "go-vet": "#2d7a88"
  };

  const RUNTIME_LABELS = {
    "kizu-direct": "kizu-direct --opt",
    "kizu-llvm": "kizu-llvm --opt",
    "rust": "rust -O3",
    "c-O3": "c-O3",
    "c-O2": "c-O2",
    "zig-fast": "zig-fast",
    "go": "go"
  };

  const COMPILE_LABELS = {
    "kizu-direct": "kizu-direct (debug)",
    "kizu-llvm": "kizu-llvm (debug)",
    "kizu-direct-opt": "kizu-direct --opt",
    "kizu-llvm-opt": "kizu-llvm --opt",
    "rust-debug": "rust-debug",
    "rust-release": "rust-release",
    "zig-debug": "zig-debug",
    "zig-fast": "zig-fast",
    "go-noopt": "go-noopt",
    "go": "go",
    "c-O0": "c-O0",
    "c-O2": "c-O2",
    "c-O3": "c-O3",
    "kizu-check": "kizu-check",
    "rust-check": "rust-check",
    "c-check": "c-check",
    "zig-check": "zig-check",
    "go-vet": "go-vet"
  };

  const PROG_SHORT = {
    fib: "fib",
    sieve: "sieve",
    matmul: "mat",
    collatz: "col",
    nbody: "nbody",
    binarytrees: "bt",
    raytrace: "raytrace",
    json_parse: "JSON",
    logagg: "logagg"
  };

  const OUTLIER_LOG_THRESHOLD = 6;
  const SPREAD_LOG_THRESHOLD = 15;

  const state = {
    data: null,
    snapId: null,
    rtView: "geomean",
    rtGroup: "recorded",
    cpTier: "debug",
    cpPhase: "cold",
    cpScale: "auto",
    caTier: "debug",
    caMode: "cache",
    caScale: "auto",
    caField: "total_mb",
    hiTier: "debug",
    hiMetric: "runtime",
    modalOpener: null,
    modalOpenedAt: 0,
    backdropDown: false
  };

  const tooltip = document.getElementById("tooltip");
  const modalBackdrop = document.getElementById("modal-backdrop");
  const modalTitle = document.getElementById("modal-title");
  const modalSub = document.getElementById("modal-sub");
  const modalBody = document.getElementById("modal-body");
  const modalClose = document.getElementById("modal-close");

  function colorOf(name) {
    return COLORS[name] || "#6b7280";
  }

  function runtimeLabel(k) {
    return RUNTIME_LABELS[k] || k;
  }

  function compileLabel(k) {
    return COMPILE_LABELS[k] || k;
  }

  function esc(str) {
    return String(str)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  function fmtIr(ir) {
    if (ir === null || ir === undefined) return "—";
    if (ir >= 1e9) return (ir / 1e9).toFixed(2) + "B Ir";
    if (ir >= 1e6) return (ir / 1e6).toFixed(1) + "M Ir";
    if (ir >= 1e3) return (ir / 1e3).toFixed(1) + "K Ir";
    return Math.round(ir) + " Ir";
  }

  function fmtIrShort(ir) {
    if (ir === null || ir === undefined) return "—";
    if (ir >= 1e9) return (ir / 1e9).toFixed(2) + "B";
    if (ir >= 1e6) return (ir / 1e6).toFixed(0) + "M";
    if (ir >= 1e3) return (ir / 1e3).toFixed(0) + "K";
    return String(Math.round(ir));
  }

  function fmtMb(mb) {
    if (mb === null || mb === undefined) return "—";
    if (mb < 10) return mb.toFixed(2) + " MB";
    if (mb < 100) return mb.toFixed(1) + " MB";
    return Math.round(mb) + " MB";
  }

  function fmtKb(bytes) {
    if (bytes === null || bytes === undefined) return "—";
    const kb = bytes / 1024;
    if (kb < 10) return kb.toFixed(2) + " KB";
    if (kb < 100) return kb.toFixed(1) + " KB";
    return Math.round(kb) + " KB";
  }

  function shortDate(snap) {
    if (snap.id && /^\d{4}-\d{2}-\d{2}/.test(snap.id)) return snap.id.slice(0, 10);
    return (snap.recorded_at || "").slice(0, 10);
  }

  function snapLabel(snap) {
    return snap.kizu_label || snap.id;
  }

  function currentSnap() {
    if (!state.data || !state.data.snapshots.length) return null;
    const list = state.data.snapshots;
    return list.find((s) => s.id === state.snapId) || list[list.length - 1];
  }

  function variantClass(name) {
    if (name.startsWith("kizu")) return "is-kizu";
    if (name.startsWith("rust")) return "is-rust";
    return "";
  }

  function hasRuntimeBaseO3(snap) {
    const v = snap && snap.runtime && snap.runtime.variants;
    return !!(v && v["c-O3"] && v["c-O3"].ir_ratio_vs_c_o3 !== null && v["c-O3"].ir_ratio_vs_c_o3 !== undefined);
  }

  function snapshotPrograms(variants) {
    return state.data.programs.filter((p) => Object.values(variants).some((v) => v.programs[p]));
  }

  function geomean(values) {
    if (!values.length || values.some((value) => !(value > 0))) return null;
    return Math.exp(values.reduce((sum, value) => sum + Math.log(value), 0) / values.length);
  }

  function classicRuntimeRatio(entry, useO3) {
    if (!entry) return null;
    return geomean(state.data.classic_programs.map((p) => progRatio(entry.programs[p], useO3)));
  }

  function runtimeRatio(entry, useO3) {
    if (!entry) return null;
    if (useO3 && entry.ir_ratio_vs_c_o3 !== null && entry.ir_ratio_vs_c_o3 !== undefined) {
      return entry.ir_ratio_vs_c_o3;
    }
    return entry.ir_ratio_vs_c;
  }

  function progRatio(prog, useO3) {
    if (!prog) return null;
    if (useO3 && prog.ir_ratio_vs_c_o3 !== null && prog.ir_ratio_vs_c_o3 !== undefined) {
      return prog.ir_ratio_vs_c_o3;
    }
    return prog.ir_ratio_vs_c;
  }

  function medianOf(nums) {
    if (!nums.length) return 0;
    const sorted = nums.slice().sort((a, b) => a - b);
    const mid = Math.floor(sorted.length / 2);
    return sorted.length % 2 === 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
  }

  function resolveScale(rows, mode) {
    const pos = rows.map((r) => r.value).filter((v) => v > 0);
    if (pos.length < 2) {
      return { scale: mode === "log" ? "log" : "lin", auto: false, ratio: 1 };
    }
    const maxV = Math.max(...pos);
    const minV = Math.min(...pos);
    const medV = medianOf(pos);
    const medRatio = medV > 0 ? maxV / medV : 1;
    const spreadRatio = minV > 0 ? maxV / minV : 1;
    const ratio = medRatio >= OUTLIER_LOG_THRESHOLD ? medRatio : spreadRatio;
    if (mode === "lin") return { scale: "lin", auto: false, ratio };
    if (mode === "log") return { scale: "log", auto: false, ratio };
    if (medRatio >= OUTLIER_LOG_THRESHOLD || spreadRatio >= SPREAD_LOG_THRESHOLD) {
      return { scale: "log", auto: true, ratio };
    }
    return { scale: "lin", auto: true, ratio };
  }

  function showTip(evt, html) {
    tooltip.innerHTML = html;
    tooltip.hidden = false;
    moveTip(evt);
  }

  function moveTip(evt) {
    const pad = 12;
    let x = evt.clientX + pad;
    let y = evt.clientY + pad;
    const rect = tooltip.getBoundingClientRect();
    if (x + rect.width > window.innerWidth - 8) {
      x = Math.max(8, evt.clientX - rect.width - pad);
    }
    if (y + rect.height > window.innerHeight - 8) {
      y = Math.max(8, evt.clientY - rect.height - pad);
    }
    tooltip.style.left = x + "px";
    tooltip.style.top = y + "px";
  }

  function hideTip() {
    tooltip.hidden = true;
  }

  function bindTips(container) {
    container.querySelectorAll("[data-tip]").forEach((el) => {
      el.addEventListener("mouseenter", (e) => showTip(e, el.getAttribute("data-tip")));
      el.addEventListener("mousemove", moveTip);
      el.addEventListener("mouseleave", hideTip);
    });
  }

  function renderSeg(el, items, activeId, onPick, accent) {
    el.innerHTML = items
      .map((it) => {
        const cls = ["seg-btn", it.id === activeId ? "active" : "", accent ? "accent-active" : ""].filter(Boolean).join(" ");
        return `<button type="button" class="${cls}" data-seg="${esc(it.id)}"${it.disabled ? " disabled" : ""}>${esc(it.label)}</button>`;
      })
      .join("");
    el.querySelectorAll("[data-seg]").forEach((btn) => {
      btn.addEventListener("click", () => {
        if (btn.disabled) return;
        onPick(btn.getAttribute("data-seg"));
      });
    });
  }

  function buildBarsHtml(rows, opts) {
    if (!rows.length) {
      return `<div class="empty-box">No measurements for this selection.</div>`;
    }
    const useLog = opts.scale === "log";
    const posVals = rows.map((r) => r.value).filter((v) => v > 0);
    const maxVal = Math.max(opts.minMax || 0.0001, ...rows.map((r) => r.value));
    const minPos = posVals.length ? Math.min(...posVals) : 1;
    const logFloor = Math.max(1e-9, minPos * 0.4);
    const logMax = Math.max(logFloor * 1.1, maxVal);
    const logSpan = Math.log10(logMax) - Math.log10(logFloor);

    const pctOf = (v) => {
      if (v <= 0) return 0.6;
      if (useLog && logSpan > 0) {
        return Math.max(1.2, Math.min(100, ((Math.log10(v) - Math.log10(logFloor)) / logSpan) * 100));
      }
      return Math.max(0.8, Math.min(100, (v / maxVal) * 100));
    };

    const refPct = opts.refVal !== undefined && opts.refVal <= maxVal ? pctOf(opts.refVal) : null;
    const html = rows
      .map((r) => {
        const pct = pctOf(r.value);
        const refMark = refPct !== null ? `<span class="bar-ref" style="left:${refPct.toFixed(2)}%"></span>` : "";
        const sub = r.sub ? `<span class="bar-val-sub">${esc(r.sub)}</span>` : "";
        const displayName = r.display || r.name;
        return `<div class="bar-row ${variantClass(r.name)}" data-tip="${esc(r.tip)}">
          <div class="bar-name" title="${esc(displayName)}"><span>${esc(displayName)}</span><span class="bar-dot" style="background:${colorOf(r.name)}"></span></div>
          <div class="bar-track">${refMark}<div class="bar-fill" style="width:${pct.toFixed(2)}%;background:${colorOf(r.name)}"></div></div>
          <div class="bar-val">${esc(r.label)}${sub}</div>
        </div>`;
      })
      .join("");
    return `<div class="bar-list">${html}</div>`;
  }

  function buildTrendSvg(seriesList, xLabels, opts) {
    const width = 560;
    const height = 186;
    const padL = 54;
    const padR = 24;
    const padT = 14;
    const padB = 26;
    const plotW = width - padL - padR;
    const plotH = height - padT - padB;

    const allVals = [];
    seriesList.forEach((s) =>
      s.points.forEach((v) => {
        if (v !== null && v !== undefined) allVals.push(v);
      })
    );
    if (opts.refVal !== undefined) allVals.push(opts.refVal);
    if (!allVals.length) {
      return `<div class="empty-box">No progression points recorded yet.</div>`;
    }

    const rawMax = Math.max(...allVals);
    const rawMin = Math.min(...allVals);
    const minV = opts.zeroBase ? 0 : Math.max(0, rawMin * 0.88);
    const maxV = rawMax === minV ? rawMax * 1.2 + 0.1 : rawMax * 1.1;
    const span = Math.max(0.001, maxV - minV);

    const xAt = (i) => (xLabels.length <= 1 ? padL + plotW / 2 : padL + (i / (xLabels.length - 1)) * plotW);
    const yAt = (v) => padT + plotH - ((v - minV) / span) * plotH;

    let grid = "";
    const ticks = 4;
    for (let i = 0; i <= ticks; i++) {
      const v = minV + (span * i) / ticks;
      const y = yAt(v);
      grid += `<line x1="${padL}" y1="${y.toFixed(1)}" x2="${width - padR}" y2="${y.toFixed(1)}" stroke="#e3dfd4" stroke-width="1"/>`;
      grid += `<text x="${padL - 7}" y="${(y + 3.5).toFixed(1)}" text-anchor="end" fill="#66645c" font-size="10" font-family="ui-monospace,SFMono-Regular,Menlo,monospace">${esc(opts.yFmt(v))}</text>`;
    }

    let refLine = "";
    if (opts.refVal !== undefined) {
      const ry = yAt(opts.refVal);
      refLine = `<line x1="${padL}" y1="${ry.toFixed(1)}" x2="${width - padR}" y2="${ry.toFixed(1)}" stroke="#4b5563" stroke-width="1" stroke-dasharray="4 3"/>`;
    }

    let selLine = "";
    if (opts.selectedIdx !== undefined && opts.selectedIdx >= 0 && opts.selectedIdx < xLabels.length) {
      const sx = xAt(opts.selectedIdx);
      selLine = `<line x1="${sx.toFixed(1)}" y1="${padT}" x2="${sx.toFixed(1)}" y2="${padT + plotH}" stroke="#e84800" stroke-opacity="0.28" stroke-width="1.5"/>`;
    }

    let xAxis = "";
    const labelStep = Math.max(1, Math.ceil(xLabels.length / 5));
    xLabels.forEach((lbl, i) => {
      const isLast = i === xLabels.length - 1;
      const show = i === 0 || isLast || (i % labelStep === 0 && xLabels.length - 1 - i >= Math.ceil(labelStep / 2));
      if (!show) return;
      const x = xAt(i);
      const anchor = xLabels.length > 1 && i === 0 ? "start" : xLabels.length > 1 && isLast ? "end" : "middle";
      xAxis += `<text x="${x.toFixed(1)}" y="${height - 7}" text-anchor="${anchor}" fill="#66645c" font-size="10" font-family="ui-monospace,SFMono-Regular,Menlo,monospace">${esc(lbl)}</text>`;
    });

    let paths = "";
    seriesList.forEach((s) => {
      const coords = [];
      s.points.forEach((v, i) => {
        if (v !== null && v !== undefined) {
          coords.push([xAt(i), yAt(v), v, i]);
        }
      });
      if (coords.length >= 2) {
        const d = coords.map((c, idx) => (idx === 0 ? "M" : "L") + c[0].toFixed(1) + "," + c[1].toFixed(1)).join(" ");
        const dash = s.dashed ? ` stroke-dasharray="4 3"` : "";
        paths += `<path d="${d}" fill="none" stroke="${s.color}" stroke-width="${s.width || 2}"${dash}/>`;
      }
      coords.forEach(([cx, cy, v, idx]) => {
        const isSel = opts.selectedIdx === idx;
        const tip = `<strong>${esc(s.label || s.name)}</strong><br>${esc(opts.tipLabels ? opts.tipLabels[idx] : xLabels[idx])}<br>${esc(opts.yFmt(v))}`;
        if (isSel) {
          paths += `<circle cx="${cx.toFixed(1)}" cy="${cy.toFixed(1)}" r="6.5" fill="none" stroke="${s.color}" stroke-opacity="0.35" stroke-width="1.5"/>`;
        }
        paths += `<circle cx="${cx.toFixed(1)}" cy="${cy.toFixed(1)}" r="${isSel ? 4.2 : 3.5}" fill="${s.color}" stroke="#faf9f3" stroke-width="1.3" data-tip="${esc(tip)}"/>`;
      });
    });

    return `<svg class="trend-svg" viewBox="0 0 ${width} ${height}" preserveAspectRatio="xMidYMid meet" role="img" aria-label="${esc(opts.aria || "Deterministic progression chart")}">${grid}${refLine}${selLine}${xAxis}${paths}</svg>`;
  }

  function populateSnapshotSelect() {
    const sel = document.getElementById("snap-select");
    const list = state.data.snapshots;
    sel.innerHTML = "";
    list
      .slice()
      .reverse()
      .forEach((s) => {
        const opt = document.createElement("option");
        opt.value = s.id;
        opt.textContent = `${shortDate(s)} · ${snapLabel(s)}`;
        opt.title = s.id;
        sel.appendChild(opt);
      });
    if ((!state.snapId || !list.some((s) => s.id === state.snapId)) && list.length) {
      state.snapId = list[list.length - 1].id;
    }
    sel.value = state.snapId || "";
  }

  function renderKpis(snap) {
    const rt = (snap.runtime && snap.runtime.variants) || {};
    const cp = snap.compiler || {};
    const phases = cp.phases || {};
    const cache = cp.cache || {};
    const scale = cp.scale || snap.scale || "m40";
    const useO3 = hasRuntimeBaseO3(snap);
    const baseName = useO3 ? "C -O3" : "C -O2";

    const klRatio = runtimeRatio(rt["kizu-llvm"], useO3);
    const kdRatio = runtimeRatio(rt["kizu-direct"], useO3);
    const ruRatio = runtimeRatio(rt["rust"], useO3);
    const runtimeVariant = klRatio != null ? "kizu-llvm" : "kizu-direct";
    const primaryRatio = klRatio ?? kdRatio;
    const runtimeDetails = [];
    if (klRatio != null && kdRatio != null) runtimeDetails.push(`direct --opt ${kdRatio.toFixed(2)}×`);
    if (ruRatio != null) runtimeDetails.push(`rust -O3 ${ruRatio.toFixed(2)}×`);
    const kpi1 = {
      label: `Runtime Ir vs ${baseName}`,
      tag: RUNTIME_LABELS[runtimeVariant],
      val: primaryRatio != null ? `${primaryRatio.toFixed(2)}×` : "—",
      cls: "accent",
      delta: primaryRatio != null ? runtimeDetails.join(" · ") : "no runtime Ir"
    };

    let kpi2 = { label: `Cold Compile Ir (${scale})`, tag: "kizu-direct (debug)", val: "—", cls: "cobalt", delta: "no cold Ir" };
    const cold = phases.cold || {};
    const kdCold = cold["kizu-direct"] && cold["kizu-direct"].ir;
    const ruCold = cold["rust-debug"] && cold["rust-debug"].ir;
    if (kdCold) {
      const delta = ruCold ? `rust-dbg ${fmtIrShort(ruCold)} (${(ruCold / kdCold).toFixed(1)}× more)` : "debug tier Ir";
      kpi2 = {
        label: `Cold Compile Ir (${scale})`,
        tag: "kizu-direct (debug)",
        val: fmtIr(kdCold),
        cls: "cobalt",
        delta
      };
    }

    let kpi3 = { label: `Edit / No-op Ir (${scale})`, tag: "kizu-direct (debug)", val: "—", cls: "", delta: "no incremental Ir" };
    const edit = phases.edit || {};
    const noop = phases.noop || {};
    const kdEdit = edit["kizu-direct"] && edit["kizu-direct"].ir;
    const kdNoop = noop["kizu-direct"] && noop["kizu-direct"].ir;
    const ruEdit = edit["rust-debug"] && edit["rust-debug"].ir;
    if (kdEdit) {
      const parts = [];
      if (kdNoop) parts.push(`noop ${fmtIrShort(kdNoop)}`);
      if (ruEdit) parts.push(`rust-dbg 1-fn ${fmtIrShort(ruEdit)}`);
      kpi3 = {
        label: `Edit / No-op Ir (${scale})`,
        tag: "kizu-direct (debug)",
        val: fmtIr(kdEdit),
        cls: "",
        delta: parts.join(" · ") || "1-fn edit Ir"
      };
    }

    let kpi4 = { label: `Build Cache (${scale})`, tag: "kizu-direct (debug)", val: "—", cls: "", delta: "no cache data" };
    const kdCache = cache["kizu-direct"] || cache["kizu-llvm"];
    const ruCache = cache["rust-debug"];
    if (kdCache) {
      const delta = ruCache
        ? `rust-dbg target/ ${fmtMb(ruCache.total_mb)} (${(ruCache.total_mb / Math.max(0.001, kdCache.total_mb)).toFixed(1)}×)`
        : `${kdCache.files} files`;
      kpi4 = {
        label: `Build Cache (${scale})`,
        tag: cache["kizu-direct"] ? "kizu-direct (debug)" : "kizu-llvm (debug)",
        val: fmtMb(kdCache.total_mb),
        cls: "",
        delta
      };
    }

    const cells = [kpi1, kpi2, kpi3, kpi4];
    document.getElementById("kpi-strip").innerHTML = cells
      .map(
        (c) => `<div class="kpi-cell">
          <div class="kpi-top">
            <span class="kpi-label">${esc(c.label)}</span>
            <span class="kpi-tag">${esc(c.tag)}</span>
          </div>
          <div class="kpi-main">
            <span class="kpi-val ${c.cls}">${esc(c.val)}</span>
            <span class="kpi-delta">${esc(c.delta)}</span>
          </div>
        </div>`
      )
      .join("");
  }

  function renderRuntime(snap) {
    const body = document.getElementById("body-runtime");
    const sub = document.getElementById("sub-runtime");
    const ctrlView = document.getElementById("ctrl-rt-view");

    renderSeg(
      ctrlView,
      [
        { id: "geomean", label: "Geomean" },
        { id: "matrix", label: "Per-Bench" }
      ],
      state.rtView,
      (v) => {
        state.rtView = v;
        renderRuntime(snap);
      },
      false
    );

    const variants = (snap.runtime && snap.runtime.variants) || {};
    const recorded = snapshotPrograms(variants);
    const groups = {
      recorded,
      classic: state.data.program_groups.classic,
      medium: state.data.program_groups.medium,
      systems: state.data.program_groups.systems,
      all: state.data.programs
    };
    const scope = ["all", "classic", "medium", "systems"].find((id) =>
      groups[id].length === recorded.length && groups[id].every((p) => recorded.includes(p))
    );

    const options = [
      ...(!scope ? [["recorded", `Recorded ${recorded.length}`]] : []),
      ["classic", "Classic 6"],
      ["medium", "Medium 3"],
      ["systems", "Systems 8"],
      ["all", "All 17"]
    ];
    const group = state.rtGroup === "recorded" ? (scope || "recorded") : state.rtGroup;
    const groupControl = document.getElementById("ctrl-rt-group");
    groupControl.innerHTML = options.map(([id, label]) => `<option value="${id}">${label}</option>`).join("");
    groupControl.value = group;
    groupControl.onchange = () => {
      state.rtGroup = groupControl.value;
      renderRuntime(snap);
    };

    const programs = groups[group];
    const preferredBase = hasRuntimeBaseO3(snap) ? "c-O3" : "c-O2";
    const base = variants[preferredBase];
    const allKeys = state.data.runtime_variants.filter((v) => variants[v]);
    const ratios = Object.fromEntries(allKeys.map((v) => {
      const entry = variants[v];
      return [v, geomean(programs.map((p) => {
        const ir = entry.programs[p]?.ir;
        const baseline = base?.programs[p]?.ir;
        return ir > 0 && baseline > 0 ? ir / baseline : null;
      }))];
    }));
    const sortedKeys = allKeys.filter((v) => ratios[v] !== null).sort((a, b) => ratios[a] - ratios[b]);
    const missingIr = sortedKeys.length ? allKeys.filter((v) => ratios[v] === null) : [];
    const baseLabel = preferredBase;

    sub.textContent = state.rtView === "geomean"
      ? `--opt / -O3 / -O2 / ReleaseFast · vs ${baseLabel}`
      : "--opt / -O3 / -O2 / ReleaseFast · B Ir";

    let contentHtml = "";
    if (!sortedKeys.length) {
      contentHtml = `<div class="empty-box">No complete Valgrind Ir measurements for this benchmark group.</div>`;
    } else if (state.rtView === "geomean") {
      const rows = sortedKeys.map((v) => {
        const entry = variants[v];
        const ratio = ratios[v];
        const ir = geomean(programs.map((p) => entry.programs[p]?.ir));
        const lines = programs.map((p) => {
          const cell = entry.programs[p];
          if (!cell || cell.ir === null) return `${p}: —`;
          const r = cell.ir / base.programs[p].ir;
          const rTxt = r !== null && r !== undefined ? ` (${r.toFixed(2)}×)` : "";
          return `${p}: ${fmtIr(cell.ir)}${rTxt}`;
        });
        return {
          name: v,
          display: runtimeLabel(v),
          value: ratio,
          label: `${ratio.toFixed(2)}×`,
          sub: v === preferredBase ? "base" : fmtIrShort(ir),
          tip: `<strong>${esc(runtimeLabel(v))}</strong> · geomean ${ratio.toFixed(3)}× ${baseLabel} (${fmtIr(Math.round(ir))})<br>${lines.join("<br>")}`
        };
      });
      contentHtml = buildBarsHtml(rows, { refVal: 1.0, minMax: 1.2, scale: "lin" });
    } else {
      const bestByProg = {};
      programs.forEach((p) => {
        const vals = sortedKeys.map((v) => variants[v].programs[p] && variants[v].programs[p].ir).filter((x) => x !== null && x !== undefined);
        bestByProg[p] = vals.length ? Math.min(...vals) : null;
      });
      const bestGm = Math.min(...sortedKeys.map((v) => ratios[v]));
      const trs = sortedKeys
        .map((v) => {
          const entry = variants[v];
          const tds = programs
            .map((p) => {
              const c = entry.programs[p];
              if (!c || c.ir === null) return `<td>—</td>`;
              const isBest = bestByProg[p] !== null && c.ir === bestByProg[p];
              const pr = c.ir / base.programs[p].ir;
              const rTxt = pr !== null && pr !== undefined ? ` (${pr.toFixed(2)}× ${baseLabel})` : "";
              const tip = `<strong>${esc(runtimeLabel(v))} · ${esc(p)}</strong><br>Ir: ${c.ir.toLocaleString()}${rTxt}<br>.text: ${fmtKb(c.text_bytes)} · spills: ${c.spill_count}`;
              return `<td class="${isBest ? "best" : ""}" data-tip="${esc(tip)}">${fmtIrShort(c.ir)}</td>`;
            })
            .join("");
          const gm = ratios[v];
          const gmBest = Math.abs(gm - bestGm) < 0.0005;
          return `<tr class="${variantClass(v)}">
            <td><span class="variant-inline"><span class="bar-dot" style="background:${colorOf(v)}"></span>${esc(runtimeLabel(v))}</span></td>
            ${tds}
            <td class="geo-col ${gmBest ? "best" : ""}">${gm.toFixed(2)}×</td>
          </tr>`;
        })
        .join("");

      contentHtml = `<div class="matrix-wrap">
        <table class="matrix-table${programs.length > 6 ? " matrix-table-wide" : ""}">
          <thead>
            <tr>
              <th>Variant</th>
              ${programs.map((p) => `<th>${esc(PROG_SHORT[p] || p)}</th>`).join("")}
              <th>Geo</th>
            </tr>
          </thead>
          <tbody>${trs}</tbody>
        </table>
      </div>`;
    }

    const note = missingIr.length ? `<span class="foot-pill">${esc(missingIr.join(", "))}: valgrind n/a</span>` : `<span class="foot-pill">0.00% noise</span>`;
    body.innerHTML = `${contentHtml}
      <div class="quad-foot">
        <div class="quad-foot-left">
          <span>${programs.length}-bench Valgrind Ir &middot; dashed = 1.00× ${esc(baseLabel)} (baseline CPU)</span>
        </div>
        <div class="quad-foot-right">${note}</div>
      </div>`;
    bindTips(body);
  }

  function renderCompile(snap) {
    const body = document.getElementById("body-compile");
    const sub = document.getElementById("sub-compile");
    const ctrlTier = document.getElementById("ctrl-cp-tier");
    const ctrlPhase = document.getElementById("ctrl-cp-phase");
    const ctrlScale = document.getElementById("ctrl-cp-scale");

    const isCheck = state.cpPhase === "check";
    if (isCheck) {
      ctrlTier.innerHTML = "";
    } else {
      renderSeg(
        ctrlTier,
        [
          { id: "debug", label: "Debug" },
          { id: "opt", label: "Opt" }
        ],
        state.cpTier,
        (v) => {
          state.cpTier = v;
          state.cpScale = "auto";
          renderCompile(snap);
        },
        false
      );
    }

    renderSeg(
      ctrlPhase,
      [
        { id: "cold", label: "Cold" },
        { id: "edit", label: "1-fn" },
        { id: "noop", label: "Noop" },
        { id: "check", label: "Check" }
      ],
      state.cpPhase,
      (v) => {
        state.cpPhase = v;
        state.cpScale = "auto";
        renderCompile(snap);
      },
      true
    );

    const cp = snap.compiler || {};
    const scale = cp.scale || snap.scale || "m40";
    const phaseMap = (cp.phases && cp.phases[state.cpPhase]) || {};
    const cv = state.data.compile_variants || {};
    const keys = isCheck
      ? (cv.check || [])
      : state.cpTier === "opt"
        ? (cv.opt || [])
        : (cv.debug || []);

    const present = keys.filter((k) => phaseMap[k] && phaseMap[k].ir !== null && phaseMap[k].ir !== undefined);
    const unavailable = keys.filter((k) => phaseMap[k] && (phaseMap[k].ir === null || phaseMap[k].ir === undefined));

    const rustKey = isCheck ? "rust-check" : state.cpTier === "opt" ? "rust-release" : "rust-debug";
    const kizuKey = isCheck ? "kizu-check" : state.cpTier === "opt" ? "kizu-direct-opt" : "kizu-direct";
    const rustRef = phaseMap[rustKey] && phaseMap[rustKey].ir;
    const kizuRef = phaseMap[kizuKey] && phaseMap[kizuKey].ir;

    const rows = present
      .map((k) => {
        const ir = phaseMap[k].ir;
        const vsRust = rustRef ? ir / rustRef : null;
        const vsKizu = kizuRef ? ir / kizuRef : null;
        let subTxt = "";
        if (rustRef) {
          subTxt = k === rustKey ? "rust" : `${vsRust.toFixed(2)}×`;
        } else if (kizuRef && k !== kizuKey) {
          subTxt = `${vsKizu.toFixed(2)}×`;
        }
        const tipLines = [
          `<strong>${esc(compileLabel(k))} · ${esc(scale)} · ${esc(state.cpPhase)}</strong>`,
          `Valgrind Ir: ${ir.toLocaleString()}`
        ];
        if (phaseMap[k].reused_from) tipLines.push(`Recorded in ${esc(phaseMap[k].reused_from)}`);
        if (vsRust !== null) tipLines.push(`vs ${compileLabel(rustKey)}: ${vsRust.toFixed(3)}×`);
        if (vsKizu !== null) tipLines.push(`vs ${compileLabel(kizuKey)}: ${vsKizu.toFixed(3)}×`);
        return {
          name: k,
          display: compileLabel(k),
          value: ir,
          label: fmtIr(ir),
          sub: subTxt,
          tip: tipLines.join("<br>")
        };
      })
      .sort((a, b) => a.value - b.value);

    const scInfo = resolveScale(rows, state.cpScale);
    renderSeg(
      ctrlScale,
      [
        { id: "lin", label: "Lin" },
        { id: "log", label: "Log" }
      ],
      scInfo.scale,
      (v) => {
        state.cpScale = v;
        renderCompile(snap);
      },
      false
    );

    const tierLabel = isCheck ? "type-check" : state.cpTier === "opt" ? "opt tier" : "debug tier";
    sub.textContent = `${scale} · ${tierLabel}`;

    const scalePill = scInfo.scale === "log"
      ? `<span class="foot-pill accent">log${scInfo.auto ? ` (auto · ${scInfo.ratio.toFixed(1)}×)` : ""}</span>`
      : `<span class="foot-pill">linear</span>`;
    const rightNote = unavailable.length
      ? `${scalePill}<span class="foot-pill">${esc(unavailable.join(", "))}: n/a</span>`
      : scalePill;

    body.innerHTML = `${buildBarsHtml(rows, { minMax: 1e6, scale: scInfo.scale })}
      <div class="quad-foot">
        <div class="quad-foot-left">
          <span>same-tier comparison &middot; ratio vs ${esc(compileLabel(rustRef ? rustKey : kizuKey))}</span>
        </div>
        <div class="quad-foot-right">${rightNote}</div>
      </div>`;
    bindTips(body);
  }

  function renderCacheCodegen(snap) {
    const body = document.getElementById("body-cache");
    const sub = document.getElementById("sub-cache");
    const ctrlTier = document.getElementById("ctrl-ca-tier");
    const ctrlMode = document.getElementById("ctrl-ca-mode");
    const ctrlScale = document.getElementById("ctrl-ca-scale");

    if (state.caMode === "cache") {
      renderSeg(
        ctrlTier,
        [
          { id: "debug", label: "Debug" },
          { id: "opt", label: "Opt" }
        ],
        state.caTier,
        (v) => {
          state.caTier = v;
          state.caScale = "auto";
          renderCacheCodegen(snap);
        },
        false
      );
    } else {
      ctrlTier.innerHTML = "";
    }

    renderSeg(
      ctrlMode,
      [
        { id: "cache", label: "Cache" },
        { id: "text", label: ".text" },
        { id: "spills", label: "Spills" }
      ],
      state.caMode,
      (v) => {
        state.caMode = v;
        state.caScale = "auto";
        renderCacheCodegen(snap);
      },
      true
    );

    const cp = snap.compiler || {};
    const scale = cp.scale || snap.scale || "m40";

    if (state.caMode === "cache") {
      const cache = cp.cache || {};
      const cv = state.data.compile_variants || {};
      const keys = state.caTier === "opt" ? (cv.opt || []) : (cv.debug || []);
      const present = keys.filter((k) => cache[k]);
      const kizuKey = state.caTier === "opt" ? "kizu-direct-opt" : "kizu-direct";
      const kizuRef = cache[kizuKey] || cache[state.caTier === "opt" ? "kizu-llvm-opt" : "kizu-llvm"];
      const refVal = kizuRef ? kizuRef[state.caField] : null;
      const rows = present
        .map((k) => {
          const e = cache[k];
          const val = e[state.caField];
          const ratio = refVal && refVal > 0 && k !== kizuKey ? `${(val / refVal).toFixed(1)}×` : k === kizuKey ? "base" : "";
          return {
            name: k,
            display: compileLabel(k),
            value: val,
            label: fmtMb(val),
            sub: ratio,
            tip: `<strong>${esc(compileLabel(k))} · ${esc(scale)}</strong><br>Total cache: ${e.total_mb.toFixed(2)} MB<br>Project delta: ${e.project_mb.toFixed(2)} MB<br>Seed: ${e.seed_mb.toFixed(2)} MB<br>Files: ${e.files.toLocaleString()}`
          };
        })
        .sort((a, b) => a.value - b.value);

      const scInfo = resolveScale(rows, state.caScale);
      renderSeg(
        ctrlScale,
        [
          { id: "lin", label: "Lin" },
          { id: "log", label: "Log" }
        ],
        scInfo.scale,
        (v) => {
          state.caScale = v;
          renderCacheCodegen(snap);
        },
        false
      );

      sub.textContent = `${scale} ${state.caTier} cache MB`;
      const scalePill = scInfo.scale === "log"
        ? `<span class="foot-pill accent">log${scInfo.auto ? ` (auto · ${scInfo.ratio.toFixed(1)}×)` : ""}</span>`
        : `<span class="foot-pill">linear</span>`;
      body.innerHTML = `${buildBarsHtml(rows, { minMax: 0.5, scale: scInfo.scale })}
        <div class="quad-foot">
          <div class="quad-foot-left">
            <span>${state.caField === "project_mb" ? "project delta" : "total cache"} &middot; vs ${esc(compileLabel(kizuKey))}</span>
          </div>
          <div class="quad-foot-right">
            ${scalePill}
            <button type="button" class="inline-btn" data-toggle-cafield="1">${state.caField === "total_mb" ? "Delta" : "Total"}</button>
          </div>
        </div>`;
      const fbtn = body.querySelector("[data-toggle-cafield]");
      if (fbtn) {
        fbtn.addEventListener("click", () => {
          state.caField = state.caField === "total_mb" ? "project_mb" : "total_mb";
          renderCacheCodegen(snap);
        });
      }
      bindTips(body);
      return;
    }

    const variants = (snap.runtime && snap.runtime.variants) || {};
    const programs = snapshotPrograms(variants);
    const rtKeys = state.data.runtime_variants.filter((v) => variants[v]);

    if (state.caMode === "text") {
      const baseKey = variants["c-O3"] ? "c-O3" : "c-O2";
      const cRef = variants[baseKey] && variants[baseKey].geomean_text_bytes;
      const rows = rtKeys
        .filter((v) => variants[v].geomean_text_bytes !== null && variants[v].geomean_text_bytes !== undefined)
        .map((v) => {
          const e = variants[v];
          const ratio = cRef && v !== baseKey ? `${(e.geomean_text_bytes / cRef).toFixed(1)}×` : v === baseKey ? "base" : "";
          const lines = programs.map((p) => {
            const b = e.programs[p];
            return `${p}: ${fmtKb(b && b.text_bytes)} (bin ${fmtKb(b && b.binary_bytes)})`;
          });
          return {
            name: v,
            display: runtimeLabel(v),
            value: e.geomean_text_bytes / 1024,
            label: fmtKb(e.geomean_text_bytes),
            sub: ratio,
            tip: `<strong>${esc(runtimeLabel(v))} · geomean .text</strong><br>${lines.join("<br>")}`
          };
        })
        .sort((a, b) => a.value - b.value);

      const scInfo = resolveScale(rows, state.caScale);
      renderSeg(
        ctrlScale,
        [
          { id: "lin", label: "Lin" },
          { id: "log", label: "Log" }
        ],
        scInfo.scale,
        (v) => {
          state.caScale = v;
          renderCacheCodegen(snap);
        },
        false
      );

      sub.textContent = "runtime --opt geomean .text";
      const scalePill = scInfo.scale === "log"
        ? `<span class="foot-pill accent">log${scInfo.auto ? ` (auto · ${scInfo.ratio.toFixed(1)}×)` : ""}</span>`
        : `<span class="foot-pill">linear</span>`;
      body.innerHTML = `${buildBarsHtml(rows, { minMax: 1, scale: scInfo.scale })}
        <div class="quad-foot">
          <div class="quad-foot-left"><span>ELF .text section &middot; ratio vs ${esc(baseKey)}</span></div>
          <div class="quad-foot-right">${scalePill}</div>
        </div>`;
      bindTips(body);
      return;
    }

    const rows = rtKeys
      .filter((v) => variants[v].spill_total !== null && variants[v].spill_total !== undefined)
      .map((v) => {
        const e = variants[v];
        const lines = programs.map((p) => {
          const b = e.programs[p];
          return `${p}: ${b ? b.spill_count : "—"} (${b ? b.spill_scope : ""})`;
        });
        return {
          name: v,
          display: runtimeLabel(v),
          value: e.spill_total,
          label: `${e.spill_total.toLocaleString()}`,
          sub: "spills",
          tip: `<strong>${esc(runtimeLabel(v))} · total stack spills</strong><br>${lines.join("<br>")}`
        };
      })
      .sort((a, b) => a.value - b.value);

    const scInfo = resolveScale(rows, state.caScale);
    renderSeg(
      ctrlScale,
      [
        { id: "lin", label: "Lin" },
        { id: "log", label: "Log" }
      ],
      scInfo.scale,
      (v) => {
        state.caScale = v;
        renderCacheCodegen(snap);
      },
      false
    );

    sub.textContent = "runtime --opt static spills";
    const scalePill = scInfo.scale === "log"
      ? `<span class="foot-pill accent">log${scInfo.auto ? ` (auto · ${scInfo.ratio.toFixed(1)}×)` : ""}</span>`
      : `<span class="foot-pill">linear</span>`;
    body.innerHTML = `${buildBarsHtml(rows, { minMax: 10, scale: scInfo.scale })}
      <div class="quad-foot">
        <div class="quad-foot-left"><span>disassembled benchmark functions &middot; lower is fewer</span></div>
        <div class="quad-foot-right">${scalePill}</div>
      </div>`;
    bindTips(body);
  }

  function renderHistory(snap) {
    const body = document.getElementById("body-history");
    const sub = document.getElementById("sub-history");
    const ctrlTier = document.getElementById("ctrl-hi-tier");
    const ctrlMetric = document.getElementById("ctrl-hi-metric");

    if (state.hiMetric === "runtime") {
      ctrlTier.innerHTML = "";
    } else {
      renderSeg(
        ctrlTier,
        [
          { id: "debug", label: "Debug" },
          { id: "opt", label: "Opt" }
        ],
        state.hiTier,
        (v) => {
          state.hiTier = v;
          renderHistory(snap);
        },
        false
      );
    }

    renderSeg(
      ctrlMetric,
      [
        { id: "runtime", label: "Runtime Ir" },
        { id: "compile", label: "Compile Ir" },
        { id: "cache", label: "Cache MB" }
      ],
      state.hiMetric,
      (v) => {
        state.hiMetric = v;
        renderHistory(snap);
      },
      true
    );

    const snaps = state.data.snapshots;
    const selIdx = snaps.findIndex((s) => s.id === snap.id);
    const xLabels = snaps.map((s) => snapLabel(s));
    const tipLabels = snaps.map((s) => `${snapLabel(s)} (${shortDate(s)})`);

    if (state.hiMetric === "runtime") {
      const useO3 = hasRuntimeBaseO3(snap);
      const baseKey = useO3 ? "c-O3" : "c-O2";
      const keys = ["kizu-llvm", "kizu-direct", "rust", baseKey];
      const series = keys
        .map((k) => ({
          name: k,
          label: runtimeLabel(k),
          color: colorOf(k),
          points: snaps.map((s) => classicRuntimeRatio(s.runtime && s.runtime.variants[k], useO3)),
          dashed: k === baseKey,
          width: k.startsWith("kizu") ? 2.4 : 1.7
        }))
        .filter((s) => s.points.some((v) => v !== null && v !== undefined));

      sub.textContent = `6 classic benchmarks · --opt vs ${baseKey}`;
      const legend = `<div class="legend-row">${series
        .map((s) => {
          const cur = s.points[selIdx >= 0 ? selIdx : s.points.length - 1];
          return `<span class="legend-item"><span class="bar-dot" style="background:${s.color}"></span>${esc(s.label)} <strong>${cur !== null && cur !== undefined ? cur.toFixed(2) + "×" : "—"}</strong></span>`;
        })
        .join("")}</div>`;

      body.innerHTML = `<div class="chart-box">
        ${legend}
        <div class="svg-stage">${buildTrendSvg(series, xLabels, {
          zeroBase: false,
          refVal: 1.0,
          selectedIdx: selIdx,
          tipLabels,
          yFmt: (v) => v.toFixed(2) + "×",
          aria: "Runtime Valgrind Ir progression"
        })}</div>
      </div>
      <div class="quad-foot">
        <div class="quad-foot-left"><span>same-tier --opt runtime &middot; Colab Linux x86_64</span></div>
        <div class="quad-foot-right"><span class="foot-pill">0.00% noise</span></div>
      </div>`;
      bindTips(body);
      return;
    }

    if (state.hiMetric === "compile") {
      const keys = state.hiTier === "opt"
        ? ["kizu-direct-opt", "kizu-llvm-opt", "rust-release", "c-O3"]
        : ["kizu-direct", "kizu-llvm", "rust-debug", "go-noopt"];
      const series = keys
        .map((k) => ({
          name: k,
          label: compileLabel(k),
          color: colorOf(k),
          points: snaps.map((s) => {
            const p = s.compiler && s.compiler.phases && s.compiler.phases.cold;
            return p && p[k] ? p[k].ir : null;
          }),
          width: k.startsWith("kizu") ? 2.4 : 1.7
        }))
        .filter((s) => s.points.some((v) => v !== null && v !== undefined));

      const tierTxt = state.hiTier === "opt" ? "opt cold" : "debug cold";
      sub.textContent = `${snap.scale} ${tierTxt} · ${snaps.length} snapshots`;
      const legend = `<div class="legend-row">${series
        .map((s) => {
          const cur = s.points[selIdx >= 0 ? selIdx : s.points.length - 1];
          return `<span class="legend-item"><span class="bar-dot" style="background:${s.color}"></span>${esc(s.label)} <strong>${fmtIrShort(cur)}</strong></span>`;
        })
        .join("")}</div>`;

      body.innerHTML = `<div class="chart-box">
        ${legend}
        <div class="svg-stage">${buildTrendSvg(series, xLabels, {
          zeroBase: true,
          selectedIdx: selIdx,
          tipLabels,
          yFmt: (v) => fmtIrShort(v),
          aria: "Compile Valgrind Ir progression"
        })}</div>
      </div>
      <div class="quad-foot">
        <div class="quad-foot-left"><span>same-tier ${esc(state.hiTier)} cold Ir &middot; never mixes debug &amp; opt</span></div>
        <div class="quad-foot-right"><span class="foot-pill">0.00% noise</span></div>
      </div>`;
      bindTips(body);
      return;
    }

    const cacheKeys = state.hiTier === "opt"
      ? ["kizu-direct-opt", "kizu-llvm-opt", "rust-release", "go"]
      : ["kizu-direct", "kizu-llvm", "rust-debug", "go-noopt"];
    const series = cacheKeys
      .map((k) => ({
        name: k,
        label: compileLabel(k),
        color: colorOf(k),
        points: snaps.map((s) => (s.compiler && s.compiler.cache && s.compiler.cache[k] ? s.compiler.cache[k].total_mb : null)),
        width: k.startsWith("kizu") ? 2.4 : 1.7
      }))
      .filter((s) => s.points.some((v) => v !== null && v !== undefined));

    sub.textContent = `${snap.scale} ${state.hiTier} cache MB · ${snaps.length} snapshots`;
    const legend = `<div class="legend-row">${series
      .map((s) => {
        const cur = s.points[selIdx >= 0 ? selIdx : s.points.length - 1];
        return `<span class="legend-item"><span class="bar-dot" style="background:${s.color}"></span>${esc(s.label)} <strong>${fmtMb(cur)}</strong></span>`;
      })
      .join("")}</div>`;

    body.innerHTML = `<div class="chart-box">
      ${legend}
      <div class="svg-stage">${buildTrendSvg(series, xLabels, {
        zeroBase: true,
        selectedIdx: selIdx,
        tipLabels,
        yFmt: (v) => Math.round(v) + " MB",
        aria: "Build cache footprint progression"
      })}</div>
    </div>
    <div class="quad-foot">
      <div class="quad-foot-left"><span>same-tier ${esc(state.hiTier)} deduplicated cache MB</span></div>
      <div class="quad-foot-right"><span class="foot-pill">0.00% noise</span></div>
    </div>`;
    bindTips(body);
  }

  function openModal(title, sub, html, opener) {
    hideTip();
    state.modalOpener = opener || document.activeElement;
    state.modalOpenedAt = Date.now();
    modalTitle.textContent = title;
    modalSub.textContent = sub;
    modalBody.innerHTML = html;
    modalBackdrop.hidden = false;
    modalClose.focus();
  }

  function closeModal() {
    if (modalBackdrop.hidden) return;
    modalBackdrop.hidden = true;
    if (state.modalOpener && typeof state.modalOpener.focus === "function") {
      state.modalOpener.focus();
    }
    state.modalOpener = null;
  }

  function openMethodModal(opener) {
    const snap = currentSnap();
    const t = (snap && snap.tools) || {};
    const fields = [
      ["Platform", snap ? snap.platform : state.data.platform],
      ["Snapshot", snap ? snap.id : "—"],
      ["Recorded", snap ? snap.recorded_at : "—"],
      ["Kizu", t.kizu || (snap && snap.kizu_version)],
      ["Commit", snap && snap.kizu_commit],
      ["Rust", t.rust],
      ["Cargo", t.cargo],
      ["Clang", t.clang],
      ["Zig", t.zig],
      ["Go", t.go],
      ["Valgrind", t.valgrind],
      ["Scale", snap && snap.scale]
    ].filter(([, v]) => v);

    const kvHtml = fields
      .map(([k, v]) => `<div class="kv-row"><span class="kv-key">${esc(k)}</span><span class="kv-val">${esc(v)}</span></div>`)
      .join("");

    const html = `
      <div class="modal-section">
        <h3>Single-Track Deterministic Measurement</h3>
        <div class="method-grid">
          <div class="method-card">
            <h4>Zero-Noise Valgrind Ir</h4>
            <p>All runtime and compile numbers are measured on Google Colab Linux x86_64 via Valgrind instruction counting (<code>Ir</code>). Instruction counts are invariant to shared-cloud CPU generation, turbo boost, and neighbor load (0.00% noise).</p>
          </div>
          <div class="method-card">
            <h4>Honest Trade-Off</h4>
            <p><code>Ir</code> measures work executed, not wall-clock time. Microarchitectural effects — IPC, branch prediction, cache latency, memory bandwidth, and SIMD width — are not captured by instruction count alone.</p>
          </div>
          <div class="method-card">
            <h4>c-O3 vs c-O2 &amp; Same-Tier Fairness</h4>
            <p><code>c-O3</code> (<code>clang -O3</code>, baseline x86_64 CPU without <code>-march=native</code>) is the C baseline for <code>kizu-direct --opt</code>, historical <code>kizu-llvm --opt</code>, and <code>rust -O3</code> (<code>-C opt-level=3</code>), while <code>c-O2</code> (<code>clang -O2</code>) is kept alongside as the conservative C baseline. Compile, Cache, and History strictly separate <code>Debug</code> and <code>Opt</code> tiers so optimization levels are never mixed.</p>
          </div>
          <div class="method-card">
            <h4>Auto Log Scale &amp; Exact Artifacts</h4>
            <p>Horizontal bar charts automatically switch to <code>Log</code> scale when <code>max / median &ge; 6</code> (toggleable via <code>Lin | Log</code>) so 10&times;&ndash;100&times; outliers never flatten smaller bars while right-hand labels always show exact values. Build cache measures inode-deduplicated bytes after cold <code>m40</code> (~28k LOC) builds.</p>
          </div>
        </div>
      </div>
      <div class="modal-section">
        <h3>Active Snapshot Toolchain</h3>
        <div class="kv-grid">${kvHtml}</div>
      </div>`;
    openModal("Methodology & Toolchain", "Single-track Colab Linux x86_64 deterministic benchmarks", html, opener);
  }

  function openRuntimeModal(opener) {
    const snap = currentSnap();
    if (!snap || !snap.runtime) return;
    const variants = snap.runtime.variants || {};
    const programs = snapshotPrograms(variants);
    const useO3 = hasRuntimeBaseO3(snap);
    const baseLabel = useO3 ? "c-O3" : "c-O2";
    const keys = state.data.runtime_variants.filter((v) => variants[v]);
    const bestByProg = {};
    programs.forEach((p) => {
      const vals = keys.map((v) => variants[v].programs[p] && variants[v].programs[p].ir).filter((x) => x !== null && x !== undefined);
      bestByProg[p] = vals.length ? Math.min(...vals) : null;
    });

    const rows = keys
      .map((v) => {
        const e = variants[v];
        const cells = programs
          .map((p) => {
            const c = e.programs[p];
            if (!c || c.ir === null) return `<td>—</td>`;
            const best = bestByProg[p] !== null && c.ir === bestByProg[p] ? "best" : "";
            const pr = progRatio(c, useO3);
            const r = pr !== null && pr !== undefined ? ` <span class="detail-muted">(${pr.toFixed(2)}×)</span>` : "";
            return `<td class="${best}">${fmtIrShort(c.ir)}${r}</td>`;
          })
          .join("");
        const gmVal = runtimeRatio(e, useO3);
        const gm = gmVal !== null && gmVal !== undefined ? `${gmVal.toFixed(2)}×` : "—";
        return `<tr>
          <td><span class="variant-inline"><span class="bar-dot" style="background:${colorOf(v)}"></span><strong>${esc(runtimeLabel(v))}</strong></span></td>
          ${cells}
          <td><strong>${gm}</strong></td>
          <td>${fmtKb(e.geomean_text_bytes)}</td>
          <td>${e.spill_total !== null ? e.spill_total.toLocaleString() : "—"}</td>
        </tr>`;
      })
      .join("");

    const html = `<div class="modal-section">
      <h3>Runtime Valgrind Ir, .text &amp; Spills (--opt / -O3 / -O2 / ReleaseFast)</h3>
      <p class="modal-note">Executed instructions (Ir) and ratio vs <code>${esc(baseLabel)}</code> (baseline CPU) across the ${programs.length} benchmarks in this snapshot.</p>
      <div class="table-scroll">
        <table class="detail-table">
          <thead><tr><th>Variant</th>${programs.map((p) => `<th>${esc(p)}</th>`).join("")}<th>Geo vs ${esc(baseLabel)}</th><th>.text geo</th><th>Spills</th></tr></thead>
          <tbody>${rows}</tbody>
        </table>
      </div>
    </div>`;
    openModal("Runtime Details", `${snapLabel(snap)} · ${snap.id}`, html, opener);
  }

  function openCompileModal(opener) {
    const snap = currentSnap();
    if (!snap || !snap.compiler) return;
    const phases = snap.compiler.phases || {};
    const cv = state.data.compile_variants || {};
    const defs = [
      ["cold", "Debug Tier — Cold Build", cv.debug || [], "rust-debug"],
      ["cold", "Opt Tier — Cold Build", cv.opt || [], "rust-release"],
      ["edit", "Debug Tier — 1-Function Edit", cv.debug || [], "rust-debug"],
      ["edit", "Opt Tier — 1-Function Edit", cv.opt || [], "rust-release"],
      ["noop", "Debug Tier — Unchanged Rebuild", cv.debug || [], "rust-debug"],
      ["noop", "Opt Tier — Unchanged Rebuild", cv.opt || [], "rust-release"],
      ["check", "Type-Check Only", cv.check || [], "rust-check"]
    ];

    const sections = defs
      .map(([ph, title, keys, rustKey]) => {
        const pm = phases[ph] || {};
        const rustRef = pm[rustKey] && pm[rustKey].ir;
        const present = keys.filter((k) => pm[k]);
        if (!present.length) return "";
        const rows = present
          .map((k) => {
            const e = pm[k];
            const irStr = e.ir !== null && e.ir !== undefined ? e.ir.toLocaleString() : `— (${esc(e.reason || "n/a")})`;
            const ratio = e.ir && rustRef ? `${(e.ir / rustRef).toFixed(2)}×` : "—";
            return `<tr>
              <td><span class="variant-inline"><span class="bar-dot" style="background:${colorOf(k)}"></span>${esc(compileLabel(k))}</span></td>
              <td>${irStr}${e.reused_from ? `<br><small>Recorded in ${esc(e.reused_from)}</small>` : ""}</td>
              <td>${e.ir ? fmtIr(e.ir) : "—"}</td>
              <td>${ratio}</td>
            </tr>`;
          })
          .join("");
        return `<div class="modal-section">
          <h3>${esc(title)}</h3>
          <div class="table-scroll">
            <table class="detail-table">
              <thead><tr><th>Toolchain</th><th>Exact Ir</th><th>Compact</th><th>vs ${esc(compileLabel(rustKey))}</th></tr></thead>
              <tbody>${rows}</tbody>
            </table>
          </div>
        </div>`;
      })
      .join("");

    openModal("Compile Valgrind Ir Details", `${snapLabel(snap)} · ${snap.scale}`, sections, opener);
  }

  function openCacheModal(opener) {
    const snap = currentSnap();
    if (!snap) return;
    const cache = (snap.compiler && snap.compiler.cache) || {};
    const cv = state.data.compile_variants || {};
    const buildCacheTable = (title, keys) => {
      const present = keys.filter((k) => cache[k]);
      if (!present.length) return "";
      const rows = present
        .map((k) => {
          const e = cache[k];
          return `<tr>
            <td><span class="variant-inline"><span class="bar-dot" style="background:${colorOf(k)}"></span>${esc(compileLabel(k))}</span></td>
            <td>${e.total_mb.toFixed(2)} MB</td>
            <td>${e.project_mb.toFixed(2)} MB</td>
            <td>${e.seed_mb.toFixed(2)} MB</td>
            <td>${e.files.toLocaleString()}</td>
          </tr>`;
        })
        .join("");
      return `<div class="modal-section">
        <h3>${esc(title)}</h3>
        <div class="table-scroll">
          <table class="detail-table">
            <thead><tr><th>Toolchain</th><th>Total</th><th>Project Delta</th><th>Seed</th><th>Files</th></tr></thead>
            <tbody>${rows}</tbody>
          </table>
        </div>
      </div>`;
    };

    const variants = (snap.runtime && snap.runtime.variants) || {};
    const codegenRows = state.data.runtime_variants
      .filter((v) => variants[v])
      .map((v) => {
        const e = variants[v];
        return `<tr>
          <td><span class="variant-inline"><span class="bar-dot" style="background:${colorOf(v)}"></span>${esc(runtimeLabel(v))}</span></td>
          <td>${fmtKb(e.geomean_text_bytes)}</td>
          <td>${fmtKb(e.geomean_binary_bytes)}</td>
          <td>${e.spill_total !== null ? e.spill_total.toLocaleString() : "—"}</td>
        </tr>`;
      })
      .join("");

    const html = `
      ${buildCacheTable(`Debug Tier Build Cache (${snap.scale})`, cv.debug || [])}
      ${buildCacheTable(`Opt Tier Build Cache (${snap.scale})`, cv.opt || [])}
      <div class="modal-section">
        <h3>Runtime Codegen Size &amp; Register Spills (--opt / -O3 / -O2 / ReleaseFast)</h3>
        <div class="table-scroll">
          <table class="detail-table">
            <thead><tr><th>Variant</th><th>Geomean .text</th><th>Geomean Binary</th><th>Total Spills</th></tr></thead>
            <tbody>${codegenRows}</tbody>
          </table>
        </div>
      </div>`;
    openModal("Cache & Codegen Details", `${snapLabel(snap)} · ${snap.id}`, html, opener);
  }

  function openHistoryModal(opener) {
    const snaps = state.data.snapshots;
    const useO3 = snaps.length ? hasRuntimeBaseO3(snaps[snaps.length - 1]) : false;
    const baseLabel = useO3 ? "c-O3" : "c-O2";
    const rows = snaps
      .slice()
      .reverse()
      .map((s) => {
        const v = (s.runtime && s.runtime.variants) || {};
        const cold = (s.compiler && s.compiler.phases && s.compiler.phases.cold) || {};
        const edit = (s.compiler && s.compiler.phases && s.compiler.phases.edit) || {};
        const cache = (s.compiler && s.compiler.cache) || {};
        const klR = classicRuntimeRatio(v["kizu-llvm"], useO3);
        const kdR = classicRuntimeRatio(v["kizu-direct"], useO3);
        const kl = klR !== null && klR !== undefined ? `${klR.toFixed(2)}×` : "—";
        const kd = kdR !== null && kdR !== undefined ? `${kdR.toFixed(2)}×` : "—";
        const kdCold = cold["kizu-direct"] && cold["kizu-direct"].ir ? fmtIrShort(cold["kizu-direct"].ir) : "—";
        const kdEdit = edit["kizu-direct"] && edit["kizu-direct"].ir ? fmtIrShort(edit["kizu-direct"].ir) : "—";
        const kdCache = cache["kizu-direct"] ? fmtMb(cache["kizu-direct"].total_mb) : "—";
        const kdSpill = v["kizu-direct"] && v["kizu-direct"].spill_total !== null ? v["kizu-direct"].spill_total.toLocaleString() : "—";
        return `<tr>
          <td><button type="button" class="run-row-btn" data-pick-snap="${esc(s.id)}">${esc(snapLabel(s))}</button></td>
          <td>${esc(shortDate(s))}</td>
          <td>${kl}</td>
          <td>${kd}</td>
          <td>${kdCold}</td>
          <td>${kdEdit}</td>
          <td>${kdCache}</td>
          <td>${kdSpill}</td>
        </tr>`;
      })
      .join("");

    const html = `<div class="modal-section">
      <h3>Canonical Colab Snapshots (${snaps.length})</h3>
      <p class="modal-note">Click any snapshot to inspect it in the cockpit. Runtime ratios cover the six classic benchmarks vs <code>${esc(baseLabel)}</code>; compile &amp; cache columns show debug tier (<code>kizu-direct (debug)</code>).</p>
      <div class="table-scroll">
        <table class="detail-table">
          <thead><tr><th>Snapshot</th><th>Date</th><th>llvm --opt</th><th>direct --opt</th><th>direct (dbg) cold</th><th>direct (dbg) 1-fn</th><th>dbg cache</th><th>direct spills</th></tr></thead>
          <tbody>${rows}</tbody>
        </table>
      </div>
    </div>`;
    openModal("Deterministic History", "Single-track progression from v0.10.0 to main", html, opener);
    modalBody.querySelectorAll("[data-pick-snap]").forEach((btn) => {
      btn.addEventListener("click", () => {
        state.snapId = btn.getAttribute("data-pick-snap");
        document.getElementById("snap-select").value = state.snapId;
        renderAll();
        closeModal();
      });
    });
  }

  function renderAll() {
    const snap = currentSnap();
    if (!snap) return;
    renderKpis(snap);
    renderRuntime(snap);
    renderCompile(snap);
    renderCacheCodegen(snap);
    renderHistory(snap);
  }

  document.getElementById("snap-select").addEventListener("change", (e) => {
    state.snapId = e.target.value;
    renderAll();
  });

  document.getElementById("btn-method").addEventListener("click", (e) => {
    openMethodModal(e.currentTarget);
  });

  document.getElementById("track-pill").addEventListener("click", (e) => {
    openMethodModal(e.currentTarget);
  });

  document.querySelectorAll("[data-expand]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const kind = btn.getAttribute("data-expand");
      if (kind === "runtime") openRuntimeModal(btn);
      else if (kind === "compile") openCompileModal(btn);
      else if (kind === "cache") openCacheModal(btn);
      else if (kind === "history") openHistoryModal(btn);
    });
  });

  modalClose.addEventListener("click", closeModal);

  modalBackdrop.addEventListener("pointerdown", (e) => {
    state.backdropDown = e.target === modalBackdrop;
  });

  modalBackdrop.addEventListener("click", (e) => {
    if (Date.now() - state.modalOpenedAt < 260) return;
    if (state.backdropDown && e.target === modalBackdrop) {
      closeModal();
    }
    state.backdropDown = false;
  });

  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && !modalBackdrop.hidden) {
      closeModal();
    }
  });

  fetch("data.json")
    .then((res) => {
      if (!res.ok) throw new Error("HTTP " + res.status);
      return res.json();
    })
    .then((data) => {
      state.data = data;
      populateSnapshotSelect();
      renderAll();
    })
    .catch((err) => {
      document.getElementById("body-runtime").innerHTML = `<div class="empty-box">Failed to load <code>data.json</code>: ${esc(err.message)}</div>`;
    });
})();
