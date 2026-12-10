//! Discourse-style Markdown extensions (`[poll]`, `[details]`, `[spoiler]`,
//! GFM tables and task lists) with strict HTML sanitization.

///|
pub(all) struct ParsedPoll {
  name : String
  poll_type : String
  min_choices : Int64
  max_choices : Int64
  public_voters : Bool
  closes_at : Int64
  options : Array[String]
}

///|
fn chars_slice(chars : Array[Char], start : Int, end : Int) -> String {
  let sb = StringBuilder()
  let mut i = if start < 0 { 0 } else { start }
  let limit = if end > chars.length() { chars.length() } else { end }
  while i < limit {
    sb.write_char(chars[i])
    i = i + 1
  }
  sb.to_string()
}

///|
fn split_md_lines(source : String) -> Array[String] {
  let normalized = source
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
    .replace_all(old="\u{0007}", new="")
  let lines : Array[String] = []
  for part in normalized.split("\n") {
    lines.push(part.to_owned())
  }
  lines
}

///|
fn parse_fence_open(trimmed : String) -> (Char, Int)? {
  let chars = trimmed.to_array()
  if chars.length() < 3 {
    return None
  }
  let ch = chars[0]
  if ch != '`' && ch != '~' {
    return None
  }
  let mut count = 0
  while count < chars.length() && chars[count] == ch {
    count = count + 1
  }
  if count >= 3 {
    Some((ch, count))
  } else {
    None
  }
}

///|
fn is_fence_close(trimmed : String, marker : Char, min_len : Int) -> Bool {
  let chars = trimmed.to_array()
  if chars.length() < min_len {
    return false
  }
  let mut count = 0
  while count < chars.length() && chars[count] == marker {
    count = count + 1
  }
  if count < min_len {
    return false
  }
  let mut i = count
  while i < chars.length() {
    if chars[i] != ' ' && chars[i] != '\t' {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn parse_bb_attrs(inside : String) -> Map[String, String] {
  let result : Map[String, String] = Map([])
  let chars = inside.to_array()
  let len = chars.length()
  let mut i = 0
  while i < len {
    while i < len && (chars[i] == ' ' || chars[i] == '\t') {
      i = i + 1
    }
    if i >= len {
      break
    }
    let key_start = i
    while i < len && chars[i] != '=' && chars[i] != ' ' && chars[i] != '\t' {
      i = i + 1
    }
    let key = chars_slice(chars, key_start, i).trim().to_lower().to_owned()
    if i >= len || chars[i] != '=' {
      continue
    }
    i = i + 1 // skip '='
    if i < len && (chars[i] == '"' || chars[i] == '\'') {
      let quote = chars[i]
      i = i + 1
      let val_start = i
      while i < len && chars[i] != quote {
        i = i + 1
      }
      let value = chars_slice(chars, val_start, i)
      if i < len && chars[i] == quote {
        i = i + 1
      }
      if !key.is_empty() {
        result[key] = value
      }
    } else {
      let val_start = i
      while i < len && chars[i] != ' ' && chars[i] != '\t' {
        i = i + 1
      }
      let value = chars_slice(chars, val_start, i)
      if !key.is_empty() {
        result[key] = value
      }
    }
  }
  result
}

///|
/// Howard Hinnant civil-from-days inverse: UTC date -> days since 1970-01-01.
fn days_from_civil(year : Int64, month : Int64, day : Int64) -> Int64 {
  let y = if month <= 2L { year - 1L } else { year }
  let era = if y >= 0L { y / 400L } else { (y - 399L) / 400L }
  let yoe = y - era * 400L
  let doy = (153L * (if month > 2L { month - 3L } else { month + 9L }) + 2L) / 5L + day - 1L
  let doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
  era * 146097L + doe - 719468L
}

///|
fn parse_close_timestamp(raw : String) -> Int64 {
  let s = raw.trim().to_owned()
  if s.is_empty() {
    return 0L
  }
  // Support integer unix seconds (or micros if large).
  match parse_int64(s) {
    Some(num) =>
      if num > 1000000000000L {
        return num
      } else if num > 0L {
        return num * 1000000L
      } else {
        return 0L
      }
    None => ()
  }
  // Support YYYY-MM-DD[THH:MM[:SS]][Z].
  let clean = if s.has_suffix("Z") || s.has_suffix("z") {
    let c = s.to_array()
    chars_slice(c, 0, c.length() - 1)
  } else {
    s
  }
  let normalized = clean.replace_all(old=" ", new="T")
  let parts : Array[String] = []
  for part in normalized.split("T") {
    parts.push(part.to_owned())
  }
  let date_str = parts[0]
  let date_parts : Array[String] = []
  for dp in date_str.split("-") {
    date_parts.push(dp.to_owned())
  }
  if date_parts.length() != 3 {
    return 0L
  }
  let year = match parse_int64(date_parts[0]) {
    Some(v) => v
    None => return 0L
  }
  let month = match parse_int64(date_parts[1]) {
    Some(v) => v
    None => return 0L
  }
  let day = match parse_int64(date_parts[2]) {
    Some(v) => v
    None => return 0L
  }
  if month < 1L || month > 12L || day < 1L || day > 31L {
    return 0L
  }
  let mut hour = 0L
  let mut minute = 0L
  let mut second = 0L
  if parts.length() >= 2 && !parts[1].is_empty() {
    let time_parts : Array[String] = []
    for tp in parts[1].split(":") {
      time_parts.push(tp.to_owned())
    }
    if time_parts.length() >= 1 {
      hour = parse_int64(time_parts[0]).unwrap_or(0L)
    }
    if time_parts.length() >= 2 {
      minute = parse_int64(time_parts[1]).unwrap_or(0L)
    }
    if time_parts.length() >= 3 {
      second = parse_int64(time_parts[2]).unwrap_or(0L)
    }
  }
  let days = days_from_civil(year, month, day)
  let secs = days * 86400L + hour * 3600L + minute * 60L + second
  secs * 1000000L
}

///|
fn parse_poll_open(trimmed : String) -> Map[String, String]? {
  if !trimmed.has_prefix("[poll") || !trimmed.has_suffix("]") {
    return None
  }
  let chars = trimmed.to_array()
  if chars.length() < 6 {
    return None
  }
  // Ensure next char after "[poll" is ']' or whitespace.
  let after = chars[5]
  if after != ']' && after != ' ' && after != '\t' {
    return None
  }
  let inner = chars_slice(chars, 5, chars.length() - 1)
  Some(parse_bb_attrs(inner))
}

///|
fn find_tag_close_bracket(chars : Array[Char], start : Int, end : Int) -> Int {
  let limit = if end > chars.length() { chars.length() } else { end }
  let mut i = if start < 0 { 0 } else { start }
  let mut in_quote : Char? = None
  while i < limit {
    let ch = chars[i]
    match in_quote {
      Some(q) =>
        if ch == q {
          in_quote = None
        }
      None =>
        if ch == '"' || ch == '\'' {
          in_quote = Some(ch)
        } else if ch == ']' {
          return i
        }
    }
    i = i + 1
  }
  -1
}

///|
fn parse_details_open(trimmed : String) -> String? {
  if !trimmed.has_prefix("[details") || !trimmed.has_suffix("]") {
    return None
  }
  let chars = trimmed.to_array()
  if chars.length() < 9 {
    return None
  }
  let after = chars[8]
  if after != ']' && after != ' ' && after != '\t' && after != '=' {
    return None
  }
  if find_tag_close_bracket(chars, 8, chars.length()) != chars.length() - 1 {
    return None
  }
  let raw_inside = chars_slice(chars, 8, chars.length() - 1).trim().to_owned()
  if raw_inside.is_empty() {
    return Some("Details")
  }
  if raw_inside.has_prefix("=") {
    let rest = raw_inside.to_array()
    let mut text = chars_slice(rest, 1, rest.length()).trim().to_owned()
    let rc = text.to_array()
    if rc.length() >= 2 &&
      ((rc[0] == '"' && rc[rc.length() - 1] == '"') ||
      (rc[0] == '\'' && rc[rc.length() - 1] == '\'')) {
      text = chars_slice(rc, 1, rc.length() - 1)
    }
    return Some(if text.is_empty() { "Details" } else { text })
  }
  let attrs = parse_bb_attrs(raw_inside)
  match attrs.get("summary") {
    Some(title) => Some(if title.is_empty() { "Details" } else { title })
    None => Some(if raw_inside.is_empty() { "Details" } else { raw_inside })
  }
}

///|
fn parse_inline_details_line(trimmed : String) -> (String, String)? {
  if !trimmed.has_prefix("[details") || !trimmed.has_suffix("[/details]") {
    return None
  }
  let chars = trimmed.to_array()
  if chars.length() < 19 {
    return None
  }
  let after = chars[8]
  if after != ']' && after != ' ' && after != '\t' && after != '=' {
    return None
  }
  let body_end = chars.length() - 10
  let close_idx = find_tag_close_bracket(chars, 8, body_end)
  if close_idx < 8 {
    return None
  }
  let open_tag = chars_slice(chars, 0, close_idx + 1)
  match parse_details_open(open_tag) {
    Some(summary) => Some((summary, chars_slice(chars, close_idx + 1, body_end)))
    None => None
  }
}

///|
fn sanitize_poll_name(raw : String) -> String {
  let sb = StringBuilder()
  for ch in raw.trim() {
    if (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '_' ||
      ch == '-' {
      sb.write_char(ch)
    }
  }
  let cleaned = sb.to_string()
  if cleaned.is_empty() { "poll" } else { cleaned }
}

///|
fn extract_poll_options(lines : Array[String]) -> Array[String] {
  let options : Array[String] = []
  for line in lines {
    let trimmed = line.trim().to_owned()
    if trimmed.has_prefix("- ") || trimmed.has_prefix("* ") {
      let chars = trimmed.to_array()
      let label = chars_slice(chars, 2, chars.length()).trim().to_owned()
      if !label.is_empty() && options.length() < 30 {
        options.push(label)
      }
    }
  }
  options
}

///|
fn build_parsed_poll(attrs : Map[String, String], body_lines : Array[String]) -> ParsedPoll? {
  let options = extract_poll_options(body_lines)
  if options.length() < 2 {
    return None
  }
  let name = sanitize_poll_name(attrs.get("name").unwrap_or("poll"))
  let raw_type = attrs.get("type").unwrap_or("regular").trim().to_lower().to_owned()
  let poll_type = if raw_type == "multiple" { "multiple" } else { "regular" }
  let opt_count = options.length().to_int64()
  let mut min_choices = parse_int64(attrs.get("min").unwrap_or("1")).unwrap_or(1L)
  let mut max_choices = parse_int64(
    attrs.get("max").unwrap_or(if poll_type == "multiple" { opt_count.to_string() } else { "1" }),
  ).unwrap_or(1L)
  if poll_type == "regular" {
    min_choices = 1L
    max_choices = 1L
  } else {
    if min_choices < 1L {
      min_choices = 1L
    }
    if min_choices > opt_count {
      min_choices = opt_count
    }
    if max_choices < min_choices {
      max_choices = min_choices
    }
    if max_choices > opt_count {
      max_choices = opt_count
    }
  }
  let pub_val = attrs.get("public").unwrap_or("false").trim().to_lower().to_owned()
  let public_voters = pub_val == "true" || pub_val == "1" || pub_val == "yes"
  let closes_at = parse_close_timestamp(attrs.get("close").unwrap_or(""))
  Some({ name, poll_type, min_choices, max_choices, public_voters, closes_at, options })
}

///|
pub fn parse_polls(raw : String) -> Array[ParsedPoll] {
  let lines = split_md_lines(raw)
  let polls : Array[ParsedPoll] = []
  let seen_names : Map[String, Bool] = Map([])
  let mut fence : (Char, Int)? = None
  let mut i = 0
  while i < lines.length() {
    let trimmed = lines[i].trim().to_owned()
    match fence {
      Some((ch, min_len)) => {
        if is_fence_close(trimmed, ch, min_len) {
          fence = None
        }
        i = i + 1
        continue
      }
      None =>
        match parse_fence_open(trimmed) {
          Some(f) => {
            fence = Some(f)
            i = i + 1
            continue
          }
          None => ()
        }
    }
    match parse_poll_open(trimmed) {
      Some(attrs) => {
        let mut j = i + 1
        let body : Array[String] = []
        let mut closed = false
        while j < lines.length() {
          if lines[j].trim() == "[/poll]" {
            closed = true
            break
          }
          body.push(lines[j])
          j = j + 1
        }
        if closed {
          match build_parsed_poll(attrs, body) {
            Some(poll) =>
              if !seen_names.contains(poll.name) {
                seen_names[poll.name] = true
                polls.push(poll)
              }
            None => ()
          }
          i = j + 1
          continue
        }
      }
      None => ()
    }
    i = i + 1
  }
  polls
}

///|
/// Marks inline `[spoiler]...[/spoiler]` spans outside backtick code spans using
/// BEL control sentinels (`\u{0007}`) stripped from raw input earlier.
fn mark_inline_spoilers(line : String) -> String {
  let chars = line.to_array()
  let len = chars.length()
  let out = StringBuilder()
  let open_tag = "[spoiler]".to_array()
  let close_tag = "[/spoiler]".to_array()
  let mut in_code = false
  let mut i = 0
  while i < len {
    if chars[i] == '`' {
      in_code = !in_code
      out.write_char('`')
      i = i + 1
      continue
    }
    if !in_code && matches_at(chars, i, open_tag) {
      // Find matching [/spoiler] outside backticks on the same line.
      let inner_start = i + open_tag.length()
      let mut j = inner_start
      let mut inner_code = false
      let mut found_end = -1
      while j < len {
        if chars[j] == '`' {
          inner_code = !inner_code
          j = j + 1
          continue
        }
        if !inner_code && matches_at(chars, j, close_tag) {
          found_end = j
          break
        }
        j = j + 1
      }
      if found_end >= 0 {
        out.write_string("\u{0007}S0\u{0007}")
        out.write_string(chars_slice(chars, inner_start, found_end))
        out.write_string("\u{0007}S1\u{0007}")
        i = found_end + close_tag.length()
        continue
      }
    }
    out.write_char(chars[i])
    i = i + 1
  }
  out.to_string()
}

///|
fn matches_at(chars : Array[Char], idx : Int, needle : Array[Char]) -> Bool {
  if idx + needle.length() > chars.length() {
    return false
  }
  let mut k = 0
  while k < needle.length() {
    if chars[idx + k] != needle[k] {
      return false
    }
    k = k + 1
  }
  true
}

///|
fn render_markdown_chunk(lines : Array[String]) -> String {
  if lines.is_empty() {
    return ""
  }
  let marked_lines : Array[String] = []
  let mut fence : (Char, Int)? = None
  for line in lines {
    let trimmed = line.trim().to_owned()
    match fence {
      Some((ch, min_len)) => {
        if is_fence_close(trimmed, ch, min_len) {
          fence = None
        }
        marked_lines.push(line)
      }
      None =>
        match parse_fence_open(trimmed) {
          Some(f) => {
            fence = Some(f)
            marked_lines.push(line)
          }
          None => marked_lines.push(mark_inline_spoilers(line))
        }
    }
  }
  let html = @markdown.render_to_string(marked_lines.join("\n"))
  html
    .replace_all(
      old="\u{0007}S0\u{0007}",
      new="<span class=\"md-spoiler\" data-spoiler=\"true\" tabindex=\"0\" role=\"button\">",
    )
    .replace_all(old="\u{0007}S1\u{0007}", new="</span>")
}

///|
fn render_inline_md(source : String) -> String {
  let clean = source.replace_all(old="\u{0007}", new="").trim().to_owned()
  if clean.is_empty() {
    return ""
  }
  let rendered = render_markdown_chunk([clean]).trim().to_owned()
  if rendered.has_prefix("<p>") && rendered.has_suffix("</p>") {
    let c = rendered.to_array()
    chars_slice(c, 3, c.length() - 4)
  } else {
    rendered
  }
}

///|
fn parse_task_line(line : String) -> (Bool, String)? {
  let chars = line.to_array()
  let mut i = 0
  while i < chars.length() && i < 3 && chars[i] == ' ' {
    i = i + 1
  }
  if i + 5 >= chars.length() {
    return None
  }
  if (chars[i] != '-' && chars[i] != '*') || chars[i + 1] != ' ' {
    return None
  }
  if chars[i + 2] != '[' || chars[i + 4] != ']' || chars[i + 5] != ' ' {
    return None
  }
  let mark = chars[i + 3]
  if mark != ' ' && mark != 'x' && mark != 'X' {
    return None
  }
  let checked = mark == 'x' || mark == 'X'
  let rest = chars_slice(chars, i + 6, chars.length())
  Some((checked, rest))
}

///|
fn split_table_cells(line : String) -> Array[String] {
  let trimmed = line.trim().to_owned()
  let chars = trimmed.to_array()
  let mut start = 0
  let mut end = chars.length()
  if end > 0 && chars[0] == '|' {
    start = 1
  }
  if end > start && chars[end - 1] == '|' {
    end = end - 1
  }
  let cells : Array[String] = []
  let current = StringBuilder()
  let mut i = start
  while i < end {
    if chars[i] == '\\' && i + 1 < end && chars[i + 1] == '|' {
      current.write_char('|')
      i = i + 2
    } else if chars[i] == '|' {
      cells.push(current.to_string().trim().to_owned())
      current.reset()
      i = i + 1
    } else {
      current.write_char(chars[i])
      i = i + 1
    }
  }
  cells.push(current.to_string().trim().to_owned())
  cells
}

///|
fn parse_table_separator(line : String) -> Array[String]? {
  if !line.contains("|") {
    return None
  }
  let cells = split_table_cells(line)
  if cells.is_empty() {
    return None
  }
  let aligns : Array[String] = []
  for cell in cells {
    let chars = cell.trim().to_array()
    if chars.length() < 3 {
      return None
    }
    let left_colon = chars[0] == ':'
    let right_colon = chars[chars.length() - 1] == ':'
    let dash_start = if left_colon { 1 } else { 0 }
    let dash_end = if right_colon { chars.length() - 1 } else { chars.length() }
    if dash_end - dash_start < 3 {
      return None
    }
    let mut k = dash_start
    while k < dash_end {
      if chars[k] != '-' {
        return None
      }
      k = k + 1
    }
    if left_colon && right_colon {
      aligns.push("center")
    } else if right_colon {
      aligns.push("right")
    } else if left_colon {
      aligns.push("left")
    } else {
      aligns.push("")
    }
  }
  Some(aligns)
}

///|
fn render_table_html(headers : Array[String], aligns : Array[String], rows : Array[Array[String]]) -> String {
  let sb = StringBuilder()
  sb.write_string("<div class=\"md-table-wrap\"><table class=\"md-table\"><thead><tr>")
  let cols = aligns.length()
  let mut c = 0
  while c < cols {
    let text = if c < headers.length() { headers[c] } else { "" }
    let align_attr = if aligns[c].is_empty() {
      ""
    } else {
      " style=\"text-align:" + aligns[c] + "\""
    }
    sb.write_string("<th" + align_attr + ">" + render_inline_md(text) + "</th>")
    c = c + 1
  }
  sb.write_string("</tr></thead><tbody>")
  for row in rows {
    sb.write_string("<tr>")
    let mut j = 0
    while j < cols {
      let cell = if j < row.length() { row[j] } else { "" }
      let align_attr = if aligns[j].is_empty() {
        ""
      } else {
        " style=\"text-align:" + aligns[j] + "\""
      }
      sb.write_string("<td" + align_attr + ">" + render_inline_md(cell) + "</td>")
      j = j + 1
    }
    sb.write_string("</tr>")
  }
  sb.write_string("</tbody></table></div>")
  sb.to_string()
}

///|
fn render_poll_preview_html(poll : ParsedPoll) -> String {
  let sb = StringBuilder()
  sb.write_string("<div class=\"poll-preview-box\"><strong>[")
  sb.write_string(@core.escape_html(poll.poll_type))
  sb.write_string("] ")
  sb.write_string(@core.escape_html(poll.name))
  sb.write_string("</strong><ul>")
  for option in poll.options {
    sb.write_string("<li>" + @core.escape_html(option) + "</li>")
  }
  sb.write_string("</ul></div>")
  sb.to_string()
}

///|
fn render_blocks_html(lines : Array[String], show_poll_preview : Bool) -> String {
  let chunks : Array[String] = []
  let plain_buf : Array[String] = []
  let flush_plain = fn() {
    if !plain_buf.is_empty() {
      let rendered = render_markdown_chunk(plain_buf)
      if !rendered.is_empty() {
        chunks.push(rendered)
      }
      plain_buf.clear()
    }
  }
  let mut fence : (Char, Int)? = None
  let mut i = 0
  while i < lines.length() {
    let line = lines[i]
    let trimmed = line.trim().to_owned()
    match fence {
      Some((ch, min_len)) => {
        plain_buf.push(line)
        if is_fence_close(trimmed, ch, min_len) {
          fence = None
        }
        i = i + 1
        continue
      }
      None =>
        match parse_fence_open(trimmed) {
          Some(f) => {
            fence = Some(f)
            plain_buf.push(line)
            i = i + 1
            continue
          }
          None => ()
        }
    }

    // 1. [poll ...] ... [/poll]
    match parse_poll_open(trimmed) {
      Some(attrs) => {
        let mut j = i + 1
        let body : Array[String] = []
        let mut closed = false
        while j < lines.length() {
          if lines[j].trim() == "[/poll]" {
            closed = true
            break
          }
          body.push(lines[j])
          j = j + 1
        }
        if closed {
          flush_plain()
          if show_poll_preview {
            match build_parsed_poll(attrs, body) {
              Some(poll) => chunks.push(render_poll_preview_html(poll))
              None => ()
            }
          }
          i = j + 1
          continue
        }
      }
      None => ()
    }

    // 2a. Single-line [details="..."] ... [/details]
    match parse_inline_details_line(trimmed) {
      Some((summary, body)) => {
        flush_plain()
        let inner_html = render_blocks_html([body], show_poll_preview)
        chunks.push(
          "<details class=\"md-details\"><summary>" +
          @core.escape_html(summary) +
          "</summary><div class=\"md-details-body\">" +
          inner_html +
          "</div></details>",
        )
        i = i + 1
        continue
      }
      None => ()
    }

    // 2b. [details="..."] ... [/details]
    match parse_details_open(trimmed) {
      Some(summary) => {
        let mut depth = 1
        let mut j = i + 1
        let inner : Array[String] = []
        let mut closed = false
        while j < lines.length() {
          let t = lines[j].trim().to_owned()
          if parse_details_open(t) is Some(_) {
            depth = depth + 1
          } else if t == "[/details]" {
            depth = depth - 1
            if depth == 0 {
              closed = true
              break
            }
          }
          inner.push(lines[j])
          j = j + 1
        }
        if closed {
          flush_plain()
          let inner_html = render_blocks_html(inner, show_poll_preview)
          chunks.push(
            "<details class=\"md-details\"><summary>" +
            @core.escape_html(summary) +
            "</summary><div class=\"md-details-body\">" +
            inner_html +
            "</div></details>",
          )
          i = j + 1
          continue
        }
      }
      None => ()
    }

    // 3. Block [spoiler] ... [/spoiler]
    if trimmed == "[spoiler]" {
      let mut j = i + 1
      let inner : Array[String] = []
      let mut closed = false
      while j < lines.length() {
        if lines[j].trim() == "[/spoiler]" {
          closed = true
          break
        }
        inner.push(lines[j])
        j = j + 1
      }
      if closed {
        flush_plain()
        let inner_html = render_blocks_html(inner, show_poll_preview)
        chunks.push(
          "<div class=\"md-spoiler md-spoiler-block\" data-spoiler=\"true\" tabindex=\"0\" role=\"button\">" +
          inner_html +
          "</div>",
        )
        i = j + 1
        continue
      }
    }

    // 4. Task list items: - [ ] / - [x]
    if parse_task_line(line) is Some(_) {
      flush_plain()
      let sb = StringBuilder()
      sb.write_string("<ul class=\"md-task-list\">")
      while i < lines.length() {
        match parse_task_line(lines[i]) {
          Some((checked, text)) => {
            let checked_attr = if checked { " checked=\"checked\"" } else { "" }
            sb.write_string(
              "<li class=\"md-task-item\"><input type=\"checkbox\" class=\"md-task-checkbox\" disabled=\"disabled\"" +
              checked_attr +
              " /> <span>" +
              render_inline_md(text) +
              "</span></li>",
            )
            i = i + 1
          }
          None => break
        }
      }
      sb.write_string("</ul>")
      chunks.push(sb.to_string())
      continue
    }

    // 5. GFM Tables
    if i + 1 < lines.length() && trimmed.contains("|") {
      match parse_table_separator(lines[i + 1]) {
        Some(aligns) => {
          flush_plain()
          let headers = split_table_cells(line)
          let rows : Array[Array[String]] = []
          let mut j = i + 2
          while j < lines.length() {
            let row_line = lines[j]
            let row_trim = row_line.trim().to_owned()
            if row_trim.is_empty() ||
              !row_trim.contains("|") ||
              parse_fence_open(row_trim) is Some(_) {
              break
            }
            rows.push(split_table_cells(row_line))
            j = j + 1
          }
          chunks.push(render_table_html(headers, aligns, rows))
          i = j
          continue
        }
        None => ()
      }
    }

    plain_buf.push(line)
    i = i + 1
  }
  flush_plain()
  chunks.join("\n")
}

///|
pub fn render_post_html(raw : String) -> String {
  render_blocks_html(split_md_lines(raw), false)
}

///|
pub fn render_preview_html(raw : String) -> String {
  render_blocks_html(split_md_lines(raw), true)
}
