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
/// 扩展格式：标题|日期|时刻|重复|间隔|时长(分)|提醒(分)
fn qfmt_x(text : String, today : String) -> String {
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
  q.title +
  "|" +
  q.date.to_iso() +
  "|" +
  hm +
  "|" +
  rt +
  "|" +
  q.interval.to_string() +
  "|" +
  q.duration_minutes.to_string() +
  "|" +
  q.alarm_minutes.to_string()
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

///|
test "quick: 时间区间与时长" {
  let t = "2026-12-26"
  // 区间：到 / 至 / 横线
  inspect(
    qfmt_x("明天下午3点到5点 开会", t),
    content="开会|2026-12-27|15:00|once|1|120|-1",
  )
  inspect(
    qfmt_x("明天 9:00-10:30 培训", t),
    content="培训|2026-12-27|09:00|once|1|90|-1",
  )
  inspect(
    qfmt_x("下午3点至5点 评审", t),
    content="评审|2026-12-26|15:00|once|1|120|-1",
  )
  // 跨午夜区间
  inspect(
    qfmt_x("晚上10点到凌晨1点 值班", t),
    content="值班|2026-12-26|22:00|once|1|180|-1",
  )
  inspect(
    qfmt_x("晚上11点到1点 值班", t),
    content="值班|2026-12-26|23:00|once|1|120|-1",
  )
  // 时长后缀
  inspect(
    qfmt_x("明天下午3点 开会 2小时", t),
    content="开会|2026-12-27|15:00|once|1|120|-1",
  )
  inspect(
    qfmt_x("明天下午3点 开会 1个半小时", t),
    content="开会|2026-12-27|15:00|once|1|90|-1",
  )
  inspect(
    qfmt_x("明天下午3点 跑步 半小时", t),
    content="跑步|2026-12-27|15:00|once|1|30|-1",
  )
  inspect(
    qfmt_x("明天下午3点 讨论 40分钟", t),
    content="讨论|2026-12-27|15:00|once|1|40|-1",
  )
  inspect(
    qfmt_x("明天下午3点 开会 1小时30分钟", t),
    content="开会|2026-12-27|15:00|once|1|90|-1",
  )
  inspect(
    qfmt_x("后天 上午九点 开会四十分钟", t),
    content="开会|2026-12-28|09:00|once|1|40|-1",
  )
  // 全天 + 时长
  inspect(
    qfmt_x("开会2小时", t),
    content="开会|2026-12-26|全天|once|1|120|-1",
  )
  // 输出 .ics 时使用区间的结束时间
  let ics = quick_to_ics("明天下午3点到5点 开会", d(t))
  inspect(ics.contains("DTSTART:20261227T150000"), content="true")
  inspect(ics.contains("DTEND:20261227T170000"), content="true")
}

///|
test "quick: 每 N 天/周/月/年" {
  let t = "2026-12-26"
  inspect(
    qfmt_x("每两天 浇花", t),
    content="浇花|2026-12-26|全天|daily|2|0|-1",
  )
  inspect(
    qfmt_x("每3天 9:00 浇花", t),
    content="浇花|2026-12-26|09:00|daily|3|0|-1",
  )
  inspect(
    qfmt_x("每隔两天 浇花", t),
    content="浇花|2026-12-26|全天|daily|2|0|-1",
  )
  inspect(
    qfmt_x("每两周 周一 9:00 健身", t),
    content="健身|2026-12-28|09:00|weekly|2|0|-1",
  )
  inspect(
    qfmt_x("每两周 9:00 健身", t),
    content="健身|2026-12-26|09:00|weekly|2|0|-1",
  )
  inspect(
    qfmt_x("每3个月 15号 交房租", t),
    content="交房租|2027-01-15|全天|monthly|3|0|-1",
  )
  inspect(
    qfmt_x("每2年 10月1日 体检", t),
    content="体检|2027-10-01|全天|yearly|2|0|-1",
  )
  // 转成 RRULE 时带 INTERVAL
  let qw = parse_quick_add("每两周 周一 9:00 健身", d(t))
  match qw.to_rrule() {
    Some(r) => inspect(r.to_value(), content="FREQ=WEEKLY;INTERVAL=2;BYDAY=MO")
    None => inspect("none", content="rrule")
  }
  let qm = parse_quick_add("每3个月 15号 交房租", d(t))
  match qm.to_rrule() {
    Some(r) =>
      inspect(r.to_value(), content="FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=15")
    None => inspect("none", content="rrule")
  }
  // 展开结果尊重间隔
  inspect(
    iso_list(qw.to_event().dates_between(d(t), d("2027-02-01"))),
    content="2026-12-28,2027-01-11,2027-01-25",
  )
}

///|
test "quick: 偏移日期、月底与下个月" {
  let t = "2026-12-26"
  inspect(
    qfmt("三天后 交材料", t),
    content="交材料|2026-12-29|全天|once",
  )
  inspect(qfmt("2周后 复查", t), content="复查|2027-01-09|全天|once")
  inspect(
    qfmt("三个月后 体检", t),
    content="体检|2027-03-26|全天|once",
  )
  inspect(
    qfmt("下个月15号 交房租", t),
    content="交房租|2027-01-15|全天|once",
  )
  inspect(
    qfmt("月底 交房租", t),
    content="交房租|2026-12-31|全天|once",
  )
  inspect(qfmt("本月底 结算", t), content="结算|2026-12-31|全天|once")
  inspect(
    qfmt("下个月底 续费", t),
    content="续费|2027-01-31|全天|once",
  )
  inspect(qfmt("2年后 换证", t), content="换证|2028-12-26|全天|once")
  // 偏移日期 + 时刻
  inspect(
    qfmt("三天后 下午两点 面试", t),
    content="面试|2026-12-29|14:00|once",
  )
}

///|
test "quick: 提前提醒" {
  let t = "2026-12-26"
  inspect(
    qfmt_x("提前15分钟 明天下午3点 开会", t),
    content="开会|2026-12-27|15:00|once|1|0|15",
  )
  inspect(
    qfmt_x("明天9点 开会 提前1小时", t),
    content="开会|2026-12-27|09:00|once|1|0|60",
  )
  inspect(
    qfmt_x("明天9点 开会 提前半小时", t),
    content="开会|2026-12-27|09:00|once|1|0|30",
  )
  inspect(
    qfmt_x("提前1天 后天 体检", t),
    content="体检|2026-12-28|全天|once|1|0|1440",
  )
  inspect(
    qfmt_x("提前15分钟提醒 明天下午3点 开会", t),
    content="开会|2026-12-27|15:00|once|1|0|15",
  )
  inspect(
    qfmt_x("提前15分钟 明天下午3点 开会 2小时", t),
    content="开会|2026-12-27|15:00|once|1|120|15",
  )
  // 提醒写入 .ics（VALARM）
  let ics = quick_to_ics("提前15分钟 明天下午3点 开会", d(t))
  inspect(ics.contains("BEGIN:VALARM"), content="true")
  inspect(ics.contains("TRIGGER:-PT15M"), content="true")
  let back = parse_ics(ics).unwrap()
  inspect(back.events[0].alarm_minutes, content="15")
}

///|
test "quick: 每月第 N 个周 X / 最后一个周 X" {
  let t = "2026-12-26"
  inspect(
    qfmt_x("每月第二个周二 10:00 例会", t),
    content="例会|2027-01-12|10:00|monthly|1|0|-1",
  )
  inspect(
    qfmt_x("每月最后一个周五 17:00 复盘", t),
    content="复盘|2027-01-29|17:00|monthly|1|0|-1",
  )
  inspect(
    qfmt_x("每两个月第一个周一 9:00 双周会", t),
    content="双周会|2027-01-04|09:00|monthly|2|0|-1",
  )
  inspect(
    qfmt_x("每月第2个周三 14:00 1对1", t),
    content="1对1|2027-01-13|14:00|monthly|1|0|-1",
  )
  // 阳性锚定：本月还有符合条件的日期时落在本月（2026-12-31 是周四）
  inspect(
    qfmt("每月最后一个周四 9:00 盘点", t),
    content="盘点|2026-12-31|09:00|monthly",
  )
  // RRULE 与展开
  let q = parse_quick_add("每月第二个周二 10:00 例会", d(t))
  match q.to_rrule() {
    Some(r) => inspect(r.to_value(), content="FREQ=MONTHLY;BYDAY=2TU")
    None => inspect("none", content="rrule")
  }
  inspect(
    iso_list(q.to_event().dates_between(d(t), d("2027-03-31"))),
    content="2027-01-12,2027-02-09,2027-03-09",
  )
  // 月间隔 + 序号
  let q2 = parse_quick_add("每两个月第一个周一 9:00 双周会", d(t))
  inspect(
    iso_list(q2.to_event().dates_between(d(t), d("2027-06-01"))),
    content="2027-01-04,2027-03-01,2027-05-03",
  )
  // 导出 .ics 带 BYDAY 序号并可回读
  let ics = quick_to_ics("每月第二个周二 10:00 例会", d(t))
  inspect(ics.contains("RRULE:FREQ=MONTHLY;BYDAY=2TU"), content="true")
  let back = parse_ics(ics).unwrap()
  inspect(
    back.events[0].rrule.unwrap().to_value(),
    content="FREQ=MONTHLY;BYDAY=2TU",
  )
}

///|
test "quick: 最后一个周 X 与间隔组合" {
  let t = "2026-12-26"
  // 12 月最后一个周五是 12-25，已过；下一次是 2027-01-29
  inspect(
    qfmt("每月最后一个周五 17:00 复盘", t),
    content="复盘|2027-01-29|17:00|monthly",
  )
  // 带间隔的最后一个周 X：锚定 2027-01-29，之后每 3 个月最后一个周五
  inspect(
    qfmt_x("每3个月最后一个周五 9:00 结算", t),
    content="结算|2027-01-29|09:00|monthly|3|0|-1",
  )
  let q = parse_quick_add("每3个月最后一个周五 9:00 结算", d(t))
  match q.to_rrule() {
    Some(r) =>
      inspect(r.to_value(), content="FREQ=MONTHLY;INTERVAL=3;BYDAY=-1FR")
    None => inspect("none", content="rrule")
  }
  // 2027-01-29 → 2027-04-30 → 2027-07-30
  inspect(
    iso_list(q.to_event().dates_between(d(t), d("2027-09-01"))),
    content="2027-01-29,2027-04-30,2027-07-30",
  )
}

///|
test "quick: 节日（阴历与阳历）" {
  let t = "2026-12-26"
  // 阴历节日
  inspect(
    qfmt_x("春节 10:00 拜年", t),
    content="拜年|2027-02-06|10:00|once|1|0|-1",
  )
  inspect(
    qfmt_x("除夕 20:00 年夜饭", t),
    content="年夜饭|2027-02-05|20:00|once|1|0|-1",
  )
  inspect(
    qfmt_x("中秋 18:00 团圆饭", t),
    content="团圆饭|2027-09-15|18:00|once|1|0|-1",
  )
  inspect(
    qfmt_x("元宵 9:00 吃汤圆", t),
    content="吃汤圆|2027-02-20|09:00|once|1|0|-1",
  )
  inspect(
    qfmt_x("端午 10点 包粽子", t),
    content="包粽子|2027-06-09|10:00|once|1|0|-1",
  )
  inspect(
    qfmt_x("腊八 8点 喝粥", t),
    content="喝粥|2027-01-15|08:00|once|1|0|-1",
  )
  // 阳历节日
  inspect(
    qfmt_x("国庆 10点 看阅兵", t),
    content="看阅兵|2027-10-01|10:00|once|1|0|-1",
  )
  inspect(
    qfmt_x("元旦 9:00 跨年跑", t),
    content="跨年跑|2027-01-01|09:00|once|1|0|-1",
  )
  // 当天即节日：2026-10-01 就是国庆节
  inspect(
    qfmt("国庆 10点 看阅兵", "2026-10-01"),
    content="看阅兵|2026-10-01|10:00|once",
  )
  // 导出 .ics 日期为节日当天
  let ics = quick_to_ics("春节 10:00 拜年", d(t))
  inspect(ics.contains("DTSTART:20270206T100000"), content="true")
}

///|
test "quick: 常用日期前缀与四类 RRULE 全覆盖" {
  let t = "2026-12-26"
  inspect(
    qfmt("今天 10点 开会", t),
    content="开会|2026-12-26|10:00|once",
  )
  inspect(
    qfmt("明天 10点 开会", t),
    content="开会|2026-12-27|10:00|once",
  )
  inspect(
    qfmt("后天 10点 开会", t),
    content="开会|2026-12-28|10:00|once",
  )
  inspect(
    qfmt("大后天 10点 开会", t),
    content="开会|2026-12-29|10:00|once",
  )
  inspect(
    qfmt("今晚8点半 看电影", t),
    content="看电影|2026-12-26|20:30|once",
  )
  inspect(
    qfmt("明晚8点 看电影", t),
    content="看电影|2026-12-27|20:00|once",
  )
  inspect(qfmt("今早7点 晨跑", t), content="晨跑|2026-12-26|07:00|once")
  inspect(qfmt("明早7点 晨跑", t), content="晨跑|2026-12-27|07:00|once")
  inspect(
    qfmt("下个月15号 交房租", t),
    content="交房租|2027-01-15|全天|once",
  )
  inspect(
    qfmt("月底 交房租", t),
    content="交房租|2026-12-31|全天|once",
  )
  inspect(
    qfmt("每天 7:30 背单词", t),
    content="背单词|2026-12-26|07:30|daily",
  )
  inspect(
    qfmt("每年10月1日 国庆", t),
    content="国庆|2027-10-01|全天|yearly",
  )
  // to_rrule 四类频率
  let t0 = d("2026-12-26")
  let rd = parse_quick_add("每天 7:30 背单词", t0).to_rrule()
  inspect(rd is Some(r0) && r0.to_value() == "FREQ=DAILY", content="true")
  let rw = parse_quick_add("每周一 9:00 健身", t0).to_rrule()
  inspect(
    rw is Some(r1) && r1.to_value() == "FREQ=WEEKLY;BYDAY=MO",
    content="true",
  )
  let rm = parse_quick_add("每月15号 交房租", t0).to_rrule()
  inspect(
    rm is Some(r2) && r2.to_value() == "FREQ=MONTHLY;BYMONTHDAY=15",
    content="true",
  )
  let ry = parse_quick_add("每年10月1日 国庆", t0).to_rrule()
  inspect(ry is Some(r3) && r3.to_value() == "FREQ=YEARLY", content="true")
  inspect(
    parse_quick_add("明天 10点 开会", t0).to_rrule() is None,
    content="true",
  )
}
