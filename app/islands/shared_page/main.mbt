//! Renders a shared/views page for the browser. The same view functions run on
//! the native server, proving the view layer is portable. The host reads the
//! returned HTML (WasmGC string builtins) and mounts it.

///|
#export_name("render_page")
pub fn render_page() -> String {
  let context = @view.PageContext::new(path="/about")
  @view.render(@views.about(context, site_name="MoonLite").render())
}
