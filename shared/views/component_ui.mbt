//! shadcn/ui style component library.
//!
//! Every component returns a `VNode` built from the semantic `ui-*` classes in
//! `app/assets/styles/`. Variants mirror shadcn: default, secondary, outline,
//! ghost, danger and link; sizes sm/md/lg; `attrs` merge with the defaults
//! (class concatenation, later attributes win) so callers can extend any part.

///|
fn ui_class(parts : Array[String]) -> @view.Attr {
  @view.attr_class(@view.class_names(parts))
}

///|
fn ui_variant(prefix : String, variant : String) -> String {
  prefix + "-" + variant
}

///|
pub fn ui_button(
  label : String,
  variant~ : String = "default",
  size~ : String = "md",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let classes = ["ui-btn", ui_variant("ui-btn", variant)]
  if size != "md" {
    classes.push(ui_variant("ui-btn", size))
  }
  @view.button([@view.text(label)], attrs=@view.merge_attrs([
    [ui_class(classes)],
    attrs,
  ]))
}

///|
pub fn ui_icon_button(
  icon_name : String,
  label~ : String,
  variant~ : String = "ghost",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  @view.button([@view.icon(name=icon_name, size=16L)], attrs=@view.merge_attrs([
    [
      ui_class(["ui-btn", ui_variant("ui-btn", variant), "ui-btn-icon"]),
      @view.attr("aria-label", label),
      @view.attr("title", label),
    ],
    attrs,
  ]))
}

///|
/// Button with a leading icon, for actions that need both a glyph and a label.
pub fn ui_icon_text_button(
  icon_name : String,
  label : String,
  variant~ : String = "default",
  size~ : String = "md",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let classes = ["ui-btn", ui_variant("ui-btn", variant)]
  if size != "md" {
    classes.push(ui_variant("ui-btn", size))
  }
  @view.button(
    [@view.icon(name=icon_name, size=16L), @view.text(label)],
    attrs=@view.merge_attrs([[ui_class(classes)], attrs]),
  )
}

///|
pub fn ui_link_button(
  label : String,
  href : String,
  variant~ : String = "default",
  size~ : String = "md",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let classes = ["ui-btn", ui_variant("ui-btn", variant)]
  if size != "md" {
    classes.push(ui_variant("ui-btn", size))
  }
  @view.a(safe_url(href), [@view.text(label)], attrs=@view.merge_attrs([
    [ui_class(classes)],
    attrs,
  ]))
}

///|
pub fn ui_badge(
  text : String,
  variant~ : String = "secondary",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  @view.span([@view.text(text)], attrs=@view.merge_attrs([
    [ui_class(["ui-badge", ui_variant("ui-badge", variant)])],
    attrs,
  ]))
}

///|
pub fn ui_alert(
  children : Array[@view.VNode],
  title~ : String? = None,
  variant~ : String = "default",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let nodes : Array[@view.VNode] = []
  match title {
    Some(value) =>
      nodes.push(@view.div([@view.text(value)], attrs=[
        ui_class(["ui-alert-title"]),
      ]))
    None => ()
  }
  for node in children {
    nodes.push(node)
  }
  let classes = ["ui-alert"]
  if variant != "default" {
    classes.push(ui_variant("ui-alert", variant))
  }
  @view.div(nodes, attrs=@view.merge_attrs([[ui_class(classes)], attrs]))
}

///|
pub fn ui_card(
  children : Array[@view.VNode],
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  @view.div(children, attrs=@view.merge_attrs([[ui_class(["ui-card"])], attrs]))
}

///|
pub fn ui_card_header(
  title : String,
  description~ : String? = None,
) -> @view.VNode {
  let nodes : Array[@view.VNode] = [
    @view.h3([@view.text(title)], attrs=[ui_class(["ui-card-title"])]),
  ]
  match description {
    Some(value) =>
      nodes.push(@view.p([@view.text(value)], attrs=[
        ui_class(["ui-card-description"]),
      ]))
    None => ()
  }
  @view.div(nodes, attrs=[ui_class(["ui-card-header"])])
}

///|
pub fn ui_card_content(
  children : Array[@view.VNode],
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  @view.div(children, attrs=@view.merge_attrs([[ui_class(["ui-card-content"])], attrs]))
}

///|
pub fn ui_card_footer(children : Array[@view.VNode]) -> @view.VNode {
  @view.div(children, attrs=[ui_class(["ui-card-footer"])])
}

///|
pub fn ui_label(text : String, for_name~ : String? = None) -> @view.VNode {
  let attrs : Array[@view.Attr] = [ui_class(["ui-label"])]
  match for_name {
    Some(value) => attrs.push(@view.attr("for", value))
    None => ()
  }
  @view.label([@view.text(text)], attrs=attrs)
}

///|
pub fn ui_input(
  name~ : String,
  value~ : String = "",
  input_type~ : String = "text",
  placeholder~ : String = "",
  errors~ : Map[String, Array[String]] = Map([]),
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let invalid = !errors.get(name).unwrap_or([]).is_empty()
  let classes = ["ui-input"]
  if invalid {
    classes.push("ui-invalid")
  }
  let base : Array[@view.Attr] = [
    ui_class(classes),
    @view.attr("name", name),
    @view.attr("value", value),
    @view.attr("type", input_type),
  ]
  if !placeholder.is_empty() {
    base.push(@view.attr("placeholder", placeholder))
  }
  @view.input(attrs=@view.merge_attrs([base, attrs]))
}

///|
pub fn ui_textarea(
  name~ : String,
  value~ : String = "",
  errors~ : Map[String, Array[String]] = Map([]),
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let invalid = !errors.get(name).unwrap_or([]).is_empty()
  let classes = ["ui-textarea"]
  if invalid {
    classes.push("ui-invalid")
  }
  @view.textarea([@view.text(value)], attrs=@view.merge_attrs([
    [
      ui_class(classes),
      @view.attr("name", name),
      @view.attr("rows", "6"),
    ],
    attrs,
  ]))
}

///|
pub fn ui_select(
  name~ : String,
  options~ : Array[(String, String)],
  selected~ : String = "",
  errors~ : Map[String, Array[String]] = Map([]),
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let invalid = !errors.get(name).unwrap_or([]).is_empty()
  let classes = ["ui-select"]
  if invalid {
    classes.push("ui-invalid")
  }
  let items : Array[@view.VNode] = []
  for option in options {
    let (value, label) = option
    let attrs : Array[@view.Attr] = [
      @view.attr("value", value),
    ]
    if value == selected {
      attrs.push(@view.attr("selected", ""))
    }
    items.push(@view.option([@view.text(label)], attrs=attrs))
  }
  @view.select(items, attrs=@view.merge_attrs([
    [ui_class(classes), @view.attr("name", name)],
    attrs,
  ]))
}

///|
pub fn ui_field(
  label : String,
  children : Array[@view.VNode],
  name~ : String,
  hint~ : String? = None,
  errors~ : Map[String, Array[String]] = Map([]),
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let nodes : Array[@view.VNode] = [ui_label(label, for_name=Some(name))]
  for node in children {
    nodes.push(node)
  }
  match hint {
    Some(value) =>
      nodes.push(@view.span([@view.text(value)], attrs=[
        ui_class(["ui-help"]),
      ]))
    None => ()
  }
  for message in errors.get(name).unwrap_or([]) {
    nodes.push(@view.span([@view.text(message)], attrs=[
      ui_class(["ui-error"]),
    ]))
  }
  @view.div(nodes, attrs=@view.merge_attrs([[ui_class(["ui-field"])], attrs]))
}

///|
/// Shared select field: every combo in the forum goes through `ui_select` so
/// the control keeps the same themed look, caret and option colours.
pub fn select_field(
  name : String,
  options : Array[(String, String)],
  label~ : String? = None,
  selected~ : String? = None,
  errors~ : Map[String, Array[String]] = Map([]),
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let selected_value = match selected {
    Some(value) => value
    None => ""
  }
  let control_attrs : Array[@view.Attr] = [@view.attr("id", name)]
  for attr in attrs {
    control_attrs.push(attr)
  }
  ui_field(
    label.unwrap_or(name),
    [ui_select(name=name, options=options, selected=selected_value, errors=errors, attrs=control_attrs)],
    name=name,
    errors=errors,
  )
}

///|
pub fn ui_checkbox(
  name~ : String,
  checked~ : Bool = false,
  value~ : String = "1",
  label~ : String = "",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let input_attrs : Array[@view.Attr] = [
    @view.attr("type", "checkbox"),
    @view.attr("name", name),
    @view.attr("value", value),
    ui_class(["ui-checkbox"]),
  ]
  if checked {
    input_attrs.push(@view.attr("checked", ""))
  }
  @view.label([
    @view.input(attrs=@view.merge_attrs([input_attrs, attrs])),
    @view.span([@view.text(label)]),
  ], attrs=[ui_class(["ui-choice"])])
}

///|
pub fn ui_switch(
  name~ : String,
  checked~ : Bool = false,
  label~ : String = "",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let input_attrs : Array[@view.Attr] = [
    @view.attr("type", "checkbox"),
    @view.attr("name", name),
    @view.attr("value", "1"),
    ui_class(["ui-switch"]),
  ]
  if checked {
    input_attrs.push(@view.attr("checked", ""))
  }
  @view.label([
    @view.input(attrs=@view.merge_attrs([input_attrs, attrs])),
    @view.span([@view.text(label)]),
  ], attrs=[ui_class(["ui-choice"])])
}

///|
pub fn ui_radio_group(
  name~ : String,
  options~ : Array[(String, String)],
  selected~ : String = "",
) -> @view.VNode {
  let items : Array[@view.VNode] = []
  for option in options {
    let (value, label) = option
    let attrs : Array[@view.Attr] = [
      @view.attr("type", "radio"),
      @view.attr("name", name),
      @view.attr("value", value),
      ui_class(["ui-radio"]),
    ]
    if value == selected {
      attrs.push(@view.attr("checked", ""))
    }
    items.push(@view.label([
      @view.input(attrs=attrs),
      @view.span([@view.text(label)]),
    ], attrs=[ui_class(["ui-choice"])]))
  }
  @view.div(items, attrs=[ui_class(["ui-choices"])])
}

///|
pub fn ui_table(
  headers : Array[String],
  rows : Array[Array[@view.VNode]],
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let head : Array[@view.VNode] = []
  for header in headers {
    head.push(@view.th([@view.text(header)]))
  }
  let body : Array[@view.VNode] = []
  for row in rows {
    let cells : Array[@view.VNode] = []
    for cell in row {
      cells.push(@view.td([cell]))
    }
    body.push(@view.tr(cells))
  }
  @view.table([
    @view.thead([@view.tr(head)]),
    @view.tbody(body),
  ], attrs=@view.merge_attrs([[ui_class(["ui-table"])], attrs]))
}

///|
pub fn ui_tabs(
  items : Array[(String, String, Bool)],
  class~ : String = "ui-tabs",
  tab_class~ : String = "ui-tab",
  active_class~ : String = "ui-tab-active",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let links : Array[@view.VNode] = []
  for item in items {
    let (label, href, active) = item
    links.push(
      @view.a(safe_url(href), [@view.text(label)], attrs=[
        ui_class(if active {
          [tab_class, active_class]
        } else {
          [tab_class]
        }),
      ]),
    )
  }
  @view.nav(links, attrs=@view.merge_attrs([[ui_class([class])], attrs]))
}

///|
pub fn ui_dropdown(
  trigger : Array[@view.VNode],
  items : Array[@view.VNode],
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  @view.VNode::element("details", [
    @view.VNode::element("summary", trigger),
    @view.div(items, attrs=[ui_class(["ui-dropdown-panel"])]),
  ], attrs=@view.merge_attrs([[ui_class(["ui-dropdown"])], attrs]))
}

///|
pub fn ui_dialog(
  children : Array[@view.VNode],
  is_open~ : Bool = false,
) -> @view.VNode {
  let attrs : Array[@view.Attr] = [ui_class(["ui-dialog"])]
  if is_open {
    attrs.push(@view.attr("open", ""))
  }
  @view.VNode::element("dialog", children, attrs=attrs)
}

///|
pub fn ui_progress(value : Int64, max~ : Int64 = 100L) -> @view.VNode {
  let safe_max = if max <= 0L { 100L } else { max }
  let clamped = if value < 0L { 0L } else if value > safe_max { safe_max } else { value }
  let percent = (clamped * 100L) / safe_max
  @view.div([
    @view.div([], attrs=[
      ui_class(["ui-progress-bar"]),
      @view.attr("style", "width: " + percent.to_string() + "%"),
    ]),
  ], attrs=[
    ui_class(["ui-progress"]),
    @view.attr("role", "progressbar"),
    @view.attr("aria-valuenow", clamped.to_string()),
    @view.attr("aria-valuemax", safe_max.to_string()),
  ])
}

///|
pub fn ui_separator() -> @view.VNode {
  @view.VNode::element("hr", [], attrs=[ui_class(["ui-separator"])])
}

///|
pub fn ui_avatar(
  letter : String,
  size~ : String = "md",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let classes = ["ui-avatar"]
  if size != "md" {
    classes.push(ui_variant("ui-avatar", size))
  }
  @view.span([@view.text(letter)], attrs=@view.merge_attrs([[ui_class(classes)], attrs]))
}

///|
pub fn ui_skeleton(width~ : String = "100%", height~ : String = "1rem") -> @view.VNode {
  @view.div([], attrs=[
    ui_class(["ui-skeleton"]),
    @view.attr("style", "width: " + width + "; height: " + height),
  ])
}

///|
pub fn ui_tooltip(children : Array[@view.VNode], text : String) -> @view.VNode {
  @view.span([
    @view.span(children, attrs=[ui_class(["ui-tooltip-trigger"])]),
    @view.span([@view.text(text)], attrs=[ui_class(["ui-tooltip-content"])]),
  ], attrs=[ui_class(["ui-tooltip"])])
}

///|
pub fn ui_toast(
  children : Array[@view.VNode],
  variant~ : String = "default",
) -> @view.VNode {
  let classes = ["ui-toast"]
  if variant != "default" {
    classes.push(ui_variant("ui-toast", variant))
  }
  @view.div(children, attrs=[ui_class(classes)])
}

///|
pub fn ui_sheet(summary : String, children : Array[@view.VNode]) -> @view.VNode {
  @view.VNode::element("details", [
    @view.VNode::element("summary", [@view.text(summary)]),
    @view.div(children, attrs=[ui_class(["ui-sheet-body"])]),
  ], attrs=[ui_class(["ui-sheet"])])
}
