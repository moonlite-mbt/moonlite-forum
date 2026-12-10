/**
 * MoonLite markdown editor enhancement.
 *
 * The textarea is the single source of truth. "Write" edits raw markdown;
 * "Preview" asks the server to render that same markdown with the renderer
 * used for published posts. Nothing is round-tripped through HTML, so the
 * preview can never drift from what will actually be published.
 */
(() => {
  "use strict";

  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => Array.from(root.querySelectorAll(selector));
  const csrfToken = () => ($('input[name="_csrf"]') || {}).value || "";

  const post = (url, data, headers = {}) =>
    fetch(url, {
      method: "POST",
      credentials: "same-origin",
      headers: { "content-type": "application/x-www-form-urlencoded", ...headers },
      body: new URLSearchParams(data).toString(),
    });

  const postJson = async (url, data) => {
    const response = await post(url, data, { "x-csrf-token": csrfToken() });
    if (!response.ok) throw new Error(String(response.status));
    return response.json();
  };

  const setStatus = (node, text, resetAfter = 0) => {
    if (!node) return;
    node.textContent = text;
    if (resetAfter) {
      setTimeout(() => {
        if (node.textContent === text) node.textContent = "";
      }, resetAfter);
    }
  };

  const imageFile = (list) => {
    if (!list) return null;
    for (const file of list) {
      if (file.type && file.type.startsWith("image/")) return file;
    }
    return null;
  };

  const mount = (root) => {
    if (root.dataset.markdownReady === "1") return;
    const input = $("[data-editor-input]", root);
    if (!input) return;
    root.dataset.markdownReady = "1";

    const form = input.closest("form");
    const draftKey = input.dataset.draftKey || "";
    const status = $("[data-editor-status]", root);
    const count = $("[data-editor-count]", root);
    const preview = $("[data-editor-preview]", root);
    const toolbar = $(".ml-editor-toolbar", root);
    const writePanel = $(".ml-editor-write", root);
    const tabs = $$("[data-editor-tab]", root);
    const upload = $("[data-upload]", root);
    const uploadLabel = upload ? upload.closest(".ml-editor-upload") : null;
    let saved = { start: 0, end: 0 };
    let saveTimer = null;
    let previewSeq = 0;

    const syncCount = () => {
      if (count) count.textContent = String(input.value.length);
    };
    const remember = () => {
      saved = { start: input.selectionStart ?? 0, end: input.selectionEnd ?? 0 };
    };
    const selection = () =>
      document.activeElement === input
        ? {
            start: input.selectionStart ?? input.value.length,
            end: input.selectionEnd ?? input.value.length,
          }
        : saved;

    // Replacing the whole value in one native edit keeps the browser's undo
    // stack intact instead of leaving a programmatically modified textarea.
    const replaceValue = (value, caret) => {
      remember();
      input.focus({ preventScroll: true });
      input.setSelectionRange(0, input.value.length);
      let inserted = false;
      try {
        inserted = document.execCommand("insertText", false, value);
      } catch (_) {
        inserted = false;
      }
      if (!inserted) input.value = value;
      const at = Math.max(0, Math.min(value.length, caret));
      input.setSelectionRange(at, at);
      saved = { start: at, end: at };
      input.dispatchEvent(new Event("input", { bubbles: true }));
      if (preview && !preview.classList.contains("hidden")) renderPreview();
    };

    const wrapInline = (before, after, placeholder) => {
      const { start, end } = selection();
      const value = input.value;
      const body = value.slice(start, end) || placeholder;
      replaceValue(
        value.slice(0, start) + before + body + after + value.slice(end),
        start + before.length + body.length,
      );
    };

    const prefixLines = (prefix) => {
      const { start, end } = selection();
      const value = input.value;
      const from = start === 0 ? 0 : value.lastIndexOf("\n", start - 1) + 1;
      const newline = value.indexOf("\n", end);
      const to = newline === -1 ? value.length : newline;
      const lines = value.slice(from, to).split("\n");
      const remove = lines.every((line) => line.startsWith(prefix));
      const block = lines
        .map((line) => (remove ? line.slice(prefix.length) : prefix + line))
        .join("\n");
      const caret = Math.max(from, start + (remove ? -prefix.length : prefix.length));
      replaceValue(value.slice(0, from) + block + value.slice(to), caret);
    };

    const insertLink = () => {
      const { start, end } = selection();
      const value = input.value;
      const label = value.slice(start, end) || "link text";
      const snippet = "[" + label + "](https://)";
      replaceValue(
        value.slice(0, start) + snippet + value.slice(end),
        start + label.length + 11,
      );
    };

    const commands = {
      bold: () => wrapInline("**", "**", "bold text"),
      italic: () => wrapInline("_", "_", "italic text"),
      code: () => wrapInline("`", "`", "code"),
      link: insertLink,
      heading: () => prefixLines("## "),
      quote: () => prefixLines("> "),
      list: () => prefixLines("- "),
      ordered: () => prefixLines("1. "),
    };

    if (toolbar) {
      $$("[data-md]", toolbar).forEach((button) => {
        button.addEventListener("click", (event) => {
          event.preventDefault();
          const command = commands[button.dataset.md];
          if (command) command();
        });
      });
    }

    input.addEventListener("keydown", (event) => {
      if (!(event.metaKey || event.ctrlKey) || event.altKey) return;
      const command = {
        b: commands.bold,
        i: commands.italic,
        k: commands.link,
      }[event.key.toLowerCase()];
      if (!command) return;
      event.preventDefault();
      command();
    });
    input.addEventListener("keyup", remember);
    input.addEventListener("mouseup", remember);
    input.addEventListener("blur", remember);
    const formCsrf = () =>
      (form && ($('input[name="_csrf"]', form) || {}).value) || csrfToken();
    input.addEventListener("input", () => {
      syncCount();
      if (!draftKey || !form) return;
      clearTimeout(saveTimer);
      saveTimer = setTimeout(async () => {
        try {
          const title = form.querySelector('input[name="title"]');
          const token = formCsrf();
          const res = await post(
            "/drafts",
            {
              draft_key: draftKey,
              title: title ? title.value : "",
              raw: input.value,
              _csrf: token,
            },
            { "x-csrf-token": token },
          );
          if (!res.ok) throw new Error(String(res.status));
          setStatus(status, "Saved", 1500);
        } catch (_) {
          setStatus(status, "Draft not saved");
        }
      }, 1200);
    });

    if (form && draftKey) {
      form.addEventListener("submit", () => {
        fetch("/drafts/" + encodeURIComponent(draftKey), {
          method: "DELETE",
          credentials: "same-origin",
          headers: { "x-csrf-token": csrfToken() },
        }).catch(() => {});
      });
    }

    const renderPreview = async () => {
      if (!preview) return;
      const seq = ++previewSeq;
      try {
        const payload = await postJson("/preview", {
          raw: input.value,
          _csrf: csrfToken(),
        });
        if (seq !== previewSeq) return;
        preview.innerHTML = payload.cooked || "";
      } catch (_) {
        if (seq === previewSeq) preview.textContent = "Preview unavailable.";
      }
    };

    const showMode = (mode, focusEditor) => {
      const isPreview = mode === "preview";
      tabs.forEach((tab) => {
        const active = tab.dataset.editorTab === mode;
        tab.classList.toggle("ui-tab-active", active);
        tab.setAttribute("aria-selected", String(active));
        tab.tabIndex = active ? 0 : -1;
      });
      if (toolbar) toolbar.classList.toggle("hidden", isPreview);
      if (uploadLabel) uploadLabel.classList.toggle("hidden", isPreview);
      if (writePanel) writePanel.classList.toggle("hidden", isPreview);
      input.classList.toggle("hidden", isPreview);
      if (preview) preview.classList.toggle("hidden", !isPreview);
      if (isPreview) renderPreview();
      else if (focusEditor) input.focus({ preventScroll: true });
    };

    tabs.forEach((tab, index) => {
      tab.addEventListener("click", () => showMode(tab.dataset.editorTab, false));
      tab.addEventListener("keydown", (event) => {
        if (event.key !== "ArrowLeft" && event.key !== "ArrowRight") return;
        event.preventDefault();
        const delta = event.key === "ArrowRight" ? 1 : tabs.length - 1;
        const next = tabs[(index + delta) % tabs.length];
        next.focus();
        showMode(next.dataset.editorTab, false);
      });
    });

    const uploadImage = async (file) => {
      if (!file) return;
      setStatus(status, "Uploading…");
      const data = new FormData();
      data.append("file", file);
      try {
        const response = await fetch(upload ? upload.dataset.upload : "/uploads", {
          method: "POST",
          credentials: "same-origin",
          headers: { "x-csrf-token": csrfToken() },
          body: data,
        });
        if (!response.ok) throw new Error(String(response.status));
        const payload = await response.json();
        if (!payload.markdown) throw new Error("upload returned no markdown");
        const at = selection();
        const snippet = payload.markdown + "\n";
        replaceValue(
          input.value.slice(0, at.start) + snippet + input.value.slice(at.end),
          at.start + snippet.length,
        );
        setStatus(status, "Image attached", 1500);
      } catch (_) {
        setStatus(status, "Upload failed");
      }
    };

    if (upload) {
      upload.addEventListener("change", () => {
        const file = upload.files && upload.files[0];
        uploadImage(file);
        upload.value = "";
      });
    }
    input.addEventListener("paste", (event) => {
      const file = imageFile(event.clipboardData && event.clipboardData.files);
      if (!file) return;
      event.preventDefault();
      uploadImage(file);
    });
    input.addEventListener("dragover", (event) => event.preventDefault());
    input.addEventListener("drop", (event) => {
      const file = imageFile(event.dataTransfer && event.dataTransfer.files);
      if (!file) return;
      event.preventDefault();
      uploadImage(file);
    });

    syncCount();
    const active = tabs.find((tab) => tab.classList.contains("ui-tab-active")) || tabs[0];
    showMode(active ? active.dataset.editorTab : "write", false);
  };

  const boot = () => $$("[data-markdown-editor]").forEach(mount);
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", boot);
  } else {
    boot();
  }
  window.MoonLiteEditor = { boot };
})();
