// 农历换算与节日测试。

///|
fn ldump(l : LunarDate) -> String {
  l.year.to_string() +
  "-" +
  l.month.to_string() +
  "-" +
  l.day.to_string() +
  (if l.is_leap { "闰" } else { "" })
}

///|
test "lunar: 公农历转换（已知日期、闰月与边界）" {
  // 边界：农历 1900 正月初一 = 1900-01-31
  inspect(
    lunar_to_solar({ year: 1900, month: 1, day: 1, is_leap: false, })
    .unwrap()
    .to_iso(),
    content="1900-01-31",
  )
  inspect(ldump(solar_to_lunar(d("1900-01-31")).unwrap()), content="1900-1-1")
  // 已知节日对应
  inspect(ldump(solar_to_lunar(d("2026-02-17")).unwrap()), content="2026-1-1")
  inspect(ldump(solar_to_lunar(d("2027-02-06")).unwrap()), content="2027-1-1")
  inspect(ldump(solar_to_lunar(d("2026-09-25")).unwrap()), content="2026-8-15")
  inspect(ldump(solar_to_lunar(d("2027-09-15")).unwrap()), content="2027-8-15")
  inspect(ldump(solar_to_lunar(d("2026-06-19")).unwrap()), content="2026-5-5")
  inspect(ldump(solar_to_lunar(d("2027-01-15")).unwrap()), content="2026-12-8")
  // 闰月：2023 闰二月（29 天）、2025 闰六月
  inspect(
    ldump(solar_to_lunar(d("2023-03-22")).unwrap()),
    content="2023-2-1闰",
  )
  inspect(
    ldump(solar_to_lunar(d("2023-04-19")).unwrap()),
    content="2023-2-29闰",
  )
  inspect(ldump(solar_to_lunar(d("2023-04-20")).unwrap()), content="2023-3-1")
  inspect(
    lunar_to_solar({ year: 2023, month: 2, day: 1, is_leap: true, })
    .unwrap()
    .to_iso(),
    content="2023-03-22",
  )
  inspect(
    lunar_to_solar({ year: 2023, month: 2, day: 30, is_leap: true, }) is None,
    content="true",
  )
  inspect(
    lunar_to_solar({ year: 2025, month: 6, day: 1, is_leap: true, })
    .unwrap()
    .to_iso(),
    content="2025-07-25",
  )
  inspect(
    lunar_to_solar({ year: 2025, month: 6, day: 1, is_leap: false, })
    .unwrap()
    .to_iso(),
    content="2025-06-25",
  )
  // 对照香港天文台公农历表修正的临界年
  inspect(ldump(solar_to_lunar(d("2057-09-28")).unwrap()), content="2057-9-1")
  inspect(ldump(solar_to_lunar(d("2057-10-27")).unwrap()), content="2057-9-30")
  inspect(ldump(solar_to_lunar(d("2089-09-04")).unwrap()), content="2089-8-1")
  inspect(ldump(solar_to_lunar(d("2097-08-07")).unwrap()), content="2097-7-1")
  // 超出范围 / 非法输入
  inspect(solar_to_lunar(d("1900-01-30")) is None, content="true")
  inspect(solar_to_lunar(d("2100-02-09")) is None, content="true")
  inspect(
    lunar_to_solar({ year: 1899, month: 12, day: 1, is_leap: false, }) is None,
    content="true",
  )
  inspect(
    lunar_to_solar({ year: 2100, month: 1, day: 1, is_leap: false, }) is None,
    content="true",
  )
  inspect(
    lunar_to_solar({ year: 2026, month: 13, day: 1, is_leap: false, }) is None,
    content="true",
  )
  inspect(
    lunar_to_solar({ year: 2026, month: 1, day: 31, is_leap: false, }) is None,
    content="true",
  )
  inspect(
    lunar_to_solar({ year: 2026, month: 1, day: 1, is_leap: true, }) is None,
    content="true",
  )
  // 1900-01-31 至 2100-02-08 共 73058 天全量往返一致
  let start = d("1900-01-31")
  let end = d("2100-02-08")
  let mut cur = start
  let mut count = 0
  let mut bad = 0
  while cur.to_days() <= end.to_days() {
    count += 1
    let ld = solar_to_lunar(cur).unwrap()
    match lunar_to_solar(ld) {
      Some(back) => if back != cur { bad += 1 }
      None => bad += 1
    }
    cur = cur.add_days(1)
  }
  inspect(count, content="73058")
  inspect(bad, content="0")
}

///|
test "festival: 节日识别与下一次日期" {
  inspect(festivals_on(d("2026-02-17")).join(","), content="春节")
  inspect(festivals_on(d("2026-02-16")).join(","), content="除夕")
  inspect(festivals_on(d("2026-09-25")).join(","), content="中秋节")
  inspect(festivals_on(d("2027-01-01")).join(","), content="元旦")
  inspect(festivals_on(d("2026-10-01")).join(","), content="国庆节")
  inspect(festivals_on(d("2026-05-01")).join(","), content="劳动节")
  inspect(festivals_on(d("2026-12-26")).length(), content="0")
  // 闰月不算节日：2023-03-23 是闰二月初二，龙抬头在 2023-02-21
  inspect(festivals_on(d("2023-03-23")).length(), content="0")
  inspect(festivals_on(d("2023-02-21")).join(","), content="龙抬头")
  inspect(festival_label(d("2026-02-17")), content="春节")
  inspect(festival_label(d("2026-12-26")), content="")
  // 下一次节日（含同日命中）
  inspect(
    festival_next("春节", d("2026-12-26")).unwrap().to_iso(),
    content="2027-02-06",
  )
  inspect(
    festival_next("中秋", d("2026-12-26")).unwrap().to_iso(),
    content="2027-09-15",
  )
  inspect(
    festival_next("中秋", d("2026-09-25")).unwrap().to_iso(),
    content="2026-09-25",
  )
  inspect(
    festival_next("元旦", d("2026-12-26")).unwrap().to_iso(),
    content="2027-01-01",
  )
  inspect(
    festival_next("除夕", d("2027-01-01")).unwrap().to_iso(),
    content="2027-02-05",
  )
  inspect(
    festival_next("国庆", d("2026-12-26")).unwrap().to_iso(),
    content="2027-10-01",
  )
  inspect(
    festival_next("春节", d("2027-02-07")).unwrap().to_iso(),
    content="2028-01-26",
  )
  inspect(festival_next("不存在", d("2026-12-26")) is None, content="true")
  // 别名与前缀匹配（取最长别名）
  inspect(
    match_festival_prefix("国庆节快乐").unwrap().0,
    content="国庆节",
  )
  inspect(match_festival_prefix("五一放假").unwrap().0, content="劳动节")
  inspect(
    match_festival_prefix("元宵吃汤圆").unwrap().0,
    content="元宵节",
  )
  inspect(match_festival_prefix("周日打球") is None, content="true")
}

///|
test "festival: 某年节日列表" {
  let list = festivals_in_year(2026)
  inspect(list.length(), content="24")
  inspect(list[0].0.to_iso(), content="2026-01-01")
  inspect(list[0].1, content="元旦")
  inspect(list[0].2, content="阳历")
  let mut spring = ""
  let mut spring_kind = ""
  let mut chuxi = ""
  for item in list {
    if item.0.to_iso() == "2026-02-17" {
      spring = item.1
      spring_kind = item.2
    }
    if item.0.to_iso() == "2026-02-16" {
      chuxi = item.1
    }
  }
  inspect(spring, content="春节")
  inspect(spring_kind, content="阴历")
  inspect(chuxi, content="除夕")
  let mut sorted = true
  let mut i = 1
  while i < list.length() {
    if list[i].0.to_days() < list[i - 1].0.to_days() {
      sorted = false
    }
    i += 1
  }
  inspect(sorted, content="true")
  // 2027 年也完整（含中秋 09-15、春节 02-06）
  let l27 = festivals_in_year(2027)
  let mut has_mid = false
  let mut has_cny = false
  for item in l27 {
    if item.0.to_iso() == "2027-09-15" && item.1 == "中秋节" {
      has_mid = true
    }
    if item.0.to_iso() == "2027-02-06" && item.1 == "春节" {
      has_cny = true
    }
  }
  inspect(has_mid, content="true")
  inspect(has_cny, content="true")
}

///|
test "festival: 范围边界与农历年天数" {
  let days_str = fn(n : Int32?) -> String {
    match n {
      Some(v) => v.to_string()
      None => "None"
    }
  }
  inspect(days_str(lunar_year_days(2026)), content="354")
  inspect(days_str(lunar_year_days(2025)), content="384")
  inspect(lunar_year_days(1899) is None, content="true")
  inspect(lunar_year_days(2100) is None, content="true")
  // 1899 年查询下一次春节：仍能锚到 1900-01-31（表起点）
  inspect(
    festival_next("春节", d("1899-12-31")).unwrap().to_iso(),
    content="1900-01-31",
  )
  // 2099 年底之后的下一次春节超出农历表范围
  inspect(festival_next("春节", d("2099-12-31")) is None, content="true")
  // 超出农历范围的年份无法换算中秋
  inspect(festival_next("中秋", d("2101-01-01")) is None, content="true")
  // 阳历节日不受农历表范围限制
  inspect(
    festival_next("国庆", d("2101-01-01")).unwrap().to_iso(),
    content="2101-10-01",
  )
}
