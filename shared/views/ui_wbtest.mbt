///|
test "shadcn buttons expose variants, sizes and merged attributes" {
  let html = @view.render(
    ui_button(
      "Save",
      variant="secondary",
      size="sm",
      attrs=[@view.attr("type", "submit"), @view.attr("data-test", "save")],
    ),
  )
  for needle in [
    "class=\"ui-btn ui-btn-secondary ui-btn-sm\"",
    "type=\"submit\"",
    "data-test=\"save\"",
    ">Save<",
  ] {
    if !html.contains(needle) {
      fail("button output is missing " + needle)
    }
  }
  let icon_html = @view.render(
    ui_icon_button("bell", label="Alerts", variant="ghost"),
  )
  for needle in ["<svg", "aria-label=\"Alerts\"", "ui-btn-icon"] {
    if !icon_html.contains(needle) {
      fail("icon button is missing " + needle)
    }
  }
}

///|
test "cards, badges, alerts and tables render the ui structure" {
  let html = @view.render(
    ui_card([
      ui_card_header("Invites", description=Some("Codes that let people in.")),
      ui_card_content([
        ui_badge("open", variant="outline"),
        ui_alert([@view.text("No codes left.")], title=Some("Heads up"), variant="danger"),
      ]),
    ]),
  )
  for needle in [
    "class=\"ui-card\"",
    "ui-card-title",
    "ui-card-description",
    "class=\"ui-badge ui-badge-outline\"",
    "ui-alert ui-alert-danger",
    "No codes left.",
  ] {
    if !html.contains(needle) {
      fail("card output is missing " + needle)
    }
  }
  let table = @view.render(
    ui_table(["Code", "Uses"], [
      [@view.text("ml-1"), @view.text("2")],
    ]),
  )
  for needle in ["<table", "ui-table", "<th>Code</th>", "<td>ml-1</td>"] {
    if !table.contains(needle) {
      fail("table output is missing " + needle)
    }
  }
}

///|
test "form and status components render their ui classes" {
  let input = @view.render(
    ui_field(
      "Email",
      [ui_input(name="email", placeholder="you@example.com")],
      name="email",
      hint=Some("We never share it."),
    ),
  )
  for needle in [
    "ui-field",
    "ui-label",
    "ui-input",
    "name=\"email\"",
    "placeholder=\"you@example.com\"",
    "We never share it.",
  ] {
    if !input.contains(needle) {
      fail("field output is missing " + needle)
    }
  }
  let select = @view.render(
    ui_select(name="visibility", options=[("0", "Public"), ("1", "Private")], selected="1"),
  )
  for needle in ["ui-select", "name=\"visibility\"", "selected", ">Private<"] {
    if !select.contains(needle) {
      fail("select output is missing " + needle)
    }
  }
  let select_field_html = @view.render(
    select_field(
      "visibility",
      [("0", "Public"), ("1", "Private")],
      label=Some("Visibility"),
      selected=Some("1"),
    ),
  )
  for needle in [
    "ui-field",
    "ui-label",
    "for=\"visibility\"",
    "id=\"visibility\"",
    "ui-select",
    "selected",
    ">Private<",
  ] {
    if !select_field_html.contains(needle) {
      fail("select field output is missing " + needle)
    }
  }
  let toggle = @view.render(ui_switch(name="watching", checked=true, label="Watch"))
  for needle in ["ui-switch", "checked", ">Watch<"] {
    if !toggle.contains(needle) {
      fail("switch output is missing " + needle)
    }
  }
  let progress = @view.render(ui_progress(30L, max=60L))
  for needle in ["ui-progress", "ui-progress-bar", "width: 50%", "aria-valuenow=\"30\""] {
    if !progress.contains(needle) {
      fail("progress output is missing " + needle)
    }
  }
  let tabs = @view.render(
    ui_tabs([("All", "/latest", true), ("Mine", "/u/moon", false)]),
  )
  for needle in ["ui-tabs", "ui-tab ui-tab-active", "Mine"] {
    if !tabs.contains(needle) {
      fail("tabs output is missing " + needle)
    }
  }
  let toast = @view.render(ui_toast([@view.text("Saved.")], variant="danger"))
  for needle in ["ui-toast ui-toast-danger", "Saved."] {
    if !toast.contains(needle) {
      fail("toast output is missing " + needle)
    }
  }
}

///
test "extended component attributes keep legacy classes and semantics" {
  let icon_button = @view.render(
    ui_icon_text_button(
      "check",
      "Apply",
      variant="secondary",
      attrs=[@view.attr("type", "submit"), @view.attr_class("button button-primary")],
    ),
  )
  for needle in [
    "class=\"ui-btn ui-btn-secondary button button-primary\"",
    "type=\"submit\"",
    ">Apply<",
  ] {
    if !icon_button.contains(needle) {
      fail("icon text button is missing " + needle)
    }
  }
  let tabs = @view.render(
    ui_tabs(
      [("All", "/latest", true)],
      class="tabs",
      tab_class="tab",
      active_class="tab-active",
    ),
  )
  for needle in ["class=\"tabs\"", "class=\"tab tab-active\"", "href=\"/latest\""] {
    if !tabs.contains(needle) {
      fail("legacy tabs are missing " + needle)
    }
  }
  let avatar = @view.render(
    ui_avatar("M", size="sm", attrs=[@view.attr_class("avatar avatar-sm")]),
  )
  for needle in ["ui-avatar ui-avatar-sm avatar avatar-sm", ">M<"] {
    if !avatar.contains(needle) {
      fail("avatar is missing " + needle)
    }
  }
  let checkbox = @view.render(
    ui_checkbox(
      name="digest",
      checked=true,
      label="Digest",
      attrs=[@view.attr_class("checkbox-input")],
    ),
  )
  for needle in ["ui-checkbox checkbox-input", "checked", ">Digest<"] {
    if !checkbox.contains(needle) {
      fail("checkbox is missing " + needle)
    }
  }
}
