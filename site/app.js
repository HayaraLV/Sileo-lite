(() => {
  "use strict";

  const BASE = "https://hayaralv.github.io/Sileo-lite/";
  const REPOSITORY = BASE + "repo/";
  const state = { packages: [], filter: "all" };
  const grid = document.getElementById("libraryGrid");
  const filters = document.getElementById("filters");

  const setText = (id, value) => {
    const node = document.getElementById(id);
    if (node && typeof value === "string" && value.trim()) node.textContent = value;
  };

  const hex = (value) => String(value || "").replace(/[^a-f0-9]/gi, "").slice(0, 16);
  const glyph = (category) => category === "Visual" ? "↯" : category === "Action" ? "↗" : "✳";
  const categoryClass = (category) => category === "Visual" ? "visual" : category === "Action" ? "action" : "";
  const relativeDate = (value) => {
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return "Library";
    return date.toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric" });
  };

  const card = (pkg) => {
    const element = document.createElement("article");
    element.className = "card";
    element.innerHTML = `
      <div class="card-top">
        <div class="card-glyph" aria-hidden="true"></div>
        <span class="category"></span>
      </div>
      <h3></h3>
      <div class="card-meta"></div>
      <p class="summary"></p>
      <div class="pill-row"></div>
      <p class="fixture-note" hidden></p>
      <div class="card-bottom">
        <div class="sha"></div>
        <div class="card-actions"></div>
      </div>`;
    element.querySelector(".card-glyph").textContent = glyph(pkg.category);
    const category = element.querySelector(".category");
    category.textContent = pkg.category;
    if (categoryClass(pkg.category)) category.classList.add(categoryClass(pkg.category));
    element.querySelector("h3").textContent = pkg.name;
    const meta = element.querySelector(".card-meta");
    [pkg.id, "v" + pkg.version, pkg.author].filter(Boolean).forEach((value) => {
      const span = document.createElement("span");
      span.textContent = value;
      meta.appendChild(span);
    });
    element.querySelector(".summary").textContent = pkg.summary || "";
    const pills = element.querySelector(".pill-row");
    const fields = (pkg.config || []).map((field) => field.key + ":" + field.type);
    [...(pkg.features || []), ...fields].slice(0, 7).forEach((value) => {
      const pill = document.createElement("span");
      pill.className = "pill";
      pill.textContent = value;
      pills.appendChild(pill);
    });
    if (pkg.testFixture) {
      const note = element.querySelector(".fixture-note");
      note.hidden = false;
      note.textContent = "Test fixture — validates configuration UI and package handling, not a visual system tweak.";
    }
    const sha = element.querySelector(".sha");
    sha.textContent = "sha256 " + hex(pkg.sha256) + "…";
    sha.title = pkg.sha256;
    const actions = element.querySelector(".card-actions");
    const download = document.createElement("a");
    download.className = "button button-primary";
    download.textContent = "Download .deb";
    download.href = pkg.download;
    download.setAttribute("download", "");
    const source = document.createElement("a");
    source.className = "button button-quiet";
    source.textContent = "Details";
    source.href = "https://github.com/HayaraLV/Sileo-lite";
    actions.append(download, source);
    return element;
  };

  const render = () => {
    if (!grid) return;
    grid.replaceChildren();
    const visible = state.packages.filter((pkg) => state.filter === "all" || pkg.category === state.filter);
    if (!visible.length) {
      const empty = document.createElement("p");
      empty.className = "loading";
      empty.textContent = "No packages in this category yet.";
      grid.appendChild(empty);
      return;
    }
    visible.forEach((pkg) => grid.appendChild(card(pkg)));
  };

  const setupFilters = () => {
    if (!filters) return;
    filters.addEventListener("click", (event) => {
      const button = event.target.closest("button[data-filter]");
      if (!button) return;
      state.filter = button.dataset.filter || "all";
      filters.querySelectorAll("button").forEach((item) => item.classList.toggle("is-active", item === button));
      render();
    });
  };

  const setupCopy = () => {
    document.querySelectorAll("[data-copy]").forEach((button) => {
      button.addEventListener("click", async () => {
        const source = document.getElementById(button.dataset.copy);
        if (!source) return;
        try {
          await navigator.clipboard.writeText(source.textContent.trim());
          button.textContent = "Copied";
          setTimeout(() => { button.textContent = "Copy"; }, 1600);
        } catch (_) {
          button.textContent = "Select URL";
          const range = document.createRange();
          range.selectNodeContents(source);
          const selection = window.getSelection();
          selection.removeAllRanges();
          selection.addRange(range);
        }
      });
    });
  };

  const loadWelcome = async () => {
    try {
      const response = await fetch("welcome.json", { cache: "no-cache" });
      if (!response.ok) return;
      const data = await response.json();
      setText("welcomeEyebrow", data.eyebrow);
      const title = document.getElementById("welcomeTitle");
      if (title && typeof data.title === "string" && data.title.trim()) {
        title.replaceChildren();
        const words = data.title.trim().split(/\s+/);
        const tail = words.pop() || "";
        title.append(words.join(" "), " ");
        const span = document.createElement("span");
        span.textContent = tail;
        title.appendChild(span);
      }
      setText("welcomeMessage", data.message);
      setText("welcomeNotice", data.notice);
      setText("libraryTitle", data.libraryTitle);
      setText("librarySummary", data.librarySummary);
    } catch (_) {
      // Static fallback copy in index.html remains visible.
    }
  };

  const loadLibrary = async () => {
    try {
      const response = await fetch("library.json", { cache: "no-cache" });
      if (!response.ok) throw new Error("HTTP " + response.status);
      const data = await response.json();
      state.packages = Array.isArray(data.packages) ? data.packages : [];
      const count = document.getElementById("countAll");
      if (count) count.textContent = String(state.packages.length);
      const repo = document.getElementById("repoURL");
      if (repo && typeof data.repositoryURL === "string") repo.textContent = data.repositoryURL;
      render();
    } catch (error) {
      grid.replaceChildren();
      const message = document.createElement("p");
      message.className = "loading";
      message.textContent = "Could not load library.json. Open it directly or reload the page.";
      grid.appendChild(message);
      console.error(error);
    }
  };

  setupFilters();
  setupCopy();
  loadWelcome();
  loadLibrary();
})();
