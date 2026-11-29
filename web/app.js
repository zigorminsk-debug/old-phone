"use strict";

const $ = (id) => document.getElementById(id);
const statusDot = $("status-dot");

function humanBytes(n) {
  if (!n) return "—";
  const u = ["B", "KB", "MB", "GB", "TB"];
  let i = 0;
  while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
  return (n.toFixed(1)) + " " + u[i];
}

function fmtUptime(s) {
  if (!s) return "—";
  const d = Math.floor(s / 86400);
  const h = Math.floor((s % 86400) / 3600);
  const m = Math.floor((s % 3600) / 60);
  const parts = [];
  if (d) parts.push(d + "д");
  if (h || d) parts.push(h + "ч");
  parts.push(m + "м");
  return parts.join(" ");
}

function setBar(barId, pct) {
  const el = $(barId);
  if (el) el.style.setProperty("--v", Math.max(0, Math.min(100, pct)) + "%");
}

function render(t) {
  $("host").textContent = t.hostname || "old-phone";

  if (t.battery) {
    const pct = t.battery.percentage ?? 0;
    $("batt-pct").textContent = pct;
    const arc = $("batt-arc");
    const circ = 2 * Math.PI * 52;
    arc.style.strokeDashoffset = circ * (1 - pct / 100);
    let color = "#4ade80";
    if (pct <= 15) color = "#f87171";
    else if (pct <= 35) color = "#fbbf24";
    arc.style.stroke = color;

    const plugged = t.battery.plugged;
    const statusMap = { CHARGING: "🔌 Заряжается", FULL: "✅ Заряжен", DISCHARGING: "🔋 Разряжается" };
    $("batt-status").textContent = (plugged ? (statusMap[t.battery.status] || t.battery.status) : "🔋 Автономно");
    $("batt-temp").textContent = t.battery.temperature_c != null ? "🌡 " + t.battery.temperature_c + "°C" : "—";
  } else {
    $("batt-status").textContent = "termux-battery-status недоступен";
  }

  if (t.load1 != null) {
    const cores = (navigator.hardwareConcurrency) || 4;
    $("load1").textContent = "1м: " + t.load1.toFixed(2);
    $("load5").textContent = "5м: " + t.load5.toFixed(2);
    $("load15").textContent = "15м: " + t.load15.toFixed(2);
    setBar("load1", (t.load1 / cores) * 100);
    setBar("load5", (t.load5 / cores) * 100);
    setBar("load15", (t.load15 / cores) * 100);
  }

  if (t.mem_percent != null) {
    $("mem-pct").textContent = t.mem_percent + "%";
    $("mem-detail").textContent = humanBytes(t.mem_used) + " / " + humanBytes(t.mem_total);
    setBar("mem-bar", t.mem_percent);
  }
  if (t.storage_percent != null) {
    $("stor-pct").textContent = t.storage_percent + "%";
    $("stor-detail").textContent = humanBytes(t.storage_used) + " / " + humanBytes(t.storage_total);
    setBar("stor-bar", t.storage_percent);
  }
  if (t.uptime_seconds != null) $("uptime").textContent = fmtUptime(t.uptime_seconds);
}

// --- SSE ---
function connect() {
  const es = new EventSource("/api/events");
  es.onopen = () => { statusDot.className = "dot on"; };
  es.onmessage = (e) => {
    try { render(JSON.parse(e.data)); } catch (_) {}
  };
  es.onerror = () => { statusDot.className = "dot off"; };
}
connect();

// --- Действия ---
function log(msg, ok) {
  const el = $("action-log");
  const ts = new Date().toLocaleTimeString();
  el.innerHTML = `<span class="${ok ? "ok" : "err"}">[${ts}] ${msg}</span>`;
}

async function sendAction(action, args) {
  try {
    const r = await fetch("/api/action", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ action, args: args || {} }),
    });
    const data = await r.json();
    if (data.ok) log(`✓ ${action} ${args ? JSON.stringify(args) : ""}`.trim(), true);
    else log(`✗ ${data.error || "ошибка"}`, false);
  } catch (e) {
    log("✗ нет связи с хабом", false);
  }
}

document.querySelectorAll("button[data-action]").forEach((btn) => {
  btn.addEventListener("click", () => {
    const action = btn.dataset.action;
    const args = {};
    if (btn.dataset.state) args.state = btn.dataset.state;
    if (btn.dataset.ms) args.ms = parseInt(btn.dataset.ms, 10);
    if (action === "tts") args.text = $("tts-text").value;
    if (action === "notify") {
      args.title = $("notif-title").value;
      args.content = $("notif-text").value;
    }
    sendAction(action, args);
  });
});
