///
test "moonlight buttons, containers and headings use the theme classes" {
  let button = @view.render(
    ml_button("Explore", "/services", attrs=[@view.attr("data-test", "cta")]),
  )
  for needle in ["class=\"tf-btn\"", "href=\"/services\"", "data-test=\"cta\"", ">Explore<"] {
    if !button.contains(needle) {
      fail("button is missing " + needle)
    }
  }
  let light = @view.render(ml_button("Pricing", "/pricing", light=true))
  if !light.contains("class=\"tf-btn-2\"") {
    fail("light button is missing tf-btn-2")
  }
  let section_html = @view.render(
    ml_section(
      "services",
      [
        ml_container([
          ml_section_heading(
            "What we do",
            "End-to-End Services",
            centered=true,
            gradient=3,
            style="style-1",
            spacing="mb-48",
          ),
        ], attrs=[@view.attr("data-test", "wrap")]),
      ],
      id=Some("services"),
    ),
  )
  for needle in [
    "class=\"section-services flat-spacing\"",
    "id=\"services\"",
    "class=\"container\"",
    "data-test=\"wrap\"",
    "class=\"heading-section center mb-48\"",
    "class=\"heading-sub fw-semibold style-1\"",
    "class=\"heading-title text-gradient-3\"",
    "End-to-End Services",
  ] {
    if !section_html.contains(needle) {
      fail("section output is missing " + needle)
    }
  }
}

///
test "moonlight hero renders the display title and paired actions" {
  let html = @view.render(
    ml_hero(
      "Your Sprint Team",
      "on Demand",
      "From discovery to deployment.",
      "Explore Services",
      "/services",
      eyebrow="AI Driven",
      secondary_label="View Pricing",
      secondary_href="/pricing",
    ),
  )
  for needle in [
    "class=\"section-hero\"",
    "class=\"content-wrap text-center\"",
    "class=\"sub fw-semibold\"",
    "AI Driven",
    "text-display-2",
    "text-gradient-1",
    "title2 d-flex gap-20 justify-content-center flex-wrap",
    "From discovery to deployment.",
    "class=\"bot-btns\"",
    "class=\"tf-btn\"",
    "class=\"tf-btn-2\"",
  ] {
    if !html.contains(needle) {
      fail("hero is missing " + needle)
    }
  }
}

///
test "moonlight feature and pricing cards render their check lists" {
  let feature = @view.render(
    ml_feature_item("icon-check-solid", "Discovery", "Ship the right thing.", style="style-2"),
  )
  for needle in [
    "class=\"features-item style-2\"",
    "class=\"icon icon-check-solid\"",
    ">Discovery<",
    "text-secondary",
    "Ship the right thing.",
  ] {
    if !feature.contains(needle) {
      fail("feature card is missing " + needle)
    }
  }
  let pricing = @view.render(
    ml_pricing_card(
      "Team",
      "$9,900",
      "/ year",
      ["Unlimited seats", "Priority support"],
      highlighted=true,
    ),
  )
  for needle in [
    "class=\"pricing-item h-100 style-black\"",
    "class=\"price-number fw-bold\"",
    "class=\"price-per\"",
    "class=\"list-text type-check\"",
    "class=\"icon icon-check-solid\"",
    "Unlimited seats",
    "Priority support",
  ] {
    if !pricing.contains(needle) {
      fail("pricing card is missing " + needle)
    }
  }
}

///
test "moonlight testimonial team blog accordion strip and stat render" {
  let testimonial = @view.render(
    ml_testimonial("Great partner.", "Ada", "Lead", stars=5),
  )
  for needle in [
    "swiper-testimonial_wrap",
    "swiper-testimonial",
    "top-icon d-flex gap-4",
    "desc text-body-1 text-white",
    "cite",
    ">Ada<",
    ">Lead<",
  ] {
    if !testimonial.contains(needle) {
      fail("testimonial is missing " + needle)
    }
  }
  let team = @view.render(
    ml_team_card(
      "Ada",
      "Engineer",
      "/assets/images/team.jpg",
      profile_href="/u/ada",
      socials=[("linkedin-in", "https://example.com/ada")],
    ),
  )
  for needle in [
    "class=\"team-item h-100\"",
    "src=\"/assets/images/team.jpg\"",
    "class=\"name h6 fw-semibold\"",
    "class=\"sub text-body-1\"",
    "class=\"social-item\"",
    "class=\"icon icon-linkedin-in\"",
  ] {
    if !team.contains(needle) {
      fail("team card is missing " + needle)
    }
  }
  let blog = @view.render(
    ml_blog_card(
      "Designing for trust",
      "A short summary.",
      "/blog/1",
      image_src="/assets/images/blog.jpg",
      category="Engineering",
    ),
  )
  for needle in [
    "article-blog hover-img",
    "blog-image img-style",
    "infor_sub text-secondary",
    "Engineering",
    "link1 infor_name",
    "A short summary.",
    "class=\"tf-btn-2\"",
    "icon-arrow-top-right",
  ] {
    if !blog.contains(needle) {
      fail("blog card is missing " + needle)
    }
  }
  let accordion = @view.render(
    ml_accordion([("Question?", "Answer."), ("Another?", "More.")], open_index=1),
  )
  for needle in [
    "class=\"accordion-asked\"",
    "class=\"accordion-asked-item\"",
    "<summary",
    "class=\"accordion-button text-body-1 fw-semibold\"",
    "class=\"right-icon\"",
    "class=\"accordion-body\"",
    "Question?",
    "Answer.",
  ] {
    if !accordion.contains(needle) {
      fail("accordion is missing " + needle)
    }
  }
  if !accordion.contains("open") {
    fail("accordion is missing the open state")
  }
  let strip = @view.render(
    ml_partner_strip("Trusted by", ["/assets/images/partner-1.svg"]),
  )
  for needle in [
    "class=\"partner-wrap\"",
    "text-secondary text fw-semibold",
    "class=\"marquee-wrapper\"",
    "/assets/images/partner-1.svg",
  ] {
    if !strip.contains(needle) {
      fail("partner strip is missing " + needle)
    }
  }
  let stat = @view.render(ml_stat("230", "K", "OUR GROWTH"))
  for needle in [
    "class=\"section-statistic\"",
    "swiper-progressbar",
    "statistic-slider",
    "class=\"number text-white fw-semibold\"",
    "class=\"prefix text-brand\"",
    "OUR GROWTH",
  ] {
    if !stat.contains(needle) {
      fail("stat is missing " + needle)
    }
  }
}

///
test "moonlight theme bootstrap carries the CSP nonce" {
  let html = @view.render(ml_theme_bootstrap(nonce=Some("nonce-123")))
  for needle in ["<script", "nonce=\"nonce-123\"", "ml-theme", "dataset.theme"] {
    if !html.contains(needle) {
      fail("theme bootstrap is missing " + needle)
    }
  }
}
