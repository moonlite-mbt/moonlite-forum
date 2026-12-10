//! RSS, sitemap and robots for readers and crawlers.

///|
fn xml_escape(value : String) -> String {
  value
    .replace_all(old="&", new="&amp;")
    .replace_all(old="<", new="&lt;")
    .replace_all(old=">", new="&gt;")
    .replace_all(old="\"", new="&quot;")
    .replace_all(old="'", new="&apos;")
}

///|
fn xml_response(ctx : @controller.Context[AppState], body : String) -> @http.Response {
  let response = @http.Response::new(@http.Status::ok())
  ignore(response.set_body(@http.Body::from_text(body)))
  ignore(response.set_header("content-type", "application/rss+xml; charset=utf-8"))
  ignore(response.set_header("cache-control", "public, max-age=60"))
  ctx.finish(response)
}

///|
pub fn rss_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let sort = ctx.query_param("sort").unwrap_or("latest")
    let order = if sort == "top" {
      "pinned DESC, like_count DESC, last_posted_at DESC"
    } else {
      "pinned DESC, last_posted_at DESC"
    }
    let topics = state.repo().all(
      @model.topic_model(),
      conditions=[
        @record.where_eq("deleted", @record.Bool(false)),
        @record.where_ne("archetype", @record.Text("private_message")),
      ],
      order_expr=Some(order),
      limit=Some(25),
    )
    let base = state.base_url()
    let items = StringBuilder()
    for topic in topics {
      let link = base + topic_path(topic)
      items.write_string("<item>")
      items.write_string("<title>" + xml_escape(topic.title) + "</title>")
      items.write_string("<link>" + xml_escape(link) + "</link>")
      items.write_string(
        "<guid isPermaLink=\"true\">" + xml_escape(link) + "</guid>",
      )
      items.write_string(
        "<pubDate>" + @http.format_http_date(topic.last_posted_at) + "</pubDate>",
      )
      items.write_string(
        "<description>" + xml_escape(topic.excerpt) + "</description>",
      )
      items.write_string("</item>")
    }
    let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" +
      "<rss version=\"2.0\"><channel>" +
      "<title>" + xml_escape(state.site_name()) + "</title>" +
      "<link>" + xml_escape(base + "/latest") + "</link>" +
      "<description>" + xml_escape(t_args_req_key(ctx.request(), @gen.I18nKey::ServerRssDescription, Map([("site", state.site_name())]))) +
      "</description>" +
      "<language>" + (if locale_for(ctx.request()) == "zh" { "zh-CN" } else { "en" }) + "</language>" +
      items.to_string() +
      "</channel></rss>\n"
    xml_response(ctx, xml)
  }
}

///|
pub fn sitemap_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let base = state.base_url()
    let entries = StringBuilder()
    let add = fn(location : String) {
      entries.write_string("<url><loc>" + xml_escape(base + location) + "</loc></url>")
    }
    add("/")
    add("/latest")
    add("/top")
    add("/tags")
    add("/u")
    add("/g")
    add("/badges")
    let categories = all_categories(state)
    for category in categories {
      add(@views.category_path(view_category(category)))
    }
    let topics = state.repo().all(
      @model.topic_model(),
      conditions=[
        @record.where_eq("deleted", @record.Bool(false)),
        @record.where_ne("archetype", @record.Text("private_message")),
      ],
      order_expr=Some("last_posted_at DESC"),
      limit=Some(1000),
    )
    for topic in topics {
      add(topic_path(topic))
    }
    let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" +
      "<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">" +
      entries.to_string() +
      "</urlset>\n"
    let response = @http.Response::new(@http.Status::ok())
    ignore(response.set_body(@http.Body::from_text(xml)))
    ignore(response.set_header("content-type", "application/xml; charset=utf-8"))
    ignore(response.set_header("cache-control", "public, max-age=300"))
    ctx.finish(response)
  }
}

///|
pub fn robots_action() -> @controller.Action[AppState] {
  fn(ctx) {
    let state = ctx.state()
    let body = "User-agent: *\n" +
      "Disallow: /admin\n" +
      "Disallow: /my/messages\n" +
      "Disallow: /drafts\n" +
      "Disallow: /notifications\n" +
      "Allow: /\n\n" +
      "Sitemap: " + state.base_url() + "/sitemap.xml\n"
    let response = @http.Response::new(@http.Status::ok())
    ignore(response.set_body(@http.Body::from_text(body)))
    ignore(response.set_header("content-type", "text/plain; charset=utf-8"))
    ctx.finish(response)
  }
}
