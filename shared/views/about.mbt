//! Example page that follows the views contract: display data in, VNode out.

///|
/// Renders the about page through the framework page shell. The view never
/// sees a request, a database handle or a controller context.
fn about_t(i18n : @view.I18n?, key : @gen.I18nKey, fallback : String) -> String {
  match i18n {
    Some(dict) => {
      let value = dict.t_msg(key)
      if value == key.key() { fallback } else { value }
    }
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
      about_t(i18n, @gen.I18nKey::PagesAboutLatest, "Latest"),
      href=@view.SafeUrl::trusted_url("/latest"),
    ).render(active~),
    @view.NavItem::new(
      "about",
      about_t(i18n, @gen.I18nKey::PagesAboutAbout, "About"),
      href=@view.SafeUrl::trusted_url("/about"),
    ).render(active~),
  ]
  let signed_in = match context.viewer {
    Some(viewer) => about_t(i18n, @gen.I18nKey::PagesAboutSignedInPrefix, "Signed in as @") + viewer.label + about_t(i18n, @gen.I18nKey::PagesAboutSignedInSuffix, ".")
    None => about_t(i18n, @gen.I18nKey::PagesAboutWelcomeGuest, "Welcome, guest.")
  }
  @view.Page::new(
    title=about_t(i18n, @gen.I18nKey::PagesAboutAbout, "About"),
    body=[
      @view.h1([@view.text(about_t(i18n, @gen.I18nKey::PagesAboutHeadingPrefix, "About ") + site_name)]),
      @view.p([@view.text(signed_in)]),
      @view.p([
        @view.text(
          about_t(i18n, @gen.I18nKey::PagesAboutDescription, "This page is rendered by app/views with the framework page shell."),
        ),
      ]),
      @view.ul([
        @view.li([@view.text(about_t(i18n, @gen.I18nKey::PagesAboutPointViews, "Views receive display values, never requests."))]),
        @view.li([@view.text(about_t(i18n, @gen.I18nKey::PagesAboutPointFragment, "The same view tree can render as a fragment."))]),
        @view.li([@view.text(about_t(i18n, @gen.I18nKey::PagesAboutPointControllers, "Controllers project data and render the page."))]),
      ]),
    ],
    nav~,
    head~,
    flash=context.flash(),
  )
}
