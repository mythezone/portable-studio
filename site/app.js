(function () {
  const RATIOS = {
    "3:2": {
      slug: "3-2",
      cls: "",
      res: "480x320",
      device: "RG351P / GBA",
      columns: 2,
      cards: [
        { kicker: "ACTION", title: "Pocket Shift" },
        { kicker: "UTILITY", title: "HW Inspector" },
        { kicker: "SHOWCASE", title: "UI Showcase" },
        { kicker: "BRIDGE", title: "Wi-Fi Deploy" },
      ],
    },
    "4:3": {
      slug: "4-3",
      cls: "ratio-4-3",
      res: "640x480",
      device: "RG35XX / RG40XX / CRT",
      columns: 2,
      cards: [
        { kicker: "ACTION", title: "Pocket Shift" },
        { kicker: "UTILITY", title: "HW Inspector" },
        { kicker: "SHOWCASE", title: "UI Showcase" },
        { kicker: "SDK", title: "3-Layer Input" },
      ],
    },
    "1:1": {
      slug: "1-1",
      cls: "ratio-1-1",
      res: "720x720",
      device: "RGB30 / RG CubeXX",
      columns: 2,
      cards: [
        { kicker: "ACTION", title: "Pocket Shift" },
        { kicker: "UTILITY", title: "HW Inspector" },
        { kicker: "SHOWCASE", title: "UI Showcase" },
        { kicker: "THEME", title: "5 WCAG Themes" },
      ],
    },
    "16:9": {
      slug: "16-9",
      cls: "ratio-16-9",
      res: "1280x720",
      device: "TrimUI Smart Pro / Desktop",
      columns: 3,
      cards: [
        { kicker: "ACTION", title: "Pocket Shift" },
        { kicker: "UTILITY", title: "HW Inspector" },
        { kicker: "SHOWCASE", title: "UI Showcase" },
        { kicker: "HARNESS", title: "Vibe Build" },
        { kicker: "STORE", title: "UniStore Sync" },
        { kicker: "SIM", title: "Fault Matrix" },
      ],
    },
  };

  const THEMES = {
    "midnight-neon": {
      label: "Midnight Neon",
      bg: "#070B12",
      surface: "#101826",
      panel: "#182236",
      border: "#6A82AE",
      primary: "#5CFFE6",
      accent: "#FF4D8D",
      text: "#F4F7FF",
    },
    "dmg-olive": {
      label: "DMG Olive",
      bg: "#C6D4A4",
      surface: "#B7C98A",
      panel: "#9BBC0F",
      border: "#306230",
      primary: "#0F380F",
      accent: "#245624",
      text: "#0F380F",
    },
    "famicom-classic": {
      label: "Famicom Classic",
      bg: "#1A120E",
      surface: "#2A1B14",
      panel: "#3A261C",
      border: "#C4A484",
      primary: "#C8102E",
      accent: "#E6B325",
      text: "#FFF4E5",
    },
    "amoled-black": {
      label: "AMOLED Black",
      bg: "#000000",
      surface: "#000000",
      panel: "#101010",
      border: "#6A6A6A",
      primary: "#7CFFB2",
      accent: "#FFD56A",
      text: "#F2F2F2",
    },
    "paper-light": {
      label: "Paper Light",
      bg: "#F7F4EC",
      surface: "#E7E1D4",
      panel: "#FFFCF7",
      border: "#1C1915",
      primary: "#0E3A78",
      accent: "#9A3412",
      text: "#14120E",
    },
  };

  const RATIO_KEYS = Object.keys(RATIOS);
  const THEME_KEYS = Object.keys(THEMES);

  let state = {
    ratio: "3:2",
    theme: "midnight-neon",
    focusIndex: 0,
    lastInput: "IDLE -> FOCUS_GRID[0] -> [A] PLAY",
  };

  function parseHash() {
    const raw = window.location.hash.replace(/^#/, "");
    if (!raw.includes("/")) return;
    const [ratioPart, themePart] = raw.split("/");
    const matchedRatio = RATIO_KEYS.find((k) => RATIOS[k].slug === ratioPart);
    if (matchedRatio) state.ratio = matchedRatio;
    if (THEMES[themePart]) state.theme = themePart;
  }

  function writeHash() {
    const slug = RATIOS[state.ratio].slug;
    const target = `#${slug}/${state.theme}`;
    if (window.location.hash !== target) {
      history.replaceState(null, "", target);
    }
  }

  function applyThemeVariables(themeKey) {
    const t = THEMES[themeKey];
    const root = document.documentElement;
    root.style.setProperty("--lcd-bg", t.bg);
    root.style.setProperty("--lcd-surface", t.surface);
    root.style.setProperty("--lcd-panel", t.panel);
    root.style.setProperty("--lcd-border", t.border);
    root.style.setProperty("--lcd-primary", t.primary);
    root.style.setProperty("--lcd-accent", t.accent);
    root.style.setProperty("--lcd-text", t.text);
  }

  function renderBench() {
    const rSpec = RATIOS[state.ratio];
    const tSpec = THEMES[state.theme];
    applyThemeVariables(state.theme);

    document.querySelectorAll("[data-ratio]").forEach((btn) => {
      btn.classList.toggle("active", btn.dataset.ratio === state.ratio);
    });
    document.querySelectorAll("[data-theme]").forEach((btn) => {
      btn.classList.toggle("active", btn.dataset.theme === state.theme);
    });

    const screen = document.getElementById("lcd-screen");
    screen.className = `lcd-screen ${rSpec.cls}`.trim();

    document.getElementById("chassis-device").textContent = `${rSpec.device} (${state.ratio} · ${rSpec.res})`;
    document.getElementById("chassis-theme").textContent = tSpec.label;
    document.getElementById("lcd-hud-ratio").textContent = `${state.ratio} ${rSpec.res}`;
    document.getElementById("lcd-hud-theme").textContent = state.theme.toUpperCase();
    document.getElementById("mapping-readout").textContent = state.lastInput;

    const cards = rSpec.cards;
    if (state.focusIndex >= cards.length) {
      state.focusIndex = 0;
    }

    const grid = document.getElementById("lcd-grid");
    grid.innerHTML = "";
    cards.forEach((card, idx) => {
      const el = document.createElement("div");
      el.className = `lcd-card${idx === state.focusIndex ? " focused" : ""}`;
      el.innerHTML = `<div class="card-kicker">${card.kicker}</div><div class="card-title">${card.title}</div>`;
      el.addEventListener("click", () => {
        state.focusIndex = idx;
        state.lastInput = `TOUCH/MOUSE -> SELECT[${idx}] (${card.title})`;
        renderBench();
      });
      grid.appendChild(el);
    });

    writeHash();
  }

  function stepFocus(deltaX, deltaY, physName) {
    const rSpec = RATIOS[state.ratio];
    const count = rSpec.cards.length;
    const cols = rSpec.columns;
    let next = state.focusIndex + deltaX + deltaY * cols;
    if (next < 0) next = (next % count + count) % count;
    if (next >= count) next = next % count;
    state.focusIndex = next;
    state.lastInput = `${physName} -> NAV_MOVE -> CARD[${next}] (${rSpec.cards[next].title})`;
    renderBench();
  }

  function handleAction(action) {
    const rSpec = RATIOS[state.ratio];
    const currentCard = rSpec.cards[state.focusIndex] || rSpec.cards[0];
    if (action === "X") {
      const idx = (THEME_KEYS.indexOf(state.theme) + 1) % THEME_KEYS.length;
      state.theme = THEME_KEYS[idx];
      state.lastInput = `EV_KEY BTN_NORTH -> ACTION_THEME -> ${state.theme}`;
    } else if (action === "Y") {
      const idx = (RATIO_KEYS.indexOf(state.ratio) + 1) % RATIO_KEYS.length;
      state.ratio = RATIO_KEYS[idx];
      state.lastInput = `EV_KEY BTN_WEST -> ACTION_ASPECT -> ${state.ratio}`;
    } else if (action === "A") {
      state.lastInput = `EV_KEY BTN_EAST -> CONFIRM_LAUNCH -> ${currentCard.title}`;
    } else if (action === "B") {
      state.focusIndex = 0;
      state.lastInput = `EV_KEY BTN_SOUTH -> ACTION_BACK -> ROOT[0]`;
    }
    renderBench();
  }

  function bindControls() {
    document.querySelectorAll("[data-ratio]").forEach((btn) => {
      btn.addEventListener("click", () => {
        state.ratio = btn.dataset.ratio;
        state.lastInput = `STUDIO_SELECTOR -> VIEWPORT ${state.ratio}`;
        renderBench();
      });
    });

    document.querySelectorAll("[data-theme]").forEach((btn) => {
      btn.addEventListener("click", () => {
        state.theme = btn.dataset.theme;
        state.lastInput = `STUDIO_SELECTOR -> THEME ${state.theme}`;
        renderBench();
      });
    });

    document.getElementById("pad-left").addEventListener("click", () => stepFocus(-1, 0, "DPAD_LEFT"));
    document.getElementById("pad-right").addEventListener("click", () => stepFocus(1, 0, "DPAD_RIGHT"));
    document.getElementById("pad-up").addEventListener("click", () => stepFocus(0, -1, "DPAD_UP"));
    document.getElementById("pad-down").addEventListener("click", () => stepFocus(0, 1, "DPAD_DOWN"));
    document.getElementById("btn-a").addEventListener("click", () => handleAction("A"));
    document.getElementById("btn-b").addEventListener("click", () => handleAction("B"));
    document.getElementById("btn-x").addEventListener("click", () => handleAction("X"));
    document.getElementById("btn-y").addEventListener("click", () => handleAction("Y"));
  }

  async function hydrateReleaseMeta() {
    try {
      const resp = await fetch("assets/release-meta.json", { cache: "no-store" });
      if (!resp.ok) return;
      const meta = await resp.json();
      const shaEl = document.getElementById("dmg-sha256");
      const sizeEl = document.getElementById("dmg-size");
      const linkEls = document.querySelectorAll("[data-dmg-link]");
      const verEl = document.getElementById("dmg-version-badge");
      if (meta.sha256 && shaEl) {
        shaEl.textContent = meta.sha256;
      }
      if (meta.sizeBytes && sizeEl) {
        const mb = (meta.sizeBytes / (1024 * 1024)).toFixed(2);
        sizeEl.textContent = `${mb} MB (${meta.arch} · ${meta.signingMode})`;
      }
      if (meta.dmgDownloadUrl) {
        linkEls.forEach((a) => {
          a.href = meta.dmgDownloadUrl;
        });
      }
      if (meta.version && verEl) {
        verEl.textContent = `v${meta.version} · macOS 14+`;
      }
    } catch (_) {
      // Static fallback stays rendered
    }
  }

  function bindCopyButtons() {
    document.querySelectorAll("[data-copy-target]").forEach((btn) => {
      btn.addEventListener("click", async () => {
        const target = document.getElementById(btn.dataset.copyTarget);
        if (!target) return;
        const text = target.textContent.trim();
        try {
          await navigator.clipboard.writeText(text);
          const orig = btn.textContent;
          btn.textContent = "已复制";
          setTimeout(() => {
            btn.textContent = orig;
          }, 1400);
        } catch (_) {
          // Ignore clipboard restrictions on local file://
        }
      });
    });
  }

  document.addEventListener("DOMContentLoaded", () => {
    parseHash();
    bindControls();
    bindCopyButtons();
    renderBench();
    hydrateReleaseMeta();
  });
})();
