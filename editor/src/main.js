/**
 * MoonLite rich text editor: TipTap (ProseMirror) mounted over the server
 * rendered markdown textarea. Markdown stays the source of truth: the editor
 * is seeded from the textarea and every update is serialised back to it, so
 * forms keep submitting markdown and the server keeps rendering it.
 */
import { Editor } from "@tiptap/core";
import StarterKit from "@tiptap/starter-kit";
import Link from "@tiptap/extension-link";
import Image from "@tiptap/extension-image";
import Placeholder from "@tiptap/extension-placeholder";
import { marked } from "marked";
import TurndownService from "turndown";

const turndown = new TurndownService({
  headingStyle: "atx",
  codeBlockStyle: "fenced",
  bulletListMarker: "-",
  emDelimiter: "_",
});
turndown.addRule("strikethrough", {
  filter: ["del", "s"],
  replacement: (content) => "~~" + content + "~~",
});

const htmlOf = (markdown) => marked.parse(markdown || "", { async: false });
const markdownOf = (html) => turndown.turndown(html || "").trim();

const commandFor = (chain, name) => {
  switch (name) {
    case "bold":
      return chain.toggleBold();
    case "italic":
      return chain.toggleItalic();
    case "heading":
      return chain.toggleHeading({ level: 2 });
    case "link":
      return chain.toggleLink({ href: window.prompt("Link URL", "https://") || "" });
    case "quote":
      return chain.toggleBlockquote();
    case "code":
      return chain.toggleCode();
    case "list":
      return chain.toggleBulletList();
    case "ordered":
      return chain.toggleOrderedList();
    default:
      return null;
  }
};

const freshen = (node) => {
  const clone = node.cloneNode(true);
  node.replaceWith(clone);
  return clone;
};

const mount = (root) => {
  if (root.dataset.tiptapReady === "1") return;
  const textarea = root.querySelector("[data-editor-input]");
  if (!textarea) return;
  const host = document.createElement("div");
  host.className = "tiptap-host";
  textarea.parentNode.insertBefore(host, textarea);
  textarea.classList.add("hidden");
  const editor = new Editor({
    element: host,
    extensions: [
      StarterKit.configure({ codeBlock: { languageClassPrefix: "language-" } }),
      Link.configure({ openOnClick: false, autolink: true }),
      Image,
      Placeholder.configure({
        placeholder: textarea.getAttribute("placeholder") || "Write your post…",
      }),
    ],
    content: htmlOf(textarea.value),
    onUpdate: () => {
      textarea.value = markdownOf(editor.getHTML());
      const count = root.querySelector("[data-editor-count]");
      if (count) count.textContent = String(textarea.value.length);
    },
  });
  root.dataset.tiptapReady = "1";
  root.querySelectorAll("[data-md]").forEach((button) => {
    const fresh = freshen(button);
    fresh.addEventListener("click", (event) => {
      event.preventDefault();
      const chain = commandFor(editor.chain().focus(), fresh.dataset.md);
      if (chain) chain.run();
    });
  });
  root.querySelectorAll("[data-editor-tab]").forEach((tab) => {
    const fresh = freshen(tab);
    fresh.addEventListener("click", (event) => {
      event.preventDefault();
      const mode = fresh.dataset.editorTab;
      root
        .querySelectorAll("[data-editor-tab]")
        .forEach((other) => other.classList.toggle("ui-tab-active", other === fresh));
      const preview = root.querySelector("[data-editor-preview]");
      if (mode === "preview") {
        if (preview) {
          preview.innerHTML = editor.getHTML();
          preview.classList.remove("hidden");
        }
        host.classList.add("hidden");
        textarea.classList.add("hidden");
      } else {
        if (preview) preview.classList.add("hidden");
        host.classList.remove("hidden");
        textarea.classList.add("hidden");
      }
    });
  });
  const upload = root.querySelector("[data-upload]");
  if (upload) {
    const freshUpload = freshen(upload);
    freshUpload.addEventListener("change", async () => {
      const file = freshUpload.files && freshUpload.files[0];
      if (!file) return;
      const csrf = (document.querySelector('input[name="_csrf"]') || {}).value || "";
      const body = new FormData();
      body.append("file", file);
      const response = await fetch(freshUpload.dataset.upload, {
        method: "POST",
        credentials: "same-origin",
        headers: { "x-csrf-token": csrf },
        body,
      });
      if (!response.ok) return;
      const payload = await response.json();
      if (payload.url) {
        editor.chain().focus().setImage({ src: payload.url, alt: file.name }).run();
      }
      freshUpload.value = "";
    });
  }
};

const boot = () => document.querySelectorAll("[data-tiptap]").forEach(mount);
if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", boot);
} else {
  boot();
}
window.MoonLiteEditor = { boot };
