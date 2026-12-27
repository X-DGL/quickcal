// 中文口语日程解析测试（对照 schedule/core.js 原型的 45 个 JS 测试移植）

///|
fn qfmt(text : String, today : String) -> String {
  let q = parse_quick_add(text, d(today))
  let hm = if q.hour < 0 {
    "全天"
  } else {
    pad2(q.hour) + ":" + pad2(q.minute)
  }
  let rt = match q.repeat {
    Once => "once"
    Daily => "daily"
    Weekly => "weekly"
    Monthly => "monthly"
    Yearly => "yearly"
  }
  q.title + "|" + q.date.to_iso() + "|" + hm + "|" + rt
}

///|
test "quick: 相对日期 + 时段 + 标题" {
  let t = "2026-12-26"
  inspect(
    qfmt("明天下午3点 开会", t),
    content="开会|2026-12-27|15:00|once",
  )
  inspect(
    qfmt("今晚8点半 看电影", t),
    content="看电影|2026-12-26|20:30|once",
  )
  inspect(
    qfmt("后天 中午12点 聚餐", t),
    content="聚餐|2026-12-28|12:00|once",
  )
  inspect(
    qfmt("大后天 9点半 体检", t),
    content="体检|2026-12-29|09:30|once",
  )
  inspect(
    qfmt("明天 凌晨1点 抢票", t),
    content="抢票|2026-12-27|01:00|once",
  )
  inspect(
    qfmt("下午3点15分 面试", t),
    content="面试|2026-12-26|15:15|once",
  )
  inspect(qfmt("上午10点 开会", t), content="开会|2026-12-26|10:00|once")
  inspect(qfmt("中午12点 午饭", t), content="午饭|2026-12-26|12:00|once")
  inspect(qfmt("明早7点 晨跑", t), content="晨跑|2026-12-27|07:00|once")
}

///|
test "quick: 不带时间的默认全天" {
  let t = "2026-12-26"
  inspect(
    qfmt("随便写点什么", t),
    content="随便写点什么|2026-12-26|全天|once",
  )
  inspect(qfmt("买牛奶", t), content="买牛奶|2026-12-26|全天|once")
}

///|
test "quick: 星期表达式（含本周/下周/下下周）" {
  let t = "2026-12-26" // 周六
  inspect(
    qfmt("周日 上午10点 打球", t),
    content="打球|2026-12-27|10:00|once",
  )
  inspect(
    qfmt("周三 下午2点 项目评审", t),
    content="项目评审|2026-12-30|14:00|once",
  )
  inspect(
    qfmt("下周三 下午2点 项目评审", t),
    content="项目评审|2026-12-30|14:00|once",
  )
  inspect(
    qfmt("下下周一 9:00 复盘", t),
    content="复盘|2027-01-04|09:00|once",
  )
  inspect(
    qfmt("这周五 晚上7点 火锅", t),
    content="火锅|2027-01-01|19:00|once",
  )
}

///|
test "quick: 绝对日期（ISO 与 N月N日）" {
  let t = "2026-12-26"
  inspect(
    qfmt("2027-01-03 10:00 年度体检", t),
    content="年度体检|2027-01-03|10:00|once",
  )
  inspect(
    qfmt("1月1日 元旦放假", t),
    content="元旦放假|2027-01-01|全天|once",
  )
  inspect(
    qfmt("12月28日 下午3点 交材料", t),
    content="交材料|2026-12-28|15:00|once",
  )
  // 同一天不跨年
  inspect(
    qfmt("12月26日 晚上6点 聚餐", t),
    content="聚餐|2026-12-26|18:00|once",
  )
}

///|
test "quick: 重复前缀 → 锚定日期与类型" {
  let t = "2026-12-26"
  inspect(
    qfmt("每天 7:30 背单词", t),
    content="背单词|2026-12-26|07:30|daily",
  )
  inspect(
    qfmt("每日 8点 吃药", t),
    content="吃药|2026-12-26|08:00|daily",
  )
  inspect(
    qfmt("每周一 9:00 健身", t),
    content="健身|2026-12-28|09:00|weekly",
  )
  inspect(
    qfmt("每周三 20:00 羽毛球", t),
    content="羽毛球|2026-12-30|20:00|weekly",
  )
  inspect(
    qfmt("每周 周报整理", t),
    content="周报整理|2026-12-26|全天|weekly",
  )
  inspect(
    qfmt("每月15号 交房租", t),
    content="交房租|2027-01-15|全天|monthly",
  )
  inspect(
    qfmt("每月1日 9点 记账", t),
    content="记账|2027-01-01|09:00|monthly",
  )
  inspect(
    qfmt("每年10月1日 国庆", t),
    content="国庆|2027-10-01|全天|yearly",
  )
}

///|
test "quick: 标题切分与标点清理" {
  let t = "2026-12-26"
  inspect(
    qfmt("  明天   下午3点   项目   评审！ ", t),
    content="项目 评审！|2026-12-27|15:00|once",
  )
  inspect(
    qfmt("周一 9点 开会，带材料", t),
    content="开会，带材料|2026-12-28|09:00|once",
  )
  inspect(
    qfmt("开会：各种对齐", t),
    content="开会：各种对齐|2026-12-26|全天|once",
  )
}

///|
test "quick: 转换 RRULE 与 Event" {
  let today = d("2026-12-26")
  let q = parse_quick_add("每周一 9:00 健身", today)
  match q.to_rrule() {
    Some(r) => {
      inspect(r.freq == Weekly, content="true")
      inspect(ints_join(r.byday), content="1")
      inspect(r.to_value(), content="FREQ=WEEKLY;BYDAY=MO")
    }
    None => inspect("none", content="rrule")
  }
  let qm = parse_quick_add("每月15号 交房租", today)
  match qm.to_rrule() {
    Some(r) => inspect(r.to_value(), content="FREQ=MONTHLY;BYMONTHDAY=15")
    None => inspect("none", content="rrule")
  }
  let qy = parse_quick_add("每年10月1日 国庆", today)
  match qy.to_rrule() {
    Some(r) => inspect(r.to_value(), content="FREQ=YEARLY")
    None => inspect("none", content="rrule")
  }
  let qo = parse_quick_add("明天下午3点 开会", today)
  inspect(qo.to_rrule() is None, content="true")
  let ev = q.to_event()
  inspect(ev.summary, content="健身")
  inspect(ev.start.hour, content="9")
  match ev.end {
    Some(e) => inspect(e.minute, content="0")
    None => inspect("none", content="end")
  }
  inspect(
    iso_list(ev.dates_between(d("2026-12-26"), d("2027-01-11"))),
    content="2026-12-28,2027-01-04,2027-01-11",
  )
}

///|
test "quick: 一句话生成 .ics 并可回读" {
  let today = d("2026-12-26")
  let ics = quick_to_ics("每周一 9:00 健身", today)
  let cal = parse_ics(ics).unwrap()
  inspect(cal.events.length(), content="1")
  let ev = cal.events[0]
  inspect(ev.summary, content="健身")
  inspect(ev.start.date.to_iso(), content="2026-12-28")
  inspect(ev.start.hour, content="9")
  inspect(
    ev.rrule is Some(r) && r.freq == Weekly && ints_join(r.byday) == "1",
    content="true",
  )
  match ev.end {
    Some(e) => inspect(e.hour, content="10")
    None => inspect("none", content="end")
  }
  // 全天一句话
  let ics2 = quick_to_ics("每月15号 交房租", today)
  let cal2 = parse_ics(ics2).unwrap()
  inspect(cal2.events[0].start.hour, content="-1")
  inspect(ics2.contains("DTSTART;VALUE=DATE:20270115"), content="true")
  inspect(ics2.contains("FREQ=MONTHLY;BYMONTHDAY=15"), content="true")
}

///|
test "quick: 边界与非法输入" {
  let today = d("2026-12-26")
  // 2 月 30 日不是合法日期：不消费日期前缀，整句当标题，默认今天全天
  inspect(
    qfmt("2月30日 开会", "2026-12-26"),
    content="2月30日 开会|2026-12-26|全天|once",
  )
  // 25 点非法：不识别为时间
  inspect(
    qfmt("25点 加班", "2026-12-26"),
    content="25点 加班|2026-12-26|全天|once",
  )
  // 空输入
  inspect(qfmt("   ", "2026-12-26"), content="新日程|2026-12-26|全天|once")
  // 闰年 2 月 29 日：2026 非闰年 → 顺延到 2028
  inspect(
    qfmt("2月29日 纪念日", "2026-12-26"),
    content="纪念日|2028-02-29|全天|once",
  )
  ignore(today)
}

///|
test "quick: 中文数字（时刻、月日、重复前缀）" {
  let t = "2026-12-26"
  // 时刻：个位数、十几、二十几、半点、带分
  inspect(
    qfmt("明天下午三点 开会", t),
    content="开会|2026-12-27|15:00|once",
  )
  inspect(
    qfmt("今晚八点半 看电影", t),
    content="看电影|2026-12-26|20:30|once",
  )
  inspect(
    qfmt("下午三点十五分 面试", t),
    content="面试|2026-12-26|15:15|once",
  )
  inspect(
    qfmt("凌晨两点半 抢票", t),
    content="抢票|2026-12-26|02:30|once",
  )
  inspect(
    qfmt("上午十点 开会", t),
    content="开会|2026-12-26|10:00|once",
  )
  inspect(
    qfmt("后天 中午十二点 聚餐", t),
    content="聚餐|2026-12-28|12:00|once",
  )
  // 月日
  inspect(
    qfmt("十月一日 元旦放假", t),
    content="元旦放假|2027-10-01|全天|once",
  )
  inspect(
    qfmt("十二月二十八日 下午三点 交材料", t),
    content="交材料|2026-12-28|15:00|once",
  )
  // 重复前缀
  inspect(
    qfmt("每月十五号 交房租", t),
    content="交房租|2027-01-15|全天|monthly",
  )
  inspect(
    qfmt("每年十月一日 国庆", t),
    content="国庆|2027-10-01|全天|yearly",
  )
  inspect(
    qfmt("每周一 上午九点半 健身", t),
    content="健身|2026-12-28|09:30|weekly",
  )
  // 阿拉伯数字与中文数字混用
  inspect(
    qfmt("每月15号 下午三点 交房租", t),
    content="交房租|2027-01-15|15:00|monthly",
  )
}
