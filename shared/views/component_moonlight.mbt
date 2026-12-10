//! Reusable components of the Moonlight theme.
//!
//! Every function returns a `VNode` built from the class contract in
//! `app/assets/styles/moonlight.css`, so pages can compose the theme's cards,
//! buttons and section blocks without copying markup. The components avoid the
//! reference template's runtime scripts: accordions use native `<details>`,
//! logo strips use the CSS-only marquee class, and sliders degrade to stacks.

///
fn ml_class(parts : Array[String]) -> @view.Attr {
  @view.attr_class(@view.class_names(parts))
}

///
fn ml_icon(name : String) -> @view.VNode {
  let glyph = if name.has_prefix("icon-") { name } else { "icon-" + name }
  @view.VNode::element(
    "i",
    [],
    attrs=[ml_class(["icon", glyph]), @view.attr("aria-hidden", "true")],
  )
}

///
/// Pill button from the theme's button kit. `light` selects the pale variant.
pub fn ml_button(
  label : String,
  href : String,
  light~ : Bool = false,
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let classes : Array[String] = if light { ["tf-btn-2"] } else { ["tf-btn"] }
  @view.a(safe_url(href), [@view.text(label)], attrs=@view.merge_attrs([
    [ml_class(classes)],
    attrs,
  ]))
}

///
/// Width constrained content column shared by every theme section.
pub fn ml_container(
  children : Array[@view.VNode],
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  @view.div(children, attrs=@view.merge_attrs([
    [ml_class(["container"])],
    attrs,
  ]))
}

///
/// Named section wrapper. Pass `spacing=""` for the hero, which has its own
/// padding, and `attrs` for utility classes such as `pt-0`.
pub fn ml_section(
  name : String,
  children : Array[@view.VNode],
  id~ : String? = None,
  spacing~ : String = "flat-spacing",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let classes = ["section-" + name]
  if !spacing.is_empty() {
    classes.push(spacing)
  }
  let base : Array[@view.Attr] = [ml_class(classes)]
  match id {
    Some(value) => base.push(@view.attr("id", value))
    None => ()
  }
  @view.div(children, attrs=@view.merge_attrs([base, attrs]))
}

///
/// Eyebrow pill plus gradient headline. `gradient` picks the theme's 1/2/3
/// gradient, `style` can be `style-1` for a dark pill, and `spacing` is one of
/// the defined `mb-48`/`mb-64`/`mb-70`/`mb-80` margins.
pub fn ml_section_heading(
  eyebrow : String,
  title : String,
  centered~ : Bool = false,
  gradient~ : Int = 1,
  style~ : String = "",
  spacing~ : String = "",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let classes = ["heading-section"]
  if centered {
    classes.push("center")
  }
  if !spacing.is_empty() {
    classes.push(spacing)
  }
  let sub_classes = ["heading-sub", "fw-semibold"]
  if !style.is_empty() {
    sub_classes.push(style)
  }
  @view.div(
    [
      @view.div([@view.text(eyebrow)], attrs=[ml_class(sub_classes)]),
      @view.div(
        [@view.text(title)],
        attrs=[ml_class(["heading-title", "text-gradient-" + gradient.to_string()])],
      ),
    ],
    attrs=@view.merge_attrs([[ml_class(classes)], attrs]),
  )
}

///
/// Centered landing hero with an optional eyebrow, accent line, description
/// and one or two pill actions.
pub fn ml_hero(
  title : String,
  accent : String,
  description : String,
  primary_label : String,
  primary_href : String,
  eyebrow~ : String = "",
  secondary_label~ : String = "",
  secondary_href~ : String = "",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let content : Array[@view.VNode] = []
  if !eyebrow.is_empty() {
    content.push(@view.div([@view.text(eyebrow)], attrs=[
      ml_class(["sub", "fw-semibold"]),
    ]))
  }
  let accent_nodes : Array[@view.VNode] = []
  if !accent.is_empty() {
    accent_nodes.push(@view.span([@view.text(accent)], attrs=[
      ml_class(["fw-semibold", "text-gradient-1"]),
    ]))
  }
  content.push(@view.div([
    @view.span([@view.text(title)], attrs=[
      ml_class(["title1", "fw-semibold", "text-gradient-1"]),
    ]),
    @view.br(),
    @view.div(accent_nodes, attrs=[
      ml_class(["title2", "d-flex", "gap-20", "justify-content-center", "flex-wrap"]),
    ]),
  ], attrs=[ml_class(["title", "text-display-2"])]))
  content.push(@view.p([@view.text(description)], attrs=[ml_class(["text"])]))
  let actions : Array[@view.VNode] = [ml_button(primary_label, primary_href)]
  if !secondary_label.is_empty() {
    actions.push(ml_button(secondary_label, secondary_href, light=true))
  }
  content.push(@view.div(actions, attrs=[ml_class(["bot-btns"])]))
  ml_section(
    "hero",
    [ml_container([@view.div(content, attrs=[ml_class(["content-wrap", "text-center"])])])],
    spacing="",
    attrs=attrs,
  )
}

///
/// Icon first feature tile. `style` supports the theme's `style-2` variant.
pub fn ml_feature_item(
  icon_name : String,
  title : String,
  description : String,
  style~ : String = "",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let classes = ["features-item"]
  if !style.is_empty() {
    classes.push(style)
  }
  @view.div(
    [
      ml_icon(icon_name),
      @view.h6([@view.text(title)], attrs=[ml_class(["title", "fw-semibold"])]),
      @view.p([@view.text(description)], attrs=[ml_class(["text", "text-secondary"])]),
    ],
    attrs=@view.merge_attrs([[ml_class(classes)], attrs]),
  )
}

///
/// Pricing card with a check list and call to action. `highlighted` selects
/// the theme's dark `style-black` treatment.
pub fn ml_pricing_card(
  plan : String,
  price : String,
  period : String,
  features : Array[String],
  highlighted~ : Bool = false,
  cta_label~ : String = "Get started",
  cta_href~ : String = "/signup",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let classes = ["pricing-item", "h-100"]
  if highlighted {
    classes.push("style-black")
  }
  let checks : Array[@view.VNode] = []
  for feature in features {
    checks.push(@view.li([
      ml_icon("check-solid"),
      @view.text(feature),
    ]))
  }
  @view.div(
    [
      @view.div(
        [@view.div([@view.text(plan)], attrs=[ml_class(["fw-semibold", "text"])])],
        attrs=[ml_class(["top", "d-flex", "gap-12", "align-items-center"])],
      ),
      @view.div(
        [
          @view.div([@view.text(price)], attrs=[ml_class(["price-number", "fw-bold"])]),
          @view.h6([@view.text(period)], attrs=[ml_class(["price-per"])]),
          ml_button(cta_label, cta_href),
        ],
        attrs=[ml_class(["heading", "d-flex", "gap-14", "align-items-end"])],
      ),
      @view.div(
        [
          @view.div(
            checks,
            attrs=[ml_class(["list-text", "type-check"])],
          ),
        ],
        attrs=[ml_class(["content"])],
      ),
    ],
    attrs=@view.merge_attrs([[ml_class(classes)], attrs]),
  )
}

///
/// Testimonial slide with a star row, quote and attribution.
pub fn ml_testimonial(
  quote : String,
  name : String,
  role : String,
  stars~ : Int = 5,
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let stars_row : Array[@view.VNode] = []
  for _ in 0..<stars {
    stars_row.push(ml_icon("star-solid"))
  }
  let slide = @view.div(
    [
      @view.div(stars_row, attrs=[ml_class(["top-icon", "d-flex", "gap-4"])]),
      @view.div([@view.text(quote)], attrs=[ml_class(["desc", "text-body-1", "text-white"])]),
      @view.div(
        [
          @view.div([@view.text(name)], attrs=[
            ml_class(["name", "text-body-3", "text-neutral-400", "fw-semibold"]),
          ]),
          @view.div([], attrs=[ml_class(["line"])]),
          @view.div([@view.text(role)], attrs=[
            ml_class(["sub", "text-body-3", "text-neutral-400"]),
          ]),
        ],
        attrs=[ml_class(["cite"])],
      ),
    ],
    attrs=[ml_class(["swiper-slide"])],
  )
  @view.div(
    [@view.div([@view.div([slide], attrs=[ml_class(["swiper-wrapper"])])], attrs=[
      ml_class(["swiper", "swiper-testimonial"]),
    ])],
    attrs=@view.merge_attrs([[ml_class(["swiper-testimonial_wrap"])], attrs]),
  )
}

///
/// Member card with an image, optional profile link and icon social links.
pub fn ml_team_card(
  name : String,
  role : String,
  image_src : String,
  profile_href~ : String = "",
  socials~ : Array[(String, String)] = [],
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let social_nodes : Array[@view.VNode] = []
  for social in socials {
    let (icon_name, href) = social
    social_nodes.push(@view.a(safe_url(href), [ml_icon(icon_name)], attrs=[
      ml_class(["social-item"]),
    ]))
  }
  let name_node = if profile_href.is_empty() {
    @view.h6([@view.text(name)], attrs=[ml_class(["name", "h6", "fw-semibold"])])
  } else {
    @view.a(safe_url(profile_href), [@view.text(name)], attrs=[
      ml_class(["name", "h6", "fw-semibold"]),
    ])
  }
  @view.div(
    [
      @view.div([@view.img(safe_url(image_src), name)], attrs=[ml_class(["image"])]),
      name_node,
      @view.div([@view.text(role)], attrs=[ml_class(["sub", "text-body-1"])]),
      @view.div(social_nodes, attrs=[ml_class(["tf-social", "justify-content-center"])]),
    ],
    attrs=@view.merge_attrs([[ml_class(["team-item", "h-100"])], attrs]),
  )
}

///
/// Article card used by blog and news listings.
pub fn ml_blog_card(
  title : String,
  summary : String,
  href : String,
  image_src~ : String = "",
  category~ : String = "",
  read_more~ : String = "Read more",
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let nodes : Array[@view.VNode] = []
  if !image_src.is_empty() {
    nodes.push(@view.a(safe_url(href), [@view.img(safe_url(image_src), title)], attrs=[
      ml_class(["blog-image", "img-style"]),
    ]))
  }
  let infor : Array[@view.VNode] = []
  if !category.is_empty() {
    infor.push(@view.p([@view.text(category)], attrs=[
      ml_class(["infor_sub", "text-secondary"]),
    ]))
  }
  infor.push(@view.h6(
    [@view.a(safe_url(href), [@view.text(title)], attrs=[ml_class(["link1", "infor_name"])])],
  ))
  infor.push(@view.p([@view.text(summary)], attrs=[ml_class(["text", "text-secondary"])]))
  nodes.push(@view.div([
    @view.div(infor, attrs=[ml_class(["infor"])]),
    @view.a(
      safe_url(href),
      [@view.text(read_more), ml_icon("arrow-top-right")],
      attrs=[ml_class(["tf-btn-2"])],
    ),
  ], attrs=[ml_class(["blog-content"])]))
  @view.div(nodes, attrs=@view.merge_attrs([[ml_class(["article-blog", "hover-img"])], attrs]))
}

///
/// Accessible FAQ accordion. Items are `(question, answer)` pairs and
/// `open_index` selects the initially expanded item (-1 keeps all closed).
pub fn ml_accordion(
  items : Array[(String, String)],
  open_index~ : Int = -1,
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let nodes : Array[@view.VNode] = []
  let mut index = 0
  for item in items {
    let (question, answer) = item
    let summary = @view.VNode::element(
      "summary",
      [@view.text(question), @view.span([], attrs=[ml_class(["right-icon"])])],
      attrs=[ml_class(["accordion-button", "text-body-1", "fw-semibold"])],
    )
    let body = @view.div([@view.text(answer)], attrs=[ml_class(["accordion-body"])])
    nodes.push(@view.VNode::element(
      "details",
      [summary, body],
      attrs=[
        ml_class(["accordion-asked-item"]),
        @view.attr_bool("open", index == open_index),
      ],
    ))
    index += 1
  }
  @view.div(nodes, attrs=@view.merge_attrs([[ml_class(["accordion-asked"])], attrs]))
}

///
/// Logo strip with the theme's CSS-only marquee. Images are rendered as-is;
/// pass duplicated paths when a seamless loop is desired.
pub fn ml_partner_strip(
  label : String,
  images : Array[String],
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let logos : Array[@view.VNode] = []
  for src in images {
    logos.push(@view.img(safe_url(src), ""))
  }
  @view.div(
    [
      @view.p([@view.text(label)], attrs=[ml_class(["text-secondary", "text", "fw-semibold"])]),
      @view.div(logos, attrs=[ml_class(["marquee-wrapper"])]),
    ],
    attrs=@view.merge_attrs([[ml_class(["partner-wrap"])], attrs]),
  )
}

///
/// Single statistic in the theme's oversized number treatment.
pub fn ml_stat(
  value : String,
  prefix : String,
  label : String,
  attrs~ : Array[@view.Attr] = [],
) -> @view.VNode {
  let numbers : Array[@view.VNode] = [@view.span([@view.text(value)], attrs=[
    ml_class(["number", "text-white", "fw-semibold"]),
  ])]
  if !prefix.is_empty() {
    numbers.push(@view.span([@view.text(prefix)], attrs=[
      ml_class(["prefix", "text-brand"]),
    ]))
  }
  let slider = @view.div(
    [@view.div(
      [@view.div(
        [
          @view.p([@view.text(label)], attrs=[
            ml_class(["text", "text-body-1", "text-neutral-400"]),
          ]),
          @view.div(numbers, attrs=[ml_class(["statistic-number"])]),
        ],
        attrs=[ml_class(["statistic-slider"])],
      )],
      attrs=[ml_class(["swiper-slide"])],
    )],
    attrs=[ml_class(["swiper-wrapper"])],
  )
  let carousel = @view.div([slider], attrs=[ml_class(["swiper", "swiper-progressbar"])])
  @view.div([carousel], attrs=@view.merge_attrs([[ml_class(["section-statistic"])], attrs]))
}

///
/// Pre-paint theme bootstrap. Kept as a component so every page shell can
/// apply the saved theme before the stylesheets load, with the CSP nonce.
pub fn ml_theme_bootstrap(nonce~ : String? = None) -> @view.VNode {
  let attrs : Array[@view.Attr] = []
  match nonce {
    Some(value) => attrs.push(@view.attr("nonce", value))
    None => ()
  }
  @view.script(
    [@view.raw(@view.SafeHtml::trusted(
      "try{var t=localStorage.getItem(\"ml-theme\");if(!t){t=window.matchMedia&&window.matchMedia(\"(prefers-color-scheme: dark)\").matches?\"dark\":\"light\"}document.documentElement.dataset.theme=t||\"light\"}catch(e){document.documentElement.dataset.theme=\"light\"}",
    ))],
    attrs=attrs,
  )
}
