// 公历日期基础运算：纯函数、零依赖，不涉及时区。
// 采用 Howard Hinnant 的 civil <-> days 算法，支持 1970 前后任意年份。

///|
/// 公历日期（年 / 月 / 日）。
#derive(Eq)
pub struct Date {
  year : Int32
  month : Int32
  day : Int32
}

///|
pub fn pad2(n : Int32) -> String {
  if n < 10 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
pub fn Date::new(year : Int32, month : Int32, day : Int32) -> Date {
  { year, month, day, }
}

///|
pub fn is_leap(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
pub fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    2 => if is_leap(year) { 29 } else { 28 }
    4 | 6 | 9 | 11 => 30
    _ => 31
  }
}

///|
/// 距 1970-01-01 的天数（可为负）。
pub fn days_from_civil(year : Int32, month : Int32, day : Int32) -> Int32 {
  let y = if month <= 2 { year - 1 } else { year }
  let m = if month > 2 { month - 3 } else { month + 9 }
  let era = if y >= 0 { y / 400 } else { (y - 399) / 400 }
  let yoe = y - era * 400
  let doy = (153 * m + 2) / 5 + day - 1
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468
}

///|
/// 由距 1970-01-01 的天数还原公历日期。
pub fn civil_from_days(z : Int32) -> Date {
  let z2 = z + 719468
  let era = if z2 >= 0 { z2 / 146097 } else { (z2 - 146096) / 146097 }
  let doe = z2 - era * 146097
  let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let y = yoe + era * 400
  let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp = (5 * doy + 2) / 153
  let d = doy - (153 * mp + 2) / 5 + 1
  let m = if mp < 10 { mp + 3 } else { mp - 9 }
  let year = if m <= 2 { y + 1 } else { y }
  { year, month: m, day: d, }
}

///|
pub fn Date::to_days(self : Date) -> Int32 {
  days_from_civil(self.year, self.month, self.day)
}

///|
pub fn from_days(days : Int32) -> Date {
  civil_from_days(days)
}

///|
pub fn Date::add_days(self : Date, n : Int32) -> Date {
  civil_from_days(self.to_days() + n)
}

///|
/// 星期：0 = 周日，1 = 周一 … 6 = 周六。
pub fn Date::weekday(self : Date) -> Int32 {
  let w = ((self.to_days() + 4) % 7 + 7) % 7
  w
}

///|
pub fn Date::days_in_month(self : Date) -> Int32 {
  days_in_month(self.year, self.month)
}

///|
/// 是否合法公历日期（年份 1–9999）。
pub fn Date::is_valid(self : Date) -> Bool {
  if self.year < 1 || self.year > 9999 {
    false
  } else if self.month < 1 || self.month > 12 {
    false
  } else {
    self.day >= 1 && self.day <= days_in_month(self.year, self.month)
  }
}

///|
/// 格式化为 "YYYY-MM-DD"。
pub fn Date::to_iso(self : Date) -> String {
  pad2(self.year) + "-" + pad2(self.month) + "-" + pad2(self.day)
}

///|
/// 格式化为 iCalendar 的 "YYYYMMDD"。
pub fn Date::to_basic(self : Date) -> String {
  let ys = if self.year < 1000 {
    pad2(self.year / 100) + pad2(self.year % 100)
  } else {
    self.year.to_string()
  }
  ys + pad2(self.month) + pad2(self.day)
}

///|
/// 解析 "YYYY-MM-DD"；非法返回 None。
pub fn parse_iso_date(s : String) -> Date? {
  let cs = s.to_array()
  if cs.length() != 10 || cs[4] != '-' || cs[7] != '-' {
    return None
  }
  match parse_fixed_int(cs, 0, 4) {
    None => None
    Some(y) =>
      match parse_fixed_int(cs, 5, 2) {
        None => None
        Some(m) =>
          match parse_fixed_int(cs, 8, 2) {
            None => None
            Some(d) => {
              let date = { year: y, month: m, day: d, }
              if date.is_valid() {
                Some(date)
              } else {
                None
              }
            }
          }
      }
  }
}

///|
/// 从字符数组的 [start, start+len) 解析十进制整数，必须全是数字。
fn parse_fixed_int(cs : Array[Char], start : Int32, len : Int32) -> Int32? {
  if start + len > cs.length() {
    return None
  }
  let mut acc = 0
  let mut i = 0
  while i < len {
    let c = cs[start + i]
    if c < '0' || c > '9' {
      return None
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
    i = i + 1
  }
  Some(acc)
}

///|
/// 解析 "YYYYMMDD"（iCalendar DATE 值）。
pub fn parse_basic_date(s : String) -> Date? {
  let cs = s.to_array()
  if cs.length() != 8 {
    return None
  }
  match parse_fixed_int(cs, 0, 4) {
    None => None
    Some(y) =>
      match parse_fixed_int(cs, 4, 2) {
        None => None
        Some(m) =>
          match parse_fixed_int(cs, 6, 2) {
            None => None
            Some(d) => {
              let date = { year: y, month: m, day: d, }
              if date.is_valid() {
                Some(date)
              } else {
                None
              }
            }
          }
      }
  }
}
