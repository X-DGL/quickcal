// iCalendar（RFC 5545）子集：内容行折行/解折、属性解析、VEVENT/VALARM、序列化。
// 范围声明见 README：支持 VEVENT / VALARM / RRULE（DAILY|WEEKLY|MONTHLY|YEARLY），
// 不做 VTIMEZONE 展开、RECURRENCE-ID、VTODO/VJOURNAL。

///|
/// 属性参数（key 已大写、value 已去引号）。
pub struct Prop {
  name : String
  params : Array[(String, String)]
  value : String
}

///|
/// 时间值：hour < 0 表示 DATE（全天）。
#derive(Eq)
pub struct Time {
  date : Date
  hour : Int32
  minute : Int32
  second : Int32
  utc : Bool
}

///|
#derive(Eq)
pub struct Event {
  uid : String
  summary : String
  description : String
  location : String
  start : Time
  end : Time?
  rrule : Rrule?
  alarm_minutes : Int32
}

///|
#derive(Eq)
pub struct Calendar {
  prodid : String
  events : Array[Event]
}

///|
/// 解折：把 CRLF/LF 后跟空格或 Tab 的续行拼回一行。
/// 普通（未折行）行按原字符串切片拷贝一次，不再逐字符经过缓冲。
pub fn unfold_lines(text : String) -> Array[String] {
  let n = text.length()
  let lines : Array[String] = []
  let mut seg_start = 0
  let mut i = 0
  let mut acc : StringBuilder? = None
  while i < n {
    let u = text.at(i).to_int()
    if u == 13 || u == 10 {
      let seg_end = i
      let mut ni = i + 1
      if u == 13 && ni < n && text.at(ni).to_int() == 10 {
        ni += 1
      }
      let cont = ni < n &&
        (text.at(ni).to_int() == 32 || text.at(ni).to_int() == 9)
      if cont {
        let sb = match acc {
          Some(s) => s
          None => {
            let s = StringBuilder()
            acc = Some(s)
            s
          }
        }
        sb.write_view(text[seg_start:seg_end])
        seg_start = ni + 1
        i = ni + 1
      } else {
        match acc {
          Some(sb) => {
            sb.write_view(text[seg_start:seg_end])
            let l = sb.to_string()
            if l != "" {
              lines.push(l)
            }
            acc = None
          }
          None =>
            if seg_end > seg_start {
              lines.push(text[seg_start:seg_end].to_owned())
            }
        }
        seg_start = ni
        i = ni
      }
    } else {
      i += 1
    }
  }
  match acc {
    Some(sb) => {
      sb.write_view(text[seg_start:n])
      let l = sb.to_string()
      if l != "" {
        lines.push(l)
      }
    }
    None => if n > seg_start { lines.push(text[seg_start:n].to_owned()) }
  }
  lines
}

///|
fn byte_len(c : Char) -> Int32 {
  let code = c.to_int()
  if code < 0x80 {
    1
  } else if code < 0x800 {
    2
  } else if code < 0x10000 {
    3
  } else {
    4
  }
}

///|
/// 折行：超过 75 个 UTF-8 字节时在 CRLF 后加一个空格续行。
/// 整行不超过 75 字节时原样返回（零拷贝）。
pub fn fold_line(line : String) -> String {
  let n = line.length()
  let mut bytes = 0
  let mut i = 0
  let mut fits = true
  while i < n {
    let u = line.at(i).to_int()
    if u < 0x80 {
      bytes += 1
    } else if u < 0x800 {
      bytes += 2
    } else if u >= 0xD800 && u <= 0xDBFF {
      // 代理对表示一个 4 字节 UTF-8 字符
      bytes += 4
      if i + 1 < n {
        let u2 = line.at(i + 1).to_int()
        if u2 >= 0xDC00 && u2 <= 0xDFFF {
          i += 1
        }
      }
    } else {
      bytes += 3
    }
    if bytes > 75 {
      fits = false
      break
    }
    i += 1
  }
  if fits {
    return line
  }
  let cs = line.to_array()
  let sb = StringBuilder()
  bytes = 0
  for c in cs {
    let l = byte_len(c)
    if bytes + l > 75 {
      sb.write("\r\n ")
      bytes = 1
    }
    sb.write(c)
    bytes += l
  }
  sb.to_string()
}

///|
/// 文本值转义：\\ ; , 换行。无需转义时原样返回（零拷贝）。
pub fn escape_text(s : String) -> String {
  let n = s.length()
  let mut i = 0
  let mut need = false
  while i < n {
    let u = s.at(i).to_int()
    if u == 92 || u == 59 || u == 44 || u == 10 || u == 13 {
      need = true
      break
    }
    i += 1
  }
  if !need {
    return s
  }
  let sb = StringBuilder()
  for c in s.to_array() {
    if c == '\\' {
      sb.write("\\\\")
    } else if c == ';' {
      sb.write("\\;")
    } else if c == ',' {
      sb.write("\\,")
    } else if c == '\n' {
      sb.write("\\n")
    } else if c == '\r' {
      ()
    } else {
      sb.write(c)
    }
  }
  sb.to_string()
}

///|
/// 文本值反转义。没有反斜杠时原样返回（零拷贝）。
pub fn unescape_text(s : String) -> String {
  let n = s.length()
  let mut i = 0
  let mut has = false
  while i < n {
    if s.at(i).to_int() == 92 {
      has = true
      break
    }
    i += 1
  }
  if !has {
    return s
  }
  let cs = s.to_array()
  let len = cs.length()
  let sb = StringBuilder()
  let mut j = 0
  while j < len {
    let c = cs[j]
    if c == '\\' && j + 1 < len {
      let nx = cs[j + 1]
      if nx == 'n' || nx == 'N' {
        sb.write('\n')
      } else if nx == ',' {
        sb.write(',')
      } else if nx == ';' {
        sb.write(';')
      } else if nx == '\\' {
        sb.write('\\')
      } else {
        sb.write(nx)
      }
      j += 2
    } else {
      sb.write(c)
      j += 1
    }
  }
  sb.to_string()
}

///|
fn trim_view(v : StringView) -> StringView {
  v.trim(chars=" \t\r\n")
}

///|
fn upper_ascii_view(v : StringView) -> String {
  let cu = v.code_units()
  let n = cu.length()
  let mut has_lower = false
  let mut i = 0
  while i < n {
    let u = cu[i].to_int()
    if u >= 97 && u <= 122 {
      has_lower = true
      break
    }
    i += 1
  }
  if !has_lower {
    v.to_owned()
  } else {
    upper_ascii(v.to_owned())
  }
}

///|
fn strip_quotes_view(v : StringView) -> String {
  let cu = v.code_units()
  let n = cu.length()
  if n >= 2 && cu[0].to_int() == 34 && cu[n - 1].to_int() == 34 {
    v[1:n - 1].to_owned()
  } else {
    v.to_owned()
  }
}

///|
/// 在 StringView 中按第一个 '=' 切成两段。
fn split_eq_view(v : StringView) -> (StringView, StringView)? {
  let cu = v.code_units()
  let n = cu.length()
  let mut i = 0
  while i < n {
    if cu[i].to_int() == 61 {
      return Some((v[0:i], v[i + 1:n]))
    }
    i += 1
  }
  None
}

///|
/// 解析一行内容属性："NAME;P1=V1;P2="V;2":VALUE"。
/// 直接在原行的 StringView 上扫描并切片，不转字符数组、不逐字符建缓冲。
pub fn parse_content_line(line : String) -> Prop? {
  let n = line.length()
  let mut colon = -1
  let mut in_q = false
  let mut i = 0
  while i < n {
    let u = line.at(i).to_int()
    if u == 34 {
      in_q = !in_q
    } else if u == 58 && !in_q {
      colon = i
      break
    }
    i += 1
  }
  if colon <= 0 {
    return None
  }
  let mut name = ""
  let params : Array[(String, String)] = []
  let mut seg_start = 0
  let mut seg_idx = 0
  in_q = false
  i = 0
  while i <= colon {
    let is_sep = if i == colon {
      true
    } else {
      let u = line.at(i).to_int()
      if u == 34 {
        in_q = !in_q
        false
      } else {
        u == 59 && !in_q
      }
    }
    if is_sep {
      let seg = trim_view(line[seg_start:i])
      if seg_idx == 0 {
        name = upper_ascii_view(seg)
      } else {
        match split_eq_view(seg) {
          Some(kv) =>
            params.push(
              (
                upper_ascii_view(trim_view(kv.0)),
                strip_quotes_view(trim_view(kv.1)),
              ),
            )
          None => ()
        }
      }
      seg_idx += 1
      seg_start = i + 1
    }
    i += 1
  }
  if name == "" {
    return None
  }
  Some({ name, params, value: line[colon + 1:n].to_owned(), })
}

///|
pub fn Prop::param(self : Prop, key : String) -> String? {
  for kv in self.params {
    if kv.0 == key {
      return Some(kv.1)
    }
  }
  None
}

///|
/// 从 [start, start+len) 取十进制整数。
fn digits_at(cs : Array[Char], start : Int32, len : Int32) -> Int32? {
  if start + len > cs.length() {
    return None
  }
  let mut acc = 0
  let mut i = 0
  while i < len {
    let c = cs[start + i]
    if !is_digit(c) {
      return None
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
    i += 1
  }
  Some(acc)
}

///|
/// 从字符串 [start, start+len) 取十进制整数（UTF-16 码元下标）。
fn digits_at_str(s : String, start : Int32, len : Int32) -> Int32? {
  if start + len > s.length() {
    return None
  }
  let mut acc = 0
  let mut i = 0
  while i < len {
    let d = s.at(start + i).to_int() - 48
    if d < 0 || d > 9 {
      return None
    }
    acc = acc * 10 + d
    i += 1
  }
  Some(acc)
}

///|
/// 解析 DATE / DATE-TIME 值（不含 TZID 处理，TZID 参数被忽略，按本地墙钟时间处理）。
/// 直接按码元下标扫描，不复制大写字符串、不转字符数组。
pub fn parse_time_value(
  value : String,
  force_date : Bool,
) -> Result[Time, String] {
  let v = trim_ascii(value)
  let mut n = v.length()
  let mut utc = false
  if n > 0 {
    let last = v.at(n - 1).to_int()
    if last == 90 || last == 122 {
      utc = true
      n -= 1
    }
  }
  if n != 8 && n != 13 && n != 15 {
    return Err("时间值格式非法: " + value)
  }
  if n != 8 {
    let t = v.at(8).to_int()
    if t != 84 && t != 116 {
      return Err("时间值缺少 T: " + value)
    }
  }
  let y = match digits_at_str(v, 0, 4) {
    Some(x) => x
    None => return Err("时间值日期非法: " + value)
  }
  let mo = match digits_at_str(v, 4, 2) {
    Some(x) => x
    None => return Err("时间值月份非法: " + value)
  }
  let d = match digits_at_str(v, 6, 2) {
    Some(x) => x
    None => return Err("时间值日期非法: " + value)
  }
  let date : Date = { year: y, month: mo, day: d, }
  if !date.is_valid() {
    return Err("时间值日期不存在: " + value)
  }
  if n == 8 || force_date {
    if utc {
      return Err("DATE 值不应带 Z: " + value)
    }
    Ok({ date, hour: -1, minute: 0, second: 0, utc: false, })
  } else {
    let h = match digits_at_str(v, 9, 2) {
      Some(x) => x
      None => return Err("时间值小时非法: " + value)
    }
    let mi = match digits_at_str(v, 11, 2) {
      Some(x) => x
      None => return Err("时间值分钟非法: " + value)
    }
    let s = if n == 15 {
      match digits_at_str(v, 13, 2) {
        Some(x) => x
        None => return Err("时间值秒非法: " + value)
      }
    } else {
      0
    }
    if h > 23 || mi > 59 || s > 60 {
      return Err("时间值超出范围: " + value)
    }
    Ok({ date, hour: h, minute: mi, second: s, utc, })
  }
}

///|
/// 解析 TRIGGER 相对时长，如 "-PT15M"、"-P1D"、"-PT1H30M"；返回提前的分钟数（准时为 0）。
fn parse_duration_minutes(value : String) -> Int32? {
  let v = upper_ascii(trim_ascii(value))
  let cs = v.to_array()
  let n = cs.length()
  if n == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  if cs[0] == '-' {
    neg = true
    i = 1
  } else if cs[0] == '+' {
    i = 1
  }
  if i >= n || cs[i] != 'P' {
    return None
  }
  i += 1
  let mut total_min = 0
  let mut in_time = false
  let mut num_start = -1
  let mut parts_count = 0
  while i < n {
    let c = cs[i]
    if c == 'T' {
      in_time = true
      i += 1
    } else if is_digit(c) {
      if num_start < 0 {
        num_start = i
      }
      i += 1
    } else {
      if num_start < 0 {
        return None
      }
      let num = match digits_at(cs, num_start, i - num_start) {
        Some(x) => x
        None => return None
      }
      num_start = -1
      parts_count += 1
      if c == 'W' {
        total_min += num * 7 * 1440
      } else if c == 'D' {
        total_min += num * 1440
      } else if c == 'H' && in_time {
        total_min += num * 60
      } else if c == 'M' && in_time {
        total_min += num
      } else if c == 'S' && in_time {
        ()
      } else {
        return None
      }
      i += 1
    }
  }
  if num_start >= 0 || parts_count == 0 {
    return None
  }
  if neg {
    Some(-total_min)
  } else {
    Some(total_min)
  }
}

///|
/// 解析 VALARM 的 TRIGGER：相对时长返回提前的分钟数（准时为 0），绝对时间按准时处理。
fn parse_trigger_minutes(value : String) -> Int32? {
  let v = upper_ascii(trim_ascii(value))
  let cs = v.to_array()
  if cs.length() == 0 {
    return None
  }
  if is_digit(cs[0]) {
    // 绝对时间触发器（"YYYYMMDDTHHMMSSZ"）
    return Some(0)
  }
  match parse_duration_minutes(v) {
    Some(m) => if m < 0 { Some(-m) } else { Some(0) }
    None => None
  }
}

///|
fn first_prop(props : Array[Prop], name : String) -> Prop? {
  for p in props {
    if p.name == name {
      return Some(p)
    }
  }
  None
}

///|
fn build_event(
  props : Array[Prop],
  alarm_minutes : Int32,
) -> Result[Event, String] {
  let alert = if alarm_minutes < 0 { -1 } else { alarm_minutes }
  let dtstart = match first_prop(props, "DTSTART") {
    Some(p) => p
    None => return Err("VEVENT 缺少 DTSTART")
  }
  let force_date = match dtstart.param("VALUE") {
    Some(v) => upper_ascii(v) == "DATE"
    None => false
  }
  let start = match parse_time_value(dtstart.value, force_date) {
    Ok(t) => t
    Err(e) => return Err("DTSTART: " + e)
  }
  let end : Time? = match first_prop(props, "DTEND") {
    Some(p) => {
      let fd = match p.param("VALUE") {
        Some(v) => upper_ascii(v) == "DATE"
        None => false
      }
      match parse_time_value(p.value, fd) {
        Ok(t) => Some(t)
        Err(e) => return Err("DTEND: " + e)
      }
    }
    None =>
      match first_prop(props, "DURATION") {
        Some(p) =>
          match parse_duration_minutes(p.value) {
            Some(mins) =>
              if mins > 0 {
                Some(add_minutes_to_time(start, mins))
              } else {
                None
              }
            None => return Err("DURATION: 时长格式非法: " + p.value)
          }
        None => None
      }
  }
  let rrule : Rrule? = match first_prop(props, "RRULE") {
    Some(p) =>
      match Rrule::parse(p.value) {
        Ok(r) => Some(r)
        Err(e) => return Err("RRULE: " + e)
      }
    None => None
  }
  let uid = match first_prop(props, "UID") {
    Some(p) => trim_ascii(p.value)
    None => ""
  }
  let summary = match first_prop(props, "SUMMARY") {
    Some(p) => {
      let t = unescape_text(p.value)
      if t == "" {
        "未命名"
      } else {
        t
      }
    }
    None => "未命名"
  }
  let description = match first_prop(props, "DESCRIPTION") {
    Some(p) => unescape_text(p.value)
    None => ""
  }
  let location = match first_prop(props, "LOCATION") {
    Some(p) => unescape_text(p.value)
    None => ""
  }
  Ok({
    uid,
    summary,
    description,
    location,
    start,
    end,
    rrule,
    alarm_minutes: alert,
  })
}

///|
/// 解析整份 .ics 文本。
pub fn parse_ics(text : String) -> Result[Calendar, String] {
  let lines = unfold_lines(text)
  let events : Array[Event] = []
  let mut prodid = ""
  let mut saw_calendar = false
  let mut in_event = false
  let mut in_alarm = false
  let mut props : Array[Prop] = []
  let mut alarm = -1
  for raw in lines {
    let tr = trim_ascii(raw)
    if tr == "" {
      continue
    }
    if tr.equal_ignore_ascii_case("BEGIN:VCALENDAR") {
      saw_calendar = true
      continue
    }
    if tr.equal_ignore_ascii_case("BEGIN:VEVENT") {
      in_event = true
      in_alarm = false
      props = []
      alarm = -1
      continue
    }
    if tr.equal_ignore_ascii_case("END:VEVENT") {
      if in_event {
        match build_event(props, alarm) {
          Ok(ev) => events.push(ev)
          Err(e) => return Err(e)
        }
      }
      in_event = false
      in_alarm = false
      continue
    }
    if tr.equal_ignore_ascii_case("BEGIN:VALARM") {
      in_alarm = true
      continue
    }
    if tr.equal_ignore_ascii_case("END:VALARM") {
      in_alarm = false
      continue
    }
    match parse_content_line(tr) {
      None =>
        if in_event && !in_alarm {
          return Err("无法解析内容行: " + tr)
        }
      Some(p) =>
        if in_event {
          if in_alarm {
            if p.name == "TRIGGER" && alarm < 0 {
              match parse_trigger_minutes(p.value) {
                Some(m) => alarm = m
                None => ()
              }
            }
          } else {
            props.push(p)
          }
        } else if p.name == "PRODID" {
          prodid = p.value
        }
    }
  }
  if !saw_calendar {
    return Err("缺少 BEGIN:VCALENDAR，不是有效的 iCalendar 文本")
  }
  Ok({ prodid, events, })
}

///|
fn write_pad2(sb : StringBuilder, n : Int32) -> Unit {
  sb.write_char((n / 10 + 48).unsafe_to_char())
  sb.write_char((n % 10 + 48).unsafe_to_char())
}

///|
fn format_time(t : Time) -> String {
  let sb = StringBuilder()
  let y = t.date.year
  if y < 1000 {
    write_pad2(sb, y / 100)
    write_pad2(sb, y % 100)
  } else {
    sb.write_string(y.to_string())
  }
  write_pad2(sb, t.date.month)
  write_pad2(sb, t.date.day)
  if t.hour >= 0 {
    sb.write_char('T')
    write_pad2(sb, t.hour)
    write_pad2(sb, t.minute)
    write_pad2(sb, t.second)
    if t.utc {
      sb.write_char('Z')
    }
  }
  sb.to_string()
}

///|
fn add_minutes_to_time(t : Time, mins : Int32) -> Time {
  if t.hour < 0 {
    let off = mins / 1440
    let days = if off > 0 { off } else if mins > 0 { 1 } else { 0 }
    { ..t, date: t.date.add_days(days), }
  } else {
    let total = t.hour * 60 + t.minute + mins
    let day_off = total / 1440
    let rem = total % 1440
    {
      ..t,
      date: t.date.add_days(day_off),
      hour: rem / 60,
      minute: rem % 60,
      second: 0,
    }
  }
}

///|
fn default_end(start : Time) -> Time {
  add_minutes_to_time(start, 60)
}

///|
/// 生成 DTSTAMP 用的 UTC 时间戳字符串。
fn utc_stamp_from_ms(ms : UInt64) -> String {
  let secs = (ms / 1000).to_int()
  let days = secs / 86400
  let rem = secs % 86400
  let d = civil_from_days(days)
  let sb = StringBuilder()
  sb.write_string(d.year.to_string())
  write_pad2(sb, d.month)
  write_pad2(sb, d.day)
  sb.write_char('T')
  write_pad2(sb, rem / 3600)
  write_pad2(sb, rem % 3600 / 60)
  write_pad2(sb, rem % 60)
  sb.write_char('Z')
  sb.to_string()
}

///|
/// 序列化为 .ics 文本（CRLF 换行、75 字节折行）。
pub fn Calendar::to_ics(self : Calendar) -> String {
  let lines : Array[String] = []
  lines.push("BEGIN:VCALENDAR")
  lines.push("VERSION:2.0")
  lines.push(
    "PRODID:" +
    (if self.prodid != "" { self.prodid } else { "-//X-DGL//quickcal//CN" }),
  )
  lines.push("CALSCALE:GREGORIAN")
  let stamp = utc_stamp_from_ms(@env.now())
  let mut ev_idx = 0
  for ev in self.events {
    let uid = if ev.uid != "" {
      ev.uid
    } else {
      "quickcal-" + stamp + "-" + ev_idx.to_string()
    }
    ev_idx += 1
    lines.push("BEGIN:VEVENT")
    lines.push("UID:" + uid)
    lines.push("DTSTAMP:" + stamp)
    if ev.start.hour < 0 {
      lines.push("DTSTART;VALUE=DATE:" + format_time(ev.start))
    } else {
      lines.push("DTSTART:" + format_time(ev.start))
    }
    let e = match ev.end {
      Some(x) => x
      None => default_end(ev.start)
    }
    if e.hour < 0 {
      lines.push("DTEND;VALUE=DATE:" + format_time(e))
    } else {
      lines.push("DTEND:" + format_time(e))
    }
    lines.push("SUMMARY:" + escape_text(ev.summary))
    if ev.description != "" {
      lines.push("DESCRIPTION:" + escape_text(ev.description))
    }
    if ev.location != "" {
      lines.push("LOCATION:" + escape_text(ev.location))
    }
    match ev.rrule {
      Some(r) => lines.push("RRULE:" + r.to_value())
      None => ()
    }
    if ev.alarm_minutes >= 0 {
      lines.push("BEGIN:VALARM")
      lines.push("ACTION:DISPLAY")
      lines.push("DESCRIPTION:" + escape_text(ev.summary))
      lines.push("TRIGGER:-PT" + ev.alarm_minutes.to_string() + "M")
      lines.push("END:VALARM")
    }
    lines.push("END:VEVENT")
  }
  lines.push("END:VCALENDAR")
  let sb = StringBuilder()
  for l in lines {
    sb.write(fold_line(l))
    sb.write("\r\n")
  }
  sb.to_string()
}

///|
/// 某个日程在 [from, to] 内发生的日期（单次日程只有起始日一天）。
pub fn Event::dates_between(
  self : Event,
  from : Date,
  to : Date,
) -> Array[Date] {
  match self.rrule {
    Some(r) => r.expand(self.start.date, from, to)
    None =>
      if self.start.date.to_days() >= from.to_days() &&
        self.start.date.to_days() <= to.to_days() {
        [self.start.date]
      } else {
        []
      }
  }
}
