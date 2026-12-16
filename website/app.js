let totalTokens = 15572394;
let activeTokens = 4812090;
let costUSD = 14.82;
let mode = "all";
let range = "1D";
let collapsed = false;

const closedCounter = document.getElementById("closedCounter");
const heroCounter = document.getElementById("heroCounter");
const costReadout = document.getElementById("costReadout");
const windowTag = document.getElementById("windowTag");
const additionDrop = document.getElementById("additionDrop");
const openCard = document.getElementById("openCard");
const usagePane = document.getElementById("usagePane");
const ranksPane = document.getElementById("ranksPane");

function renderCounters() {
  const mult = range === "1D" ? 1 : range === "1W" ? 4.6 : 16.2;
  const base = mode === "all" ? totalTokens : activeTokens;
  const value = Math.round(base * mult).toLocaleString("en-US");
  closedCounter.textContent = totalTokens.toLocaleString("en-US");
  heroCounter.textContent = value;
  windowTag.textContent = range === "1D" ? "Today" : range === "1W" ? "7D" : "30D";
  const c = costUSD * mult;
  costReadout.textContent = c >= 100 ? `$${Math.round(c)}` : `$${c.toFixed(2)}`;
}

document.getElementById("simAddBtn").addEventListener("click", () => {
  const delta = 1248;
  additionDrop.textContent = `+ ${delta.toLocaleString("en-US")}`;
  additionDrop.classList.add("show");
  setTimeout(() => {
    totalTokens += delta;
    activeTokens += Math.round(delta * 0.42);
    costUSD += 0.04;
    renderCounters();
    additionDrop.classList.remove("show");
  }, 420);
});

const closedNotchBtn = document.getElementById("closedNotchBtn");

function toggleNotch() {
  collapsed = !collapsed;
  openCard.classList.toggle("collapsed", collapsed);
  if (closedNotchBtn) {
    closedNotchBtn.setAttribute("aria-expanded", String(!collapsed));
  }
}

closedNotchBtn.addEventListener("click", toggleNotch);
document.getElementById("toggleNotchBtn").addEventListener("click", toggleNotch);

const navToggle = document.getElementById("navToggle");
const navSheet = document.getElementById("navSheet");
const navScrim = document.getElementById("navScrim");

function setMenuOpen(open) {
  if (!navToggle || !navSheet || !navScrim) return;
  navSheet.classList.toggle("open", open);
  navScrim.classList.toggle("open", open);
  navToggle.setAttribute("aria-expanded", String(open));
  navToggle.setAttribute("aria-label", open ? "Close menu" : "Open menu");
}

if (navToggle && navSheet && navScrim) {
  navToggle.addEventListener("click", () => {
    setMenuOpen(!navSheet.classList.contains("open"));
  });
  navScrim.addEventListener("click", () => setMenuOpen(false));
  navSheet.querySelectorAll("a").forEach((a) => {
    a.addEventListener("click", () => setMenuOpen(false));
  });
  window.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && navSheet.classList.contains("open")) {
      setMenuOpen(false);
      navToggle.focus();
    }
  });
}

document.getElementById("tabGroup").addEventListener("click", (e) => {
  const btn = e.target.closest(".seg-btn");
  if (!btn) return;
  document.querySelectorAll("#tabGroup .seg-btn").forEach((b) => b.classList.remove("active"));
  btn.classList.add("active");
  const tab = btn.dataset.tab;
  usagePane.style.display = tab === "usage" ? "block" : "none";
  ranksPane.classList.toggle("active", tab === "ranks");
});

document.getElementById("modeGroup").addEventListener("click", (e) => {
  const btn = e.target.closest(".seg-btn");
  if (!btn) return;
  document.querySelectorAll("#modeGroup .seg-btn").forEach((b) => b.classList.remove("active"));
  btn.classList.add("active");
  mode = btn.dataset.mode;
  renderCounters();
});

const paths = {
  "1D": "M 0 68 C 55 66, 95 50, 140 52 C 190 54, 235 30, 285 34 C 340 38, 390 12, 440 10",
  "1W": "M 0 62 C 60 48, 105 58, 160 42 C 215 26, 265 36, 320 20 C 375 16, 405 10, 440 14",
  "1M": "M 0 72 C 65 68, 115 60, 175 48 C 235 40, 285 24, 350 18 C 395 14, 420 8, 440 8"
};

document.getElementById("rangeGroup").addEventListener("click", (e) => {
  const btn = e.target.closest(".seg-btn");
  if (!btn) return;
  document.querySelectorAll("#rangeGroup .seg-btn").forEach((b) => b.classList.remove("active"));
  btn.classList.add("active");
  range = btn.dataset.range;
  renderCounters();
  const d = paths[range];
  document.getElementById("curvePath").setAttribute("d", d);
  document.getElementById("areaPath").setAttribute("d", `${d} L 440 82 L 0 82 Z`);
});

const launchVideo = document.getElementById("launchVideo");
if (launchVideo && "IntersectionObserver" in window) {
  const observer = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        launchVideo.play().catch(() => {});
      } else {
        launchVideo.pause();
      }
    });
  }, { threshold: 0.45 });
  observer.observe(launchVideo);
}
