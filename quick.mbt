// 中文口语日程解析：把「明天下午3点 开会」「每周一 9:00 健身」变成结构化日程。
// 语法（从左到右，可省略）：
//   [重复前缀] [日期前缀] 标题（时间可出现在标题任意位置）
//   重复前缀：每天/每日、每周X、每周、每月N号、每月第N个周X、每月最后一个周X、每年N月N日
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
  interval : Int32 // 每 N 天/周/月/年 的步长，默认 1
  duration_minutes : Int32 // 0 表示未指定（定时日程默认 60 分钟）
  alarm_minutes : Int32 // -1 表示无提醒
  monthly_ord : Int32 // 0 表示无；否则「每月第 ord 个周 X」的序号（±1..±5）
  monthly_weekday : Int32 // 0..6，仅当 monthly_ord != 0 有效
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
/// 匹配「周X / 星期X / 礼拜X」，返回 (星期编号, 消耗字符数)。
fn q_try_weekday(cs : Array[Char], pos : Int32) -> (Int32, Int32)? {
  let n = cs.length()
  let prefixes : Array[String] = ["星期", "礼拜", "周"]
  for pre in prefixes {
    if q_startswith(cs, pos, pre) {
      let pl = pre.to_array().length()
      if pos + pl < n {
        match q_weekday_of(cs[pos + pl]) {
          Some(wd) => return Some((wd, pl + 1))
          None => ()
        }
      }
    }
  }
  None
}

///|
/// 解析「每 N 天 / 每 N 周[周X] / 每 N 个月[N号] / 每 N 年[N月N日]」，返回
/// (重复类型, 锚定日期, 消耗字符数, 间隔)。前缀「每隔」同义。
fn q_parse_every_n(
  cs : Array[Char],
  today : Date,
) -> (Repeat, Date, Int32, Int32)? {
  let n = cs.length()
  let mut p = 0
  if q_startswith(cs, 0, "每隔") {
    p = 2
  } else if q_startswith(cs, 0, "每") {
    p = 1
  } else {
    return None
  }
  let ng = match q_number(cs, p, 2) {
    Some(x) => x
    None => return None
  }
  if ng.0 < 1 || ng.0 > 99 {
    return None
  }
  let iv = ng.0
  p += ng.1
  if p < n && cs[p] == '个' {
    p += 1
  }
  if p >= n {
    return None
  }
  let unit = cs[p]
  if unit == '天' || unit == '日' {
    return Some((Daily, today, p + 1, iv))
  }
  if unit == '周' {
    let mut used = p + 1
    let mut anchor = today
    let sp = q_skip_spaces(cs, used)
    match q_try_weekday(cs, sp) {
      Some(w) => {
        anchor = q_next_weekday(today, w.0)
        used = sp + w.1
      }
      None => ()
    }
    return Some((Weekly, anchor, used, iv))
  }
  if unit == '月' {
    let used = p + 1
    let sp = q_skip_spaces(cs, used)
    match q_number(cs, sp, 2) {
      Some(dg) =>
        if dg.0 >= 1 &&
          dg.0 <= 31 &&
          sp + dg.1 < n &&
          (cs[sp + dg.1] == '号' || cs[sp + dg.1] == '日') {
          let d = dg.0
          let mut yy = today.year
          let mut mm = today.month
          let mut k = 0
          while k < 48 {
            if d <= days_in_month(yy, mm) {
              let cand = { year: yy, month: mm, day: d, }
              if cand.to_days() >= today.to_days() {
                return Some((Monthly, cand, sp + dg.1 + 1, iv))
              }
            }
            mm += 1
            if mm > 12 {
              mm = 1
              yy += 1
            }
            k += 1
          }
          return None
        }
      None => ()
    }
    return Some((Monthly, today, used, iv))
  }
  if unit == '年' {
    let used = p + 1
    let sp = q_skip_spaces(cs, used)
    match q_number(cs, sp, 2) {
      Some(mg) =>
        if mg.0 >= 1 && mg.0 <= 12 && sp + mg.1 < n && cs[sp + mg.1] == '月' {
          let mpos = sp + mg.1 + 1
          match q_number(cs, mpos, 2) {
            Some(dg) =>
              if dg.0 >= 1 && dg.0 <= 31 {
                let mut used2 = mpos + dg.1
                if used2 < n && (cs[used2] == '日' || cs[used2] == '号') {
                  used2 += 1
                }
                let mut y = today.year
                let mut k = 0
                while k < 8 {
                  if dg.0 <= days_in_month(y, mg.0) {
                    let cand = { year: y, month: mg.0, day: dg.0, }
                    if cand.to_days() >= today.to_days() {
                      return Some((Yearly, cand, used2, iv))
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
    return Some((Yearly, today, used, iv))
  }
  None
}

///|
/// 尝试解析「每月第 N 个周 X / 每月最后一个周 X / 每 N 个月第 N 个周 X」前缀，
/// 返回 (锚定日期, 消耗字符数, 间隔, 序号, 星期)。锚定日期取今天或之后第一次符合条件的那天。
fn q_try_monthly_nth(
  cs : Array[Char],
  today : Date,
) -> (Date, Int32, Int32, Int32, Int32)? {
  let n = cs.length()
  let mut p = 0
  let mut iv = 1
  if q_startswith(cs, 0, "每月") {
    p = 2
  } else if q_startswith(cs, 0, "每隔") || q_startswith(cs, 0, "每") {
    let start = if q_startswith(cs, 0, "每隔") { 2 } else { 1 }
    let ng = match q_number(cs, start, 2) {
      Some(x) => x
      None => return None
    }
    let mut q = start + ng.1
    if q < n && cs[q] == '个' {
      q += 1
    }
    if q >= n || cs[q] != '月' || ng.0 < 1 || ng.0 > 99 {
      return None
    }
    iv = ng.0
    p = q + 1
  } else {
    return None
  }
  let mut sp = q_skip_spaces(cs, p)
  if sp >= n {
    return None
  }
  let mut ord = 0
  if cs[sp] == '第' {
    match q_number(cs, sp + 1, 2) {
      Some(ng) =>
        if ng.0 >= 1 && ng.0 <= 5 {
          ord = ng.0
          sp = sp + 1 + ng.1
        } else {
          return None
        }
      None => return None
    }
  } else if q_startswith(cs, sp, "最后") {
    ord = -1
    sp += 2
    if sp < n && (cs[sp] == '一' || cs[sp] == '1') {
      sp += 1
    }
  } else {
    return None
  }
  if sp < n && cs[sp] == '个' {
    sp += 1
  }
  let wd = match q_try_weekday(cs, sp) {
    Some(x) => x
    None => return None
  }
  let used = sp + wd.1
  // 锚定：今天或之后第一次出现「当月第 ord 个星期 wd」的日期
  let mut yy = today.year
  let mut mm = today.month
  let mut k = 0
  while k < 120 {
    match month_nth_weekday(yy, mm, wd.0, ord) {
      Some(day) => {
        let cand : Date = { year: yy, month: mm, day, }
        if cand.to_days() >= today.to_days() {
          return Some((cand, used, iv, ord, wd.0))
        }
      }
      None => ()
    }
    mm += 1
    if mm > 12 {
      mm = 1
      yy += 1
    }
    k += 1
  }
  None
}

///|
/// 解析重复前缀，返回 (重复类型, 锚定日期, 消耗的字符数, 间隔)。
fn q_parse_repeat(
  cs : Array[Char],
  today : Date,
) -> (Repeat, Date, Int32, Int32)? {
  match q_parse_every_n(cs, today) {
    Some(r) => return Some(r)
    None => ()
  }
  let n = cs.length()
  // 每天 / 每日
  if q_startswith(cs, 0, "每天") || q_startswith(cs, 0, "每日") {
    return Some((Daily, today, 2, 1))
  }
  // 每周X / 每周
  if q_startswith(cs, 0, "每周") {
    if n >= 3 {
      match q_weekday_of(cs[2]) {
        Some(wd) => return Some((Weekly, q_next_weekday(today, wd), 3, 1))
        None => ()
      }
    }
    return Some((Weekly, today, 2, 1))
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
                return Some((Monthly, cand, 2 + dg.1 + 1, 1))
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
                      return Some((Yearly, cand, used, 1))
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
/// 节日别名首字集合的快速过滤（非这些字开头不可能匹配节日，避免为每一句构造字符串）。
fn q_is_festival_first(c : Char) -> Bool {
  match c {
    '元'
    | '情'
    | '三'
    | '妇'
    | '植'
    | '愚'
    | '五'
    | '劳'
    | '青'
    | '六'
    | '儿'
    | '建'
    | '七'
    | '军'
    | '八'
    | '教'
    | '国'
    | '平'
    | '圣'
    | '春'
    | '过'
    | '大'
    | '龙'
    | '端'
    | '中'
    | '重'
    | '腊'
    | '小'
    | '年'
    | '除' => true
    _ => false
  }
}

///|
/// 尝试把句首的节日名（含别名）解析为「今天或之后下一次该节日」的公历日期。
fn q_try_festival(cs : Array[Char], today : Date) -> (Date, Int32)? {
  if cs.length() == 0 || !q_is_festival_first(cs[0]) {
    return None
  }
  let sb = StringBuilder()
  for c in cs {
    sb.write(c)
  }
  match match_festival_prefix(sb.to_string()) {
    Some(r) =>
      match festival_next(r.0, today) {
        Some(d) => Some((d, r.1))
        None => None
      }
    None => None
  }
}

///|
/// 解析日期前缀，返回 (日期, 消耗字符数, 强制时段 0=无 1=早上 3=晚上)。
fn q_parse_date(cs : Array[Char], today : Date) -> (Date, Int32, Int32)? {
  let n = cs.length()
  // 节日（阳历 / 阴历，含别名），取下一次出现
  match q_try_festival(cs, today) {
    Some(r) => return Some((r.0, r.1, 0))
    None => ()
  }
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
  // 月底 / 本月底 / 下个月底
  if q_startswith(cs, 0, "本月底") {
    return Some(
      (
        {
          year: today.year,
          month: today.month,
          day: days_in_month(today.year, today.month),
        },
        3,
        0,
      ),
    )
  }
  if q_startswith(cs, 0, "月底") {
    return Some(
      (
        {
          year: today.year,
          month: today.month,
          day: days_in_month(today.year, today.month),
        },
        2,
        0,
      ),
    )
  }
  if q_startswith(cs, 0, "下个月底") {
    let mut yy = today.year
    let mut mm = today.month + 1
    if mm > 12 {
      mm = 1
      yy += 1
    }
    return Some(({ year: yy, month: mm, day: days_in_month(yy, mm), }, 4, 0))
  }
  // 下个月N号 / 下个月N日
  if q_startswith(cs, 0, "下个月") {
    match q_number(cs, 3, 2) {
      Some(dg) =>
        if dg.0 >= 1 &&
          dg.0 <= 31 &&
          3 + dg.1 < n &&
          (cs[3 + dg.1] == '号' || cs[3 + dg.1] == '日') {
          let d = dg.0
          let mut yy = today.year
          let mut mm = today.month + 1
          if mm > 12 {
            mm = 1
            yy += 1
          }
          let mut k = 0
          while k < 48 {
            if d <= days_in_month(yy, mm) {
              return Some(({ year: yy, month: mm, day: d, }, 3 + dg.1 + 1, 0))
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
  // N天后 / N周后 / N个月后 / N年后
  match q_number(cs, 0, 2) {
    Some(ng) =>
      if ng.0 >= 1 && ng.0 <= 99 {
        let p = ng.1
        if p + 1 < n && (cs[p] == '天' || cs[p] == '日') && cs[p + 1] == '后' {
          return Some((today.add_days(ng.0), p + 2, 0))
        }
        if p + 1 < n && cs[p] == '周' && cs[p + 1] == '后' {
          return Some((today.add_days(ng.0 * 7), p + 2, 0))
        }
        if p + 2 < n &&
          cs[p] == '个' &&
          cs[p + 1] == '月' &&
          cs[p + 2] == '后' {
          return Some((q_add_months(today, ng.0), p + 3, 0))
        }
        if p + 1 < n && cs[p] == '月' && cs[p + 1] == '后' {
          return Some((q_add_months(today, ng.0), p + 2, 0))
        }
        if p + 1 < n && cs[p] == '年' && cs[p + 1] == '后' {
          return Some((q_add_months(today, ng.0 * 12), p + 2, 0))
        }
      }
    None => ()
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
/// 日期加 n 个月；目标月没有该日时收敛到月末（1 月 31 日 + 1 个月 → 2 月 28/29 日）。
fn q_add_months(d : Date, n : Int32) -> Date {
  let total = d.year * 12 + (d.month - 1) + n
  let y = total / 12
  let m = total % 12 + 1
  let dim = days_in_month(y, m)
  let day = if d.day > dim { dim } else { d.day }
  { year: y, month: m, day, }
}

///|
/// 解析时长表达式（「2小时」「1个半小时」「40分钟」「半小时」），
/// 返回 (分钟数, 消耗的字符数)。allow_days 为真时接受「N天」（用于提前提醒）。
fn q_try_duration(
  cs : Array[Char],
  pos : Int32,
  allow_days : Bool,
) -> (Int32, Int32)? {
  let n = cs.length()
  // 半小时
  if q_startswith(cs, pos, "半小时") {
    return Some((30, 3))
  }
  let ng = match q_number(cs, pos, 3) {
    Some(x) => x
    None => return None
  }
  if ng.0 < 1 {
    return None
  }
  let mut i = pos + ng.1
  if i < n && cs[i] == '个' {
    i += 1
  }
  if i >= n {
    return None
  }
  // N个半小时
  if q_startswith(cs, i, "半小时") {
    return Some((ng.0 * 60 + 30, i + 3 - pos))
  }
  // N小时 / N个小时 / N钟头 (+ M分/分钟)
  if q_startswith(cs, i, "小时") || q_startswith(cs, i, "钟头") {
    let mut mins = ng.0 * 60
    let mut j = i + 2
    match q_number(cs, j, 2) {
      Some(mg) =>
        if mg.0 > 0 && mg.0 < 60 {
          let mut k = j + mg.1
          if k < n && cs[k] == '分' {
            mins += mg.0
            k += 1
            if k < n && cs[k] == '钟' {
              k += 1
            }
            j = k
          }
        }
      None => ()
    }
    return Some((mins, j - pos))
  }
  if q_startswith(cs, i, "分钟") {
    return Some((ng.0, i + 2 - pos))
  }
  if cs[i] == '分' {
    return Some((ng.0, i + 1 - pos))
  }
  if allow_days && (cs[i] == '天' || cs[i] == '日') {
    return Some((ng.0 * 1440, i + 1 - pos))
  }
  None
}

///|
/// 解析「提前N分钟/小时/天/半小时[提醒]」，返回 (提前的分钟数, 消耗字符数)。
fn q_try_alarm(cs : Array[Char], pos : Int32) -> (Int32, Int32)? {
  if !q_startswith(cs, pos, "提前") {
    return None
  }
  let base = pos + 2
  let d = match q_try_duration(cs, base, true) {
    Some(x) => x
    None => return None
  }
  let mut j = base + d.1
  if q_startswith(cs, j, "提醒") {
    j += 2
  }
  Some((d.0, j - pos))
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
  let mut interval = 1
  let mut monthly_ord = 0
  let mut monthly_wd = 0
  let n0 = cs.length()
  match q_try_monthly_nth(cs, today) {
    Some(r) => {
      repeat = Monthly
      date = r.0
      interval = r.2
      monthly_ord = r.3
      monthly_wd = r.4
      cs = q_slice(cs, r.1, n0)
    }
    None =>
      match q_parse_repeat(cs, today) {
        Some(r) => {
          repeat = r.0
          date = r.1
          interval = r.3
          cs = q_slice(cs, r.2, n0)
        }
        None => ()
      }
  }
  // 提前N分钟/小时/天[提醒]（可出现在句首或句尾）
  let mut alarm_minutes = -1
  let na = cs.length()
  let mut ai = 0
  while ai < na {
    match q_try_alarm(cs, ai) {
      Some(r) => {
        alarm_minutes = r.0
        cs = q_concat(q_slice(cs, 0, ai), q_slice(cs, ai + r.1, na))
        let lead = q_skip_spaces(cs, 0)
        if lead > 0 {
          cs = q_slice(cs, lead, cs.length())
        }
        break
      }
      None => ai += 1
    }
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
  let mut duration_minutes = 0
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
    // 时间区间：3点到5点 / 9:00-10:30 / 下午3点到晚上8点
    let mut total_len = hit_len
    let p = q_skip_spaces(cs, hit + hit_len)
    if p < n2 &&
      (
        cs[p] == '到' ||
        cs[p] == '至' ||
        cs[p] == '-' ||
        cs[p] == '~' ||
        cs[p] == '～' ||
        cs[p] == '—' ||
        cs[p] == '－'
      ) {
      let q = q_skip_spaces(cs, p + 1)
      match q_try_time(cs, q) {
        Some(r2) => {
          let mut eh = r2.0
          if eh == 24 {
            eh = 0
          }
          let start_min = hour * 60 + minute
          let end_h = if r2.2 != 0 {
            q_apply_period(eh, r2.2)
          } else if kind != 0 {
            // 后半段没写时段（如「下午3点到5点」）时沿用前半段时段；
            // 若沿用后仍不晚于开始时间（如「晚上11点到1点」），按次日原小时算
            let guess = q_apply_period(eh, kind)
            if guess * 60 + r2.1 > start_min {
              guess
            } else {
              eh
            }
          } else {
            eh
          }
          let mut end_min = end_h * 60 + r2.1
          if end_min <= start_min {
            end_min += 1440
          }
          duration_minutes = end_min - start_min
          total_len = q + r2.3 - hit
        }
        None => ()
      }
    }
    cs = q_concat(q_slice(cs, 0, hit), q_slice(cs, hit + total_len, n2))
  }
  // 时长：2小时 / 1个半小时 / 40分钟（未写区间时）
  if duration_minutes == 0 {
    let n4 = cs.length()
    let mut di = 0
    while di < n4 {
      let prev_ok = if di == 0 {
        true
      } else {
        let p = cs[di - 1]
        !(is_digit(p) || (p >= 'a' && p <= 'z') || (p >= 'A' && p <= 'Z'))
      }
      if prev_ok {
        match q_try_duration(cs, di, false) {
          Some(r) => {
            duration_minutes = r.0
            cs = q_concat(q_slice(cs, 0, di), q_slice(cs, di + r.1, n4))
            break
          }
          None => ()
        }
      }
      di += 1
    }
  }
  let raw_title = q_clean_title(cs)
  let title = if raw_title == "" { "新日程" } else { raw_title }
  {
    title,
    date,
    hour,
    minute,
    repeat,
    interval,
    duration_minutes,
    alarm_minutes,
    monthly_ord,
    monthly_weekday: monthly_wd,
  }
}

///|
/// 把解析结果转成 RRULE（「每周一」「每月 15 号」「每年 10 月 1 日」都锚定在起始日上）。
pub fn QuickEvent::to_rrule(self : QuickEvent) -> Rrule? {
  match self.repeat {
    Once => None
    Daily =>
      Some({
        freq: Daily,
        interval: self.interval,
        count: 0,
        until: None,
        bymonth: [],
        byday: [],
        byday_nth: [],
        bymonthday: [],
      })
    Weekly =>
      Some({
        freq: Weekly,
        interval: self.interval,
        count: 0,
        until: None,
        bymonth: [],
        byday: [self.date.weekday()],
        byday_nth: [],
        bymonthday: [],
      })
    Monthly =>
      if self.monthly_ord != 0 {
        Some({
          freq: Monthly,
          interval: self.interval,
          count: 0,
          until: None,
          bymonth: [],
          byday: [],
          byday_nth: [(self.monthly_ord, self.monthly_weekday)],
          bymonthday: [],
        })
      } else {
        Some({
          freq: Monthly,
          interval: self.interval,
          count: 0,
          until: None,
          bymonth: [],
          byday: [],
          byday_nth: [],
          bymonthday: [self.date.day],
        })
      }
    Yearly =>
      Some({
        freq: Yearly,
        interval: self.interval,
        count: 0,
        until: None,
        bymonth: [],
        byday: [],
        byday_nth: [],
        bymonthday: [],
      })
  }
}

///|
/// 转成可导出的日程事件（时长未指定时定时日程默认 1 小时；全天日程默认次日结束由 to_ics 处理）。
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
  let dur = if self.duration_minutes > 0 { self.duration_minutes } else { 60 }
  {
    uid: "",
    summary: self.title,
    description: "",
    location: "",
    start,
    end: Some(add_minutes_to_time(start, dur)),
    rrule: self.to_rrule(),
    exdates: [],
    alarm_minutes: self.alarm_minutes,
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
