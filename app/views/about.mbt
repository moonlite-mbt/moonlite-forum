//! Example page that follows the views contract: display data in, VNode out.

///|
/// Renders the about page through the framework page shell. The view never
/// sees a request, a database handle or a controller context.
pub fn about(
  context : @view.PageContext,
  site_name~ : String,
  head~ : Array[@view.VNode] = [],
) -> @view.Page {
  let active = if context.under("/about") { "about" } else { "latest" }
  let nav : Array[@view.VNode] = [
    @view.NavItem::new(
      "latest",
      "Latest",
      href=@view.SafeUrl::trusted_url("/latest"),
    ).render(active~),
    @view.NavItem::new(
      "about",
      "About",
      href=@view.SafeUrl::trusted_url("/about"),
    ).render(active~),
  ]
  let signed_in = match context.viewer {
    Some(viewer) => "Signed in as @" + viewer.label + "."
    None => "Welcome, guest."
  }
  @view.Page::new(
    title="About",
    body=[
      @view.h1([@view.text("About " + site_name)]),
      @view.p([@view.text(signed_in)]),
      @view.p([
        @view.text(
          "This page is rendered by app/views with the framework page shell.",
        ),
      ]),
      @view.ul([
        @view.li([@view.text("Views receive display values, never requests.")]),
        @view.li([@view.text("The same view tree can render as a fragment.")]),
        @view.li([@view.text("Controllers project data and render the page.")]),
      ]),
    ],
    nav~,
    head~,
    flash=context.flash(),
  )
}
