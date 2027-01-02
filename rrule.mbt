// RFC 5545 RRULE：解析 + 发生日期展开。
// 支持 FREQ(DAILY/WEEKLY/MONTHLY/YEARLY)、INTERVAL、COUNT、UNTIL、BYMONTH、BYDAY、BYMONTHDAY。
// 约定：一周从周一开始（WKST=MO），星期编号 0=周日 … 6=周六，与 Date::weekday 一致。

///|
#derive(Eq)
pub enum Freq {
  Daily
  Weekly
  Monthly
  Yearly
}

///|
#derive(Eq)
pub struct Rrule {
  freq : Freq
  interval : Int32
  count : Int32
  until : Date?
  bymonth : Array[Int32] // BYMONTH：1..12，仅支持 YEARLY / MONTHLY
  byday : Array[Int32]
  byday_nth : Array[(Int32, Int32)] // BYDAY 带序号项：(序号 ±1..±5, 星期 0..6)
  bymonthday : Array[Int32]
}

///|
/// 解析单个 BYDAY 项："MO" -> (0, 1)；"2TU" -> (2, 2)；"-1FR" -> (-1, 5)。
fn parse_byday_item(raw : String) -> Result[(Int32, Int32), String] {
  let item = upper_ascii(trim_ascii(raw))
  let n = item.length()
  if n < 2 {
    return Err("不支持的 BYDAY 项: " + raw)
  }
  let wd = match weekday_from_code(item[n - 2:n].to_owned()) {
    Some(w) => w
    None => return Err("不支持的 BYDAY 项: " + raw)
  }
  if n == 2 {
    return Ok((0, wd))
  }
  let prefix = item[:n - 2].to_owned()
  match parse_int_opt(prefix) {
    Some(ord) if (ord >= 1 && ord <= 5) || (ord <= -1 && ord >= -5) =>
      Ok((ord, wd))
    _ => Err("BYDAY 序号必须在 ±1..±5 之间: " + raw)
  }
}

///|
/// 解析 RRULE 属性值（不含 "RRULE:" 前缀），如 "FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE"。
pub fn Rrule::parse(value : String) -> Result[Rrule, String] {
  let mut freq : Freq? = None
  let mut interval = 1
  let mut count = 0
  let mut until : Date? = None
  let bymonth : Array[Int32] = []
  let byday : Array[Int32] = []
  let byday_nth : Array[(Int32, Int32)] = []
  let bymonthday : Array[Int32] = []
  for raw_part in str_split(value, ';') {
    let part = trim_ascii(raw_part)
    if part == "" {
      continue
    }
    match split_once(upper_ascii(part), '=') {
      None => return Err("RRULE 片段缺少 '=': " + part)
      Some(kv) => {
        let key = trim_ascii(kv.0)
        let val = trim_ascii(kv.1)
        match key {
          "FREQ" =>
            match val {
              "DAILY" => freq = Some(Daily)
              "WEEKLY" => freq = Some(Weekly)
              "MONTHLY" => freq = Some(Monthly)
              "YEARLY" => freq = Some(Yearly)
              _ => return Err("不支持的 FREQ: " + val)
            }
          "INTERVAL" =>
            match parse_int_opt(val) {
              Some(n) if n >= 1 => interval = n
              _ => return Err("INTERVAL 必须为正整数: " + val)
            }
          "COUNT" =>
            match parse_int_opt(val) {
              Some(n) if n >= 1 => count = n
              _ => return Err("COUNT 必须为正整数: " + val)
            }
          "UNTIL" => {
            let ds = if val.length() > 8 { val[:8].to_owned() } else { val }
            match parse_basic_date(ds) {
              Some(d) => until = Some(d)
              None => return Err("UNTIL 日期非法: " + val)
            }
          }
          "BYDAY" =>
            for wd_raw in str_split(val, ',') {
              match parse_byday_item(wd_raw) {
                Ok(item) =>
                  if item.0 == 0 {
                    if !byday.contains(item.1) {
                      byday.push(item.1)
                    }
                  } else if !byday_nth.contains(item) {
                    byday_nth.push(item)
                  }
                Err(e) => return Err(e)
              }
            }
          "BYMONTH" =>
            for mo_raw in str_split(val, ',') {
              match parse_int_opt(trim_ascii(mo_raw)) {
                Some(m) if m >= 1 && m <= 12 =>
                  if !bymonth.contains(m) {
                    bymonth.push(m)
                  }
                _ => return Err("BYMONTH 非法: " + mo_raw)
              }
            }
          "BYMONTHDAY" =>
            for md_raw in str_split(val, ',') {
              match parse_int_opt(trim_ascii(md_raw)) {
                Some(d) if d >= 1 && d <= 31 =>
                  if !bymonthday.contains(d) {
                    bymonthday.push(d)
                  }
                _ => return Err("BYMONTHDAY 非法: " + md_raw)
              }
            }
          // 已知但未实现的扩展关键字，宽容忽略
          "WKST" => ()
          "BYSETPOS" | "BYHOUR" | "BYMINUTE" | "BYYEARDAY" | "BYWEEKNO" =>
            return Err("暂不支持 " + key)
          _ => ()
        }
      }
    }
  }
  match freq {
    None => Err("RRULE 缺少 FREQ")
    Some(f) => {
      if byday_nth.length() > 0 && f != Monthly && f != Yearly {
        return Err("BYDAY 带序号仅支持 FREQ=MONTHLY / YEARLY")
      }
      if bymonth.length() > 0 && f != Yearly && f != Monthly {
        return Err("BYMONTH 目前仅支持 FREQ=YEARLY / MONTHLY")
      }
      let rr : Rrule = {
        freq: f,
        interval,
        count,
        until,
        bymonth: sort_ints(bymonth),
        byday: sort_ints(byday),
        byday_nth,
        bymonthday: sort_ints(bymonthday),
      }
      Ok(rr)
    }
  }
}

///|
fn weekday_from_code(code : String) -> Int32? {
  match code {
    "SU" => Some(0)
    "MO" => Some(1)
    "TU" => Some(2)
    "WE" => Some(3)
    "TH" => Some(4)
    "FR" => Some(5)
    "SA" => Some(6)
    _ => None
  }
}

///|
fn weekday_code(w : Int32) -> String {
  match w {
    0 => "SU"
    1 => "MO"
    2 => "TU"
    3 => "WE"
    4 => "TH"
    5 => "FR"
    _ => "SA"
  }
}

///|
fn sort_ints(a : Array[Int32]) -> Array[Int32] {
  let out = a.copy()
  let mut i = 1
  while i < out.length() {
    let v = out[i]
    let mut j = i - 1
    while j >= 0 && out[j] > v {
      out[j + 1] = out[j]
      j -= 1
    }
    out[j + 1] = v
    i += 1
  }
  out
}

///|
/// 序列化为 RRULE 属性值（不含 "RRULE:"）。
pub fn Rrule::to_value(self : Rrule) -> String {
  let sb = StringBuilder()
  sb.write("FREQ=")
  sb.write(
    match self.freq {
      Daily => "DAILY"
      Weekly => "WEEKLY"
      Monthly => "MONTHLY"
      Yearly => "YEARLY"
    },
  )
  if self.interval != 1 {
    sb.write(";INTERVAL=")
    sb.write(self.interval.to_string())
  }
  if self.count > 0 {
    sb.write(";COUNT=")
    sb.write(self.count.to_string())
  }
  match self.until {
    Some(u) => {
      sb.write(";UNTIL=")
      sb.write(u.to_basic())
    }
    None => ()
  }
  if self.bymonth.length() > 0 {
    sb.write(";BYMONTH=")
    let mut first = true
    for mo in self.bymonth {
      if !first {
        sb.write(",")
      }
      first = false
      sb.write(mo.to_string())
    }
  }
  if self.byday.length() > 0 || self.byday_nth.length() > 0 {
    sb.write(";BYDAY=")
    let mut first = true
    for w in self.byday {
      if !first {
        sb.write(",")
      }
      first = false
      sb.write(weekday_code(w))
    }
    for item in self.byday_nth {
      if !first {
        sb.write(",")
      }
      first = false
      sb.write(item.0.to_string())
      sb.write(weekday_code(item.1))
    }
  }
  if self.bymonthday.length() > 0 {
    sb.write(";BYMONTHDAY=")
    let mut first = true
    for d in self.bymonthday {
      if !first {
        sb.write(",")
      }
      first = false
      sb.write(d.to_string())
    }
  }
  sb.to_string()
}

///|
/// 正数向上取整除法：a >= 0，b > 0。
fn ceil_div_pos(a : Int32, b : Int32) -> Int32 {
  (a + b - 1) / b
}

///|
/// 当月第 ord 个星期 wd 的日号（ord 正数=第几个，负数=倒数第几个）；
/// ord 为 0 或该月不存在此序号的星期几时返回 None。
fn month_nth_weekday(y : Int32, m : Int32, wd : Int32, ord : Int32) -> Int32? {
  if ord == 0 {
    return None
  }
  let dim = days_in_month(y, m)
  if ord > 0 {
    let first : Date = { year: y, month: m, day: 1, }
    let day = 1 + (wd - first.weekday() + 7) % 7 + (ord - 1) * 7
    if day <= dim {
      Some(day)
    } else {
      None
    }
  } else {
    let neg = -ord
    let last : Date = { year: y, month: m, day: dim, }
    let day = dim - (last.weekday() - wd + 7) % 7 - (neg - 1) * 7
    if day >= 1 {
      Some(day)
    } else {
      None
    }
  }
}

///|
/// 对当月候选日号升序去重。
fn sort_dedupe_ints(a : Array[Int32]) -> Array[Int32] {
  let sorted = sort_ints(a)
  let out : Array[Int32] = []
  for d in sorted {
    if out.length() == 0 || out[out.length() - 1] != d {
      out.push(d)
    }
  }
  out
}

///|
/// 计算某个月候选日号（升序去重）：BYMONTHDAY 优先、与 BYDAY 取交集；
/// 否则 BYDAY（普通星期 / 带序号星期）；都没有时取 start_day（若该月存在）。
fn month_candidates(
  y : Int32,
  m : Int32,
  start_day : Int32,
  bymonthday : Array[Int32],
  byday : Array[Int32],
  byday_nth : Array[(Int32, Int32)],
) -> Array[Int32] {
  let dim = days_in_month(y, m)
  let has_md = bymonthday.length() > 0
  let has_byday = byday.length() > 0
  let has_nth = byday_nth.length() > 0
  let raw : Array[Int32] = []
  if has_md {
    let mut i = 0
    while i < bymonthday.length() {
      let d = bymonthday[i]
      if d <= dim {
        let mut ok = true
        if has_byday || has_nth {
          let dt : Date = { year: y, month: m, day: d, }
          let dwd = dt.weekday()
          let mut hit = false
          if has_byday {
            let mut j = 0
            while j < byday.length() {
              if byday[j] == dwd {
                hit = true
              }
              j += 1
            }
          }
          if !hit && has_nth {
            let mut j = 0
            while j < byday_nth.length() {
              let item = byday_nth[j]
              match month_nth_weekday(y, m, item.1, item.0) {
                Some(nd) => if nd == d { hit = true }
                None => ()
              }
              j += 1
            }
          }
          ok = hit
        }
        if ok {
          raw.push(d)
        }
      }
      i += 1
    }
  } else if has_byday || has_nth {
    if has_byday {
      let mut d = 1
      while d <= dim {
        let dt : Date = { year: y, month: m, day: d, }
        if byday.contains(dt.weekday()) {
          raw.push(d)
        }
        d += 1
      }
    }
    if has_nth {
      let mut j = 0
      while j < byday_nth.length() {
        let item = byday_nth[j]
        match month_nth_weekday(y, m, item.1, item.0) {
          Some(nd) => raw.push(nd)
          None => ()
        }
        j += 1
      }
    }
  } else if start_day <= dim {
    raw.push(start_day)
  }
  sort_dedupe_ints(raw)
}

///|
/// 年内 BYDAY（没有 BYMONTH 的 YEARLY）：普通 BYDAY 取年内所有匹配星期；
/// 带序号 BYDAY 取年内第 N 个 / 倒数第 N 个星期几（超出该年范围则跳过）。
fn year_byday_dates(
  y : Int32,
  byday : Array[Int32],
  byday_nth : Array[(Int32, Int32)],
) -> Array[Date] {
  let jan1 : Date = { year: y, month: 1, day: 1, }
  let ydays = if is_leap(y) { 366 } else { 365 }
  let start_days = jan1.to_days()
  let raw : Array[Int32] = []
  let jan1_wd = jan1.weekday()
  if byday.length() > 0 {
    let mut d = 0
    while d < ydays {
      if byday.contains((jan1_wd + d) % 7) {
        raw.push(start_days + d)
      }
      d += 1
    }
  }
  let last_wd = (jan1_wd + ydays - 1) % 7
  let mut j = 0
  while j < byday_nth.length() {
    let item = byday_nth[j]
    let ord = item.0
    let wd = item.1
    if ord > 0 {
      let off = (wd - jan1_wd + 7) % 7 + (ord - 1) * 7
      if off < ydays {
        raw.push(start_days + off)
      }
    } else if ord < 0 {
      let neg = -ord
      let off = ydays - 1 - (last_wd - wd + 7) % 7 - (neg - 1) * 7
      if off >= 0 {
        raw.push(start_days + off)
      }
    }
    j += 1
  }
  let out : Array[Date] = []
  for dn in sort_dedupe_ints(raw) {
    out.push(from_days(dn))
  }
  out
}

///|
/// 按 RRULE 展开，返回 [from, to] 闭区间内的所有发生日期（升序、去重）。
/// 计数（COUNT）与截止（UNTIL）从 DTSTART 起算，早于 from 的发生也占计数。
///
/// 优化：查询窗口 [from, to] 远离 DTSTART 时，DAILY/WEEKLY/MONTHLY/YEARLY
/// 直接算出窗口起点对应的迭代序号，跳过窗口之前的候选（COUNT 仍按算术补齐），
/// 不再从 DTSTART 逐个推演到 from。
pub fn Rrule::expand(
  self : Rrule,
  start : Date,
  from : Date,
  to : Date,
) -> Array[Date] {
  let out : Array[Date] = []
  let start_days = start.to_days()
  let from_days = from.to_days()
  let to_days = to.to_days()
  if from_days > to_days {
    return out
  }
  let until_days = match self.until {
    Some(u) => u.to_days()
    None => 99999999
  }
  // 所有发生都必须 <= until；若 from 已越过 until，结果必为空
  if from_days > until_days {
    return out
  }
  let limit = if to_days < until_days { to_days } else { until_days }
  let mut emitted = 0
  let mut steps = 0
  match self.freq {
    Daily => {
      let iv = self.interval
      // 第一个日期 >= from 的迭代序号
      let k = if from_days > start_days {
        ceil_div_pos(from_days - start_days, iv)
      } else {
        0
      }
      // 被跳过的前 k 次发生（都 <= from 且未越过 limit）已消耗的计数
      emitted = k
      let mut cur = start_days + k * iv
      while steps < 400000 {
        steps += 1
        if cur > limit {
          break
        }
        if self.count > 0 && emitted >= self.count {
          break
        }
        emitted += 1
        if cur >= from_days {
          out.push(civil_from_days(cur))
        }
        cur += iv
      }
    }
    Weekly => {
      // 每天对应的"周一开头"序号：周一=0 … 周日=6
      let idxs : Array[Int32] = []
      if self.byday.length() > 0 {
        for d in self.byday {
          idxs.push((d + 6) % 7)
        }
      } else {
        idxs.push((start.weekday() + 6) % 7)
      }
      let sorted_idx = sort_ints(idxs)
      let week_start = start_days - (start.weekday() + 6) % 7
      let step_days = 7 * self.interval
      let n_idx = sorted_idx.length()
      let max_idx = if n_idx > 0 { sorted_idx[n_idx - 1] } else { 0 }
      // 第一个"最晚候选 >= from"的周序号
      let mut w = 0
      if from_days > week_start + max_idx {
        w = ceil_div_pos(from_days - max_idx - week_start, step_days)
      }
      if w > 0 {
        // 被跳过的周里已发生的次数：每周 n_idx 次，但第 0 周里早于 start 的候选不算
        let mut skip_first = 0
        let mut j = 0
        while j < n_idx {
          if week_start + sorted_idx[j] < start_days {
            skip_first += 1
          }
          j += 1
        }
        emitted = w * n_idx - skip_first
      }
      steps = w
      while steps < 200000 {
        steps += 1
        let base = week_start + w * step_days
        if base > limit {
          break
        }
        let mut done = false
        for idx in sorted_idx {
          if self.count > 0 && emitted >= self.count {
            done = true
            break
          }
          let cand = base + idx
          if cand > limit {
            done = true
            break
          }
          if cand < start_days {
            continue
          }
          emitted += 1
          if cand >= from_days {
            out.push(civil_from_days(cand))
          }
        }
        if done {
          break
        }
        w += 1
      }
    }
    Monthly => {
      let start_total = start.year * 12 + (start.month - 1)
      let from_total = from.year * 12 + (from.month - 1)
      let mut k = 0
      if self.count == 0 && from_total > start_total {
        k = ceil_div_pos(from_total - start_total, self.interval)
      }
      steps = k
      while steps < 48000 {
        steps += 1
        let total = start_total + k * self.interval
        let y = total / 12
        let m = total % 12 + 1
        if y > 9999 || days_from_civil(y, m, 1) > limit {
          break
        }
        if self.bymonth.length() == 0 || self.bymonth.contains(m) {
          let cands = month_candidates(
            y,
            m,
            start.day,
            self.bymonthday,
            self.byday,
            self.byday_nth,
          )
          let mut done = false
          for d in cands {
            if self.count > 0 && emitted >= self.count {
              done = true
              break
            }
            let cand = days_from_civil(y, m, d)
            if cand > limit {
              done = true
              break
            }
            if cand < start_days {
              continue
            }
            emitted += 1
            if cand >= from_days {
              out.push(civil_from_days(cand))
            }
          }
          if done {
            break
          }
        }
        k += 1
      }
    }
    Yearly => {
      let has_byday = self.byday.length() > 0 || self.byday_nth.length() > 0
      // 没有 BYMONTH / BYMONTHDAY、只给 BYDAY：按「年内第 N 个星期几 / 年内所有星期几」展开
      let year_wide = self.bymonth.length() == 0 &&
        self.bymonthday.length() == 0 &&
        has_byday
      let mut k = 0
      if self.count == 0 && from.year > start.year {
        k = ceil_div_pos(from.year - start.year, self.interval)
      }
      steps = k
      while steps < 8000 {
        steps += 1
        let y = start.year + k * self.interval
        if y > 9999 || days_from_civil(y, 1, 1) > limit {
          break
        }
        let dates : Array[Date] = []
        if year_wide {
          for dt in year_byday_dates(y, self.byday, self.byday_nth) {
            dates.push(dt)
          }
        } else {
          let months : Array[Int32] = if self.bymonth.length() > 0 {
            self.bymonth
          } else {
            [start.month]
          }
          for m in months {
            let days = month_candidates(
              y,
              m,
              start.day,
              self.bymonthday,
              self.byday,
              self.byday_nth,
            )
            for d in days {
              dates.push({ year: y, month: m, day: d, })
            }
          }
        }
        // 日期升序（BYMONTH 手动构造时可能无序）
        let mut si = 1
        while si < dates.length() {
          let cur = dates[si]
          let mut sj = si - 1
          while sj >= 0 && dates[sj].to_days() > cur.to_days() {
            dates[sj + 1] = dates[sj]
            sj -= 1
          }
          dates[sj + 1] = cur
          si += 1
        }
        let mut done = false
        let mut i = 0
        while i < dates.length() {
          let dt = dates[i]
          if i > 0 && dt.to_days() == dates[i - 1].to_days() {
            i += 1
            continue
          }
          if self.count > 0 && emitted >= self.count {
            done = true
            break
          }
          let cand = dt.to_days()
          if cand > limit {
            done = true
            break
          }
          if cand < start_days {
            i += 1
            continue
          }
          emitted += 1
          if cand >= from_days {
            out.push(dt)
          }
          i += 1
        }
        if done {
          break
        }
        k += 1
      }
    }
  }
  out
}
