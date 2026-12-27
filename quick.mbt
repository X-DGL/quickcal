// 中文口语日程解析：把「明天下午3点 开会」「每周一 9:00 健身」变成结构化日程。
// 语法（从左到右，可省略）：
//   [重复前缀] [日期前缀] 标题（时间可出现在标题任意位置）
//   重复前缀：每天/每日、每周X、每周、每月N号、每年N月N日
//   日期前缀：今天/明天/后天/大后天、YYYY-MM-DD、N月N日、周X/星期X/下周X/下下周X、今晚/明晚/今早/明早
//   时间：上午/下午/晚上/中午/凌晨… + N点[半|N分]，或 HH:MM / N:MM

///|
#derive(Eq)
pub enum Repeat {
  Once
  Daily
  Weekly
  Monthly
  Yearly
}

///|
#derive(Eq)
pub struct QuickEvent {
  title : String
  date : Date
  hour : Int32 // -1 表示全天
  minute : Int32
  repeat : Repeat
}

///|
fn q_startswith(cs : Array[Char], pos : Int32, lit : String) -> Bool {
  let lc = lit.to_array()
  if pos + lc.length() > cs.length() {
    return false
  }
  let mut i = 0
  while i < lc.length() {
    if cs[pos + i] != lc[i] {
      return false
    }
    i += 1
  }
  true
}

///|
fn q_slice(cs : Array[Char], start : Int32, end : Int32) -> Array[Char] {
  let out : Array[Char] = []
  let mut i = start
  while i < end && i < cs.length() {
    out.push(cs[i])
    i += 1
  }
  out
}

///|
/// 取从 pos 开始的最多 max_len 位十进制数字，返回 (值, 数字位数)。
fn q_digits(cs : Array[Char], pos : Int32, max_len : Int32) -> (Int32, Int32)? {
  let mut i = pos
  let mut acc = 0
  let mut cnt = 0
  while i < cs.length() && cnt < max_len && is_digit(cs[i]) {
    acc = acc * 10 + (cs[i].to_int() - '0'.to_int())
    i += 1
    cnt += 1
  }
  if cnt == 0 {
    return None
  }
  Some((acc, cnt))
}

///|
fn q_cn_digit(c : Char) -> Int32? {
  match c {
    '零' | '〇' => Some(0)
    '一' | '壹' => Some(1)
    '二' | '两' | '贰' => Some(2)
    '三' | '叁' => Some(3)
    '四' | '肆' => Some(4)
    '五' | '伍' => Some(5)
    '六' | '陆' => Some(6)
    '七' | '柒' => Some(7)
    '八' | '捌' => Some(8)
    '九' | '玖' => Some(9)
    _ => None
  }
}

///|
/// 解析 0..99 的中文数字，返回 (值, 消耗的字符数)。
/// 支持「三」「十」「十五」「二十」「二十三」及大写数字。
fn q_cn_number(cs : Array[Char], pos : Int32) -> (Int32, Int32)? {
  let n = cs.length()
  if pos >= n {
    return None
  }
  let c = cs[pos]
  if c == '十' || c == '拾' {
    if pos + 1 < n {
      match q_cn_digit(cs[pos + 1]) {
        Some(d) => return Some((10 + d, 2))
        None => ()
      }
    }
    return Some((10, 1))
  }
  match q_cn_digit(c) {
    Some(d) =>
      if pos + 1 < n && (cs[pos + 1] == '十' || cs[pos + 1] == '拾') {
        if pos + 2 < n {
          match q_cn_digit(cs[pos + 2]) {
            Some(d2) => return Some((d * 10 + d2, 3))
            None => ()
          }
        }
        return Some((d * 10, 2))
      } else {
        Some((d, 1))
      }
    None => None
  }
}

///|
/// 解析数字：优先阿拉伯数字，其次中文数字；返回 (值, 消耗的字符数)。
fn q_number(cs : Array[Char], pos : Int32, max_len : Int32) -> (Int32, Int32)? {
  match q_digits(cs, pos, max_len) {
    Some(d) => Some(d)
    None => q_cn_number(cs, pos)
  }
}

///|
fn q_weekday_of(c : Char) -> Int32? {
  match c {
    '一' => Some(1)
    '二' => Some(2)
    '三' => Some(3)
    '四' => Some(4)
    '五' => Some(5)
    '六' => Some(6)
    '日' => Some(0)
    '天' => Some(0)
    _ => None
  }
}

///|
fn q_next_weekday(base : Date, wd : Int32) -> Date {
  base.add_days((wd - base.weekday() + 7) % 7)
}

///|
/// 解析重复前缀，返回 (重复类型, 锚定日期, 消耗的字符数)。
fn q_parse_repeat(cs : Array[Char], today : Date) -> (Repeat, Date, Int32)? {
  let n = cs.length()
  // 每天 / 每日
  if q_startswith(cs, 0, "每天") || q_startswith(cs, 0, "每日") {
    return Some((Daily, today, 2))
  }
  // 每周X / 每周
  if q_startswith(cs, 0, "每周") {
    if n >= 3 {
      match q_weekday_of(cs[2]) {
        Some(wd) => return Some((Weekly, q_next_weekday(today, wd), 3))
        None => ()
      }
    }
    return Some((Weekly, today, 2))
  }
  // 每月N号 / 每月N日
  if q_startswith(cs, 0, "每月") {
    match q_number(cs, 2, 2) {
      Some(dg) =>
        if dg.0 >= 1 &&
          dg.0 <= 31 &&
          2 + dg.1 < n &&
          (cs[2 + dg.1] == '号' || cs[2 + dg.1] == '日') {
          let d = dg.0
          let mut yy = today.year
          let mut mm = today.month
          let mut k = 0
          while k < 48 {
            if d <= days_in_month(yy, mm) {
              let cand = { year: yy, month: mm, day: d, }
              if cand.to_days() >= today.to_days() {
                return Some((Monthly, cand, 2 + dg.1 + 1))
              }
            }
            mm += 1
            if mm > 12 {
              mm = 1
              yy += 1
            }
            k += 1
          }
        }
      None => ()
    }
  }
  // 每年N月N日
  if q_startswith(cs, 0, "每年") {
    match q_number(cs, 2, 2) {
      Some(mg) =>
        if mg.0 >= 1 && mg.0 <= 12 && 2 + mg.1 < n && cs[2 + mg.1] == '月' {
          let mpos = 2 + mg.1 + 1
          match q_number(cs, mpos, 2) {
            Some(dg) =>
              if dg.0 >= 1 && dg.0 <= 31 {
                let mut used = mpos + dg.1
                if used < n && (cs[used] == '日' || cs[used] == '号') {
                  used += 1
                }
                let mut y = today.year
                let mut k = 0
                while k < 8 {
                  if dg.0 <= days_in_month(y, mg.0) {
                    let cand = { year: y, month: mg.0, day: dg.0, }
                    if cand.to_days() >= today.to_days() {
                      return Some((Yearly, cand, used))
                    }
                  }
                  y += 1
                  k += 1
                }
              }
            None => ()
          }
        }
      None => ()
    }
  }
  None
}

///|
fn q_concat(a : Array[Char], b : Array[Char]) -> Array[Char] {
  let out : Array[Char] = []
  for c in a {
    out.push(c)
  }
  for c in b {
    out.push(c)
  }
  out
}

///|
/// 解析日期前缀，返回 (日期, 消耗字符数, 强制时段 0=无 1=早上 3=晚上)。
fn q_parse_date(cs : Array[Char], today : Date) -> (Date, Int32, Int32)? {
  let n = cs.length()
  // 相对日
  if q_startswith(cs, 0, "大后天") {
    return Some((today.add_days(3), 3, 0))
  }
  if q_startswith(cs, 0, "后天") {
    return Some((today.add_days(2), 2, 0))
  }
  if q_startswith(cs, 0, "明天") {
    return Some((today.add_days(1), 2, 0))
  }
  if q_startswith(cs, 0, "今天") {
    return Some((today, 2, 0))
  }
  // 今晚 / 明晚 / 今早 / 明早
  if q_startswith(cs, 0, "今晚") {
    return Some((today, 2, 3))
  }
  if q_startswith(cs, 0, "明晚") {
    return Some((today.add_days(1), 2, 3))
  }
  if q_startswith(cs, 0, "今早") {
    return Some((today, 2, 1))
  }
  if q_startswith(cs, 0, "明早") {
    return Some((today.add_days(1), 2, 1))
  }
  // YYYY-MM-DD
  match q_digits(cs, 0, 4) {
    Some(yg) =>
      if yg.1 == 4 && yg.0 >= 1 && yg.0 <= 9999 && 4 < n && cs[4] == '-' {
        match q_digits(cs, 5, 2) {
          Some(mg) =>
            if 5 + mg.1 < n && cs[5 + mg.1] == '-' {
              match q_digits(cs, 5 + mg.1 + 1, 2) {
                Some(dgd) => {
                  let used = 5 + mg.1 + 1 + dgd.1
                  let d = { year: yg.0, month: mg.0, day: dgd.0, }
                  if used == n || cs[used] == ' ' || cs[used] == '\t' {
                    if d.is_valid() {
                      return Some((d, used, 0))
                    }
                  }
                }
                None => ()
              }
            }
          None => ()
        }
      }
    None => ()
  }
  // N月N日[号]
  match q_number(cs, 0, 2) {
    Some(mg) =>
      if mg.0 >= 1 && mg.0 <= 12 && mg.1 < n && cs[mg.1] == '月' {
        let dpos = mg.1 + 1
        match q_number(cs, dpos, 2) {
          Some(dg) =>
            if dg.0 >= 1 && dg.0 <= 31 {
              let mut used = dpos + dg.1
              if used < n && (cs[used] == '日' || cs[used] == '号') {
                used += 1
              }
              let mut y = today.year
              let mut k = 0
              while k < 8 {
                if dg.0 <= days_in_month(y, mg.0) {
                  let cand = { year: y, month: mg.0, day: dg.0, }
                  if cand.to_days() >= today.to_days() {
                    return Some((cand, used, 0))
                  }
                }
                y += 1
                k += 1
              }
            }
          None => ()
        }
      }
    None => ()
  }
  // 周X / 星期X / 礼拜X / 本周X / 这周X / 下周X / 下下周X
  let wd_words : Array[String] = [
    "下下周", "下周", "本周", "这周", "星期", "礼拜", "周",
  ]
  let mut wi = 0
  while wi < wd_words.length() {
    let w = wd_words[wi]
    if q_startswith(cs, 0, w) {
      let wl = w.to_array().length()
      if wl < n {
        match q_weekday_of(cs[wl]) {
          Some(wd) => {
            if w == "下周" || w == "下下周" {
              let week_start = today.to_days() - (today.weekday() + 6) % 7
              let idx = if wd == 0 { 6 } else { wd - 1 }
              let off = if w == "下周" { 7 } else { 14 }
              return Some((from_days(week_start + off + idx), wl + 1, 0))
            }
            return Some((q_next_weekday(today, wd), wl + 1, 0))
          }
          None => ()
        }
      }
    }
    wi += 1
  }
  None
}

///|
/// 识别时段词，返回 (时段类型 1=早/2=午/3=晚, 消耗字符数)。
fn q_period_at(cs : Array[Char], pos : Int32) -> (Int32, Int32)? {
  let words : Array[(String, Int32)] = [
    ("凌晨", 1),
    ("早上", 1),
    ("早晨", 1),
    ("上午", 1),
    ("中午", 2),
    ("下午", 3),
    ("傍晚", 3),
    ("晚上", 3),
    ("夜里", 3),
  ]
  for w in words {
    if q_startswith(cs, pos, w.0) {
      return Some((w.1, w.0.to_array().length()))
    }
  }
  None
}

///|
fn q_skip_spaces(cs : Array[Char], pos : Int32) -> Int32 {
  let mut i = pos
  while i < cs.length() && (cs[i] == ' ' || cs[i] == '\t') {
    i += 1
  }
  i
}

///|
/// 在 pos 处尝试匹配时间，返回 (原始小时, 分钟, 时段类型, 消耗字符数)。
fn q_try_time(cs : Array[Char], pos : Int32) -> (Int32, Int32, Int32, Int32)? {
  let n = cs.length()
  let mut i = pos
  let mut kind = 0
  match q_period_at(cs, i) {
    Some(pk) => {
      kind = pk.0
      i += pk.1
    }
    None => ()
  }
  i = q_skip_spaces(cs, i)
  let hg = match q_number(cs, i, 2) {
    Some(x) => x
    None => return None
  }
  i += hg.1
  if i >= n {
    return None
  }
  let sep = cs[i]
  if sep != '点' && sep != ':' && sep != '：' {
    return None
  }
  i += 1
  i = q_skip_spaces(cs, i)
  let mut mi = 0
  if i < n && cs[i] == '半' {
    mi = 30
    i += 1
  } else {
    match q_number(cs, i, 2) {
      Some(x) => {
        mi = x.0
        i += x.1
      }
      None => ()
    }
  }
  if i < n && cs[i] == '分' {
    i += 1
  }
  if hg.0 > 24 || mi > 59 {
    return None
  }
  Some((hg.0, mi, kind, i - pos))
}

///|
fn q_apply_period(h : Int32, kind : Int32) -> Int32 {
  match kind {
    1 => if h == 12 { 0 } else { h }
    2 => if h < 11 { h + 12 } else { h }
    3 => if h < 12 { h + 12 } else { h }
    _ => h
  }
}

///|
fn q_is_edge_punct(c : Char) -> Bool {
  c == ',' ||
  c == '，' ||
  c == '、' ||
  c == ':' ||
  c == '：' ||
  c == '-' ||
  c == '—' ||
  c == ';' ||
  c == '；' ||
  c == '.' ||
  c == '。' ||
  c == '!'
}

///|
fn q_clean_title(cs : Array[Char]) -> String {
  let n = cs.length()
  // 去除首尾空白
  let mut a = 0
  while a < n && (cs[a] == ' ' || cs[a] == '\t') {
    a += 1
  }
  let mut b = n
  while b > a && (cs[b - 1] == ' ' || cs[b - 1] == '\t') {
    b -= 1
  }
  // 去除首尾标点
  while a < b && q_is_edge_punct(cs[a]) {
    a += 1
  }
  while b > a && q_is_edge_punct(cs[b - 1]) {
    b -= 1
  }
  let sb = StringBuilder()
  let mut i = a
  let mut last_space = false
  while i < b {
    let c = cs[i]
    if c == ' ' || c == '\t' {
      if !last_space && sb.to_string() != "" {
        sb.write(' ')
      }
      last_space = true
    } else {
      sb.write(c)
      last_space = false
    }
    i += 1
  }
  trim_ascii(sb.to_string())
}

///|
/// 解析一句中文日程描述。
pub fn parse_quick_add(text : String, today : Date) -> QuickEvent {
  let t = trim_ascii(text)
  let mut cs = t.to_array()
  let mut repeat = Once
  let mut date = today
  let mut forced = 0
  let n0 = cs.length()
  match q_parse_repeat(cs, today) {
    Some(r) => {
      repeat = r.0
      date = r.1
      cs = q_slice(cs, r.2, n0)
    }
    None => ()
  }
  if repeat == Once {
    let n1 = cs.length()
    match q_parse_date(cs, today) {
      Some(d) => {
        date = d.0
        forced = d.2
        cs = q_slice(cs, d.1, n1)
      }
      None => ()
    }
  }
  // 在剩余文本里找时间
  let n2 = cs.length()
  let mut hour = -1
  let mut minute = 0
  let mut hit = -1
  let mut hit_len = 0
  let mut raw_h = 0
  let mut raw_m = 0
  let mut raw_kind = 0
  let mut i = 0
  while i < n2 {
    let prev_ok = if i == 0 {
      true
    } else {
      let p = cs[i - 1]
      !(is_digit(p) ||
      (p >= 'a' && p <= 'z') ||
      (p >= 'A' && p <= 'Z') ||
      (p >= '0' && p <= '9'))
    }
    if prev_ok {
      match q_try_time(cs, i) {
        Some(r) => {
          raw_h = r.0
          raw_m = r.1
          raw_kind = r.2
          hit_len = r.3
          hit = i
          break
        }
        None => ()
      }
    }
    i += 1
  }
  if hit >= 0 {
    let kind = if raw_kind != 0 { raw_kind } else { forced }
    let mut h = raw_h
    if h == 24 {
      h = 0
    }
    hour = q_apply_period(h, kind)
    minute = raw_m
    cs = q_concat(q_slice(cs, 0, hit), q_slice(cs, hit + hit_len, n2))
  }
  let raw_title = q_clean_title(cs)
  let title = if raw_title == "" { "新日程" } else { raw_title }
  { title, date, hour, minute, repeat, }
}

///|
/// 把解析结果转成 RRULE（「每周一」「每月 15 号」「每年 10 月 1 日」都锚定在起始日上）。
pub fn QuickEvent::to_rrule(self : QuickEvent) -> Rrule? {
  match self.repeat {
    Once => None
    Daily =>
      Some({
        freq: Daily,
        interval: 1,
        count: 0,
        until: None,
        byday: [],
        bymonthday: [],
      })
    Weekly =>
      Some({
        freq: Weekly,
        interval: 1,
        count: 0,
        until: None,
        byday: [self.date.weekday()],
        bymonthday: [],
      })
    Monthly =>
      Some({
        freq: Monthly,
        interval: 1,
        count: 0,
        until: None,
        byday: [],
        bymonthday: [self.date.day],
      })
    Yearly =>
      Some({
        freq: Yearly,
        interval: 1,
        count: 0,
        until: None,
        byday: [],
        bymonthday: [],
      })
  }
}

///|
/// 转成可导出的日程事件（定时日程默认 1 小时；全天日程默认次日结束由 to_ics 处理）。
pub fn QuickEvent::to_event(self : QuickEvent) -> Event {
  let start : Time = {
    date: self.date,
    hour: self.hour,
    minute: if self.hour < 0 {
      0
    } else {
      self.minute
    },
    second: 0,
    utc: false,
  }
  {
    uid: "",
    summary: self.title,
    description: "",
    location: "",
    start,
    end: Some(add_minutes_to_time(start, 60)),
    rrule: self.to_rrule(),
    alarm_minutes: -1,
  }
}

///|
/// 一句话生成一份单事件 .ics 文本。
pub fn quick_to_ics(text : String, today : Date) -> String {
  let qe = parse_quick_add(text, today)
  let cal : Calendar = {
    prodid: "-//X-DGL//quickcal//CN",
    events: [qe.to_event()],
  }
  cal.to_ics()
}
