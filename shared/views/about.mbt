//! Example page that follows the views contract: display data in, VNode out.

///|
/// Renders the about page through the framework page shell. The view never
/// sees a request, a database handle or a controller context.
fn about_t(i18n : @view.I18n?, key : String, fallback : String) -> String {
  match i18n {
    Some(dict) => if dict.has(key) { dict.t(key) } else { fallback }
    None => fallback
  }
}

///|
pub fn about(
  context : @view.PageContext,
  site_name~ : String,
  head~ : Array[@view.VNode] = [],
  i18n~ : @view.I18n? = None,
) -> @view.Page {
  let active = if context.under("/about") { "about" } else { "latest" }
  let nav : Array[@view.VNode] = [
    @view.NavItem::new(
      "latest",
      about_t(i18n, "pages.about.latest", "Latest"),
      href=@view.SafeUrl::trusted_url("/latest"),
    ).render(active~),
    @view.NavItem::new(
      "about",
      about_t(i18n, "pages.about.about", "About"),
      href=@view.SafeUrl::trusted_url("/about"),
    ).render(active~),
  ]
  let signed_in = match context.viewer {
    Some(viewer) => about_t(i18n, "pages.about.signed_in_prefix", "Signed in as @") + viewer.label + about_t(i18n, "pages.about.signed_in_suffix", ".")
    None => about_t(i18n, "pages.about.welcome_guest", "Welcome, guest.")
  }
  @view.Page::new(
    title=about_t(i18n, "pages.about.about", "About"),
    body=[
      @view.h1([@view.text(about_t(i18n, "pages.about.heading_prefix", "About ") + site_name)]),
      @view.p([@view.text(signed_in)]),
      @view.p([
        @view.text(
          about_t(i18n, "pages.about.description", "This page is rendered by app/views with the framework page shell."),
        ),
      ]),
      @view.ul([
        @view.li([@view.text(about_t(i18n, "pages.about.point_views", "Views receive display values, never requests."))]),
        @view.li([@view.text(about_t(i18n, "pages.about.point_fragment", "The same view tree can render as a fragment."))]),
        @view.li([@view.text(about_t(i18n, "pages.about.point_controllers", "Controllers project data and render the page."))]),
      ]),
    ],
    nav~,
    head~,
    flash=context.flash(),
  )
}
