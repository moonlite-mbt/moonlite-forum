//! Markdown editor with a formatting toolbar, write/preview tabs, character
//! count, draft autosave and image upload.
//!
//! Progressive enhancement: without JavaScript this is a plain textarea inside
//! the form, and the server still renders the submitted markdown.

///|
fn editor_tool(icon_name : String, command : String, label : String) -> @view.VNode {
  @view.button([@view.icon(name=icon_name, size=15L)], attrs=[
    ui_class(["ui-btn", "ui-btn-ghost", "ui-btn-icon", "ml-editor-tool"]),
    @view.attr("type", "button"),
    @view.attr("data-md", command),
    @view.attr("title", label),
    @view.attr("aria-label", label),
  ])
}

///|
fn editor_tab(label : String, mode : String, active : Bool) -> @view.VNode {
  @view.button([@view.text(label)], attrs=[
    ui_class(if active {
      ["ui-tab", "ui-tab-active", "ml-editor-tab"]
    } else {
      ["ui-tab", "ml-editor-tab"]
    }),
    @view.attr("type", "button"),
    @view.attr("data-editor-tab", mode),
  ])
}

///|
pub fn markdown_editor(
  value~ : String = "",
  draft_key~ : String = "",
  errors~ : Map[String, Array[String]] = Map([]),
  rows~ : String = "10",
  upload_url~ : String = "",
  editor_script~ : String? = None,
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let textarea_attrs : Array[@view.Attr] = [
    ui_class(["ui-textarea", "ml-editor-input"]),
    @view.attr("name", "raw"),
    @view.attr("rows", rows),
    @view.attr("data-editor-input", ""),
    @view.attr("spellcheck", "true"),
  ]
  if !draft_key.is_empty() {
    textarea_attrs.push(@view.attr("data-draft-key", draft_key))
  }
  let upload : Array[@view.VNode] = []
  if !upload_url.is_empty() {
    upload.push(
      @view.label([
        @view.icon(name="image", size=15L),
        @view.text("Attach"),
        @view.input(attrs=[
          @view.attr("type", "file"),
          @view.attr("name", "file"),
          @view.attr("accept", "image/png,image/jpeg,image/gif,image/webp"),
          @view.attr("data-upload", upload_url),
          @view.attr_class("ml-editor-file"),
        ]),
      ], attrs=[
        ui_class(["ui-btn", "ui-btn-outline", "ui-btn-sm", "ml-editor-upload"]),
      ]),
    )
  }
  let error_nodes : Array[@view.VNode] = []
  for message in errors.get("raw").unwrap_or([]) {
    error_nodes.push(@view.div([@view.text(message)], attrs=[
      ui_class(["ui-error"]),
    ]))
  }
  let status : Array[@view.VNode] = [
    @view.span([
      @view.span([@view.text(value.length().to_string())], attrs=[
        @view.attr("data-editor-count", ""),
      ]),
      @view.text(" chars"),
    ], attrs=[ui_class(["ml-editor-count"])]),
    @view.span([], attrs=[
      @view.attr_id("draft-status"),
      @view.attr_class("draft-status"),
    ]),
    @view.span([@view.text("Markdown formatting is supported.")], attrs=[
      ui_class(["ml-editor-hint"]),
    ]),
  ]
  for node in upload {
    status.push(node)
  }
  let root : Array[@view.VNode] = [
    @view.div([
      editor_tab("Write", "write", true),
      editor_tab("Preview", "preview", false),
      @view.span([@view.text("Markdown")], attrs=[ui_class(["ml-editor-badge"])]),
    ], attrs=[
      ui_class(["ui-tabs", "ml-editor-tabs"]),
      @view.attr("role", "tablist"),
    ]),
    @view.div([
      editor_tool("bold", "bold", "Bold (Ctrl+B)"),
      editor_tool("italic", "italic", "Italic (Ctrl+I)"),
      editor_tool("heading", "heading", "Heading"),
      editor_tool("link", "link", "Link (Ctrl+K)"),
      editor_tool("quote", "quote", "Quote"),
      editor_tool("code", "code", "Inline code"),
      editor_tool("list", "list", "Bulleted list"),
      editor_tool("list-ordered", "ordered", "Numbered list"),
    ], attrs=[
      ui_class(["ml-editor-toolbar"]),
      @view.attr("role", "toolbar"),
      @view.attr("aria-label", "Formatting"),
    ]),
    @view.div([
      @view.textarea([@view.text(value)], attrs=textarea_attrs),
      @view.div([], attrs=[
        @view.attr_id("preview-raw"),
        ui_class(["ml-editor-preview", "hidden"]),
        @view.attr("data-editor-preview", ""),
      ]),
    ], attrs=[ui_class(["ml-editor-body"])]),
    @view.div(status, attrs=[ui_class(["ml-editor-status"])]),
  ]
  for node in error_nodes {
    root.push(node)
  }
  match editor_script {
    Some(url) =>
      root.push(
        @view.script([], attrs=[
          @view.attr_src(safe_url(url)),
          @view.attr("defer", ""),
        ]),
      )
    None => ()
  }
  @view.div(root, attrs=@view.merge_attrs([
    [
      ui_class(["ml-editor"]),
      @view.attr("data-editor", ""),
      @view.attr("data-tiptap", ""),
    ],
    attrs,
  ]))
}
