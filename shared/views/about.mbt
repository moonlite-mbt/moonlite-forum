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
  let description = about_t(
    i18n,
    @gen.I18nKey::PagesAboutDescription,
    "This page is rendered by app/views with the framework page shell.",
  )
  let entries : Array[(String, String)] = [
    (
      about_t(i18n, @gen.I18nKey::PagesAboutPointViews, "Views receive display values, never requests."),
      about_t(i18n, @gen.I18nKey::PagesAboutFaqViews, "Views only receive display values, so they work on the server and in an island."),
    ),
    (
      about_t(i18n, @gen.I18nKey::PagesAboutPointFragment, "The same view tree can render as a fragment."),
      about_t(i18n, @gen.I18nKey::PagesAboutFaqFragment, "Yes. A view tree can be rendered on its own and embedded anywhere."),
    ),
    (
      about_t(i18n, @gen.I18nKey::PagesAboutPointControllers, "Controllers project data and render the page."),
      about_t(i18n, @gen.I18nKey::PagesAboutFaqControllers, "Controllers project rows into display data and hand it to the page."),
    ),
  ]
  let features : Array[@view.VNode] = []
  for entry in entries {
    let (point, answer) = entry
    features.push(ml_feature_item(
      "check-solid",
      point,
      answer,
      attrs=[@view.attr_class("col-lg-4")],
    ))
  }
  @view.Page::new(
    title=about_t(i18n, @gen.I18nKey::PagesAboutAbout, "About"),
    body=[
      ml_hero(
        about_t(i18n, @gen.I18nKey::PagesAboutHeadingPrefix, "About ") + site_name,
        "",
        signed_in,
        about_t(i18n, @gen.I18nKey::PagesAboutLatest, "Latest"),
        "/latest",
        secondary_label=about_t(i18n, @gen.I18nKey::PagesAboutAbout, "About"),
        secondary_href="/about",
      ),
      ml_section(
        "views",
        [
          ml_container([
            ml_section_heading(
              "app/views",
              about_t(i18n, @gen.I18nKey::PagesAboutShowcaseTitle, "Built from reusable components"),
              centered=true,
              gradient=2,
              spacing="mb-64",
            ),
            @view.p([@view.text(description)], attrs=[@view.attr_class("about-intro")]),
            @view.div(features, attrs=[@view.attr_class("row")]),
            ml_accordion(entries, attrs=[@view.attr_class("about-faq")]),
          ]),
        ],
      ),
    ],
    nav~,
    head~,
    flash=context.flash(),
  )
}
