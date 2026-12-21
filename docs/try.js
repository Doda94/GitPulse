// "Try it": a working HTML copy of the GitPulse popover with the same made-up data as the
// app's --demo mode. Nothing here talks to GitHub.
(() => {
  const root = document.getElementById("try");
  if (!root) return;

  // ---------- icons ----------
  const P = {
    tray: '<path d="M3 13h5l1.5 3h5L16 13h5"/><path d="M5.5 5h13L21 13v6H3v-6z"/>',
    eye: '<path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
    pr: '<circle cx="6" cy="5.5" r="2.5"/><circle cx="6" cy="18.5" r="2.5"/><circle cx="18" cy="18.5" r="2.5"/><path d="M6 8v8M18 16V9.5a3 3 0 0 0-3-3h-3.5m0 0L14 4m-2.5 2.5L14 9"/>',
    issue: '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="1.6" fill="currentColor"/>',
    discussion: '<path d="M4 5h11v8H8.5L4 16.5z"/><path d="M15 9h5v8.5L16.5 15H11v-2"/>',
    shield: '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/>',
    check: '<path d="m5 12.5 4.5 4.5L19 7.5"/>',
    link: '<path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1"/><path d="M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"/>',
    open: '<path d="M7 17 17 7M8.5 7H17v8.5"/>',
    refresh: '<path d="M19.5 12a7.5 7.5 0 1 1-2.2-5.3"/><path d="M19.5 4.5v4.5H15"/>',
    more: '<circle cx="5.5" cy="12" r="1.4" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.4" fill="currentColor" stroke="none"/><circle cx="18.5" cy="12" r="1.4" fill="currentColor" stroke="none"/>',
    filter: '<path d="M4 7h16M7 12h10M10 17h4"/>',
    search: '<circle cx="11" cy="11" r="6.5"/><path d="m16 16 4 4"/>',
    bell: '<path d="M6 9.5a6 6 0 1 1 12 0c0 5.5 2.5 7.5 2.5 7.5h-17S6 15 6 9.5"/><path d="M10 20.5a2 2 0 0 0 4 0"/>',
    clock: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
    x: '<path d="M7 7l10 10M17 7 7 17"/>',
    checkCircle: '<circle cx="12" cy="12" r="8.5"/><path d="m8.5 12.5 2.5 2.5 4.5-5"/>',
    xCircle: '<circle cx="12" cy="12" r="8.5"/><path d="m9.5 9.5 5 5m0-5-5 5"/>',
    wifi: '<path d="M2.5 9a14 14 0 0 1 19 0M6 12.5a9 9 0 0 1 12 0M9.3 16a4.5 4.5 0 0 1 5.4 0"/><circle cx="12" cy="19" r="1" fill="currentColor"/>',
    battery: '<rect x="2" y="7" width="18" height="10" rx="3"/><rect x="4.2" y="9.2" width="10" height="5.6" rx="1.5" fill="currentColor" stroke="none"/><path d="M22.5 10.5v3"/>',
    seal: '<path d="M12 2.5l2.4 1.7 2.9-.1.9 2.8 2.3 1.8-.9 2.8.9 2.8-2.3 1.8-.9 2.8-2.9-.1L12 21.5l-2.4-1.7-2.9.1-.9-2.8-2.3-1.8.9-2.8-.9-2.8 2.3-1.8.9-2.8 2.9.1z"/><path d="m8.5 12 2.5 2.5 4.5-5"/>',
  };
  const ic = (n, w = 2) => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${P[n]}</svg>`;
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));

  // Same colours and initials as the app's Avatar view.
  const PALETTE = ["#ff3b30", "#ff9500", "#34c759", "#30b0c7", "#5856d6", "#ff2d55", "#af52de", "#007aff"];
  const color = (name) => PALETTE[[...name].reduce((a, c) => a + c.codePointAt(0), 0) % PALETTE.length];
  const initials = (name) => {
    const parts = name.split(/[-_ .]/).filter(Boolean);
    return (parts.length >= 2 ? parts[0][0] + parts[1][0] : name.slice(0, 2)).toUpperCase();
  };

  // ---------- data (matches Sources/GitPulse/Demo.swift) ----------
  const REASONS = {
    mention: ["Mentioned", true], assign: ["Assigned", true], review_requested: ["Review requested", true],
    team_mention: ["Team mentioned", true], security_alert: ["Security alert", true],
    comment: ["Comment", false], author: ["Activity on yours", false], state_change: ["State changed", false],
  };
  const TYPES = {
    pr: ["pr", "var(--green)"], issue: ["issue", "var(--green)"],
    discussion: ["discussion", "var(--blue)"], security: ["shield", "var(--red)"],
  };
  const n = (id, repo, num, title, type, reason, time, group, isNew = false) => ({ id, repo, num, title, type, reason, time, group, isNew });
  const r = (id, repo, num, title, author, time, group, extra = {}) => ({ id, repo, num, title, author, time, group, ...extra });
  const initial = () => ({
    inbox: [
      n("n1", "gitpulse/gitpulse", 142, "Add Liquid Glass tab bar", "pr", "mention", "4m", "Today", true),
      n("n2", "gitpulse/gitpulse", 139, "Badge count doesn't update after Mark all read", "issue", "assign", "18m", "Today", true),
      n("n3", "gitpulse/gitpulse", 144, "Cache avatars on disk", "pr", "review_requested", "52m", "Today"),
      n("n4", "gitpulse/gitpulse", null, "Snooze until tomorrow?", "discussion", "comment", "2h", "Today"),
      n("n5", "gitpulse/gitpulse", 137, "Retry gh auth token when the keychain is locked", "pr", "author", "3h", "Today"),
      n("n6", "gitpulse/gitpulse", 135, "Popover opens on the wrong screen with two displays", "issue", "team_mention", "5h", "Today"),
      n("n7", "gitpulse/homebrew-tap", 12, "gitpulse 1.0", "pr", "comment", "1d", "Yesterday"),
      n("n8", "gitpulse/website", 8, "Add dark mode screenshots", "issue", "state_change", "2d", "This week"),
      n("n9", "gitpulse/website", null, "Path traversal in markdown-it", "security", "security_alert", "3d", "This week"),
    ],
    reviews: [
      r("r1", "gitpulse/gitpulse", 146, "Group the inbox by repository", "priya-r", "12m", "Today", { add: 214, del: 38, isNew: true }),
      r("r2", "gitpulse/gitpulse", 144, "Cache avatars on disk", "mkowalski", "52m", "Today", { add: 188, del: 24 }),
      r("r3", "gitpulse/website", 9, "Landing page with a download button", "sam-okafor", "22h", "Yesterday", { add: 1204, del: 310, draft: true }),
      r("r4", "gitpulse/gitpulse", 131, "Keyboard shortcuts for every tab", "jlee", "3d", "This week", { add: 532, del: 120, waiting: 3 }),
    ],
    mine: [
      r("m1", "gitpulse/gitpulse", 142, "Add Liquid Glass tab bar", "Doda94", "4m", "Today",
        { ci: "success", decision: "APPROVED", reviewers: [["sarah-chen", "approved"], ["devon-w", "commented"]] }),
      r("m2", "gitpulse/gitpulse", 145, "Back off when GitHub rate-limits us", "Doda94", "40m", "Today",
        { ci: "pending", decision: "REVIEW_REQUIRED", reviewers: [["priya-r", "pending"], ["tomasz-n", "pending"]] }),
      r("m3", "gitpulse/gitpulse", 137, "Retry gh auth token when the keychain is locked", "Doda94", "3h", "Today",
        { ci: "failure", decision: "CHANGES_REQUESTED", reviewers: [["priya-r", "changes"], ["sarah-chen", "commented"]] }),
      r("m4", "gitpulse/gitpulse", 147, "Spike: notarized builds in GitHub Actions", "Doda94", "2d", "This week", { draft: true }),
    ],
  });
  const INCOMING = [
    ["Ship the 1.1 release notes", "pr", "mention", 150],
    ["Menu bar count is off by one after login", "issue", "assign", 151],
    ["Show CI annotations in My PRs", "pr", "review_requested", 152],
    ["Support GitHub Enterprise Server", "issue", "team_mention", 153],
  ];

  // ---------- state ----------
  let data = initial();
  let state = { tab: "inbox", query: "", sel: null, read: new Set(), confirmAll: false };
  let incoming = 0;
  let lastRefresh = Date.now();
  const TABS = [["inbox", "Inbox", "tray"], ["reviews", "Reviews", "eye"], ["mine", "My PRs", "pr"]];

  // ---------- DOM ----------
  const stage = root.querySelector(".stage");
  stage.innerHTML = `
    <div class="mbar">
      <span class="bell">${ic("bell")}<span class="bell-n"></span></span>
      ${ic("wifi")}${ic("battery", 1.6)}${ic("search")}<span>Mon 9:41</span>
    </div>
    <div class="banner" role="status" aria-live="polite"></div>
    <div class="pop" tabindex="0" aria-label="GitPulse popover demo">
      <div class="p-head">
        <div class="titles"><div class="name">GitPulse</div><div class="upd"></div></div>
        <button class="circle glass refresh" title="Refresh">${ic("refresh")}</button>
        <button class="circle glass more" title="More">${ic("more")}</button>
      </div>
      <div class="p-search">
        <label class="glass">${ic("search")}<input type="search" placeholder="Search titles, repos, people" aria-label="Search"><kbd>⌘F</kbd></label>
        <button class="circle glass" title="Filter">${ic("filter")}</button>
      </div>
      <div class="p-sep"></div>
      <div class="p-list"></div>
      <div class="tabs glass"><span class="lens"></span>${TABS.map(([id, label, icon]) =>
        `<button data-tab="${id}">${ic(icon)}<span>${label}</span><span class="count" data-count="${id}">0</span></button>`).join("")}</div>
      <div class="toast glass"></div>
    </div>`;
  const $ = (s) => stage.querySelector(s);
  const pop = $(".pop"), list = $(".p-list"), input = $("input"), toast = $(".toast"), banner = $(".banner");

  // ---------- "things to try" checklist ----------
  const done = (key) => root.querySelector(`[data-task="${key}"]`)?.classList.add("done");

  // ---------- filtering ----------
  const people = (it) => [it.author, ...(it.reviewers || []).map((x) => x[0]), it.reason && REASONS[it.reason][0]];
  const matches = (it) => {
    const q = state.query.trim().toLowerCase();
    if (!q) return true;
    return [it.title, it.repo, it.num && "#" + it.num, ...people(it)].filter(Boolean).join(" ").toLowerCase().includes(q);
  };
  const rows = (tab) => data[tab].filter((it) => !(tab === "inbox" && state.read.has(it.id)) && matches(it));
  const visibleIDs = () => rows(state.tab).map((it) => it.id);
  const findItem = (id) => [...data.inbox, ...data.reviews, ...data.mine].find((it) => it.id === id);
  const urlFor = (it) => `https://github.com/${it.repo}${it.num ? (it.type === "issue" ? "/issues/" : "/pull/") + it.num : ""}`;

  // ---------- rendering ----------
  const chip = (text, c, icon = "") => `<span class="chip" style="--c:${c}">${icon}${esc(text)}</span>`;
  const fmt = (x) => x.toLocaleString("en-US");

  function inboxRow(it) {
    const [label, direct] = REASONS[it.reason];
    const [icon, c] = TYPES[it.type];
    const owner = it.repo.split("/")[0];
    return `
      <div class="av sq"><img src="images/icon.png" alt="${esc(owner)}"><span class="badge" style="background:${c}">${ic(icon, 2.6)}</span></div>
      <div class="body">
        <div class="t"><span class="title">${esc(it.title)}</span><span class="time">${it.time}</span></div>
        <div class="meta">${esc(it.repo)}${it.num ? " #" + it.num : ""} · ${direct ? `<b>${label}</b>` : label}</div>
      </div>
      <div class="actions glass">
        <button data-act="read" title="Mark as read (E)">${ic("check", 2.4)}</button>
        <button data-act="copy" title="Copy link">${ic("link")}</button>
        <button data-act="open" title="Open on GitHub (↩)">${ic("open", 2.4)}</button>
      </div>`;
  }

  function reviewRow(it) {
    const c = it.draft ? "var(--gray)" : "var(--green)";
    return `
      <div class="av" style="background:${color(it.author)}">${initials(it.author)}<span class="badge" style="background:${c}">${ic("pr", 2.6)}</span></div>
      <div class="body">
        <div class="t"><span class="title">${esc(it.title)}</span><span class="time">${it.time}</span></div>
        <div class="meta">${esc(it.repo)}#${it.num} · by ${esc(it.author)}</div>
        <div class="chips">
          ${it.draft ? chip("Draft", "var(--gray)") : ""}
          ${it.waiting ? chip(`Waiting ${it.waiting}d`, "var(--orange)", ic("clock")) : ""}
          <span class="diff"><span class="add">+${fmt(it.add)}</span> <span class="del">−${fmt(it.del)}</span></span>
        </div>
      </div>
      <div class="actions glass">
        <button data-act="copy" title="Copy link">${ic("link")}</button>
        <button data-act="open" title="Open on GitHub (↩)">${ic("open", 2.4)}</button>
      </div>`;
  }

  const RV = { approved: ["check", "var(--green)"], changes: ["x", "var(--red)"], commented: ["more", "var(--blue)"], pending: ["clock", "var(--gray)"] };
  function mineRow(it) {
    const ci = { success: chip("Checks passed", "var(--green)", ic("checkCircle")),
                 failure: chip("Checks failing", "var(--red)", ic("xCircle")),
                 pending: chip("Checks running", "var(--orange)", '<span class="spinner"></span>') }[it.ci] || "";
    const dec = { APPROVED: chip("Approved", "var(--green)"), CHANGES_REQUESTED: chip("Changes requested", "var(--red)"),
                  REVIEW_REQUIRED: chip("Review required", "var(--gray)") }[it.decision] || "";
    const reviewers = (it.reviewers || []).map(([who, st]) =>
      `<span class="rv" style="background:${color(who)}" title="${esc(who)}">${initials(who)}<span class="badge" style="background:${RV[st][1]}">${ic(RV[st][0], 3)}</span></span>`).join("");
    return `
      <div class="av mine${it.draft ? " draft" : ""}">${ic("pr", 2.2)}</div>
      <div class="body">
        <div class="t"><span class="title">${esc(it.title)}</span><span class="time">${it.time}</span></div>
        <div class="meta">${esc(it.repo)}#${it.num}</div>
        <div class="chips">${it.draft ? chip("Draft", "var(--gray)") : ""}${ci}${dec}<span class="spacer"></span><span class="reviewers">${reviewers}</span></div>
      </div>
      <div class="actions glass">
        <button data-act="copy" title="Copy link">${ic("link")}</button>
        <button data-act="open" title="Open on GitHub (↩)">${ic("open", 2.4)}</button>
      </div>`;
  }

  const EMPTY = {
    inbox: ["seal", "All caught up", "New notifications land here and in the menu bar."],
    reviews: ["eye", "No reviews requested", "Requests to you or your teams show up here."],
    mine: ["pr", "No open pull requests", "Your PRs show up here with CI and review status."],
  };

  function render(enteringID) {
    const items = rows(state.tab);
    const order = ["Today", "Yesterday", "This week"];
    const groups = order.map((g) => [g, items.filter((it) => it.group === g)]).filter(([, xs]) => xs.length);
    const rowHTML = state.tab === "inbox" ? inboxRow : state.tab === "reviews" ? reviewRow : mineRow;

    if (!items.length) {
      const [icon, title, sub] = state.query ? ["search", "No matches", `Nothing in ${TABS.find((t) => t[0] === state.tab)[1]} matches “${esc(state.query)}”.`] : EMPTY[state.tab];
      list.innerHTML = `<div class="empty"><div class="big">${ic(icon, 1.5)}</div><b>${title}</b>${sub}</div>`;
    } else {
      list.innerHTML = groups.map(([g, xs], i) => `
        <div class="g-head"><span>${g}</span>${state.tab === "inbox" && i === 0
          ? `<button class="all${state.confirmAll ? " confirm" : ""}">${state.confirmAll ? "Click again to confirm" : "Mark all read"}</button>` : ""}</div>
        ${xs.map((it) => `<div class="row${state.sel === it.id ? " sel" : ""}${enteringID === it.id ? " entering" : ""}" data-id="${it.id}">
          ${it.isNew ? '<span class="dot"></span>' : ""}${rowHTML(it)}</div>`).join("")}`).join("");
    }

    for (const [id] of TABS) {
      stage.querySelector(`[data-count="${id}"]`).textContent = rows(id).length;
      stage.querySelector(`[data-tab="${id}"]`).classList.toggle("on", id === state.tab);
    }
    const on = stage.querySelector(`[data-tab="${state.tab}"]`);
    const lens = $(".lens");
    lens.style.left = on.offsetLeft + "px";
    lens.style.width = on.offsetWidth + "px";

    const unread = data.inbox.filter((it) => !state.read.has(it.id)).length;
    $(".bell-n").textContent = unread + data.reviews.length;
  }

  function updated() {
    const s = Math.round((Date.now() - lastRefresh) / 1000);
    $(".upd").textContent = `Updated ${s < 5 ? "just now" : s < 60 ? s + " sec ago" : Math.floor(s / 60) + " min ago"} · @Doda94`;
  }

  // ---------- toast ----------
  let toastTimer;
  function showToast(msg, undo) {
    clearTimeout(toastTimer);
    toast.className = "toast glass show" + (undo ? "" : " plain");
    toast.innerHTML = `<span>${esc(msg)}</span>${undo ? "<button>Undo</button>" : ""}`;
    if (undo) toast.querySelector("button").onclick = () => { hideToast(); undo(); };
    toastTimer = setTimeout(hideToast, undo ? 5000 : 2200);
  }
  const hideToast = () => toast.classList.remove("show");

  // ---------- actions ----------
  function neighbour(id) {
    const ids = visibleIDs(), i = ids.indexOf(id);
    return i < 0 ? null : ids[i + 1] ?? ids[i - 1] ?? null;
  }

  function markRead(id, message = "Marked as read") {
    const el = list.querySelector(`[data-id="${id}"]`);
    const next = state.sel === id ? neighbour(id) : state.sel;
    const finish = () => {
      state.read.add(id);
      state.sel = next;
      render();
      showToast(message, () => { state.read.delete(id); render(id); done("undo"); });
    };
    done("read");
    if (el) { el.classList.add("leaving"); setTimeout(finish, 200); } else finish();
  }

  function open(id) {
    const it = findItem(id);
    if (state.tab === "inbox") markRead(id, "Opened and marked read");
    else showToast(`Would open ${it.repo}#${it.num} on GitHub`);
  }

  async function copy(id) {
    try { await navigator.clipboard.writeText(urlFor(findItem(id))); } catch { /* clipboard blocked: still show the toast */ }
    showToast("Link copied");
  }

  function setTab(tab) {
    if (tab === state.tab) return;
    state.tab = tab; state.sel = null; state.confirmAll = false;
    list.scrollTop = 0;
    render();
    done("tabs");
  }

  let confirmTimer;
  function markAll() {
    if (!state.confirmAll) {
      state.confirmAll = true; render();
      clearTimeout(confirmTimer);
      confirmTimer = setTimeout(() => { state.confirmAll = false; render(); }, 3000);
      return;
    }
    clearTimeout(confirmTimer);
    const count = data.inbox.filter((it) => !state.read.has(it.id)).length;
    data.inbox.forEach((it) => state.read.add(it.id));
    state.confirmAll = false; state.sel = null;
    render();
    showToast(`${count} threads marked read on GitHub`);
  }

  let bannerTimer;
  function deliver() {
    const [title, type, reason, num] = INCOMING[incoming % INCOMING.length];
    const id = "x" + incoming++;
    data.inbox.forEach((it) => { if (it.time === "now") it.time = "1m"; });
    data.inbox.unshift(n(id, "gitpulse/gitpulse", num + (Math.floor((incoming - 1) / INCOMING.length) * 10), title, type, reason, "now", "Today", true));
    render(state.tab === "inbox" ? id : undefined);
    const bell = $(".bell");
    bell.classList.remove("bump"); void bell.offsetWidth; bell.classList.add("bump");

    banner.innerHTML = `<img src="images/icon.png" alt=""><div><div class="b-top">GitPulse<span>now</span></div>
      <div><b>💬 gitpulse/gitpulse</b></div><div class="b-body">${REASONS[reason][0]}: ${esc(title)}</div></div>`;
    banner.dataset.id = id;
    banner.classList.add("show");
    clearTimeout(bannerTimer);
    bannerTimer = setTimeout(() => banner.classList.remove("show"), 5000);
  }

  function reset() {
    data = initial(); incoming = 0; lastRefresh = Date.now();
    state = { tab: "inbox", query: "", sel: null, read: new Set(), confirmAll: false };
    input.value = ""; hideToast(); banner.classList.remove("show");
    root.querySelectorAll("[data-task]").forEach((li) => li.classList.remove("done"));
    render(); updated();
  }

  // ---------- events ----------
  list.addEventListener("click", (e) => {
    if (e.target.closest(".all")) return markAll();
    const row = e.target.closest(".row");
    if (!row) return;
    const act = e.target.closest("[data-act]")?.dataset.act;
    const id = row.dataset.id;
    if (act === "read") markRead(id);
    else if (act === "copy") copy(id);
    else open(id);
  });
  stage.querySelectorAll("[data-tab]").forEach((b) => b.addEventListener("click", () => setTab(b.dataset.tab)));
  input.addEventListener("input", () => { state.query = input.value; state.sel = null; render(); if (state.query.trim()) done("search"); });
  $(".refresh").addEventListener("click", (e) => {
    const b = e.currentTarget; b.classList.remove("spin"); void b.offsetWidth; b.classList.add("spin");
    lastRefresh = Date.now(); updated(); showToast("Up to date");
  });
  $(".more").addEventListener("click", () => showToast("Settings live in the real app ✌️"));
  banner.addEventListener("click", () => {
    banner.classList.remove("show");
    state.tab = "inbox"; state.query = ""; input.value = ""; state.sel = banner.dataset.id;
    render(); done("banner"); pop.focus({ preventScroll: true });
  });

  pop.addEventListener("keydown", (e) => {
    const typing = e.target === input;
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "f") { e.preventDefault(); input.focus(); return; }
    if ((e.metaKey || e.ctrlKey) && ["1", "2", "3"].includes(e.key)) { e.preventDefault(); setTab(TABS[+e.key - 1][0]); return; }
    if (e.key === "ArrowDown" || e.key === "ArrowUp") {
      e.preventDefault();
      if (typing) pop.focus({ preventScroll: true });
      const ids = visibleIDs();
      if (!ids.length) return;
      const i = ids.indexOf(state.sel), d = e.key === "ArrowDown" ? 1 : -1;
      state.sel = i < 0 ? (d > 0 ? ids[0] : ids[ids.length - 1]) : ids[Math.max(0, Math.min(ids.length - 1, i + d))];
      render();
      const el = list.querySelector(".row.sel");
      if (el) { // scroll only the list, never the page or the stage
        const top = el.offsetTop - 8, bottom = el.offsetTop + el.offsetHeight + 64;
        if (top < list.scrollTop) list.scrollTop = top;
        else if (bottom > list.scrollTop + list.clientHeight) list.scrollTop = bottom - list.clientHeight;
      }
      done("keys");
    } else if (e.key === "Enter" && state.sel && !typing) {
      e.preventDefault(); open(state.sel);
    } else if (e.key.toLowerCase() === "e" && state.sel && !typing && state.tab === "inbox") {
      e.preventDefault(); markRead(state.sel); done("keys");
    } else if (e.key === "Escape") {
      if (state.sel) state.sel = null; else if (state.query) { state.query = ""; input.value = ""; } else if (typing) pop.focus();
      render();
    }
  });

  root.querySelector("[data-try=notify]")?.addEventListener("click", deliver);
  root.querySelector("[data-try=dark]")?.addEventListener("click", (e) => {
    const dark = stage.classList.toggle("dark");
    e.currentTarget.textContent = dark ? "Light mode" : "Dark mode";
  });
  root.querySelector("[data-try=reset]")?.addEventListener("click", reset);

  // The first banner arrives a few seconds after the demo scrolls into view.
  let greeted = false;
  new IntersectionObserver((entries, obs) => {
    if (entries.some((x) => x.isIntersecting) && !greeted) {
      greeted = true; obs.disconnect();
      setTimeout(deliver, 3500);
    }
  }, { threshold: 0.5 }).observe(stage);

  render(); updated();
  setInterval(updated, 5000);
  window.addEventListener("resize", () => render());
})();
