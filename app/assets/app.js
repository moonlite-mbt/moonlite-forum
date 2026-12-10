// MoonLite forum progressive enhancement. Everything here builds on the
// server rendered pages: no framework, no build step, and every interaction
// degrades to a plain form when JavaScript is unavailable.
(() => {
  "use strict";

  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => Array.from(root.querySelectorAll(selector));
  const csrfToken = () => ($('input[name="_csrf"]') || {}).value || "";
  const POST = (url, data, headers = {}) =>
    fetch(url, {
      method: "POST",
      credentials: "same-origin",
      headers: { "content-type": "application/x-www-form-urlencoded", ...headers },
      body: new URLSearchParams(data).toString(),
    });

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

  // --- Composer preview and drafts -------------------------------------
  const textarea = $("textarea[data-draft-key]");
  if (textarea) {
    const key = textarea.dataset.draftKey;
    const form = textarea.closest("form");
    const status = $("#draft-status");
    const preview = $("#preview-raw");
    let saveTimer = null;
    const save = async () => {
      if (!form) return;
      const titleInput = form.querySelector('input[name="title"]');
      try {
        await POST("/drafts", {
          draft_key: key,
          title: titleInput ? titleInput.value : "",
          raw: textarea.value,
          _csrf: csrfToken(),
        });
        if (status) {
          status.textContent = "Saved";
          setTimeout(() => (status.textContent = ""), 1500);
        }
      } catch (_) {
        if (status) status.textContent = "Draft not saved";
      }
    };
    const schedule = () => {
      clearTimeout(saveTimer);
      saveTimer = setTimeout(save, 1200);
    };
    textarea.addEventListener("input", schedule);
    if (form) {
      form.addEventListener("submit", () => {
        fetch("/drafts/" + encodeURIComponent(key), {
          method: "DELETE",
          credentials: "same-origin",
          headers: { "x-csrf-token": csrfToken() },
        }).catch(() => {});
      });
    }
    const uploadTarget = (() => {
      const uploader = $("[data-upload]", form || document);
      return uploader ? uploader.dataset.upload : "/uploads";
    })();
    const insertAtCursor = (text) => {
      const start = textarea.selectionStart || textarea.value.length;
      const end = textarea.selectionEnd || start;
      textarea.setRangeText(text, start, end, "end");
      textarea.dispatchEvent(new Event("input"));
    };
    const uploadFile = async (file) => {
      if (!file) return;
      const statusLabel = $("#draft-status");
      if (statusLabel) statusLabel.textContent = "Uploading…";
      try {
        const data = new FormData();
        data.append("file", file);
        const response = await fetch(uploadTarget, {
          method: "POST",
          credentials: "same-origin",
          headers: { "x-csrf-token": csrfToken() },
          body: data,
        });
        if (!response.ok) throw new Error(String(response.status));
        const payload = await response.json();
        insertAtCursor(payload.markdown);
        if (statusLabel) statusLabel.textContent = "Image attached";
      } catch (_) {
        if (statusLabel) statusLabel.textContent = "Upload failed";
      }
    };
    const uploader = $("[data-upload]", form || document);
    if (uploader) {
      uploader.addEventListener("change", async () => {
        const file = uploader.files && uploader.files[0];
        await uploadFile(file);
        uploader.value = "";
      });
    }
    const imageFile = (list) => {
      if (!list) return null;
      for (const file of list) {
        if (file.type && file.type.startsWith("image/")) return file;
      }
      return null;
    };
    textarea.addEventListener("paste", (event) => {
      const file = imageFile(event.clipboardData && event.clipboardData.files);
      if (!file) return;
      event.preventDefault();
      uploadFile(file);
    });
    textarea.addEventListener("dragover", (event) => event.preventDefault());
    textarea.addEventListener("drop", (event) => {
      const file = imageFile(event.dataTransfer && event.dataTransfer.files);
      if (!file) return;
      event.preventDefault();
      uploadFile(file);
    });
    const previewButton = $("[data-preview]", form || document);
    if (previewButton && preview) {
      previewButton.addEventListener("click", async () => {
        previewButton.disabled = true;
        try {
          const response = await POST(
            "/preview",
            { raw: textarea.value, _csrf: csrfToken() },
            { "x-csrf-token": csrfToken() },
          );
          if (!response.ok) return;
          const payload = await response.json();
          preview.innerHTML = payload.cooked;
          preview.classList.toggle("hidden");
        } finally {
          previewButton.disabled = false;
        }
      });
    }
  }

  // --- Markdown editors ---------------------------------------------------
  const initEditors = () => {
    $$("[data-editor]").forEach((editor) => {
      const input = $("[data-editor-input]", editor);
      const preview = $("[data-editor-preview]", editor);
      const count = $("[data-editor-count]", editor);
      if (!input) return;
      const syncCount = () => {
        if (count) count.textContent = String(input.value.length);
      };
      syncCount();
      input.addEventListener("input", syncCount);
      const wrap = (before, after, fallback) => {
        const start = input.selectionStart;
        const end = input.selectionEnd;
        const value = input.value;
        const selected = value.slice(start, end) || fallback;
        input.value = value.slice(0, start) + before + selected + after + value.slice(end);
        input.focus();
        const cursor = start + before.length + selected.length;
        input.setSelectionRange(cursor, cursor);
        syncCount();
      };
      const commands = {
        bold: () => wrap("**", "**", "bold text"),
        italic: () => wrap("_", "_", "italic text"),
        heading: () => wrap("## ", "", "Heading"),
        link: () => wrap("[", "](https://)", "link text"),
        quote: () => wrap("> ", "", "quote"),
        code: () => wrap("`", "`", "code"),
        list: () => wrap("- ", "", "item"),
        ordered: () => wrap("1. ", "", "item"),
      };
      $$("[data-md]", editor).forEach((button) => {
        button.addEventListener("click", (event) => {
          event.preventDefault();
          const command = commands[button.dataset.md];
          if (command) command();
        });
      });
      input.addEventListener("keydown", (event) => {
        if (!(event.metaKey || event.ctrlKey)) return;
        const key = event.key.toLowerCase();
        const shortcut =
          key === "b" ? commands.bold : key === "i" ? commands.italic : key === "k" ? commands.link : null;
        if (shortcut) {
          event.preventDefault();
          shortcut();
        }
      });
      const tabs = $$("[data-editor-tab]", editor);
      const showPreview = async () => {
        if (!preview) return;
        const response = await POST(
          "/preview",
          { raw: input.value, _csrf: csrfToken() },
          { "x-csrf-token": csrfToken() },
        );
        if (!response.ok) return;
        const payload = await response.json();
        preview.innerHTML = payload.cooked || "";
      };
      tabs.forEach((tab) => {
        tab.addEventListener("click", async () => {
          const mode = tab.dataset.editorTab;
          tabs.forEach((other) => other.classList.toggle("ui-tab-active", other === tab));
          if (mode === "preview") {
            await showPreview();
            if (preview) preview.classList.remove("hidden");
            input.classList.add("hidden");
          } else {
            if (preview) preview.classList.add("hidden");
            input.classList.remove("hidden");
          }
        });
      });
    });
  };
  initEditors();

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
})();
