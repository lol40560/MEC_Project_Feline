(() => {
  "use strict";

  const RING_CIRCUMFERENCE = 2 * Math.PI * 28; // r=28 -> 175.93

  const state = {
    cats: [],
    selectedCatId: null,
    chartDays: 30,
    summary: null,
    alerts: [],
    events: [],
    activeScenario: null,
    charts: {
      visits: null,
      hydration: null,
    },
  };

  const els = {};

  function escapeHtml(value) {
    if (value === null || value === undefined) return "";
    return String(value)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function formatTaipeiDateTime(isoStr) {
    if (!isoStr) return "—";
    const d = new Date(isoStr);
    if (Number.isNaN(d.getTime())) return "—";
    const formatted = new Intl.DateTimeFormat("sv-SE", {
      timeZone: "Asia/Taipei",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
      hour12: false,
    }).format(d);
    return formatted.replace("T", " ");
  }

  function formatRelativeTime(isoStr) {
    if (!isoStr) return "";
    const d = new Date(isoStr);
    if (Number.isNaN(d.getTime())) return "";
    const diffMin = Math.round((Date.now() - d.getTime()) / 60000);
    if (diffMin < 1) return "just now";
    if (diffMin < 60) return `${diffMin}m ago`;
    const diffHrs = Math.round(diffMin / 60);
    if (diffHrs < 48) return `${diffHrs}h ago`;
    return `${Math.round(diffHrs / 24)}d ago`;
  }

  function formatNum(val, decimals = 1) {
    if (val === null || val === undefined || Number.isNaN(Number(val))) return "—";
    return Number(val).toLocaleString("en-US", {
      minimumFractionDigits: decimals,
      maximumFractionDigits: decimals,
    });
  }

  function computeRecent3d(dailySeries) {
    const recent = (dailySeries || []).slice(-3);
    if (recent.length === 0) {
      return { visits: null, duration: null, output: null, water: null };
    }
    const n = recent.length;
    const visits = recent.reduce((acc, d) => acc + (d.visit_count || 0), 0) / n;
    const output = recent.reduce((acc, d) => acc + (d.total_output_g || 0), 0) / n;
    const water = recent.reduce((acc, d) => acc + (d.total_water_ml || 0), 0) / n;

    let durWeighted = 0;
    let visitTotal = 0;
    for (const d of recent) {
      if (d.avg_duration_sec !== null && d.avg_duration_sec !== undefined && d.visit_count > 0) {
        durWeighted += d.avg_duration_sec * d.visit_count;
        visitTotal += d.visit_count;
      }
    }
    const duration = visitTotal > 0 ? durWeighted / visitTotal : null;
    return { visits, duration, output, water };
  }

  function applySignificantDelta(badgeEl, recent, baseline) {
    if (
      recent === null ||
      recent === undefined ||
      baseline === null ||
      baseline === undefined ||
      baseline <= 0
    ) {
      badgeEl.hidden = true;
      return;
    }
    const pct = ((recent - baseline) / baseline) * 100;
    if (Math.abs(pct) < 20) {
      badgeEl.hidden = true;
      return;
    }
    const sign = pct > 0 ? "+" : "";
    badgeEl.textContent = `${sign}${pct.toFixed(0)}%`;
    badgeEl.dataset.tone = pct > 0 ? "warning" : "critical";
    badgeEl.hidden = false;
  }

  async function fetchJson(url, options = {}) {
    const response = await fetch(url, options);
    if (!response.ok) {
      let detail = `HTTP ${response.status}`;
      try {
        const body = await response.json();
        if (body.detail) detail = body.detail;
      } catch (_) {
        // Ignore non-JSON error bodies
      }
      throw new Error(detail);
    }
    return response.json();
  }

  function showFeedback(title, message, showHint = false) {
    els.dashboardContent.hidden = true;
    els.dashboardFeedback.hidden = false;
    els.dashboardFeedback.innerHTML = `
      <h2>${escapeHtml(title)}</h2>
      <p>${escapeHtml(message)}</p>
      ${showHint ? '<p style="margin-top:8px;font-size:12px;">Use the Demo switcher below or tap + to register a cat.</p>' : ""}
    `;
  }

  function clearFeedback() {
    els.dashboardFeedback.hidden = true;
    els.dashboardContent.hidden = false;
  }

  function renderCatSelector() {
    if (!state.cats.length) {
      els.catSelector.innerHTML = '<option value="">No cats</option>';
      els.catSelector.disabled = true;
      els.catAvatar.textContent = "?";
      els.exportPdfLink.classList.add("is-disabled");
      return;
    }

    els.catSelector.disabled = false;
    els.catSelector.innerHTML = state.cats
      .map((c) => {
        const flag = c.current_status !== "NORMAL" ? ` · ${c.current_status}` : "";
        return `<option value="${escapeHtml(c.id)}">${escapeHtml(c.name)}${escapeHtml(flag)}</option>`;
      })
      .join("");
    els.catSelector.value = state.selectedCatId;

    const currentCat = state.cats.find((c) => c.id === state.selectedCatId);
    els.catAvatar.textContent = currentCat ? currentCat.name.charAt(0).toUpperCase() : "C";

    const pdfHref = `/api/v1/cats/${encodeURIComponent(state.selectedCatId)}/vet-report.pdf?days=30`;
    els.exportPdfLink.href = pdfHref;
    els.exportPdfLink.classList.remove("is-disabled");
    if (els.mobilePdfLink) {
      els.mobilePdfLink.href = pdfHref;
    }
  }

  function renderHeroAndSensor(summary) {
    const status = summary.current_status || "NORMAL";
    const cat = summary.cat;
    const dev = summary.device;
    const catName = cat.name || "Your cat";

    const cfgMap = {
      NORMAL: {
        label: "Normal",
        headline: `${catName} is doing well`,
        subtitle: "Urinary habits and water intake are steady within the 7-day rolling baseline.",
        progress: 1.0,
        stroke: "#2F6F5E",
        icon: '<path d="M5 13l4 4L19 7" stroke-linecap="round" stroke-linejoin="round" />',
      },
      WARNING: {
        label: "Watch",
        headline: "Watch: Hydration & output rising",
        subtitle: "A gradual upward trend appeared over the past 3 days — monitor closely and schedule a routine vet check.",
        progress: 0.68,
        stroke: "#B45309",
        icon: '<path d="M12 8v5M12 16.5h.01" stroke-linecap="round" />',
      },
      CRITICAL: {
        label: "Urgent",
        headline: "Urgent: Possible urinary blockage",
        subtitle: "Straining or a prolonged absence of litter visits was detected — check the litter box and contact a vet promptly.",
        progress: 0.28,
        stroke: "#DC2626",
        icon: '<path d="M12 7v6M12 16.5h.01" stroke-linecap="round" />',
      },
    };
    const cfg = cfgMap[status] || cfgMap.NORMAL;

    els.heroCard.setAttribute("data-status", status);
    els.heroStatusLabel.textContent = cfg.label;
    els.heroHeadline.textContent = cfg.headline;
    els.heroSubtitle.textContent = cfg.subtitle;

    const offset = RING_CIRCUMFERENCE * (1 - cfg.progress);
    els.heroRingProgress.style.strokeDashoffset = String(offset);
    els.heroRingIcon.setAttribute("stroke", cfg.stroke);
    els.heroRingIcon.innerHTML = cfg.icon;

    const metaParts = [];
    if (cat.breed) metaParts.push(cat.breed);
    if (cat.age_years !== null && cat.age_years !== undefined) metaParts.push(`${cat.age_years} yrs`);
    if (cat.baseline_weight_g) metaParts.push(`${(cat.baseline_weight_g / 1000).toFixed(2)} kg`);
    if (cat.medical_notes) metaParts.push(cat.medical_notes);
    els.heroMetaLine.textContent = metaParts.join(" · ");

    if (dev) {
      const pieces = [dev.id];
      if (dev.battery_pct !== null && dev.battery_pct !== undefined) {
        pieces.push(`${dev.battery_pct}% battery`);
      }
      if (dev.rssi_dbm !== null && dev.rssi_dbm !== undefined) {
        pieces.push(`${dev.rssi_dbm} dBm`);
      }
      if (dev.last_seen_at) {
        pieces.push(`synced ${formatRelativeTime(dev.last_seen_at)}`);
      } else {
        pieces.push("awaiting first sync");
      }
      els.sensorDot.classList.remove("is-offline");
      els.sensorFooterText.textContent = pieces.join(" · ");
      els.sensorFirmware.textContent = dev.firmware_version ? `v${dev.firmware_version}` : "";
    } else {
      els.sensorDot.classList.add("is-offline");
      els.sensorFooterText.textContent = "No sensor paired yet";
      els.sensorFirmware.textContent = "";
    }
  }

  function renderMetrics(summary) {
    const b7 = summary.baseline_7d || {};
    const recent = computeRecent3d(summary.daily_series);

    els.kpiVisitsVal.textContent = formatNum(recent.visits, 1);
    els.kpiVisitsBase.textContent = `vs ${formatNum(b7.mean_daily_visits, 1)}/day avg`;
    applySignificantDelta(els.kpiVisitsDelta, recent.visits, b7.mean_daily_visits);

    els.kpiDurationVal.textContent = formatNum(recent.duration, 0);
    els.kpiDurationBase.textContent =
      b7.avg_duration_sec !== null && b7.avg_duration_sec !== undefined
        ? `vs ${formatNum(b7.avg_duration_sec, 0)}s avg`
        : "vs — avg";
    applySignificantDelta(els.kpiDurationDelta, recent.duration, b7.avg_duration_sec);

    els.kpiOutputVal.textContent = formatNum(recent.output, 0);
    els.kpiOutputBase.textContent = `vs ${formatNum(b7.mean_daily_output_g, 0)}g avg`;
    applySignificantDelta(els.kpiOutputDelta, recent.output, b7.mean_daily_output_g);

    els.kpiWaterVal.textContent = formatNum(recent.water, 0);
    els.kpiWaterBase.textContent = `vs ${formatNum(b7.mean_daily_water_ml, 0)}mL avg`;
    applySignificantDelta(els.kpiWaterDelta, recent.water, b7.mean_daily_water_ml);
  }

  function renderAlerts(summary, allAlerts) {
    const active = summary.active_alerts || [];

    if (active.length === 0) {
      els.activeAlertsSection.hidden = true;
      els.activeAlertsSection.innerHTML = "";
    } else {
      els.activeAlertsSection.hidden = false;
      els.activeAlertsSection.innerHTML = active
        .map((alert) => {
          const isCritical = alert.severity === "CRITICAL";
          return `
            <article class="alert-card ${isCritical ? "is-critical" : ""}">
              <div class="alert-header">
                <div>
                  <div class="alert-badge-row">
                    <span class="alert-badge">${escapeHtml(alert.severity)}</span>
                    <span class="alert-time tabular-nums">${escapeHtml(formatTaipeiDateTime(alert.triggered_at))}</span>
                  </div>
                  <h2 class="alert-title">${escapeHtml(alert.title)}</h2>
                </div>
                <button
                  type="button"
                  data-ack-id="${escapeHtml(alert.id)}"
                  class="ack-btn"
                >
                  Acknowledge
                </button>
              </div>
              <p class="alert-message">${escapeHtml(alert.message)}</p>
              <div class="alert-action-box">
                <p class="alert-action-label">Recommended action</p>
                <p class="alert-action-text">${escapeHtml(alert.recommended_action)}</p>
              </div>
            </article>
          `;
        })
        .join("");

      els.activeAlertsSection.querySelectorAll(".ack-btn").forEach((btn) => {
        btn.addEventListener("click", () => handleAcknowledgeAlert(btn.dataset.ackId, btn));
      });
    }

    const history = allAlerts || [];
    els.alertHistorySummaryLabel.textContent = `Alert History (${history.length})`;

    if (history.length === 0) {
      els.alertHistoryList.innerHTML =
        '<p style="padding:12px 0 4px;margin:0;font-size:12.5px;color:#78716C;">No historical alerts recorded.</p>';
    } else {
      els.alertHistoryList.innerHTML = history
        .map((alert) => {
          const sevClass = alert.severity === "CRITICAL" ? "is-critical" : "is-warning";
          const ackLabel = alert.acknowledged_at
            ? `Ack ${formatTaipeiDateTime(alert.acknowledged_at)}`
            : "Active";
          return `
            <div class="history-row">
              <div>
                <span class="history-sev ${sevClass}">${escapeHtml(alert.severity)}</span>
                <strong style="font-size:12.5px;margin-left:6px;">${escapeHtml(alert.title)}</strong>
                <div style="font-size:12px;color:#78716C;margin-top:2px;">${escapeHtml(alert.message)}</div>
              </div>
              <div class="tabular-nums" style="font-size:11.5px;color:#78716C;text-align:right;flex-shrink:0;">
                <div>${escapeHtml(formatTaipeiDateTime(alert.triggered_at))}</div>
                <div>${escapeHtml(ackLabel)}</div>
              </div>
            </div>
          `;
        })
        .join("");
    }
  }

  function renderCharts(summary) {
    if (typeof window.Chart === "undefined") {
      return;
    }

    const fullSeries = summary.daily_series || [];
    const sliced = fullSeries.slice(-state.chartDays);
    const labels = sliced.map((d) => d.date.slice(5));
    const visits = sliced.map((d) => d.visit_count);
    const durations = sliced.map((d) => d.avg_duration_sec);
    const baselineVisits = Number(summary.baseline_7d?.mean_daily_visits || 0);
    const baselineLine = sliced.map(() => baselineVisits);
    const outputs = sliced.map((d) => d.total_output_g);
    const waters = sliced.map((d) => d.total_water_ml);

    if (state.charts.visits) state.charts.visits.destroy();
    if (state.charts.hydration) state.charts.hydration.destroy();

    const fontSpec = {
      family: '-apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", sans-serif',
      size: 11,
    };

    const tooltipStyle = {
      backgroundColor: "#1C1917",
      titleColor: "#FAF8F5",
      bodyColor: "#E7E5E4",
      cornerRadius: 10,
      padding: 10,
      displayColors: true,
      boxPadding: 4,
    };

    const visitsCtx = document.getElementById("chart-visits-duration").getContext("2d");
    state.charts.visits = new window.Chart(visitsCtx, {
      data: {
        labels,
        datasets: [
          {
            type: "bar",
            label: "Daily Visits",
            data: visits,
            backgroundColor: "rgba(47, 111, 94, 0.22)",
            borderColor: "#2F6F5E",
            borderWidth: 1,
            borderRadius: 6,
            yAxisID: "yVisits",
            order: 2,
          },
          {
            type: "line",
            label: "7d Baseline",
            data: baselineLine,
            borderColor: "#A8A29E",
            borderWidth: 1.5,
            borderDash: [5, 4],
            pointRadius: 0,
            fill: false,
            yAxisID: "yVisits",
            order: 1,
          },
          {
            type: "line",
            label: "Avg Duration (s)",
            data: durations,
            borderColor: "#B45309",
            backgroundColor: "rgba(180, 83, 9, 0.08)",
            borderWidth: 2,
            tension: 0.35,
            spanGaps: true,
            pointRadius: state.chartDays <= 7 ? 3 : 1.5,
            pointHoverRadius: 5,
            yAxisID: "yDuration",
            order: 0,
          },
        ],
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        interaction: { mode: "index", intersect: false },
        plugins: {
          tooltip: tooltipStyle,
          legend: {
            position: "bottom",
            labels: { boxWidth: 10, usePointStyle: true, font: fontSpec, color: "#78716C" },
          },
        },
        scales: {
          x: {
            border: { display: false },
            grid: { display: false },
            ticks: { font: fontSpec, color: "#78716C", maxRotation: 0, autoSkip: true, maxTicksLimit: 8 },
          },
          yVisits: {
            type: "linear",
            position: "left",
            beginAtZero: true,
            border: { display: false },
            ticks: { font: fontSpec, color: "#78716C", precision: 0 },
            grid: { color: "#F0ECE5" },
          },
          yDuration: {
            type: "linear",
            position: "right",
            beginAtZero: true,
            border: { display: false },
            ticks: { font: fontSpec, color: "#78716C" },
            grid: { drawOnChartArea: false },
          },
        },
      },
    });

    const hydrationCtx = document.getElementById("chart-output-water").getContext("2d");
    state.charts.hydration = new window.Chart(hydrationCtx, {
      type: "line",
      data: {
        labels,
        datasets: [
          {
            label: "Water Intake (mL)",
            data: waters,
            borderColor: "#2F6F5E",
            backgroundColor: "rgba(47, 111, 94, 0.10)",
            borderWidth: 2.2,
            tension: 0.35,
            fill: true,
            pointRadius: state.chartDays <= 7 ? 3 : 1.5,
            pointHoverRadius: 5,
          },
          {
            label: "Litter Output (g)",
            data: outputs,
            borderColor: "#C07A3E",
            backgroundColor: "rgba(192, 122, 62, 0.08)",
            borderWidth: 2.2,
            tension: 0.35,
            fill: true,
            pointRadius: state.chartDays <= 7 ? 3 : 1.5,
            pointHoverRadius: 5,
          },
        ],
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        interaction: { mode: "index", intersect: false },
        plugins: {
          tooltip: tooltipStyle,
          legend: {
            position: "bottom",
            labels: { boxWidth: 10, usePointStyle: true, font: fontSpec, color: "#78716C" },
          },
        },
        scales: {
          x: {
            border: { display: false },
            grid: { display: false },
            ticks: { font: fontSpec, color: "#78716C", maxRotation: 0, autoSkip: true, maxTicksLimit: 8 },
          },
          y: {
            beginAtZero: true,
            border: { display: false },
            ticks: { font: fontSpec, color: "#78716C" },
            grid: { color: "#F0ECE5" },
          },
        },
      },
    });
  }

  function renderEventsTable(events) {
    const total = (events || []).length;
    els.eventCountBadge.textContent = `${total} events in 30d`;

    const latest20 = (events || []).slice(-20).reverse();
    if (latest20.length === 0) {
      els.eventsTableBody.innerHTML = `
        <tr>
          <td colspan="6" style="text-align:center;color:#78716C;padding:20px;">
            No telemetry events recorded yet.
          </td>
        </tr>
      `;
      return;
    }

    const labels = {
      litter_visit: { name: "Litter Visit", dot: "is-litter" },
      water_intake: { name: "Water Intake", dot: "is-water" },
      heartbeat: { name: "Heartbeat", dot: "" },
    };

    els.eventsTableBody.innerHTML = latest20
      .map((ev) => {
        const meta = labels[ev.event_type] || { name: ev.event_type, dot: "" };
        return `
          <tr>
            <td>${escapeHtml(formatTaipeiDateTime(ev.timestamp))}</td>
            <td>
              <span class="event-type-tag">
                <span class="event-dot ${meta.dot}" aria-hidden="true"></span>
                ${escapeHtml(meta.name)}
              </span>
            </td>
            <td class="num-col">${ev.duration_sec !== null && ev.duration_sec !== undefined ? `${escapeHtml(ev.duration_sec)}s` : "—"}</td>
            <td class="num-col">${ev.delta_weight_g !== null && ev.delta_weight_g !== undefined ? `${formatNum(ev.delta_weight_g, 1)}g` : "—"}</td>
            <td class="num-col">${ev.water_ml !== null && ev.water_ml !== undefined ? `${formatNum(ev.water_ml, 1)}mL` : "—"}</td>
            <td class="num-col">${ev.cat_weight_g !== null && ev.cat_weight_g !== undefined ? `${formatNum(ev.cat_weight_g, 0)}g` : "—"}</td>
          </tr>
        `;
      })
      .join("");
  }

  async function loadCatDashboard(catId) {
    if (!catId) {
      showFeedback("No cats registered", "Tap + to register a cat profile.", true);
      return;
    }

    try {
      const [summary, alertsData, eventsData] = await Promise.all([
        fetchJson(`/api/v1/cats/${encodeURIComponent(catId)}/summary?days=30`),
        fetchJson(`/api/v1/cats/${encodeURIComponent(catId)}/alerts`),
        fetchJson(`/api/v1/cats/${encodeURIComponent(catId)}/events?days=30`),
      ]);

      state.summary = summary;
      state.alerts = alertsData.alerts || [];
      state.events = eventsData.events || [];

      clearFeedback();
      renderHeroAndSensor(summary);
      renderMetrics(summary);
      renderAlerts(summary, state.alerts);
      renderCharts(summary);
      renderEventsTable(state.events);
    } catch (err) {
      showFeedback("Unable to load telemetry", err.message || "Unexpected error.", false);
    }
  }

  async function refreshCatsList(preferredCatId = null) {
    const cats = await fetchJson("/api/v1/cats");
    state.cats = cats;

    if (preferredCatId && cats.some((c) => c.id === preferredCatId)) {
      state.selectedCatId = preferredCatId;
    } else if (state.selectedCatId && cats.some((c) => c.id === state.selectedCatId)) {
      // keep existing selection
    } else if (cats.some((c) => c.id === "cat-mochi-01")) {
      state.selectedCatId = "cat-mochi-01";
    } else if (cats.length > 0) {
      state.selectedCatId = cats[0].id;
    } else {
      state.selectedCatId = null;
    }

    renderCatSelector();
  }

  async function loadDemoScenario(scenario) {
    const demoBtns = document.querySelectorAll(".demo-pill");
    demoBtns.forEach((b) => {
      b.disabled = true;
    });
    els.demoStatusText.textContent = "Loading…";
    els.demoStatusText.hidden = false;

    try {
      const result = await fetchJson(
        `/api/v1/demo/load-scenario?scenario=${encodeURIComponent(scenario)}`,
        { method: "POST" }
      );
      state.activeScenario = scenario;
      demoBtns.forEach((b) => {
        b.setAttribute("aria-pressed", String(b.dataset.scenario === scenario));
      });

      await refreshCatsList(result.cat_id);
      await loadCatDashboard(result.cat_id);
      els.demoStatusText.hidden = true;
    } catch (err) {
      els.demoStatusText.textContent = "Error";
    } finally {
      demoBtns.forEach((b) => {
        b.disabled = false;
      });
    }
  }

  async function handleAcknowledgeAlert(alertId, buttonEl) {
    if (!alertId) return;
    buttonEl.disabled = true;
    buttonEl.textContent = "Saving…";

    try {
      await fetchJson(`/api/v1/alerts/${encodeURIComponent(alertId)}/acknowledge`, {
        method: "POST",
      });
      await refreshCatsList(state.selectedCatId);
      await loadCatDashboard(state.selectedCatId);
    } catch (_) {
      buttonEl.disabled = false;
      buttonEl.textContent = "Acknowledge";
    }
  }

  async function handleAddCatSubmit(event) {
    event.preventDefault();
    els.addCatError.hidden = true;

    const formData = new FormData(els.addCatForm);
    const name = String(formData.get("name") || "").trim();
    if (!name) {
      els.addCatError.textContent = "Please enter a cat name.";
      els.addCatError.hidden = false;
      return;
    }

    const payload = { household_id: "hh-8842", name };
    const breed = String(formData.get("breed") || "").trim();
    if (breed) payload.breed = breed;

    const ageStr = String(formData.get("age_years") || "").trim();
    if (ageStr !== "") payload.age_years = Number(ageStr);

    const weightStr = String(formData.get("baseline_weight_g") || "").trim();
    if (weightStr !== "") payload.baseline_weight_g = Number(weightStr);

    const notes = String(formData.get("medical_notes") || "").trim();
    if (notes) payload.medical_notes = notes;

    els.submitCatBtn.disabled = true;
    els.submitCatBtn.textContent = "Saving…";

    try {
      const created = await fetchJson("/api/v1/cats", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      els.addCatForm.reset();
      els.addCatDialog.close();
      await refreshCatsList(created.id);
      await loadCatDashboard(created.id);
    } catch (err) {
      els.addCatError.textContent = err.message || "Failed to save cat profile.";
      els.addCatError.hidden = false;
    } finally {
      els.submitCatBtn.disabled = false;
      els.submitCatBtn.textContent = "Save Cat";
    }
  }

  function cacheElements() {
    els.catAvatar = document.getElementById("cat-avatar");
    els.catSelector = document.getElementById("cat-selector");
    els.exportPdfLink = document.getElementById("export-pdf-link");
    els.mobilePdfLink = document.getElementById("mobile-pdf-link");

    els.addCatBtn = document.getElementById("add-cat-btn");
    els.addCatDialog = document.getElementById("add-cat-dialog");
    els.addCatForm = document.getElementById("add-cat-form");
    els.addCatError = document.getElementById("add-cat-error");
    els.closeCatDialogBtn = document.getElementById("close-cat-dialog-btn");
    els.cancelCatDialogBtn = document.getElementById("cancel-cat-dialog-btn");
    els.submitCatBtn = document.getElementById("submit-cat-btn");

    els.demoStatusText = document.getElementById("demo-status-text");
    els.dashboardFeedback = document.getElementById("dashboard-feedback");
    els.dashboardContent = document.getElementById("dashboard-content");

    els.heroCard = document.getElementById("hero-card");
    els.heroRingProgress = document.getElementById("hero-ring-progress");
    els.heroRingIcon = document.getElementById("hero-ring-icon");
    els.heroStatusLabel = document.getElementById("hero-status-label");
    els.heroHeadline = document.getElementById("hero-headline");
    els.heroSubtitle = document.getElementById("hero-subtitle");
    els.heroMetaLine = document.getElementById("hero-meta-line");

    els.sensorDot = document.getElementById("sensor-dot");
    els.sensorFooterText = document.getElementById("sensor-footer-text");
    els.sensorFirmware = document.getElementById("sensor-firmware");

    els.activeAlertsSection = document.getElementById("active-alerts-section");

    els.kpiVisitsVal = document.getElementById("kpi-visits-val");
    els.kpiVisitsDelta = document.getElementById("kpi-visits-delta");
    els.kpiVisitsBase = document.getElementById("kpi-visits-base");

    els.kpiDurationVal = document.getElementById("kpi-duration-val");
    els.kpiDurationDelta = document.getElementById("kpi-duration-delta");
    els.kpiDurationBase = document.getElementById("kpi-duration-base");

    els.kpiOutputVal = document.getElementById("kpi-output-val");
    els.kpiOutputDelta = document.getElementById("kpi-output-delta");
    els.kpiOutputBase = document.getElementById("kpi-output-base");

    els.kpiWaterVal = document.getElementById("kpi-water-val");
    els.kpiWaterDelta = document.getElementById("kpi-water-delta");
    els.kpiWaterBase = document.getElementById("kpi-water-base");

    els.alertHistorySummaryLabel = document.getElementById("alert-history-summary-label");
    els.alertHistoryList = document.getElementById("alert-history-list");
    els.eventCountBadge = document.getElementById("event-count-badge");
    els.eventsTableBody = document.getElementById("events-table-body");
  }

  function bindEvents() {
    els.catSelector.addEventListener("change", (e) => {
      state.selectedCatId = e.target.value;
      renderCatSelector();
      loadCatDashboard(state.selectedCatId);
    });

    document.querySelectorAll(".demo-pill").forEach((btn) => {
      btn.addEventListener("click", () => {
        loadDemoScenario(btn.dataset.scenario);
      });
    });

    document.querySelectorAll(".range-pill").forEach((btn) => {
      btn.addEventListener("click", () => {
        const days = Number(btn.dataset.days);
        if (!days || days === state.chartDays) return;
        state.chartDays = days;
        document.querySelectorAll(".range-pill").forEach((b) => {
          b.setAttribute("aria-pressed", String(Number(b.dataset.days) === days));
        });
        if (state.summary) {
          renderCharts(state.summary);
        }
      });
    });

    els.addCatBtn.addEventListener("click", () => {
      els.addCatError.hidden = true;
      els.addCatDialog.showModal();
      document.getElementById("cat-name-input").focus();
    });

    els.closeCatDialogBtn.addEventListener("click", () => els.addCatDialog.close());
    els.cancelCatDialogBtn.addEventListener("click", () => els.addCatDialog.close());
    els.addCatDialog.addEventListener("click", (e) => {
      if (e.target === els.addCatDialog) {
        els.addCatDialog.close();
      }
    });
    els.addCatForm.addEventListener("submit", handleAddCatSubmit);
  }

  async function init() {
    cacheElements();
    bindEvents();

    try {
      await refreshCatsList();
      if (state.selectedCatId) {
        await loadCatDashboard(state.selectedCatId);
      } else {
        showFeedback("No cats registered", "Get started by adding a cat profile or running a demo.", true);
      }
    } catch (err) {
      showFeedback("Connection error", err.message || "Could not reach backend API.", false);
    }
  }

  document.addEventListener("DOMContentLoaded", init);
})();
