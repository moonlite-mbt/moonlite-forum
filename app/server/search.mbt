//! Advanced Discourse-style search parser, visibility-isolated query executor,
//! relevance/metric ranking and XSS-safe snippet highlighters.

///|
pub(all) struct SearchQuery {
  raw_q : String
  terms : Array[String]
  in_title : Bool
  category : String
  status : String
  author : String
  tag : String
  after : String
  before : String
  order : String
}

///|
pub(all) struct SearchExecution {
  filters : @views.SearchFilterValues
  hits : Array[@views.SearchHitView]
  categories : Array[@gen.Category]
  total_count : Int64
  has_more : Bool
  has_query : Bool
}

///|
fn tokenize_search(raw : String) -> Array[(String, Bool)] {
  let tokens : Array[(String, Bool)] = []
  let chars = raw.trim().to_array()
  let len = chars.length()
  let mut i = 0
  while i < len {
    while i < len && (chars[i] == ' ' || chars[i] == '\t' || chars[i] == '\n') {
      i = i + 1
    }
    if i >= len {
      break
    }
    if chars[i] == '"' {
      i = i + 1
      let sb = StringBuilder()
      while i < len && chars[i] != '"' {
        sb.write_char(chars[i])
        i = i + 1
      }
      if i < len && chars[i] == '"' {
        i = i + 1
      }
      let phrase = sb.to_string().trim().to_owned()
      if !phrase.is_empty() {
        tokens.push((phrase, true))
      }
    } else {
      let sb = StringBuilder()
      while i < len && chars[i] != ' ' && chars[i] != '\t' && chars[i] != '\n' {
        sb.write_char(chars[i])
        i = i + 1
      }
      let word = sb.to_string().trim().to_owned()
      if !word.is_empty() {
        tokens.push((word, false))
      }
    }
  }
  tokens
}

///|
fn ascii_lower(value : String) -> String {
  let sb = StringBuilder()
  for ch in value {
    sb.write_char(ch.to_ascii_lowercase())
  }
  sb.to_string()
}

///|
fn strip_leading_sigil(value : String, sigil : Char) -> String {
  let chars = value.trim().to_array()
  if chars.length() > 0 && chars[0] == sigil {
    chars_slice(chars, 1, chars.length())
  } else {
    value.trim().to_owned()
  }
}

///|
fn normalize_search_status(raw : String) -> String {
  match raw.trim().to_lower().to_owned() {
    "open" | "closed" | "archived" | "solved" | "unsolved" as value => value
    _ => ""
  }
}

///|
fn normalize_search_order(raw : String) -> String {
  match raw.trim().to_lower().to_owned() {
    "relevance" | "latest" | "likes" | "views" as value => value
    _ => ""
  }
}

///|
pub fn parse_search_date_micros(raw : String, end_of_day~ : Bool = false) -> Int64? {
  let s = raw.trim().to_owned()
  if s.is_empty() {
    return None
  }
  let parts : Array[String] = []
  for part in s.split("-") {
    parts.push(part.to_owned())
  }
  if parts.length() != 3 {
    return None
  }
  let year = match parse_int64(parts[0]) {
    Some(v) => v
    None => return None
  }
  let month = match parse_int64(parts[1]) {
    Some(v) => v
    None => return None
  }
  let day = match parse_int64(parts[2]) {
    Some(v) => v
    None => return None
  }
  if year < 1970L || year > 2200L || month < 1L || month > 12L || day < 1L || day > 31L {
    return None
  }
  let days = days_from_civil(year, month, day)
  if end_of_day {
    Some((days + 1L) * 86400L * 1000000L - 1L)
  } else {
    Some(days * 86400L * 1000000L)
  }
}

///|
pub fn parse_search_query(raw : String) -> SearchQuery {
  let tokens = tokenize_search(raw)
  let terms : Array[String] = []
  let mut in_title = false
  let mut category = ""
  let mut status = ""
  let mut author = ""
  let mut tag = ""
  let mut after = ""
  let mut before = ""
  let mut order = ""
  for entry in tokens {
    let (tok, quoted) = entry
    if quoted {
      let lower = ascii_lower(tok)
      if !lower.is_empty() && !terms.contains(lower) {
        terms.push(lower)
      }
      continue
    }
    let lower = ascii_lower(tok)
    if lower == "in:title" {
      in_title = true
    } else if lower.has_prefix("category:") {
      let val = strip_leading_sigil(lower.replace(old="category:", new=""), '#').to_lower()
      if !val.is_empty() {
        category = val
      }
    } else if lower.has_prefix("c:") {
      let val = lower.replace(old="c:", new="").trim().to_owned()
      if !val.is_empty() {
        category = val
      }
    } else if lower.has_prefix("status:") {
      let val = normalize_search_status(lower.replace(old="status:", new=""))
      if !val.is_empty() {
        status = val
      }
    } else if lower.has_prefix("order:") {
      let val = normalize_search_order(lower.replace(old="order:", new=""))
      if !val.is_empty() {
        order = val
      }
    } else if lower.has_prefix("sort:") {
      let val = normalize_search_order(lower.replace(old="sort:", new=""))
      if !val.is_empty() {
        order = val
      }
    } else if lower.has_prefix("after:") {
      let val = lower.replace(old="after:", new="").trim().to_owned()
      if parse_search_date_micros(val) is Some(_) {
        after = val
      }
    } else if lower.has_prefix("before:") {
      let val = lower.replace(old="before:", new="").trim().to_owned()
      if parse_search_date_micros(val, end_of_day=true) is Some(_) {
        before = val
      }
    } else if lower.has_prefix("#") && lower.length() > 1 {
      let val = @core.slugify(strip_leading_sigil(lower, '#'), max_chars=30)
      if !val.is_empty() {
        tag = val
      }
    } else if lower.has_prefix("tags:") {
      let val = @core.slugify(lower.replace(old="tags:", new=""), max_chars=30)
      if !val.is_empty() {
        tag = val
      }
    } else if lower.has_prefix("tag:") {
      let val = @core.slugify(lower.replace(old="tag:", new=""), max_chars=30)
      if !val.is_empty() {
        tag = val
      }
    } else if lower.has_prefix("@") && lower.length() > 1 {
      let val = strip_leading_sigil(lower, '@')
      if !val.is_empty() {
        author = val
      }
    } else if lower.has_prefix("user:") {
      let val = strip_leading_sigil(lower.replace(old="user:", new=""), '@')
      if !val.is_empty() {
        author = val
      }
    } else if !lower.is_empty() && !terms.contains(lower) {
      terms.push(lower)
    }
  }
  {
    raw_q: raw.trim().to_owned(),
    terms,
    in_title,
    category,
    status,
    author,
    tag,
    after,
    before,
    order: if order.is_empty() { "relevance" } else { order },
  }
}

///|
pub fn merge_search_query(
  raw_q : String,
  category_param : String,
  status_param : String,
  author_param : String,
  tag_param : String,
  in_title_param : Bool,
  after_param : String,
  before_param : String,
  order_param : String,
) -> SearchQuery {
  let parsed = parse_search_query(raw_q)
  let cat_clean = category_param.trim().to_lower().to_owned()
  let st_clean = normalize_search_status(status_param)
  let auth_clean = strip_leading_sigil(ascii_lower(author_param), '@')
  let tag_clean = @core.slugify(strip_leading_sigil(tag_param.trim().to_lower().to_owned(), '#'), max_chars=30)
  let ord_clean = normalize_search_order(order_param)
  let after_clean = if parse_search_date_micros(after_param) is Some(_) {
    after_param.trim().to_owned()
  } else {
    ""
  }
  let before_clean = if parse_search_date_micros(before_param, end_of_day=true) is Some(_) {
    before_param.trim().to_owned()
  } else {
    ""
  }
  let effective_order = if parsed.raw_q.contains("order:") || parsed.raw_q.contains("sort:") {
    parsed.order
  } else if !ord_clean.is_empty() {
    ord_clean
  } else {
    parsed.order
  }
  {
    raw_q: parsed.raw_q,
    terms: parsed.terms,
    in_title: parsed.in_title || in_title_param,
    category: if !parsed.category.is_empty() { parsed.category } else { cat_clean },
    status: if !parsed.status.is_empty() { parsed.status } else { st_clean },
    author: if !parsed.author.is_empty() { parsed.author } else { auth_clean },
    tag: if !parsed.tag.is_empty() { parsed.tag } else { tag_clean },
    after: if !parsed.after.is_empty() { parsed.after } else { after_clean },
    before: if !parsed.before.is_empty() { parsed.before } else { before_clean },
    order: if effective_order.is_empty() { "relevance" } else { effective_order },
  }
}

///|
fn find_term_at(chars : Array[Char], idx : Int, term : Array[Char]) -> Bool {
  if term.is_empty() || idx + term.length() > chars.length() {
    return false
  }
  let mut k = 0
  while k < term.length() {
    if chars[idx + k].to_ascii_lowercase() != term[k] {
      return false
    }
    k = k + 1
  }
  true
}

///|
fn find_first_term_pos(chars : Array[Char], terms : Array[String]) -> Int? {
  let mut best : Int? = None
  for term_str in terms {
    let term = ascii_lower(term_str).to_array()
    if term.is_empty() {
      continue
    }
    let mut i = 0
    while i + term.length() <= chars.length() {
      if find_term_at(chars, i, term) {
        match best {
          Some(prev) => if i < prev { best = Some(i) }
          None => best = Some(i)
        }
        break
      }
      i = i + 1
    }
  }
  best
}

///|
pub fn highlight_segments(text : String, terms : Array[String]) -> Array[(String, Bool)] {
  if text.is_empty() {
    return []
  }
  let clean_terms : Array[Array[Char]] = []
  for t in terms {
    let lower = ascii_lower(t).trim().to_owned()
    if !lower.is_empty() {
      clean_terms.push(lower.to_array())
    }
  }
  if clean_terms.is_empty() {
    return [(text, false)]
  }
  let chars = text.to_array()
  let len = chars.length()
  let segments : Array[(String, Bool)] = []
  let plain = StringBuilder()
  let mut i = 0
  while i < len {
    let mut matched_len = 0
    for term in clean_terms {
      if term.length() > matched_len && find_term_at(chars, i, term) {
        matched_len = term.length()
      }
    }
    if matched_len > 0 {
      let plain_str = plain.to_string()
      if !plain_str.is_empty() {
        segments.push((plain_str, false))
        plain.reset()
      }
      segments.push((chars_slice(chars, i, i + matched_len), true))
      i = i + matched_len
    } else {
      plain.write_char(chars[i])
      i = i + 1
    }
  }
  let rest = plain.to_string()
  if !rest.is_empty() {
    segments.push((rest, false))
  }
  segments
}

///|
pub fn build_snippet_segments(plain : String, terms : Array[String]) -> Array[(String, Bool)] {
  let clean = plain.replace_all(old="\n", new=" ").trim().to_owned()
  if clean.is_empty() {
    return []
  }
  let chars = clean.to_array()
  let len = chars.length()
  let window = 210
  let excerpt = if len <= window {
    clean
  } else {
    let focus = find_first_term_pos(chars, terms).unwrap_or(0)
    let mut start = if focus > 65 { focus - 65 } else { 0 }
    if start + window > len {
      start = if len > window { len - window } else { 0 }
    }
    let end = if start + window < len { start + window } else { len }
    let prefix = if start > 0 { "…" } else { "" }
    let suffix = if end < len { "…" } else { "" }
    prefix + chars_slice(chars, start, end) + suffix
  }
  highlight_segments(excerpt, terms)
}

///|
priv struct RankedHit {
  topic : @gen.Topic
  post : @gen.Post
  score : Int64
}

///|
fn score_hit(
  topic : @gen.Topic,
  title_lower : String,
  body_lower : String,
  post : @gen.Post,
  terms : Array[String],
  in_title : Bool,
) -> Int64? {
  if terms.is_empty() {
    return Some(if post.post_number == 1L { 10L } else { 1L })
  }
  let mut score = if post.post_number == 1L { 5L } else { 0L }
  for term in terms {
    let in_t = title_lower.contains(term)
    let in_b = !in_title && body_lower.contains(term)
    if !in_t && !in_b {
      return None
    }
    if in_t {
      if title_lower == term {
        score = score + 100L
      } else {
        score = score + 35L
      }
    }
    if in_b {
      score = score + 12L
    }
  }
  ignore(topic)
  Some(score)
}

///|
fn hit_comes_before(a : RankedHit, b : RankedHit, order : String) -> Bool {
  match order {
    "latest" =>
      if a.post.created_at != b.post.created_at {
        a.post.created_at > b.post.created_at
      } else {
        a.topic.id > b.topic.id
      }
    "likes" =>
      if a.post.like_count != b.post.like_count {
        a.post.like_count > b.post.like_count
      } else if a.topic.like_count != b.topic.like_count {
        a.topic.like_count > b.topic.like_count
      } else {
        a.post.created_at > b.post.created_at
      }
    "views" =>
      if a.topic.views != b.topic.views {
        a.topic.views > b.topic.views
      } else {
        a.post.created_at > b.post.created_at
      }
    _ =>
      if a.score != b.score {
        a.score > b.score
      } else if a.topic.like_count != b.topic.like_count {
        a.topic.like_count > b.topic.like_count
      } else {
        a.topic.last_posted_at > b.topic.last_posted_at
      }
  }
}

///|
fn insert_ranked_hit(list : Array[RankedHit], hit : RankedHit, order : String) -> Unit {
  let mut idx = 0
  while idx < list.length() {
    if hit_comes_before(hit, list[idx], order) {
      list.insert(idx, hit)
      return
    }
    idx = idx + 1
  }
  list.push(hit)
}

///|
pub async fn execute_search(
  state : AppState,
  viewer : @gen.User?,
  query : SearchQuery,
  page~ : Int32 = 1,
  page_size~ : Int32 = 20,
) -> SearchExecution raise {
  let repo = state.repo()
  let hidden = hidden_category_ids(state, viewer)
  let all_cats = all_categories(state)
  let visible_cats : Array[@gen.Category] = []
  let mut filter_cat_id : Int64? = None
  for cat in all_cats {
    if !hidden.contains(cat.id) {
      visible_cats.push(cat)
      if !query.category.is_empty() && ascii_lower(cat.slug) == query.category {
        filter_cat_id = Some(cat.id)
      }
    }
  }
  let filters_view : @views.SearchFilterValues = {
    q: query.raw_q,
    category: query.category,
    status: query.status,
    author: query.author,
    tag: query.tag,
    in_title: query.in_title,
    after: query.after,
    before: query.before,
    order: query.order,
  }
  let has_query = !query.terms.is_empty() ||
    !query.category.is_empty() ||
    !query.status.is_empty() ||
    !query.author.is_empty() ||
    !query.tag.is_empty() ||
    !query.after.is_empty() ||
    !query.before.is_empty() ||
    query.in_title
  if !has_query {
    return {
      filters: filters_view,
      hits: [],
      categories: visible_cats,
      total_count: 0L,
      has_more: false,
      has_query: false,
    }
  }
  // Hidden or unknown category returns empty without leaking existence.
  if !query.category.is_empty() && filter_cat_id is None {
    return {
      filters: filters_view,
      hits: [],
      categories: visible_cats,
      total_count: 0L,
      has_more: false,
      has_query: true,
    }
  }
  let mut filter_author_id : Int64? = None
  if !query.author.is_empty() {
    let all_users = repo.all(@gen.user_model())
    for u in all_users {
      if ascii_lower(u.username) == query.author {
        filter_author_id = Some(u.id)
        break
      }
    }
    if filter_author_id is None {
      return {
        filters: filters_view,
        hits: [],
        categories: visible_cats,
        total_count: 0L,
        has_more: false,
        has_query: true,
      }
    }
  }
  let mut tag_topic_ids : Array[Int64]? = None
  if !query.tag.is_empty() {
    let tags = repo.all(
      @gen.tag_model(),
      conditions=[@record.where_eq("name", @record.Text(query.tag))],
      limit=Some(1),
    )
    match tags {
      [found_tag, ..] => {
        let links = repo.all(
          @gen.topic_tag_model(),
          conditions=[@record.where_eq("tag_id", @record.Int64(found_tag.id))],
        )
        let ids : Array[Int64] = []
        for link in links {
          ids.push(link.topic_id)
        }
        tag_topic_ids = Some(ids)
      }
      [] =>
        return {
          filters: filters_view,
          hits: [],
          categories: visible_cats,
          total_count: 0L,
          has_more: false,
          has_query: true,
        }
    }
  }
  match tag_topic_ids {
    Some(ids) =>
      if ids.is_empty() {
        return {
          filters: filters_view,
          hits: [],
          categories: visible_cats,
          total_count: 0L,
          has_more: false,
          has_query: true,
        }
      }
    None => ()
  }

  let topic_conds : Array[@record.Condition] = [
    @record.where_eq("archetype", @record.Text("regular")),
    @record.where_eq("deleted", @record.Bool(false)),
  ]
  match filter_cat_id {
    Some(cid) => topic_conds.push(@record.where_eq("category_id", @record.Int64(cid)))
    None => ()
  }
  match query.status {
    "open" => {
      topic_conds.push(@record.where_eq("closed", @record.Bool(false)))
      topic_conds.push(@record.where_eq("archived", @record.Bool(false)))
    }
    "closed" => topic_conds.push(@record.where_eq("closed", @record.Bool(true)))
    "archived" => topic_conds.push(@record.where_eq("archived", @record.Bool(true)))
    "solved" => topic_conds.push(@record.where_gt("accepted_post_id", @record.Int64(0L)))
    "unsolved" => topic_conds.push(@record.where_eq("accepted_post_id", @record.Int64(0L)))
    _ => ()
  }
  match tag_topic_ids {
    Some(ids) => {
      let sql_ids : Array[@record.SqlValue] = []
      for tid in ids {
        sql_ids.push(@record.Int64(tid))
      }
      topic_conds.push(@record.where_in("id", sql_ids))
    }
    None => ()
  }
  let raw_topics = repo.all(
    @gen.topic_model(),
    conditions=topic_conds,
    order=Some("last_posted_at"),
    direction=@record.Desc,
    limit=Some(400),
  )
  let topics_by_id : Map[Int64, @gen.Topic] = Map([])
  let candidate_topic_ids : Array[@record.SqlValue] = []
  for topic in raw_topics {
    if hidden.contains(topic.category_id) {
      continue
    }
    topics_by_id[topic.id] = topic
    candidate_topic_ids.push(@record.Int64(topic.id))
  }
  if candidate_topic_ids.is_empty() {
    return {
      filters: filters_view,
      hits: [],
      categories: visible_cats,
      total_count: 0L,
      has_more: false,
      has_query: true,
    }
  }

  let viewer_is_staff = match viewer {
    Some(user) => user.admin || user.moderator
    None => false
  }
  let post_conds : Array[@record.Condition] = [
    @record.where_in("topic_id", candidate_topic_ids),
    @record.where_eq("deleted", @record.Bool(false)),
  ]
  if !viewer_is_staff {
    post_conds.push(@record.where_ne("post_type", @record.Int64(4L)))
  }
  match filter_author_id {
    Some(uid) => post_conds.push(@record.where_eq("user_id", @record.Int64(uid)))
    None => ()
  }
  match parse_search_date_micros(query.after, end_of_day=false) {
    Some(ts) => post_conds.push(@record.where_gte("created_at", @record.Int64(ts)))
    None => ()
  }
  match parse_search_date_micros(query.before, end_of_day=true) {
    Some(ts) => post_conds.push(@record.where_lte("created_at", @record.Int64(ts)))
    None => ()
  }
  let candidate_posts = repo.all(
    @gen.post_model(),
    conditions=post_conds,
    order=Some("id"),
    direction=@record.Desc,
    limit=Some(1200),
  )

  let best_by_topic : Map[Int64, RankedHit] = Map([])
  for post in candidate_posts {
    let topic = match topics_by_id.get(post.topic_id) {
      Some(t) => t
      None => continue
    }
    let title_lower = ascii_lower(topic.title)
    let plain_body = @markdown.plain_text(post.raw)
    let body_lower = ascii_lower(plain_body + " " + post.raw)
    match score_hit(topic, title_lower, body_lower, post, query.terms, query.in_title) {
      Some(score) => {
        let hit : RankedHit = { topic, post, score }
        match best_by_topic.get(topic.id) {
          Some(prev) =>
            if hit_comes_before(hit, prev, query.order) {
              best_by_topic[topic.id] = hit
            }
          None => best_by_topic[topic.id] = hit
        }
      }
      None => ()
    }
  }

  let ranked : Array[RankedHit] = []
  for _, hit in best_by_topic {
    insert_ranked_hit(ranked, hit, query.order)
  }
  let total_count = ranked.length().to_int64()
  let start_idx = ((page - 1) * page_size).to_int()
  let page_hits : Array[RankedHit] = []
  let mut idx = if start_idx < 0 { 0 } else { start_idx }
  let end_idx = idx + page_size.to_int()
  while idx < ranked.length() && idx < end_idx {
    page_hits.push(ranked[idx])
    idx = idx + 1
  }
  let has_more = end_idx < ranked.length()

  let page_posts : Array[@gen.Post] = []
  let page_topics : Array[@gen.Topic] = []
  for item in page_hits {
    page_posts.push(item.post)
    page_topics.push(item.topic)
  }
  let post_authors = repo.preload_belongs_to(page_posts, @model.post_author())
  let topic_cats = repo.preload_belongs_to(page_topics, @model.topic_category_of())
  let topic_tags = repo.preload_many_to_many(page_topics, @model.topic_tags())
  let result_hits : Array[@views.SearchHitView] = []
  for item in page_hits {
    let author = match post_authors.get_one(item.post) {
      Some(u) => u
      None => placeholder_user(item.post.user_id, "deleted")
    }
    let category = category_option(topic_cats.get_one(item.topic))
    let tags : Array[String] = []
    for t in topic_tags.get(item.topic) {
      tags.push(t.name)
    }
    let plain = @markdown.plain_text(item.post.raw)
    let href = if item.post.post_number > 1L {
      topic_path(item.topic) + "?post=" + item.post.post_number.to_string() + "#" + @views.post_anchor(item.post.post_number)
    } else {
      topic_path(item.topic)
    }
    result_hits.push({
      topic: view_topic(item.topic),
      author: view_author(author),
      category: view_category(category),
      tags,
      post_number: item.post.post_number,
      post_href: href,
      title_segments: highlight_segments(item.topic.title, query.terms),
      snippet_segments: build_snippet_segments(plain, query.terms),
      like_count: item.post.like_count,
      views: item.topic.views,
      created_at: item.post.created_at,
    })
  }
  {
    filters: filters_view,
    hits: result_hits,
    categories: visible_cats,
    total_count,
    has_more,
    has_query: true,
  }
}

///|
pub fn search_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let q = ctx.query_param("q").unwrap_or("")
    let category = ctx.query_param("category").unwrap_or("")
    let status = ctx.query_param("status").unwrap_or("")
    let author = ctx.query_param("author").unwrap_or("")
    let tag = ctx.query_param("tag").unwrap_or("")
    let in_title = ctx.query_param("in_title").unwrap_or("") == "1"
    let after = ctx.query_param("after").unwrap_or("")
    let before = ctx.query_param("before").unwrap_or("")
    let order = ctx.query_param("order").unwrap_or("")
    let query = merge_search_query(
      q, category, status, author, tag, in_title, after, before, order,
    )
    let page = page_param(ctx)
    let exec = execute_search(state, viewer, query, page~, page_size=20)
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(
      @views.search_page(
        frame,
        exec.filters,
        exec.hits,
        view_categories(exec.categories),
        exec.total_count,
        page,
        exec.has_more,
        exec.has_query,
      ),
    )
  }
}
