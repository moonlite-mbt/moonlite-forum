// MoonLite forum progressive enhancement. Everything here builds on the
// server rendered pages: no framework, no build step, and every interaction
// degrades to a plain form when JavaScript is unavailable.
(() => {
  "use strict";

  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => Array.from(root.querySelectorAll(selector));
  // --- Theme -------------------------------------------------------------
  const root = document.documentElement;
  if (!root.dataset.theme) {
    const stored = localStorage.getItem("ml-theme");
    const prefersDark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
    root.dataset.theme = stored || (prefersDark ? "dark" : "light");
  }
  const themeToggle = $("#theme-toggle");
  if (themeToggle) {
    const sync = () => {
      const dark = root.dataset.theme === "dark";
      themeToggle.textContent = dark
        ? themeToggle.dataset.labelLight || "Light"
        : themeToggle.dataset.labelDark || "Dark";
      themeToggle.setAttribute("aria-pressed", String(dark));
    };
    sync();
    themeToggle.addEventListener("click", () => {
      root.dataset.theme = root.dataset.theme === "dark" ? "light" : "dark";
      localStorage.setItem("ml-theme", root.dataset.theme);
      sync();
    });
  }

  // --- Flash messages fade ----------------------------------------------
  $$(".flash").forEach((flash) => {
    setTimeout(() => flash.classList.add("flash-fading"), 4000);
    setTimeout(() => flash.remove(), 4800);
  });

  // --- Notification bell ------------------------------------------------
  const bell = $("#notification-bell");
  const dropdown = $("#notification-dropdown");
  const badge = $("#unread-count");

  function renderNotifications(payload) {
    if (!dropdown) return;
    dropdown.replaceChildren();
    const list = document.createElement("div");
    list.className = "dropdown-list";
    if (!payload.items || payload.items.length === 0) {
      const empty = document.createElement("p");
      empty.className = "dropdown-empty";
      empty.textContent = "No notifications yet.";
      list.appendChild(empty);
    } else {
      payload.items.forEach((item) => {
        const row = document.createElement("a");
        row.className = "dropdown-item" + (item.read ? "" : " dropdown-unread");
        row.href = item.href;
        const who = document.createElement("strong");
        who.textContent = item.actor;
        const what = document.createElement("span");
        what.textContent = " " + item.summary;
        const when = document.createElement("time");
        when.className = "dropdown-time";
        when.textContent = item.created_at;
        row.append(who, what, when);
        list.appendChild(row);
      });
    }
    const all = document.createElement("a");
    all.className = "dropdown-footer";
    all.href = "/notifications";
    all.textContent = "View all notifications";
    dropdown.append(list, all);
    if (badge) {
      badge.textContent = payload.unread > 99 ? "99+" : String(payload.unread);
      badge.dataset.unread = String(payload.unread);
      badge.classList.toggle("hidden", payload.unread === 0);
    }
  }

  async function loadNotifications() {
    if (!bell) return;
    try {
      const response = await fetch(bell.dataset.notifications, { credentials: "same-origin" });
      if (!response.ok) return;
      renderNotifications(await response.json());
    } catch (_) {
      /* offline: keep the server rendered count */
    }
  }

  if (bell && dropdown) {
    bell.addEventListener("click", async (event) => {
      event.stopPropagation();
      dropdown.classList.toggle("hidden");
      if (!dropdown.classList.contains("hidden")) {
        await loadNotifications();
      }
    });
    document.addEventListener("click", (event) => {
      if (!dropdown.classList.contains("hidden") && !dropdown.contains(event.target)) {
        dropdown.classList.add("hidden");
      }
    });
    loadNotifications();
    setInterval(loadNotifications, 60000);
  }

  function applyUnread(payload) {
    if (!badge || !payload || typeof payload.unread !== "number") return;
    badge.textContent = payload.unread > 99 ? "99+" : String(payload.unread);
    badge.dataset.unread = String(payload.unread);
    badge.classList.toggle("hidden", payload.unread === 0);
  }

  function handleNotificationEvent(event) {
    let payload = null;
    try {
      payload = JSON.parse(event.data);
    } catch (_) {
      return null;
    }
    applyUnread(payload);
    if (dropdown && !dropdown.classList.contains("hidden")) {
      loadNotifications();
    }
    return payload;
  }

  // Server-Sent Events upgrade the bell to push when the browser supports it.
  //
  // HTTP/1.1 gives every origin a small pool of connections (six in Chrome), and
  // an EventSource is held open for the lifetime of the page. One stream per tab
  // drains that pool as soon as a few forum tabs are open, so navigations and
  // asset loads queue behind the streams until one of them is released: the page
  // appears to freeze, then every pending request completes at once. Elect a
  // single leader tab with the Web Locks API (a held lock is released when its
  // document goes away) and fan the payload out over a BroadcastChannel, so the
  // whole browser profile keeps at most one stream open. Browsers without those
  // APIs keep the per-tab stream, and polling still covers the rest.
  if (bell && "EventSource" in window) {
    const channel = "BroadcastChannel" in window ? new BroadcastChannel("moonlite-notifications") : null;
    if (channel) {
      channel.addEventListener("message", (event) => applyUnread(event.data));
    }
    const openStream = () => {
      try {
        const source = new EventSource("/notifications/stream");
        source.addEventListener("notification", (event) => {
          const payload = handleNotificationEvent(event);
          if (payload && channel) {
            try {
              channel.postMessage(payload);
            } catch (_) {}
          }
        });
        return source;
      } catch (_) {
        return null;
      }
    };
    if (channel && navigator.locks && navigator.locks.request) {
      navigator.locks
        .request("moonlite-notifications-stream", () => {
          openStream();
          // Never settle: the lock is meant to be held until the tab is gone.
          return new Promise(() => {});
        })
        .catch(() => {
          /* lock unavailable: leave the polling fallback in place */
        });
    } else {
      openStream();
    }
  }

  // --- Hover profile card ----------------------------------------------
  let cardTimer = null;
  let cardNode = null;
  function hideCard() {
    clearTimeout(cardTimer);
    if (cardNode) {
      cardNode.remove();
      cardNode = null;
    }
  }
  function showCard(anchor, user) {
    hideCard();
    const card = document.createElement("div");
    card.className = "user-card";
    const name = document.createElement("h4");
    name.textContent = user.name;
    const handle = document.createElement("p");
    handle.className = "user-card-handle";
    handle.textContent = "@" + user.username + " · " + user.trust_name;
    const stats = document.createElement("p");
    stats.className = "user-card-stats";
    stats.textContent =
      user.post_count + " posts · " + user.topic_count + " topics · " +
      user.likes_received + " likes";
    const joined = document.createElement("p");
    joined.className = "user-card-joined";
    joined.textContent = "Joined " + user.joined_at;
    const actions = document.createElement("div");
    actions.className = "user-card-actions";
    const profile = document.createElement("a");
    profile.href = "/u/" + user.username;
    profile.textContent = "View profile";
    actions.appendChild(profile);
    card.append(name, handle, stats, joined);
    if (user.badges && user.badges.length) {
      const badges = document.createElement("p");
      badges.className = "user-card-badges";
      badges.textContent = user.badges.join(" · ");
      card.appendChild(badges);
    }
    if (user.groups && user.groups.length) {
      const groups = document.createElement("p");
      groups.className = "user-card-groups";
      groups.textContent = user.groups.join(", ");
      card.appendChild(groups);
    }
    card.append(actions);
    document.body.appendChild(card);
    const rect = anchor.getBoundingClientRect();
    const width = 320;
    let left = rect.left;
    if (left + width > window.innerWidth - 12) {
      left = Math.max(12, window.innerWidth - width - 12);
    }
    card.style.left = left + "px";
    card.style.top = rect.bottom + 8 + "px";
    cardNode = card;
  }
  const cardCache = new Map();
  $$("[data-user-card]").forEach((anchor) => {
    const username = anchor.dataset.userCard;
    const enter = () => {
      clearTimeout(cardTimer);
      cardTimer = setTimeout(async () => {
        try {
          if (!cardCache.has(username)) {
            const response = await fetch("/u/" + encodeURIComponent(username) + "/card.json", {
              credentials: "same-origin",
            });
            if (!response.ok) return;
            cardCache.set(username, await response.json());
          }
          if (cardNode || document.querySelector(".user-card")) return;
          showCard(anchor, cardCache.get(username));
        } catch (_) {}
      }, 350);
    };
    anchor.addEventListener("mouseenter", enter);
    anchor.addEventListener("focus", enter);
    anchor.addEventListener("mouseleave", hideCard);
    anchor.addEventListener("blur", hideCard);
  });

  // --- Search suggestions ----------------------------------------------
  const searchInput = $("input[data-autocomplete]");
  const suggestions = $("#search-suggestions");
  if (searchInput && suggestions) {
    let timer = null;
    let active = -1;
    const close = () => {
      suggestions.classList.add("hidden");
      suggestions.replaceChildren();
      active = -1;
    };
    const render = (items) => {
      suggestions.replaceChildren();
      if (!items.length) {
        close();
        return;
      }
      items.forEach((item, index) => {
        const link = document.createElement("a");
        link.className = "suggestion";
        link.href = item.href;
        link.dataset.index = String(index);
        const kind = document.createElement("span");
        kind.className = "suggestion-kind";
        kind.textContent = item.kind;
        const label = document.createElement("span");
        label.textContent = item.label;
        link.append(kind, label);
        suggestions.appendChild(link);
      });
      suggestions.classList.remove("hidden");
    };
    searchInput.addEventListener("input", () => {
      const query = searchInput.value.trim();
      clearTimeout(timer);
      if (query.length < 2) {
        close();
        return;
      }
      timer = setTimeout(async () => {
        try {
          const response = await fetch(
            searchInput.dataset.autocomplete + "?q=" + encodeURIComponent(query),
            { credentials: "same-origin" },
          );
          if (!response.ok) return;
          const payload = await response.json();
          render(payload.items || []);
        } catch (_) {}
      }, 180);
    });
    searchInput.addEventListener("keydown", (event) => {
      const links = $$(".suggestion", suggestions);
      if (event.key === "ArrowDown" || event.key === "ArrowUp") {
        if (!links.length) return;
        event.preventDefault();
        active += event.key === "ArrowDown" ? 1 : -1;
        if (active < 0) active = links.length - 1;
        if (active >= links.length) active = 0;
        links.forEach((link, index) => link.classList.toggle("suggestion-active", index === active));
      } else if (event.key === "Enter" && active >= 0 && links[active]) {
        event.preventDefault();
        window.location.href = links[active].href;
      } else if (event.key === "Escape") {
        close();
      }
    });
    document.addEventListener("click", (event) => {
      if (!suggestions.contains(event.target) && event.target !== searchInput) close();
    });
  }

  // --- Infinite scrolling ----------------------------------------------
  const list = $("#topic-list");
  if (list && "IntersectionObserver" in window) {
    let loading = false;
    const sentinel = document.createElement("div");
    sentinel.className = "infinite-sentinel";
    sentinel.textContent = "Loading more topics…";
    list.after(sentinel);
    sentinel.style.display = list.dataset.nextUrl ? "block" : "none";
    const loadMore = async () => {
      const next = list.dataset.nextUrl;
      if (!next || loading) return;
      loading = true;
      sentinel.textContent = "Loading more topics…";
      try {
        const response = await fetch(next, { credentials: "same-origin" });
        if (!response.ok) throw new Error(String(response.status));
        const html = await response.text();
        const holder = document.createElement("div");
        holder.innerHTML = html;
        const fresh = holder.querySelector("#topic-list");
        if (!fresh) {
          list.dataset.nextUrl = "";
          sentinel.style.display = "none";
          return;
        }
        const rows = Array.from(fresh.children);
        rows.forEach((row) => list.appendChild(row));
        list.dataset.nextUrl = fresh.dataset.nextUrl || "";
        sentinel.style.display = list.dataset.nextUrl && rows.length ? "block" : "none";
      } catch (_) {
        sentinel.textContent = "Could not load more topics.";
      } finally {
        loading = false;
      }
    };
    const observer = new IntersectionObserver(
      (entries) => {
        if (entries.some((entry) => entry.isIntersecting)) loadMore();
      },
      { rootMargin: "400px 0px" },
    );
    observer.observe(sentinel);
  }

  // --- Keyboard shortcuts ----------------------------------------------
  const help = document.createElement("div");
  help.className = "shortcut-help hidden";
  help.innerHTML =
    "<h3>Keyboard shortcuts</h3>" +
    "<p><kbd>j</kbd>/<kbd>k</kbd> next or previous topic · <kbd>/</kbd> search · " +
    "<kbd>?</kbd> this help · <kbd>Esc</kbd> close</p>";
  document.body.appendChild(help);
  let focusIndex = -1;
  const rows = () => $$("#topic-list .topic-row");
  document.addEventListener("keydown", (event) => {
    const tag = (event.target.tagName || "").toLowerCase();
    if (tag === "input" || tag === "textarea" || event.target.isContentEditable) return;
    if (event.key === "?" ) {
      help.classList.toggle("hidden");
    } else if (event.key === "Escape") {
      help.classList.add("hidden");
    } else if (event.key === "/") {
      event.preventDefault();
      if (searchInput) searchInput.focus();
    } else if (event.key === "j" || event.key === "k") {
      const all = rows();
      if (!all.length) return;
      focusIndex += event.key === "j" ? 1 : -1;
      if (focusIndex < 0) focusIndex = 0;
      if (focusIndex >= all.length) focusIndex = all.length - 1;
      all.forEach((row) => row.classList.remove("topic-row-focus"));
      all[focusIndex].classList.add("topic-row-focus");
      all[focusIndex].scrollIntoView({ block: "nearest" });
    }
  });

  // --- Topic timeline scrubber -----------------------------------------
  const timelineRange = $("[data-timeline-range]");
  const timelineCurrent = $("[data-timeline-current]");
  const timelineDate = $("[data-timeline-current-date]");
  const streamPosts = $$("#topic-posts .post[data-post-number]");
  if (timelineRange && timelineCurrent && streamPosts.length) {
    const syncTimeline = (postEl) => {
      if (!postEl) return;
      const num = postEl.dataset.postNumber || "1";
      timelineCurrent.textContent = num;
      timelineRange.value = num;
      if (timelineDate && postEl.dataset.createdAt) {
        timelineDate.textContent = postEl.dataset.createdAt;
      }
    };
    if ("IntersectionObserver" in window) {
      const observer = new IntersectionObserver(
        (entries) => {
          const visible = entries
            .filter((entry) => entry.isIntersecting)
            .sort((a, b) => a.boundingClientRect.top - b.boundingClientRect.top);
          if (visible.length > 0) {
            syncTimeline(visible[0].target);
          }
        },
        { rootMargin: "-20% 0px -65% 0px" },
      );
      streamPosts.forEach((post) => observer.observe(post));
    }
    timelineRange.addEventListener("input", () => {
      timelineCurrent.textContent = timelineRange.value;
    });
    timelineRange.addEventListener("change", () => {
      const targetNum = timelineRange.value;
      const localPost = document.getElementById("post-" + targetNum);
      if (localPost) {
        localPost.scrollIntoView({ behavior: "smooth", block: "start" });
        syncTimeline(localPost);
      } else if (timelineRange.dataset.topicUrl) {
        window.location.href =
          timelineRange.dataset.topicUrl + "?post=" + encodeURIComponent(targetNum) + "#post-" + targetNum;
      }
    });
  }

  // --- Permalink share popovers ----------------------------------------
  const closeSharePopovers = () => {
    $$("[data-share-popover]").forEach((panel) => panel.classList.add("hidden"));
  };
  document.addEventListener("click", (event) => {
    const trigger = event.target.closest("[data-share-post]");
    if (trigger) {
      event.preventDefault();
      event.stopPropagation();
      const postNum = trigger.dataset.sharePost;
      const popover = $(`[data-share-popover="${postNum}"]`);
      const wasOpen = popover && !popover.classList.contains("hidden");
      closeSharePopovers();
      if (popover && !wasOpen) {
        const input = $("[data-share-input]", popover);
        if (input && trigger.dataset.shareUrl) {
          input.value = window.location.origin + trigger.dataset.shareUrl;
        }
        popover.classList.remove("hidden");
        if (input) {
          input.focus();
          input.select();
        }
      }
      return;
    }
    const copyBtn = event.target.closest("[data-share-copy]");
    if (copyBtn) {
      const popover = copyBtn.closest("[data-share-popover]");
      const input = popover ? $("[data-share-input]", popover) : null;
      if (input) {
        const text = input.value;
        if (navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText(text).catch(() => {});
        } else {
          input.select();
          try { document.execCommand("copy"); } catch (_) {}
        }
        const copiedLabel = copyBtn.dataset.labelCopied || "Copied!";
        const defaultLabel = copyBtn.dataset.labelCopy || "Copy link";
        copyBtn.textContent = copiedLabel;
        setTimeout(() => { copyBtn.textContent = defaultLabel; }, 1600);
      }
      return;
    }
    if (!event.target.closest("[data-share-popover]")) {
      closeSharePopovers();
    }
  });
  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape") closeSharePopovers();
  });

  // --- Inline parent post preview & threaded replies drawer ------------
  const summaryCache = new Map();
  const repliesCache = new Map();
  document.addEventListener("click", async (event) => {
    const parentBtn = event.target.closest("[data-reply-parent-toggle]");
    if (parentBtn) {
      const notice = parentBtn.closest(".reply-notice");
      const preview = notice ? $("[data-reply-parent-preview]", notice) : null;
      if (!preview) return;
      const hidden = preview.classList.toggle("hidden");
      parentBtn.setAttribute("aria-expanded", String(!hidden));
      const url = parentBtn.dataset.summaryUrl;
      if (!hidden && url && !preview.dataset.loaded) {
        try {
          if (!summaryCache.has(url)) {
            const resp = await fetch(url, { credentials: "same-origin" });
            if (resp.ok) summaryCache.set(url, await resp.json());
          }
          const data = summaryCache.get(url);
          if (data) {
            preview.replaceChildren();
            const head = document.createElement("div");
            head.className = "reply-parent-meta";
            const link = document.createElement("a");
            link.href = data.href;
            link.textContent = "@" + data.username + " · #" + data.post_number;
            head.appendChild(link);
            const body = document.createElement("p");
            body.className = "reply-parent-excerpt";
            body.textContent = data.excerpt;
            preview.append(head, body);
            preview.dataset.loaded = "1";
          }
        } catch (_) {}
      }
      return;
    }

    const repliesBtn = event.target.closest("[data-post-replies-toggle]");
    if (repliesBtn) {
      const postNum = repliesBtn.dataset.postRepliesToggle;
      const drawer = $(`[data-post-replies-drawer="${postNum}"]`);
      if (!drawer) return;
      const hidden = drawer.classList.toggle("hidden");
      repliesBtn.setAttribute("aria-expanded", String(!hidden));
      const url = repliesBtn.dataset.repliesUrl;
      if (!hidden && url && !drawer.dataset.loaded) {
        try {
          if (!repliesCache.has(url)) {
            const resp = await fetch(url, { credentials: "same-origin" });
            if (resp.ok) repliesCache.set(url, await resp.json());
          }
          const data = repliesCache.get(url);
          if (data && Array.isArray(data.replies)) {
            drawer.replaceChildren();
            data.replies.forEach((reply) => {
              const card = document.createElement("div");
              card.className = "reply-drawer-item";
              const head = document.createElement("div");
              head.className = "reply-drawer-meta";
              const link = document.createElement("a");
              link.href = reply.href;
              link.textContent = "#" + reply.post_number + " @" + reply.username;
              head.appendChild(link);
              const excerpt = document.createElement("p");
              excerpt.className = "reply-drawer-excerpt";
              excerpt.textContent = reply.excerpt;
              card.append(head, excerpt);
              drawer.appendChild(card);
            });
            drawer.dataset.loaded = "1";
          }
        } catch (_) {}
      }
    }
  });

  // --- Progressive AJAX post reactions ---------------------------------
  document.addEventListener("submit", async (event) => {
    const form = event.target.closest("form[data-reaction-form]");
    if (!form) return;
    event.preventDefault();
    const postId = form.dataset.reactionForm;
    const bar = $(`.post-reactions-bar[data-reactions-post="${postId}"]`);
    if (!bar) {
      form.submit();
      return;
    }
    const csrfInput = form.querySelector('input[name="_csrf"]');
    const csrfToken = csrfInput ? csrfInput.value : "";
    try {
      const body = new URLSearchParams(new FormData(form));
      const resp = await fetch(form.action, {
        method: "POST",
        headers: {
          Accept: "application/json",
          "Content-Type": "application/x-www-form-urlencoded",
        },
        body: body.toString(),
        credentials: "same-origin",
      });
      if (!resp.ok) {
        form.submit();
        return;
      }
      const payload = await resp.json();
      const picker = $(".reaction-picker", bar);
      if (picker) picker.open = false;
      $$(".reaction-chip-wrap, .reaction-form:not(.reaction-palette .reaction-form)", bar).forEach((el) => {
        if (!el.closest(".reaction-picker")) el.remove();
      });
      (payload.reactions || []).forEach((item) => {
        const chipForm = document.createElement("form");
        chipForm.method = "post";
        chipForm.action = form.action;
        chipForm.className = "inline-form reaction-form";
        chipForm.dataset.reactionForm = postId;
        const csrf = document.createElement("input");
        csrf.type = "hidden";
        csrf.name = "_csrf";
        csrf.value = csrfToken;
        const reactInput = document.createElement("input");
        reactInput.type = "hidden";
        reactInput.name = "reaction";
        reactInput.value = item.key;
        const btn = document.createElement("button");
        btn.type = "submit";
        btn.title = (item.users || []).join(", ");
        btn.className = "ui-btn ui-btn-default reaction-chip" + (item.reacted_by_me ? " reaction-chip-active" : "");
        btn.textContent = item.emoji + " " + item.count;
        chipForm.append(csrf, reactInput, btn);
        if (picker) {
          bar.insertBefore(chipForm, picker);
        } else {
          bar.appendChild(chipForm);
        }
      });
    } catch (_) {
      form.submit();
    }
  });

  // --- Spoiler click/keyboard toggle -----------------------------------
  document.addEventListener("click", (event) => {
    const spoiler = event.target.closest("[data-spoiler]");
    if (spoiler && !event.target.closest("a")) {
      spoiler.classList.toggle("revealed");
    }
  });
  document.addEventListener("keydown", (event) => {
    if (event.key !== "Enter" && event.key !== " ") return;
    const spoiler = event.target.closest("[data-spoiler]");
    if (spoiler) {
      event.preventDefault();
      spoiler.classList.toggle("revealed");
    }
  });

  // --- Code block copy buttons -----------------------------------------
  const pageMain = $("main.page");
  const copyCodeLabel = pageMain?.dataset.copyCode || "Copy";
  const copiedCodeLabel = pageMain?.dataset.copiedCode || "Copied";
  $$(".post-body pre").forEach((pre) => {
    if (pre.querySelector(".code-copy-btn")) return;
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "action-button code-copy-btn";
    btn.textContent = copyCodeLabel;
    btn.addEventListener("click", () => {
      const codeEl = pre.querySelector("code");
      const text = (codeEl || pre).textContent || "";
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).catch(() => {});
      } else {
        const tmp = document.createElement("textarea");
        tmp.value = text;
        tmp.style.position = "fixed";
        tmp.style.opacity = "0";
        document.body.appendChild(tmp);
        tmp.select();
        try { document.execCommand("copy"); } catch (_) {}
        tmp.remove();
      }
      btn.textContent = copiedCodeLabel;
      setTimeout(() => { btn.textContent = copyCodeLabel; }, 1500);
    });
    pre.appendChild(btn);
  });

  // --- Composer Insert Poll builder ------------------------------------
  document.addEventListener("click", (event) => {
    const toggleBtn = event.target.closest("[data-poll-toggle]");
    if (toggleBtn) {
      const editor = toggleBtn.closest(".ml-editor");
      const panel = editor ? $("[data-poll-builder]", editor) : null;
      if (panel) {
        const hidden = panel.classList.toggle("hidden");
        toggleBtn.setAttribute("aria-expanded", String(!hidden));
      }
      return;
    }
    const insertBtn = event.target.closest("[data-poll-insert]");
    if (insertBtn) {
      const editor = insertBtn.closest(".ml-editor");
      if (!editor) return;
      const typeEl = $('[data-poll-field="type"]', editor);
      const maxEl = $('[data-poll-field="max"]', editor);
      const closeEl = $('[data-poll-field="close_hours"]', editor);
      const publicEl = $('[data-poll-field="public"]', editor);
      const optionsEl = $('[data-poll-field="options"]', editor);
      const textarea = $('textarea[name="raw"]', editor);
      if (!optionsEl || !textarea) return;
      const lines = optionsEl.value
        .split(/\r?\n/)
        .map((s) => s.trim())
        .filter(Boolean);
      if (lines.length < 2) {
        optionsEl.focus();
        return;
      }
      const pollType = typeEl && typeEl.value === "multiple" ? "multiple" : "regular";
      const attrs = ["type=" + pollType];
      if (pollType === "multiple") {
        const maxVal = Math.max(1, Math.min(lines.length, Number.parseInt(maxEl?.value || "2", 10) || 2));
        attrs.push("min=1", "max=" + maxVal);
      }
      if (publicEl && publicEl.checked) {
        attrs.push("public=true");
      }
      const hours = Number.parseInt(closeEl?.value || "0", 10) || 0;
      if (hours > 0) {
        const dt = new Date(Date.now() + hours * 3600000).toISOString().slice(0, 16);
        attrs.push("close=" + dt);
      }
      const block = `[poll ${attrs.join(" ")}]\n${lines.map((o) => "- " + o).join("\n")}\n[/poll]\n`;
      const pos = textarea.selectionStart ?? textarea.value.length;
      const before = textarea.value.slice(0, pos);
      const after = textarea.value.slice(pos);
      const padBefore = before.length > 0 && !before.endsWith("\n") ? "\n\n" : "";
      const padAfter = after.length > 0 && !after.startsWith("\n") ? "\n" : "";
      textarea.value = before + padBefore + block + padAfter + after;
      textarea.dispatchEvent(new Event("input", { bubbles: true }));
      const panel = $("[data-poll-builder]", editor);
      const tBtn = $("[data-poll-toggle]", editor);
      if (panel) panel.classList.add("hidden");
      if (tBtn) tBtn.setAttribute("aria-expanded", "false");
    }
  });

  // --- Category topic template auto-fill -------------------------------
  $$("form[data-category-templates]").forEach((form) => {
    const select = $('select[name="category_id"]', form);
    const textarea = $('textarea[name="raw"]', form);
    if (!select || !textarea) return;
    let map = {};
    try {
      map = JSON.parse(form.dataset.categoryTemplates || "{}");
    } catch (_) {
      map = {};
    }
    let lastAuto = map[select.value] || "";
    if (!textarea.value.trim() && lastAuto) {
      textarea.value = lastAuto;
    }
    select.addEventListener("change", () => {
      const nextTpl = map[select.value] || "";
      const current = textarea.value;
      if (!current.trim() || current === lastAuto) {
        textarea.value = nextTpl;
        lastAuto = nextTpl;
        textarea.dispatchEvent(new Event("input", { bubbles: true }));
      }
    });
  });

  // --- Avatar multipart upload with CSRF header ------------------------
  const avatarForm = $("[data-avatar-upload-form]");
  if (avatarForm) {
    avatarForm.addEventListener("submit", async (event) => {
      event.preventDefault();
      const input = $('input[type="file"]', avatarForm);
      if (!input || !input.files || !input.files.length) return;
      const csrfInput = $('input[name="_csrf"]', avatarForm);
      const token = csrfInput ? csrfInput.value : "";
      const data = new FormData();
      data.append("file", input.files[0]);
      try {
        const resp = await fetch(avatarForm.getAttribute("action") || "/preferences/avatar", {
          method: "POST",
          headers: token ? { "X-CSRF-Token": token } : {},
          body: data,
          credentials: "same-origin",
        });
        if (resp.redirected) {
          window.location.href = resp.url;
        } else {
          window.location.reload();
        }
      } catch (_) {
        window.location.reload();
      }
    });
  }
})();
