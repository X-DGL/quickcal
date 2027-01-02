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
  exdates : Array[Date] // EXDATE 例外日期（按天排除）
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
/// 文本值转义：\\ ; , 换行。无需转义时原样返回（零拷贝）；
/// 需要转义时按码元下标分段写原串切片，不转字符数组。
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
  let mut run = 0
  i = 0
  while i < n {
    let u = s.at(i).to_int()
    if u == 92 || u == 59 || u == 44 || u == 10 || u == 13 {
      if i > run {
        sb.write_view(s[run:i])
      }
      if u == 92 {
        sb.write_string("\\\\")
      } else if u == 59 {
        sb.write_string("\\;")
      } else if u == 44 {
        sb.write_string("\\,")
      } else if u == 10 {
        sb.write_string("\\n")
      }
      run = i + 1
    }
    i += 1
  }
  if run < n {
    sb.write_view(s[run:n])
  }
  sb.to_string()
}

///|
/// 文本值反转义。没有反斜杠时原样返回（零拷贝）；
/// 有反斜杠时也按码元下标分段写原串切片，不转字符数组。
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
  let sb = StringBuilder()
  let mut run = 0
  i = 0
  while i < n {
    let u = s.at(i).to_int()
    if u == 92 && i + 1 < n {
      if i > run {
        sb.write_view(s[run:i])
      }
      let nx = s.at(i + 1).to_int()
      let mut skip = 2
      if nx == 110 || nx == 78 {
        sb.write_char('\n')
      } else if nx == 44 {
        sb.write_char(',')
      } else if nx == 59 {
        sb.write_char(';')
      } else if nx == 92 {
        sb.write_char('\\')
      } else if nx >= 0xD800 &&
        nx <= 0xDBFF &&
        i + 2 < n &&
        s.at(i + 2).to_int() >= 0xDC00 &&
        s.at(i + 2).to_int() <= 0xDFFF {
        // 反斜杠后跟 emoji 等代理对：原样保留完整字符
        sb.write_view(s[i + 1:i + 3])
        skip = 3
      } else {
        sb.write_view(s[i + 1:i + 2])
      }
      i += skip
      run = i
    } else {
      i += 1
    }
  }
  if run < n {
    sb.write_view(s[run:n])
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
fn upper_u(u : Int32) -> Int32 {
  if u >= 97 && u <= 122 {
    u - 32
  } else {
    u
  }
}

///|
/// 解析 TRIGGER 相对时长，如 "-PT15M"、"-P1D"、"-PT1H30M"；返回提前的分钟数（准时为 0）。
/// 直接在裁剪后的字符串上按码元下标扫描，不复制大写串、不转字符数组。
fn parse_duration_minutes(value : String) -> Int32? {
  let v = trim_ascii(value)
  let n = v.length()
  if n == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  let c0 = v.at(0).to_int()
  if c0 == 45 {
    neg = true
    i = 1
  } else if c0 == 43 {
    i = 1
  }
  if i >= n || upper_u(v.at(i).to_int()) != 80 {
    return None
  }
  i += 1
  let mut total_min = 0
  let mut in_time = false
  let mut num_start = -1
  let mut parts_count = 0
  while i < n {
    let c = upper_u(v.at(i).to_int())
    if c == 84 {
      in_time = true
      i += 1
    } else if c >= 48 && c <= 57 {
      if num_start < 0 {
        num_start = i
      }
      i += 1
    } else {
      if num_start < 0 {
        return None
      }
      let num = match digits_at_str(v, num_start, i - num_start) {
        Some(x) => x
        None => return None
      }
      num_start = -1
      parts_count += 1
      if c == 87 {
        total_min += num * 7 * 1440
      } else if c == 68 {
        total_min += num * 1440
      } else if c == 72 && in_time {
        total_min += num * 60
      } else if c == 77 && in_time {
        total_min += num
      } else if c == 83 && in_time {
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
  let v = trim_ascii(value)
  let n = v.length()
  if n == 0 {
    return None
  }
  let c0 = v.at(0).to_int()
  if c0 >= 48 && c0 <= 57 {
    // 绝对时间触发器（"YYYYMMDDTHHMMSSZ"）
    return Some(0)
  }
  match parse_duration_minutes(v) {
    Some(m) => if m < 0 { Some(-m) } else { Some(0) }
    None => None
  }
}

///|
/// 把 VEVENT 属性数组解析为 Event。一次遍历归类关心的属性（同名的取第一个），
/// 避免对每个属性名重复扫描整个数组。
fn build_event(
  props : Array[Prop],
  alarm_minutes : Int32,
) -> Result[Event, String] {
  let alert = if alarm_minutes < 0 { -1 } else { alarm_minutes }
  let mut p_dtstart : Prop? = None
  let mut p_dtend : Prop? = None
  let mut p_duration : Prop? = None
  let mut p_rrule : Prop? = None
  let mut p_uid : Prop? = None
  let mut p_summary : Prop? = None
  let mut p_description : Prop? = None
  let mut p_location : Prop? = None
  let exdates : Array[Date] = []
  for p in props {
    match p.name {
      "DTSTART" => if p_dtstart is None { p_dtstart = Some(p) }
      "DTEND" => if p_dtend is None { p_dtend = Some(p) }
      "DURATION" => if p_duration is None { p_duration = Some(p) }
      "RRULE" => if p_rrule is None { p_rrule = Some(p) }
      "UID" => if p_uid is None { p_uid = Some(p) }
      "SUMMARY" => if p_summary is None { p_summary = Some(p) }
      "DESCRIPTION" => if p_description is None { p_description = Some(p) }
      "LOCATION" => if p_location is None { p_location = Some(p) }
      "EXDATE" =>
        for raw_ex in str_split(p.value, ',') {
          let ex = trim_ascii(raw_ex)
          if ex != "" {
            match parse_time_value(ex, false) {
              Ok(tt) => if !exdates.contains(tt.date) { exdates.push(tt.date) }
              Err(e) => return Err("EXDATE: " + e)
            }
          }
        }
      _ => ()
    }
  }
  let dtstart = match p_dtstart {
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
  let end : Time? = match p_dtend {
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
      match p_duration {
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
  let rrule : Rrule? = match p_rrule {
    Some(p) =>
      match Rrule::parse(p.value) {
        Ok(r) => Some(r)
        Err(e) => return Err("RRULE: " + e)
      }
    None => None
  }
  let uid = match p_uid {
    Some(p) => trim_ascii(p.value)
    None => ""
  }
  let summary = match p_summary {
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
  let description = match p_description {
    Some(p) => unescape_text(p.value)
    None => ""
  }
  let location = match p_location {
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
    exdates,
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
/// 把 DATE / DATE-TIME 值直接写到输出缓冲（不生成中间字符串）。
fn write_time_to(sb : StringBuilder, t : Time) -> Unit {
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
}

///|
/// 写入一条时间属性行：前缀 + 日期/时间 + CRLF。
/// 固定前缀与时间值合计不超过 75 字节（最长 19+15=34），无需折行。
fn emit_time_line(out : StringBuilder, prefix : String, t : Time) -> Unit {
  out.write_string(prefix)
  write_time_to(out, t)
  out.write_string("\r\n")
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
fn emit_lit(out : StringBuilder, lit : String) -> Unit {
  out.write_string(lit)
  out.write_string("\r\n")
}

///|
/// 把「ASCII 前缀 + 值」作为一条内容行写入 out，并按 75 字节折行。
/// 前缀为 ASCII（长度即字节数）；整行不超过 75 字节时直接写入，不拼接临时串。
fn emit_kv(out : StringBuilder, prefix : String, value : String) -> Unit {
  let n = value.length()
  let mut bytes = prefix.length()
  let mut i = 0
  let mut fits = bytes <= 75
  if fits {
    while i < n {
      let u = value.at(i).to_int()
      if u < 0x80 {
        bytes += 1
      } else if u < 0x800 {
        bytes += 2
      } else if u >= 0xD800 && u <= 0xDBFF {
        bytes += 4
        if i + 1 < n {
          let u2 = value.at(i + 1).to_int()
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
  }
  if fits {
    out.write_string(prefix)
    out.write_string(value)
    out.write_string("\r\n")
  } else {
    out.write_string(fold_line(prefix + value))
    out.write_string("\r\n")
  }
}

///|
/// 序列化为 .ics 文本（CRLF 换行、75 字节折行）。直接写入单个 StringBuilder。
pub fn Calendar::to_ics(self : Calendar) -> String {
  // 按事件数预估输出长度，减少 StringBuilder 扩容拷贝
  let out = StringBuilder(capacity=128 + self.events.length() * 256)
  emit_lit(out, "BEGIN:VCALENDAR")
  emit_lit(out, "VERSION:2.0")
  emit_kv(
    out,
    "PRODID:",
    if self.prodid != "" {
      self.prodid
    } else {
      "-//X-DGL//quickcal//CN"
    },
  )
  emit_lit(out, "CALSCALE:GREGORIAN")
  let stamp = utc_stamp_from_ms(@env.now())
  let mut ev_idx = 0
  for ev in self.events {
    let generated_uid : String? = if ev.uid != "" {
      None
    } else {
      Some("quickcal-" + stamp + "-" + ev_idx.to_string())
    }
    ev_idx += 1
    emit_lit(out, "BEGIN:VEVENT")
    match generated_uid {
      Some(u) => emit_kv(out, "UID:", u)
      None => emit_kv(out, "UID:", ev.uid)
    }
    emit_kv(out, "DTSTAMP:", stamp)
    if ev.start.hour < 0 {
      emit_time_line(out, "DTSTART;VALUE=DATE:", ev.start)
    } else {
      emit_time_line(out, "DTSTART:", ev.start)
    }
    let e = match ev.end {
      Some(x) => x
      None => default_end(ev.start)
    }
    if e.hour < 0 {
      emit_time_line(out, "DTEND;VALUE=DATE:", e)
    } else {
      emit_time_line(out, "DTEND:", e)
    }
    let esc_summary = escape_text(ev.summary)
    emit_kv(out, "SUMMARY:", esc_summary)
    if ev.description != "" {
      emit_kv(out, "DESCRIPTION:", escape_text(ev.description))
    }
    if ev.location != "" {
      emit_kv(out, "LOCATION:", escape_text(ev.location))
    }
    match ev.rrule {
      Some(r) => emit_kv(out, "RRULE:", r.to_value())
      None => ()
    }
    if ev.exdates.length() > 0 {
      let ex_sb = StringBuilder()
      let mut ex_first = true
      for exd in ev.exdates {
        if !ex_first {
          ex_sb.write(",")
        }
        ex_first = false
        ex_sb.write(exd.to_basic())
      }
      emit_kv(out, "EXDATE:", ex_sb.to_string())
    }
    if ev.alarm_minutes >= 0 {
      emit_lit(out, "BEGIN:VALARM")
      emit_lit(out, "ACTION:DISPLAY")
      emit_kv(out, "DESCRIPTION:", esc_summary)
      // TRIGGER:-PT<分钟>M 永远远短于 75 字节，直接写
      out.write_string("TRIGGER:-PT")
      out.write_string(ev.alarm_minutes.to_string())
      out.write_string("M\r\n")
      emit_lit(out, "END:VALARM")
    }
    emit_lit(out, "END:VEVENT")
  }
  emit_lit(out, "END:VCALENDAR")
  out.to_string()
}

///|
/// 某个日程在 [from, to] 内发生的日期（单次日程只有起始日一天）。
pub fn Event::dates_between(
  self : Event,
  from : Date,
  to : Date,
) -> Array[Date] {
  let out : Array[Date] = []
  match self.rrule {
    Some(r) =>
      for day in r.expand(self.start.date, from, to) {
        if !self.exdates.contains(day) {
          out.push(day)
        }
      }
    None =>
      if self.start.date.to_days() >= from.to_days() &&
        self.start.date.to_days() <= to.to_days() &&
        !self.exdates.contains(self.start.date) {
        out.push(self.start.date)
      }
  }
  out
}
