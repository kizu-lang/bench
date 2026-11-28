(function () {
  "use strict";

  const COLORS = {
    "kizu-llvm": "#e84800",
    "kizu-check": "#e84800",
    "kizu-direct": "#1d4ed8",
    "rust": "#b45309",
    "rust-debug": "#b45309",
    "rust-check": "#b45309",
    "c-O2": "#4b5563",
    "c-O0": "#6b7280",
    "c-check": "#4b5563",
    "zig-fast": "#6d7a58",
    "zig-debug": "#6d7a58",
    "zig-check": "#6d7a58",
    "go": "#2d7a88",
    "go-noopt": "#4e96a3",
    "go-vet": "#2d7a88"
  };

  const PROG_SHORT = {
    fib: "fib",
    sieve: "sieve",
    matmul: "mat",
    collatz: "col",
    nbody: "nbody",
    binarytrees: "bt"
  };

  const state = {
    data: null,
    snapId: null,
    rtView: "geomean",
    cpPhase: "cold",
    caMode: "cache",
    caField: "total_mb",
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
    const maxVal = Math.max(opts.minMax || 0.0001, ...rows.map((r) => r.value));
    const refPct = opts.refVal !== undefined && opts.refVal <= maxVal ? (opts.refVal / maxVal) * 100 : null;
    const html = rows
      .map((r) => {
        const pct = Math.max(0.8, Math.min(100, (r.value / maxVal) * 100));
        const refMark = refPct !== null ? `<span class="bar-ref" style="left:${refPct.toFixed(2)}%"></span>` : "";
        const sub = r.sub ? `<span class="bar-val-sub">${esc(r.sub)}</span>` : "";
        return `<div class="bar-row ${variantClass(r.name)}" data-tip="${esc(r.tip)}">
          <div class="bar-name"><span>${esc(r.name)}</span><span class="bar-dot" style="background:${colorOf(r.name)}"></span></div>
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
        const tip = `<strong>${esc(s.name)}</strong><br>${esc(opts.tipLabels ? opts.tipLabels[idx] : xLabels[idx])}<br>${esc(opts.yFmt(v))}`;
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

    let kpi1 = { label: "Runtime Ir vs C", tag: "kizu-llvm", val: "—", cls: "accent", delta: "no runtime Ir" };
    if (rt["kizu-llvm"] && rt["kizu-llvm"].ir_ratio_vs_c !== null) {
      const kl = rt["kizu-llvm"].ir_ratio_vs_c;
      const kd = rt["kizu-direct"] && rt["kizu-direct"].ir_ratio_vs_c !== null ? `${rt["kizu-direct"].ir_ratio_vs_c.toFixed(2)}×` : "—";
      const ru = rt["rust"] && rt["rust"].ir_ratio_vs_c !== null ? `${rt["rust"].ir_ratio_vs_c.toFixed(2)}×` : "—";
      kpi1 = {
        label: "Runtime Ir vs C",
        tag: "kizu-llvm",
        val: `${kl.toFixed(2)}×`,
        cls: "accent",
        delta: `direct ${kd} · rust ${ru}`
      };
    }

    let kpi2 = { label: `Cold Compile Ir (${scale})`, tag: "kizu-direct", val: "—", cls: "cobalt", delta: "no cold Ir" };
    const cold = phases.cold || {};
    const kdCold = cold["kizu-direct"] && cold["kizu-direct"].ir;
    const ruCold = cold["rust-debug"] && cold["rust-debug"].ir;
    if (kdCold) {
      const delta = ruCold ? `rust-dbg ${fmtIrShort(ruCold)} (${(ruCold / kdCold).toFixed(1)}× more)` : "callgrind Ir";
      kpi2 = {
        label: `Cold Compile Ir (${scale})`,
        tag: "kizu-direct",
        val: fmtIr(kdCold),
        cls: "cobalt",
        delta
      };
    }

    let kpi3 = { label: `Edit / No-op Ir (${scale})`, tag: "kizu-direct", val: "—", cls: "", delta: "no incremental Ir" };
    const edit = phases.edit || {};
    const noop = phases.noop || {};
    const kdEdit = edit["kizu-direct"] && edit["kizu-direct"].ir;
    const kdNoop = noop["kizu-direct"] && noop["kizu-direct"].ir;
    const ruEdit = edit["rust-debug"] && edit["rust-debug"].ir;
    if (kdEdit) {
      const parts = [];
      if (kdNoop) parts.push(`noop ${fmtIrShort(kdNoop)}`);
      if (ruEdit) parts.push(`rust 1-fn ${fmtIrShort(ruEdit)}`);
      kpi3 = {
        label: `Edit / No-op Ir (${scale})`,
        tag: "kizu-direct",
        val: fmtIr(kdEdit),
        cls: "",
        delta: parts.join(" · ") || "1-fn edit Ir"
      };
    }

    let kpi4 = { label: `Build Cache (${scale})`, tag: "kizu-direct", val: "—", cls: "", delta: "no cache data" };
    const kdCache = cache["kizu-direct"] || cache["kizu-llvm"];
    const ruCache = cache["rust-debug"];
    if (kdCache) {
      const delta = ruCache
        ? `rust target/ ${fmtMb(ruCache.total_mb)} (${(ruCache.total_mb / Math.max(0.001, kdCache.total_mb)).toFixed(1)}×)`
        : `${kdCache.files} files`;
      kpi4 = {
        label: `Build Cache (${scale})`,
        tag: cache["kizu-direct"] ? "kizu-direct" : "kizu-llvm",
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
    const programs = state.data.programs;
    const allKeys = state.data.runtime_variants.filter((v) => variants[v]);
    const irKeys = allKeys.filter((v) => variants[v].ir_ratio_vs_c !== null && variants[v].ir_ratio_vs_c !== undefined);
    const missingIr = allKeys.filter((v) => !irKeys.includes(v));
    const sortedKeys = irKeys.slice().sort((a, b) => variants[a].ir_ratio_vs_c - variants[b].ir_ratio_vs_c);

    sub.textContent = state.rtView === "geomean" ? "Callgrind Ir vs C -O2 · lower is fewer" : "Callgrind B Ir · lower is fewer";

    let contentHtml = "";
    if (!sortedKeys.length) {
      contentHtml = `<div class="empty-box">No Callgrind Ir runtime measurements in this snapshot.</div>`;
    } else if (state.rtView === "geomean") {
      const rows = sortedKeys.map((v) => {
        const entry = variants[v];
        const ratio = entry.ir_ratio_vs_c;
        const lines = programs.map((p) => {
          const cell = entry.programs[p];
          if (!cell || cell.ir === null) return `${p}: —`;
          const r = cell.ir_ratio_vs_c !== null ? ` (${cell.ir_ratio_vs_c.toFixed(2)}×)` : "";
          return `${p}: ${fmtIr(cell.ir)}${r}`;
        });
        return {
          name: v,
          value: ratio,
          label: `${ratio.toFixed(2)}×`,
          sub: fmtIrShort(entry.geomean_ir),
          tip: `<strong>${esc(v)}</strong> · geomean ${ratio.toFixed(3)}× C -O2 (${fmtIr(entry.geomean_ir)})<br>${lines.join("<br>")}`
        };
      });
      contentHtml = buildBarsHtml(rows, { refVal: 1.0, minMax: 1.2 });
    } else {
      const bestByProg = {};
      programs.forEach((p) => {
        const vals = sortedKeys.map((v) => variants[v].programs[p] && variants[v].programs[p].ir).filter((x) => x !== null && x !== undefined);
        bestByProg[p] = vals.length ? Math.min(...vals) : null;
      });
      const bestGm = Math.min(...sortedKeys.map((v) => variants[v].ir_ratio_vs_c));
      const trs = sortedKeys
        .map((v) => {
          const entry = variants[v];
          const tds = programs
            .map((p) => {
              const c = entry.programs[p];
              if (!c || c.ir === null) return `<td>—</td>`;
              const isBest = bestByProg[p] !== null && c.ir === bestByProg[p];
              const tip = `<strong>${esc(v)} · ${esc(p)}</strong><br>Ir: ${c.ir.toLocaleString()}${c.ir_ratio_vs_c !== null ? ` (${c.ir_ratio_vs_c.toFixed(2)}× C -O2)` : ""}<br>.text: ${fmtKb(c.text_bytes)} · spills: ${c.spill_count}`;
              return `<td class="${isBest ? "best" : ""}" data-tip="${esc(tip)}">${fmtIrShort(c.ir)}</td>`;
            })
            .join("");
          const gmBest = Math.abs(entry.ir_ratio_vs_c - bestGm) < 0.0005;
          return `<tr class="${variantClass(v)}">
            <td><span class="variant-inline"><span class="bar-dot" style="background:${colorOf(v)}"></span>${esc(v)}</span></td>
            ${tds}
            <td class="geo-col ${gmBest ? "best" : ""}">${entry.ir_ratio_vs_c.toFixed(2)}×</td>
          </tr>`;
        })
        .join("");

      contentHtml = `<div class="matrix-wrap">
        <table class="matrix-table">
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
          <span>6-bench Valgrind Callgrind Ir &middot; dashed = 1.00× C -O2</span>
        </div>
        <div class="quad-foot-right">${note}</div>
      </div>`;
    bindTips(body);
  }

  function renderCompile(snap) {
    const body = document.getElementById("body-compile");
    const sub = document.getElementById("sub-compile");
    const ctrlPhase = document.getElementById("ctrl-cp-phase");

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
        renderCompile(snap);
      },
      true
    );

    const cp = snap.compiler || {};
    const scale = cp.scale || snap.scale || "m40";
    const phaseMap = (cp.phases && cp.phases[state.cpPhase]) || {};
    const keys = state.cpPhase === "check" ? state.data.compile_variants.check : state.data.compile_variants.build;
    const present = keys.filter((k) => phaseMap[k] && phaseMap[k].ir !== null && phaseMap[k].ir !== undefined);
    const unavailable = keys.filter((k) => phaseMap[k] && (phaseMap[k].ir === null || phaseMap[k].ir === undefined));

    const rustKey = state.cpPhase === "check" ? "rust-check" : "rust-debug";
    const kizuKey = state.cpPhase === "check" ? "kizu-check" : "kizu-direct";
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
          `<strong>${esc(k)} · ${esc(scale)} · ${esc(state.cpPhase)}</strong>`,
          `Callgrind Ir: ${ir.toLocaleString()}`
        ];
        if (vsRust !== null) tipLines.push(`vs ${rustKey}: ${vsRust.toFixed(3)}×`);
        if (vsKizu !== null) tipLines.push(`vs ${kizuKey}: ${vsKizu.toFixed(3)}×`);
        return {
          name: k,
          value: ir,
          label: fmtIr(ir),
          sub: subTxt,
          tip: tipLines.join("<br>")
        };
      })
      .sort((a, b) => a.value - b.value);

    const locBySize = { m10: "~7k LOC", m40: "~28k LOC", m160: "~113k LOC" };
    sub.textContent = `${scale} (${locBySize[scale] || scale}) · Callgrind Ir`;

    const rightNote = unavailable.length
      ? `<span class="foot-pill">${esc(unavailable.join(", "))}: valgrind n/a</span>`
      : `<span>${rows.length} compilers</span>`;

    body.innerHTML = `${buildBarsHtml(rows, { minMax: 1e6 })}
      <div class="quad-foot">
        <div class="quad-foot-left">
          <span>sorted fewest Ir first &middot; ratio vs ${esc(rustRef ? rustKey : kizuKey)}</span>
        </div>
        <div class="quad-foot-right">${rightNote}</div>
      </div>`;
    bindTips(body);
  }

  function renderCacheCodegen(snap) {
    const body = document.getElementById("body-cache");
    const sub = document.getElementById("sub-cache");
    const ctrlMode = document.getElementById("ctrl-ca-mode");

    renderSeg(
      ctrlMode,
      [
        { id: "cache", label: "Cache MB" },
        { id: "text", label: ".text KB" },
        { id: "spills", label: "Spills" }
      ],
      state.caMode,
      (v) => {
        state.caMode = v;
        renderCacheCodegen(snap);
      },
      true
    );

    const cp = snap.compiler || {};
    const scale = cp.scale || snap.scale || "m40";

    if (state.caMode === "cache") {
      const cache = cp.cache || {};
      const present = state.data.compile_variants.build.filter((k) => cache[k]);
      const kizuRef = cache["kizu-direct"] || cache["kizu-llvm"];
      const refVal = kizuRef ? kizuRef[state.caField] : null;
      const rows = present
        .map((k) => {
          const e = cache[k];
          const val = e[state.caField];
          const ratio = refVal && refVal > 0 && k !== "kizu-direct" ? `${(val / refVal).toFixed(1)}×` : "";
          return {
            name: k,
            value: val,
            label: fmtMb(val),
            sub: ratio,
            tip: `<strong>${esc(k)} · ${esc(scale)}</strong><br>Total cache: ${e.total_mb.toFixed(2)} MB<br>Project delta: ${e.project_mb.toFixed(2)} MB<br>Seed: ${e.seed_mb.toFixed(2)} MB<br>Files: ${e.files.toLocaleString()}`
          };
        })
        .sort((a, b) => a.value - b.value);

      sub.textContent = `${scale} post-cold disk footprint`;
      body.innerHTML = `${buildBarsHtml(rows, { minMax: 0.5 })}
        <div class="quad-foot">
          <div class="quad-foot-left">
            <span>${state.caField === "project_mb" ? "project delta" : "total cache"} &middot; ratio vs kizu-direct</span>
          </div>
          <div class="quad-foot-right">
            <button type="button" class="inline-btn" data-toggle-cafield="1">${state.caField === "total_mb" ? "Show delta" : "Show total"}</button>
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
    const programs = state.data.programs;
    const rtKeys = state.data.runtime_variants.filter((v) => variants[v]);

    if (state.caMode === "text") {
      const cRef = variants["c-O2"] && variants["c-O2"].geomean_text_bytes;
      const rows = rtKeys
        .filter((v) => variants[v].geomean_text_bytes !== null && variants[v].geomean_text_bytes !== undefined)
        .map((v) => {
          const e = variants[v];
          const ratio = cRef && v !== "c-O2" ? `${(e.geomean_text_bytes / cRef).toFixed(2)}×` : v === "c-O2" ? "base" : "";
          const lines = programs.map((p) => {
            const b = e.programs[p];
            return `${p}: ${fmtKb(b && b.text_bytes)} (bin ${fmtKb(b && b.binary_bytes)})`;
          });
          return {
            name: v,
            value: e.geomean_text_bytes / 1024,
            label: fmtKb(e.geomean_text_bytes),
            sub: ratio,
            tip: `<strong>${esc(v)} · geomean .text</strong><br>${lines.join("<br>")}`
          };
        })
        .sort((a, b) => a.value - b.value);

      sub.textContent = "6-bench geomean .text section";
      body.innerHTML = `${buildBarsHtml(rows, { minMax: 1 })}
        <div class="quad-foot">
          <div class="quad-foot-left"><span>ELF .text size &middot; ratio vs C -O2</span></div>
          <div class="quad-foot-right"><span>${rows.length} variants</span></div>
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
          value: e.spill_total,
          label: `${e.spill_total.toLocaleString()}`,
          sub: "spills",
          tip: `<strong>${esc(v)} · total stack spills</strong><br>${lines.join("<br>")}`
        };
      })
      .sort((a, b) => a.value - b.value);

    sub.textContent = "6-bench static stack spill count";
    body.innerHTML = `${buildBarsHtml(rows, { minMax: 10 })}
      <div class="quad-foot">
        <div class="quad-foot-left"><span>disassembled benchmark functions &middot; lower is fewer</span></div>
        <div class="quad-foot-right"><span>${rows.length} variants</span></div>
      </div>`;
    bindTips(body);
  }

  function renderHistory(snap) {
    const body = document.getElementById("body-history");
    const sub = document.getElementById("sub-history");
    const ctrlMetric = document.getElementById("ctrl-hi-metric");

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
      const keys = ["kizu-llvm", "kizu-direct", "rust", "c-O2"];
      const series = keys
        .map((k) => ({
          name: k,
          color: colorOf(k),
          points: snaps.map((s) => (s.runtime && s.runtime.variants[k] ? s.runtime.variants[k].ir_ratio_vs_c : null)),
          dashed: k === "c-O2",
          width: k.startsWith("kizu") ? 2.4 : 1.7
        }))
        .filter((s) => s.points.some((v) => v !== null && v !== undefined));

      sub.textContent = `${snaps.length} snapshot${snaps.length === 1 ? "" : "s"} · 0%-noise`;
      const legend = `<div class="legend-row">${series
        .map((s) => {
          const cur = s.points[selIdx >= 0 ? selIdx : s.points.length - 1];
          return `<span class="legend-item"><span class="bar-dot" style="background:${s.color}"></span>${esc(s.name)} <strong>${cur !== null && cur !== undefined ? cur.toFixed(2) + "×" : "—"}</strong></span>`;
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
          aria: "Runtime Callgrind Ir progression"
        })}</div>
      </div>
      <div class="quad-foot">
        <div class="quad-foot-left"><span>Colab Linux x86_64 &middot; single canonical track</span></div>
        <div class="quad-foot-right"><span class="foot-pill">0.00% noise</span></div>
      </div>`;
      bindTips(body);
      return;
    }

    if (state.hiMetric === "compile") {
      const specs = [
        { name: "kizu-direct", phase: "cold", key: "kizu-direct" },
        { name: "kizu-llvm", phase: "cold", key: "kizu-llvm" },
        { name: "rust-debug", phase: "cold", key: "rust-debug" },
        { name: "kizu-check", phase: "check", key: "kizu-check" }
      ];
      const series = specs
        .map((sp) => ({
          name: sp.name,
          color: colorOf(sp.name),
          points: snaps.map((s) => {
            const p = s.compiler && s.compiler.phases && s.compiler.phases[sp.phase];
            return p && p[sp.key] ? p[sp.key].ir : null;
          }),
          dashed: sp.phase === "check",
          width: sp.name.startsWith("kizu") ? 2.4 : 1.7
        }))
        .filter((s) => s.points.some((v) => v !== null && v !== undefined));

      sub.textContent = `${snap.scale} cold & check Ir · ${snaps.length} snapshots`;
      const legend = `<div class="legend-row">${series
        .map((s) => {
          const cur = s.points[selIdx >= 0 ? selIdx : s.points.length - 1];
          return `<span class="legend-item"><span class="bar-dot" style="background:${s.color}"></span>${esc(s.name)} <strong>${fmtIrShort(cur)}</strong></span>`;
        })
        .join("")}</div>`;

      body.innerHTML = `<div class="chart-box">
        ${legend}
        <div class="svg-stage">${buildTrendSvg(series, xLabels, {
          zeroBase: true,
          selectedIdx: selIdx,
          tipLabels,
          yFmt: (v) => fmtIrShort(v),
          aria: "Compile Callgrind Ir progression"
        })}</div>
      </div>
      <div class="quad-foot">
        <div class="quad-foot-left"><span>${esc(snap.scale)} Callgrind Ir &middot; single canonical track</span></div>
        <div class="quad-foot-right"><span class="foot-pill">0.00% noise</span></div>
      </div>`;
      bindTips(body);
      return;
    }

    const cacheKeys = ["kizu-direct", "kizu-llvm", "rust-debug", "zig-debug", "go-noopt"];
    const series = cacheKeys
      .map((k) => ({
        name: k,
        color: colorOf(k),
        points: snaps.map((s) => (s.compiler && s.compiler.cache && s.compiler.cache[k] ? s.compiler.cache[k].total_mb : null)),
        width: k.startsWith("kizu") ? 2.4 : 1.7
      }))
      .filter((s) => s.points.some((v) => v !== null && v !== undefined));

    sub.textContent = `${snap.scale} cache MB · ${snaps.length} snapshots`;
    const legend = `<div class="legend-row">${series
      .slice(0, 4)
      .map((s) => {
        const cur = s.points[selIdx >= 0 ? selIdx : s.points.length - 1];
        return `<span class="legend-item"><span class="bar-dot" style="background:${s.color}"></span>${esc(s.name)} <strong>${fmtMb(cur)}</strong></span>`;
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
      <div class="quad-foot-left"><span>exact deduplicated bytes &middot; single canonical track</span></div>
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
            <h4>Zero-Noise Callgrind Ir</h4>
            <p>All runtime and compile numbers are measured on Google Colab Linux x86_64 via <code>valgrind --tool=callgrind</code>, counting executed CPU instructions (<code>Ir</code>). Instruction counts are invariant to shared-cloud CPU generation, turbo boost, and neighbor load (0.00% noise).</p>
          </div>
          <div class="method-card">
            <h4>Honest Trade-Off</h4>
            <p><code>Ir</code> measures work executed, not wall-clock time. Microarchitectural effects — IPC, branch prediction, cache latency, memory bandwidth, and SIMD width — are not captured by instruction count alone.</p>
          </div>
          <div class="method-card">
            <h4>Exact Cache, .text &amp; Spills</h4>
            <p>Build cache sizes measure exact inode-deduplicated bytes after a cold <code>m40</code> (~28k LOC) build from warmed stdlib seeds. Codegen metrics record ELF <code>.text</code> bytes, binary size, and static stack spill instructions from disassembly.</p>
          </div>
          <div class="method-card">
            <h4>Pinned Fair Baselines</h4>
            <p><code>kizu</code>, <code>zig</code>, and <code>go</code> are pinned by SHA-256 in <code>kugi.toml</code> + <code>kugi.lock</code> alongside system <code>clang</code> and <code>rustc</code>/<code>cargo</code>. Every runtime benchmark prevents constant folding via <code>argc - 1</code> and verifies identical stdout.</p>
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
    const programs = state.data.programs;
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
            const r = c.ir_ratio_vs_c !== null ? ` <span class="detail-muted">(${c.ir_ratio_vs_c.toFixed(2)}×)</span>` : "";
            return `<td class="${best}">${fmtIrShort(c.ir)}${r}</td>`;
          })
          .join("");
        const gm = e.ir_ratio_vs_c !== null ? `${e.ir_ratio_vs_c.toFixed(2)}×` : "—";
        return `<tr>
          <td><span class="variant-inline"><span class="bar-dot" style="background:${colorOf(v)}"></span><strong>${esc(v)}</strong></span></td>
          ${cells}
          <td><strong>${gm}</strong></td>
          <td>${fmtKb(e.geomean_text_bytes)}</td>
          <td>${e.spill_total !== null ? e.spill_total.toLocaleString() : "—"}</td>
        </tr>`;
      })
      .join("");

    const html = `<div class="modal-section">
      <h3>Runtime Callgrind Ir, .text &amp; Spills</h3>
      <p class="modal-note">Executed instructions (Ir) and ratio vs <code>c-O2</code> across all 6 benchmarks.</p>
      <div class="table-scroll">
        <table class="detail-table">
          <thead><tr><th>Variant</th>${programs.map((p) => `<th>${esc(p)}</th>`).join("")}<th>Geomean</th><th>.text geo</th><th>Spills</th></tr></thead>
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
    const defs = [
      ["cold", "Cold Build (from warmed stdlib seed)", state.data.compile_variants.build],
      ["edit", "1-Function Edit (incremental rebuild)", state.data.compile_variants.build],
      ["noop", "Unchanged (no-op rebuild)", state.data.compile_variants.build],
      ["check", "Type-Check Only", state.data.compile_variants.check]
    ];

    const sections = defs
      .map(([ph, title, keys]) => {
        const pm = phases[ph] || {};
        const rustKey = ph === "check" ? "rust-check" : "rust-debug";
        const rustRef = pm[rustKey] && pm[rustKey].ir;
        const present = keys.filter((k) => pm[k]);
        if (!present.length) return "";
        const rows = present
          .map((k) => {
            const e = pm[k];
            const irStr = e.ir !== null && e.ir !== undefined ? e.ir.toLocaleString() : `— (${esc(e.reason || "n/a")})`;
            const ratio = e.ir && rustRef ? `${(e.ir / rustRef).toFixed(2)}×` : "—";
            return `<tr>
              <td><span class="variant-inline"><span class="bar-dot" style="background:${colorOf(k)}"></span>${esc(k)}</span></td>
              <td>${irStr}</td>
              <td>${e.ir ? fmtIr(e.ir) : "—"}</td>
              <td>${ratio}</td>
            </tr>`;
          })
          .join("");
        return `<div class="modal-section">
          <h3>${esc(title)}</h3>
          <div class="table-scroll">
            <table class="detail-table">
              <thead><tr><th>Toolchain</th><th>Exact Ir</th><th>Compact</th><th>vs ${esc(rustKey)}</th></tr></thead>
              <tbody>${rows}</tbody>
            </table>
          </div>
        </div>`;
      })
      .join("");

    openModal("Compile Callgrind Ir Details", `${snapLabel(snap)} · ${snap.scale}`, sections, opener);
  }

  function openCacheModal(opener) {
    const snap = currentSnap();
    if (!snap) return;
    const cache = (snap.compiler && snap.compiler.cache) || {};
    const cacheRows = state.data.compile_variants.build
      .filter((k) => cache[k])
      .map((k) => {
        const e = cache[k];
        return `<tr>
          <td><span class="variant-inline"><span class="bar-dot" style="background:${colorOf(k)}"></span>${esc(k)}</span></td>
          <td>${e.total_mb.toFixed(2)} MB</td>
          <td>${e.project_mb.toFixed(2)} MB</td>
          <td>${e.seed_mb.toFixed(2)} MB</td>
          <td>${e.files.toLocaleString()}</td>
        </tr>`;
      })
      .join("");

    const variants = (snap.runtime && snap.runtime.variants) || {};
    const codegenRows = state.data.runtime_variants
      .filter((v) => variants[v])
      .map((v) => {
        const e = variants[v];
        return `<tr>
          <td><span class="variant-inline"><span class="bar-dot" style="background:${colorOf(v)}"></span>${esc(v)}</span></td>
          <td>${fmtKb(e.geomean_text_bytes)}</td>
          <td>${fmtKb(e.geomean_binary_bytes)}</td>
          <td>${e.spill_total !== null ? e.spill_total.toLocaleString() : "—"}</td>
        </tr>`;
      })
      .join("");

    const html = `
      <div class="modal-section">
        <h3>Build Cache Footprint (${esc(snap.scale)})</h3>
        <div class="table-scroll">
          <table class="detail-table">
            <thead><tr><th>Toolchain</th><th>Total</th><th>Project Delta</th><th>Seed</th><th>Files</th></tr></thead>
            <tbody>${cacheRows}</tbody>
          </table>
        </div>
      </div>
      <div class="modal-section">
        <h3>Runtime Codegen Size &amp; Register Spills</h3>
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
    const rows = snaps
      .slice()
      .reverse()
      .map((s) => {
        const v = (s.runtime && s.runtime.variants) || {};
        const cold = (s.compiler && s.compiler.phases && s.compiler.phases.cold) || {};
        const edit = (s.compiler && s.compiler.phases && s.compiler.phases.edit) || {};
        const cache = (s.compiler && s.compiler.cache) || {};
        const kl = v["kizu-llvm"] && v["kizu-llvm"].ir_ratio_vs_c !== null ? `${v["kizu-llvm"].ir_ratio_vs_c.toFixed(2)}×` : "—";
        const kd = v["kizu-direct"] && v["kizu-direct"].ir_ratio_vs_c !== null ? `${v["kizu-direct"].ir_ratio_vs_c.toFixed(2)}×` : "—";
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
      <p class="modal-note">Click any snapshot to inspect it in the cockpit. All rows are 0%-noise Colab Linux x86_64 Callgrind Ir measurements.</p>
      <div class="table-scroll">
        <table class="detail-table">
          <thead><tr><th>Snapshot</th><th>Date</th><th>llvm Ir</th><th>direct Ir</th><th>direct cold</th><th>direct 1-fn</th><th>cache</th><th>direct spills</th></tr></thead>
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
