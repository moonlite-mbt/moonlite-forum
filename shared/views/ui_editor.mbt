//! Markdown editor with a formatting toolbar, write/preview tabs, character
//! count, draft autosave and image upload.
//!
//! Progressive enhancement: without JavaScript this is a plain textarea inside
//! the form, and the server still renders the submitted markdown.

///|
fn editor_tool(icon_name : String, command : String, label : String) -> @view.VNode {
  ui_icon_button(icon_name, label=label, variant="ghost", attrs=[
    @view.attr_class("ml-editor-tool"),
    @view.attr("type", "button"),
    @view.attr("data-md", command),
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
    @view.attr("id", "ml-tab-" + mode),
    @view.attr("role", "tab"),
    @view.attr("aria-selected", if active { "true" } else { "false" }),
    @view.attr("aria-controls", "ml-panel-" + mode),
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
  i18n~ : @view.I18n? = None,
) -> @view.VNode {
  let textarea_attrs : Array[@view.Attr] = [
    @view.attr_class("ml-editor-input"),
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
        @view.text(i18n_or(i18n, @gen.I18nKey::LayoutEditorAttach, "Attach")),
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
      @view.text(i18n_or(i18n, @gen.I18nKey::LayoutEditorChars, " chars")),
    ], attrs=[ui_class(["ml-editor-count"])]),
    @view.span([], attrs=[
      @view.attr("data-editor-status", ""),
      @view.attr_class("draft-status"),
    ]),
    @view.span([@view.text(i18n_or(i18n, @gen.I18nKey::LayoutEditorHint, "Markdown formatting is supported."))], attrs=[
      ui_class(["ml-editor-hint"]),
    ]),
  ]
  for node in upload {
    status.push(node)
  }
  let root : Array[@view.VNode] = [
    @view.div([
      editor_tab(i18n_or(i18n, @gen.I18nKey::LayoutEditorWrite, "Write"), "write", true),
      editor_tab(i18n_or(i18n, @gen.I18nKey::LayoutEditorPreview, "Preview"), "preview", false),
      ui_badge(i18n_or(i18n, @gen.I18nKey::LayoutEditorBadge, "Markdown"), attrs=[@view.attr_class("ml-editor-badge")]),
    ], attrs=[
      ui_class(["ui-tabs", "ml-editor-tabs"]),
      @view.attr("role", "tablist"),
    ]),
    @view.div([
      editor_tool("bold", "bold", i18n_or(i18n, @gen.I18nKey::LayoutEditorBold, "Bold (Ctrl+B)")),
      editor_tool("italic", "italic", i18n_or(i18n, @gen.I18nKey::LayoutEditorItalic, "Italic (Ctrl+I)")),
      editor_tool("heading", "heading", i18n_or(i18n, @gen.I18nKey::LayoutEditorHeading, "Heading")),
      editor_tool("link", "link", i18n_or(i18n, @gen.I18nKey::LayoutEditorLink, "Link (Ctrl+K)")),
      editor_tool("quote", "quote", i18n_or(i18n, @gen.I18nKey::LayoutEditorQuote, "Quote")),
      editor_tool("code", "code", i18n_or(i18n, @gen.I18nKey::LayoutEditorInlineCode, "Inline code")),
      editor_tool("list", "list", i18n_or(i18n, @gen.I18nKey::LayoutEditorBulletedList, "Bulleted list")),
      editor_tool("list-ordered", "ordered", i18n_or(i18n, @gen.I18nKey::LayoutEditorNumberedList, "Numbered list")),
      ui_button(i18n_or(i18n, @gen.I18nKey::TopicsPollBuilderToggle, "Poll"), attrs=[
        @view.attr("type", "button"),
        @view.attr("data-poll-toggle", ""),
        @view.attr("aria-expanded", "false"),
        ui_class(["action-button", "ml-editor-poll-btn"]),
      ]),
    ], attrs=[
      ui_class(["ml-editor-toolbar"]),
      @view.attr("role", "toolbar"),
      @view.attr("aria-label", i18n_or(i18n, @gen.I18nKey::LayoutEditorFormatting, "Formatting")),
    ]),
    @view.div([
      @view.strong([@view.text(i18n_or(i18n, @gen.I18nKey::TopicsPollBuilderTitle, "Insert poll"))], attrs=[
        ui_class(["poll-builder-title"]),
      ]),
      @view.div([
        select_field(
          "poll_builder_type",
          [
            ("regular", i18n_or(i18n, @gen.I18nKey::TopicsPollBuilderTypeRegular, "Single choice")),
            ("multiple", i18n_or(i18n, @gen.I18nKey::TopicsPollBuilderTypeMultiple, "Multiple choice")),
          ],
          label=Some(i18n_or(i18n, @gen.I18nKey::TopicsPollBuilderType, "Poll type")),
          attrs=[@view.attr("data-poll-field", "type")],
        ),
        ui_field(
          i18n_or(i18n, @gen.I18nKey::TopicsPollBuilderMaxChoices, "Max choices (multiple)"),
          [
            ui_input(
              name="poll_builder_max",
              value="2",
              input_type="number",
              attrs=[
                @view.attr("min", "1"),
                @view.attr("max", "20"),
                @view.attr("data-poll-field", "max"),
              ],
            ),
          ],
          name="poll_builder_max",
        ),
        ui_field(
          i18n_or(i18n, @gen.I18nKey::TopicsPollBuilderCloseHours, "Auto-close (hours, 0 = manual)"),
          [
            ui_input(
              name="poll_builder_close_hours",
              value="0",
              input_type="number",
              attrs=[
                @view.attr("min", "0"),
                @view.attr("max", "8760"),
                @view.attr("data-poll-field", "close_hours"),
              ],
            ),
          ],
          name="poll_builder_close_hours",
        ),
      ], attrs=[ui_class(["poll-builder-grid"])]),
      @view.label([
        @view.input(attrs=[
          @view.attr("type", "checkbox"),
          @view.attr("data-poll-field", "public"),
        ]),
        @view.text(" " + i18n_or(i18n, @gen.I18nKey::TopicsPollBuilderPublic, "Show who voted")),
      ], attrs=[ui_class(["poll-builder-public"])]),
      ui_field(
        i18n_or(i18n, @gen.I18nKey::TopicsPollBuilderOptions, "Options (one per line)"),
        [
          ui_textarea(
            name="poll_builder_options",
            attrs=[
              @view.attr("rows", "4"),
              @view.attr("placeholder", "Option 1\nOption 2"),
              @view.attr("data-poll-field", "options"),
            ],
          ),
        ],
        name="poll_builder_options",
      ),
      @view.div([
        ui_button(i18n_or(i18n, @gen.I18nKey::TopicsPollBuilderInsert, "Insert into post"), attrs=[
          @view.attr("type", "button"),
          @view.attr("data-poll-insert", ""),
          ui_class(["button", "button-primary"]),
        ]),
      ], attrs=[ui_class(["poll-builder-actions"])]),
    ], attrs=[
      ui_class(["poll-builder-panel", "hidden"]),
      @view.attr("data-poll-builder", ""),
    ]),
    @view.div([
      @view.div([
        ui_textarea(name="raw", value=value, errors=errors, attrs=textarea_attrs),
      ], attrs=[
        ui_class(["ml-editor-write"]),
        @view.attr("id", "ml-panel-write"),
        @view.attr("role", "tabpanel"),
        @view.attr("aria-labelledby", "ml-tab-write"),
      ]),
      @view.div([], attrs=[
        @view.attr_id("ml-panel-preview"),
        @view.attr("role", "tabpanel"),
        @view.attr("aria-labelledby", "ml-tab-preview"),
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
      @view.attr("data-markdown-editor", ""),
    ],
    attrs,
  ]))
}
