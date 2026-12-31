// 农历换算与节日表（阳历 / 阴历）。
// 农历年份表覆盖农历 1900–2099（对应公历 1900-01-31 至 2100-02-08）。
// 年份数据参考 MIT 许可的 LunarCalendar 年份表，并对照香港天文台公农历对照表
// 修正 2057 / 2089 / 2097 三个临界年；1900–2099 全部 73,058 天已逐日校验无差异。

///|
/// 农历年数据表（1900–2099，共 200 年）。每年一个 Int32：
/// - bit 0..3   ：闰月月份（0 表示无闰月；1..12 表示闰几月）
/// - bit 4..15  ：正月至十二月的天数（bit 4 = 正月；置 1 为 30 天，0 为 29 天）
/// - bit 16     ：闰月天数（置 1 为 30 天，0 为 29 天）
let lunar_year_info : Array[Int32] = [
  0xbd28, 0x7520, 0xea50, 0xb2a5, 0x64b0, 0xa9b0, 0x1aa64, 0x56a0, 0xb590, 0xbaa2,
  0x7520, 0xda56, 0xb250, 0xa4b0, 0x1a4b5, 0x2ad0, 0x56b0, 0x5b52, 0xda90, 0x1e927,
  0xe920, 0xd250, 0xd2d5, 0xa560, 0x2b60, 0x1ad54, 0x6d40, 0xea90, 0xf4a2, 0xe920,
  0x6a66, 0x52b0, 0xa570, 0x19565, 0xb5a0, 0x6d40, 0x17613, 0x7490, 0x1b137, 0xa930,
  0x52b0, 0x151b6, 0xaad0, 0x56a0, 0x1da54, 0xba40, 0xb490, 0xd4b2, 0xa950, 0xaad7,
  0x5360, 0xaad0, 0x1aca5, 0x5b20, 0xda50, 0x1ea23, 0xd4a0, 0x5958, 0xa970, 0x5560,
  0x5756, 0xad50, 0x6d20, 0x7554, 0xea50, 0x64a0, 0x64f3, 0xa9b0, 0xada7, 0x56a0,
  0xb690, 0xbb25, 0xb520, 0xb250, 0xb2b4, 0xa4b0, 0xaab8, 0x2ad0, 0x56d0, 0x15a96,
  0xda90, 0xd920, 0xe954, 0xd250, 0xe4da, 0xa560, 0x2b60, 0x2f56, 0x6d50, 0xea90,
  0xf525, 0xe920, 0xd260, 0x52e3, 0xa570, 0xad68, 0x35a0, 0x6d50, 0xb695, 0x7490,
  0x6930, 0xa9b4, 0x52b0, 0xa5b0, 0xaae2, 0x56a0, 0xdd57, 0xba40, 0xb490, 0xd535,
  0xa950, 0x52d0, 0x55d4, 0xab50, 0xbaa9, 0x5d20, 0xda50, 0x1e8a6, 0xd4a0, 0xc950,
  0xa9e4, 0x5560, 0xab50, 0xada2, 0x6d20, 0x7656, 0x7250, 0x64b0, 0x6575, 0xcab0,
  0x55a0, 0x56e3, 0xb690, 0xf52b, 0xb520, 0xb250, 0x1d0b6, 0xa4b0, 0x4ab0, 0x2bb5,
  0x5ad0, 0xb6a0, 0xdaa2, 0xd920, 0xea57, 0xd250, 0xa550, 0x1a4d5, 0x4b60, 0x5b50,
  0x16d23, 0xec90, 0xf928, 0xe920, 0xd260, 0x15166, 0xa570, 0x5560, 0x13654, 0x7550,
  0x7490, 0x74b3, 0x6930, 0xaab7, 0x52b0, 0xa5b0, 0xaba5, 0x56a0, 0xb650, 0xbaa4,
  0xb4a0, 0xd958, 0xa950, 0x52d0, 0x56d6, 0xab50, 0x5aa0, 0x5d54, 0xda50, 0xd4a0,
  0xe4d3, 0xc960, 0xcce7, 0x5560, 0xab50, 0x1ad25, 0x6d20, 0xea50, 0x72a4, 0x68b0,
  0x6978, 0x4ab0, 0x55b0, 0x15566, 0xb6a0, 0x7520, 0xb954, 0xb450, 0xa8b0, 0xa4f2,
]

///|
const LUNAR_BASE_YEAR : Int32 = 1900

///|
const LUNAR_LAST_YEAR : Int32 = 2099

///|
/// 农历日期（is_leap 表示闰月）。
#derive(Eq)
pub struct LunarDate {
  year : Int32
  month : Int32
  day : Int32
  is_leap : Bool
}

///|
fn lunar_year_days_info(info : Int32) -> Int32 {
  let mut days = 0
  let mut m = 0
  while m < 12 {
    if ((info >> (4 + m)) & 1) == 1 {
      days += 30
    } else {
      days += 29
    }
    m += 1
  }
  if (info & 0xF) != 0 {
    if ((info >> 16) & 1) == 1 {
      days += 30
    } else {
      days += 29
    }
  }
  days
}

///|
/// 农历某年的总天数（354–384）；年份超出 1900–2099 返回 None。
pub fn lunar_year_days(year : Int32) -> Int32? {
  if year < LUNAR_BASE_YEAR || year > LUNAR_LAST_YEAR {
    return None
  }
  Some(lunar_year_days_info(lunar_year_info[year - LUNAR_BASE_YEAR]))
}

///|
/// 农历某年闰几月（0 表示无闰月）。
fn lunar_leap_month(year : Int32) -> Int32 {
  lunar_year_info[year - LUNAR_BASE_YEAR] & 0xF
}

///|
/// 农历某年某月（非闰月）的天数：29 或 30。
fn lunar_month_len(year : Int32, month : Int32) -> Int32 {
  let info = lunar_year_info[year - LUNAR_BASE_YEAR]
  if ((info >> (4 + month - 1)) & 1) == 1 {
    30
  } else {
    29
  }
}

///|
/// 农历某年闰月的天数（调用前保证该年有闰月）。
fn lunar_leap_len(year : Int32) -> Int32 {
  let info = lunar_year_info[year - LUNAR_BASE_YEAR]
  if ((info >> 16) & 1) == 1 {
    30
  } else {
    29
  }
}

///|
/// 公历转农历；支持公历 1900-01-31 至 2100-02-08，超出范围返回 None。
pub fn solar_to_lunar(date : Date) -> LunarDate? {
  let mut off = date.to_days() - days_from_civil(1900, 1, 31)
  if off < 0 {
    return None
  }
  let mut y = LUNAR_BASE_YEAR
  while y <= LUNAR_LAST_YEAR {
    let yd = lunar_year_days_info(lunar_year_info[y - LUNAR_BASE_YEAR])
    if off < yd {
      break
    }
    off -= yd
    y += 1
  }
  if y > LUNAR_LAST_YEAR {
    return None
  }
  let leap = lunar_leap_month(y)
  let mut m = 1
  while m <= 12 {
    let ml = lunar_month_len(y, m)
    if off < ml {
      return Some({ year: y, month: m, day: off + 1, is_leap: false, })
    }
    off -= ml
    if leap == m {
      let ll = lunar_leap_len(y)
      if off < ll {
        return Some({ year: y, month: m, day: off + 1, is_leap: true, })
      }
      off -= ll
    }
    m += 1
  }
  None
}

///|
/// 农历转公历；日期非法或超出 1900–2099 返回 None。
pub fn lunar_to_solar(lunar : LunarDate) -> Date? {
  if lunar.year < LUNAR_BASE_YEAR ||
    lunar.year > LUNAR_LAST_YEAR ||
    lunar.month < 1 ||
    lunar.month > 12 {
    return None
  }
  let info = lunar_year_info[lunar.year - LUNAR_BASE_YEAR]
  let leap = info & 0xF
  if lunar.is_leap && leap != lunar.month {
    return None
  }
  let mut days = 0
  let mut y = LUNAR_BASE_YEAR
  while y < lunar.year {
    days += lunar_year_days_info(lunar_year_info[y - LUNAR_BASE_YEAR])
    y += 1
  }
  let mut m = 1
  while m < lunar.month {
    days += lunar_month_len(lunar.year, m)
    if leap == m {
      days += lunar_leap_len(lunar.year)
    }
    m += 1
  }
  if lunar.is_leap {
    days += lunar_month_len(lunar.year, lunar.month)
  }
  let mlen = if lunar.is_leap {
    lunar_leap_len(lunar.year)
  } else {
    lunar_month_len(lunar.year, lunar.month)
  }
  if lunar.day < 1 || lunar.day > mlen {
    return None
  }
  Some(from_days(days_from_civil(1900, 1, 31) + days + lunar.day - 1))
}

///|
/// 阳历固定日期节日：(月, 日, 名称)
let solar_festivals : Array[(Int32, Int32, String)] = [
  (1, 1, "元旦"),
  (2, 14, "情人节"),
  (3, 8, "妇女节"),
  (3, 12, "植树节"),
  (4, 1, "愚人节"),
  (5, 1, "劳动节"),
  (5, 4, "青年节"),
  (6, 1, "儿童节"),
  (7, 1, "建党节"),
  (8, 1, "建军节"),
  (9, 10, "教师节"),
  (10, 1, "国庆节"),
  (12, 24, "平安夜"),
  (12, 25, "圣诞节"),
]

///|
/// 阴历固定日期节日：(月, 日, 名称)；除夕单独按腊月最后一天计算。
let lunar_festivals : Array[(Int32, Int32, String)] = [
  (1, 1, "春节"),
  (1, 15, "元宵节"),
  (2, 2, "龙抬头"),
  (5, 5, "端午节"),
  (7, 7, "七夕节"),
  (8, 15, "中秋节"),
  (9, 9, "重阳节"),
  (12, 8, "腊八节"),
  (12, 23, "小年"),
]

///|
/// 口语别名 -> 规范节日名（用于匹配节日名/别名与最长前缀匹配）。
let festival_aliases : Array[(String, String)] = [
  ("元旦节", "元旦"),
  ("元旦", "元旦"),
  ("情人节", "情人节"),
  ("三八妇女节", "妇女节"),
  ("三八节", "妇女节"),
  ("妇女节", "妇女节"),
  ("植树节", "植树节"),
  ("愚人节", "愚人节"),
  ("五一劳动节", "劳动节"),
  ("劳动节", "劳动节"),
  ("五一节", "劳动节"),
  ("五一", "劳动节"),
  ("五四青年节", "青年节"),
  ("青年节", "青年节"),
  ("五四", "青年节"),
  ("六一儿童节", "儿童节"),
  ("儿童节", "儿童节"),
  ("六一", "儿童节"),
  ("建党节", "建党节"),
  ("七一", "建党节"),
  ("建军节", "建军节"),
  ("八一", "建军节"),
  ("教师节", "教师节"),
  ("国庆节", "国庆节"),
  ("国庆", "国庆节"),
  ("平安夜", "平安夜"),
  ("圣诞节", "圣诞节"),
  ("圣诞", "圣诞节"),
  ("春节", "春节"),
  ("过年", "春节"),
  ("大年初一", "春节"),
  ("元宵节", "元宵节"),
  ("元宵", "元宵节"),
  ("龙抬头", "龙抬头"),
  ("端午节", "端午节"),
  ("端午", "端午节"),
  ("七夕节", "七夕节"),
  ("七夕", "七夕节"),
  ("中秋节", "中秋节"),
  ("中秋", "中秋节"),
  ("重阳节", "重阳节"),
  ("重阳", "重阳节"),
  ("腊八节", "腊八节"),
  ("腊八", "腊八节"),
  ("小年", "小年"),
  ("大年三十", "除夕"),
  ("年三十", "除夕"),
  ("除夕", "除夕"),
]

///|
/// 把节日别名规范化为规范节日名；未知名称返回 None。
pub fn canonical_festival(name : String) -> String? {
  for kv in festival_aliases {
    if kv.0 == name {
      return Some(kv.1)
    }
  }
  None
}

///|
/// 若字符串以某个节日名或别名开头，返回 (规范节日名, 消耗字符数)；
/// 多个匹配时取最长别名。
pub fn match_festival_prefix(s : String) -> (String, Int32)? {
  let mut best : (String, Int32)? = None
  for kv in festival_aliases {
    let nm = kv.0
    if s.has_prefix(nm.to_string_view()) {
      let alen = nm.length()
      let better = match best {
        Some(b) => alen > b.1
        None => true
      }
      if better {
        best = Some((kv.1, alen))
      }
    }
  }
  best
}

///|
/// 某公历日期对应的节日名（可能多个，如阳历 + 阴历同日）；无则为空数组。
pub fn festivals_on(date : Date) -> Array[String] {
  let out : Array[String] = []
  for spec in solar_festivals {
    if date.month == spec.0 && date.day == spec.1 {
      out.push(spec.2)
    }
  }
  match solar_to_lunar(date) {
    Some(ld) =>
      if !ld.is_leap {
        for spec in lunar_festivals {
          if ld.month == spec.0 && ld.day == spec.1 {
            out.push(spec.2)
          }
        }
        // 除夕：腊月最后一天
        if ld.month == 12 &&
          ld.day == lunar_month_len(ld.year, 12) &&
          lunar_leap_month(ld.year) != 12 {
          out.push("除夕")
        }
      }
    None => ()
  }
  out
}

///|
/// 某公历日期的节日标注文本（多个用「、」连接）；无节日返回空串。
pub fn festival_label(date : Date) -> String {
  festivals_on(date).join("、")
}

///|
/// 节日下一次出现（>= from）。支持规范名与别名（如「中秋」「五一」）；
/// 阴历节日按 1900–2099 农历年表查找，找不到返回 None。
pub fn festival_next(name : String, from : Date) -> Date? {
  let canonical = match canonical_festival(name) {
    Some(c) => c
    None => return None
  }
  // 阳历节日
  let mut is_solar = false
  let mut sm = 0
  let mut sd = 0
  for spec in solar_festivals {
    if spec.2 == canonical {
      is_solar = true
      sm = spec.0
      sd = spec.1
    }
  }
  if is_solar {
    let mut y = from.year
    let mut k = 0
    while k < 4 {
      let cand : Date = { year: y, month: sm, day: sd, }
      if cand.is_valid() && cand.to_days() >= from.to_days() {
        return Some(cand)
      }
      y += 1
      k += 1
    }
    return None
  }
  // 阴历节日
  let mut lm = 0
  let mut lday = 0
  let mut found = false
  for spec in lunar_festivals {
    if spec.2 == canonical {
      lm = spec.0
      lday = spec.1
      found = true
    }
  }
  let is_chuxi = canonical == "除夕"
  if !found && !is_chuxi {
    return None
  }
  let start_ly = match solar_to_lunar(from) {
    Some(ld) => ld.year
    None => if from.year < 1900 { 1900 } else { return None }
  }
  let mut ly = start_ly
  let mut k = 0
  while k < 4 && ly <= LUNAR_LAST_YEAR {
    let month = if is_chuxi { 12 } else { lm }
    let day = if is_chuxi { lunar_month_len(ly, 12) } else { lday }
    match lunar_to_solar({ year: ly, month, day, is_leap: false, }) {
      Some(d) => if d.to_days() >= from.to_days() { return Some(d) }
      None => ()
    }
    ly += 1
    k += 1
  }
  None
}

///|
/// 某公历年的全部节日（阳历 + 阴历），按日期升序。
/// 返回 (公历日期, 节日名, "阳历" | "阴历")；支持 1901–2099 年。
pub fn festivals_in_year(year : Int32) -> Array[(Date, String, String)] {
  let out : Array[(Date, String, String)] = []
  for spec in solar_festivals {
    let d : Date = { year, month: spec.0, day: spec.1, }
    if d.is_valid() {
      out.push((d, spec.2, "阳历"))
    }
  }
  let mut ly = year - 1
  while ly <= year + 1 {
    if ly >= LUNAR_BASE_YEAR && ly <= LUNAR_LAST_YEAR {
      for spec in lunar_festivals {
        match
          lunar_to_solar({
            year: ly,
            month: spec.0,
            day: spec.1,
            is_leap: false,
          }) {
          Some(d) => if d.year == year { out.push((d, spec.2, "阴历")) }
          None => ()
        }
      }
      let cd = lunar_month_len(ly, 12)
      match lunar_to_solar({ year: ly, month: 12, day: cd, is_leap: false, }) {
        Some(d) => if d.year == year { out.push((d, "除夕", "阴历")) }
        None => ()
      }
    }
    ly += 1
  }
  // 按日期升序（插入排序；同一天保持阳历在前）
  let mut i = 1
  while i < out.length() {
    let cur = out[i]
    let mut j = i - 1
    while j >= 0 && out[j].0.to_days() > cur.0.to_days() {
      out[j + 1] = out[j]
      j -= 1
    }
    out[j + 1] = cur
    i += 1
  }
  out
}
