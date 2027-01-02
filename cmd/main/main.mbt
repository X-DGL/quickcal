// quickcal CLI：中文一句话 → 日程；以及 .ics 文件的 check / events / agenda 查看。
//   moon run cmd/main -- quick "每周一 9:00 健身" --today 2026-12-26 --count 3
//   moon run cmd/main -- quick "明天下午3点 开会" --ics
//   moon run cmd/main -- agenda sample/birthday-week.ics --from 2026-12-26 --days 7
//   moon run cmd/main -- events sample/birthday-week.ics
//   moon run cmd/main -- check sample/birthday-week.ics

///|
fn quickcal_version() -> String {
  "0.1.7"
}

///|
fn weekday_cn(w : Int32) -> String {
  match w {
    0 => "周日"
    1 => "周一"
    2 => "周二"
    3 => "周三"
    4 => "周四"
    5 => "周五"
    _ => "周六"
  }
}

///|
fn usage() -> Unit {
  println(
    "quickcal " +
    quickcal_version() +
    " —— 中文口语记日程，生成可导入手机日历的 .ics",
  )
  println("")
  println("用法:")
  println(
    "  quickcal quick <一句话> [--today YYYY-MM-DD] [--count N] [--ics] [--out file.ics]",
  )
  println(
    "      解析口语日程并展开未来 N 次（默认 3）；--ics 打印 .ics，--out 写入文件",
  )
  println(
    "      例: quickcal quick \"每周一 9:00 健身\" --today 2026-12-26 --count 3 --ics",
  )
  println(
    "          quickcal quick \"明天下午3点到5点 开会 提前15分钟\" --today 2026-12-26 --out meeting.ics",
  )
  println("  quickcal check <file.ics>")
  println("      校验 .ics 并输出日程 / 重复 / 提醒 / 全天统计")
  println("  quickcal festival [YYYY]")
  println(
    "      列出某公历年阳历 + 阴历节日（默认今年；支持 1901–2099）",
  )
  println("  quickcal agenda <file.ics> [--from YYYY-MM-DD] [--days N]")
  println(
    "      按天打印 [from, from+days) 的议程并标注节日（默认 from=今天(UTC)，days=7）",
  )
  println("  quickcal events <file.ics>")
  println("      列出文件中的全部日程（含重复规则与提醒）")
  println("  quickcal version | --version | -V    显示版本号")
  println("  quickcal help                        显示本帮助")
  println("")
  println("说明: 成功退出码 0，出错退出码 1")
}

///|
fn to_int(s : String) -> Int32? {
  let cs = s.to_array()
  if cs.length() == 0 {
    return None
  }
  let mut acc = 0
  for c in cs {
    if c < '0' || c > '9' {
      return None
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
fn today_utc() -> @ical.Date {
  let secs = (@env.now() / 1000).to_int()
  @ical.from_days(secs / 86400)
}

///|
fn repeat_label(ev : @ical.Event) -> String {
  match ev.rrule {
    None => ""
    Some(r) => {
      let unit = match r.freq {
        Daily => "天"
        Weekly => "周"
        Monthly => "个月"
        Yearly => "年"
      }
      if r.interval > 1 {
        "  ↻ 每 " + r.interval.to_string() + " " + unit
      } else {
        "  ↻ 每" + unit
      }
    }
  }
}

///|
fn alarm_label(ev : @ical.Event) -> String {
  if ev.alarm_minutes < 0 {
    ""
  } else if ev.alarm_minutes == 0 {
    "  ⏰ 准时"
  } else if ev.alarm_minutes % 1440 == 0 {
    "  ⏰ 提前 " + (ev.alarm_minutes / 1440).to_string() + " 天"
  } else if ev.alarm_minutes % 60 == 0 {
    "  ⏰ 提前 " + (ev.alarm_minutes / 60).to_string() + " 小时"
  } else {
    "  ⏰ 提前 " + ev.alarm_minutes.to_string() + " 分钟"
  }
}

///|
fn event_time(ev : @ical.Event) -> String {
  if ev.start.hour < 0 {
    return "全天        "
  }
  let start = @ical.pad2(ev.start.hour) + ":" + @ical.pad2(ev.start.minute)
  match ev.end {
    Some(e) if e.hour >= 0 && e.date.to_iso() == ev.start.date.to_iso() =>
      start + "-" + @ical.pad2(e.hour) + ":" + @ical.pad2(e.minute)
    _ => start + "        "
  }
}

///|
fn cmd_events(cal : @ical.Calendar) -> Unit {
  println("共 " + cal.events.length().to_string() + " 个日程")
  let mut idx = 1
  for ev in cal.events {
    println(
      idx.to_string() +
      ". " +
      ev.start.date.to_iso() +
      " " +
      event_time(ev) +
      "  " +
      ev.summary +
      repeat_label(ev) +
      alarm_label(ev),
    )
    idx += 1
  }
}

///|
fn cmd_check(cal : @ical.Calendar, path : String) -> Unit {
  let mut recurring = 0
  let mut with_alarm = 0
  let mut all_day = 0
  for ev in cal.events {
    match ev.rrule {
      Some(_) => recurring += 1
      None => ()
    }
    if ev.alarm_minutes >= 0 {
      with_alarm += 1
    }
    if ev.start.hour < 0 {
      all_day += 1
    }
  }
  println("检查通过: " + path)
  println(
    "日程: " +
    cal.events.length().to_string() +
    "（重复 " +
    recurring.to_string() +
    "，带提醒 " +
    with_alarm.to_string() +
    "，全天 " +
    all_day.to_string() +
    "）",
  )
  println(
    "PRODID: " + (if cal.prodid != "" { cal.prodid } else { "（无）" }),
  )
}

///|
/// 中文名称按显示宽度补到 3 个汉字宽（2 字名补 2 个空格），用于列对齐。
fn cn_pad3(name : String) -> String {
  let sb = StringBuilder()
  sb.write(name)
  let mut i = name.length()
  while i < 3 {
    sb.write("  ")
    i += 1
  }
  sb.to_string()
}

///|
fn cmd_festival(year : Int32) -> Unit {
  let list = @ical.festivals_in_year(year)
  let mut solar_n = 0
  let mut lunar_n = 0
  for item in list {
    if item.2 == "阳历" {
      solar_n += 1
    } else {
      lunar_n += 1
    }
  }
  println(year.to_string() + " 年节日（阳历 + 阴历）")
  for item in list {
    println(
      item.0.to_iso() +
      " " +
      weekday_cn(item.0.weekday()) +
      "  " +
      cn_pad3(item.1) +
      "（" +
      item.2 +
      "）",
    )
  }
  println(
    "共 " +
    list.length().to_string() +
    " 个节日（阳历 " +
    solar_n.to_string() +
    "，阴历 " +
    lunar_n.to_string() +
    "）",
  )
}

///|
fn cmd_agenda(cal : @ical.Calendar, from : @ical.Date, days : Int32) -> Unit {
  let range_end = from.add_days(days - 1)
  println(
    "议程 " +
    from.to_iso() +
    " → " +
    range_end.to_iso() +
    "（" +
    cal.events.length().to_string() +
    " 个日程参与展开）",
  )
  let mut total = 0
  let mut i = 0
  while i < days {
    let day = from.add_days(i)
    let keys : Array[Int32] = []
    let evs : Array[@ical.Event] = []
    for ev in cal.events {
      if ev.dates_between(day, day).length() > 0 {
        let k = if ev.start.hour < 0 {
          -1
        } else {
          ev.start.hour * 60 + ev.start.minute
        }
        keys.push(k)
        evs.push(ev)
      }
    }
    if evs.length() > 0 {
      // 插入排序（同一天的事件数量很少）
      let mut a = 1
      while a < keys.length() {
        let kv = keys[a]
        let evv = evs[a]
        let mut b = a - 1
        while b >= 0 && keys[b] > kv {
          keys[b + 1] = keys[b]
          evs[b + 1] = evs[b]
          b -= 1
        }
        keys[b + 1] = kv
        evs[b + 1] = evv
        a += 1
      }
      println("")
      let flabel = @ical.festival_label(day)
      println(
        day.to_iso() +
        " " +
        weekday_cn(day.weekday()) +
        (if flabel != "" { " · " + flabel } else { "" }),
      )
      for ev in evs {
        total += 1
        println("  " + event_time(ev) + "  " + ev.summary + repeat_label(ev))
      }
    }
    i += 1
  }
  println("")
  if total == 0 {
    println("（这段时间没有日程）")
  } else {
    println("共 " + total.to_string() + " 条发生记录")
  }
  // 区间内节日汇总（即使当天没有日程也标出）
  let fests : Array[String] = []
  let mut di = 0
  while di < days {
    let d0 = from.add_days(di)
    let fl = @ical.festival_label(d0)
    if fl != "" {
      fests.push(d0.to_iso() + " " + fl)
    }
    di += 1
  }
  if fests.length() > 0 {
    println("节日: " + fests.join("；"))
  }
}

///|
fn quick_repeat_label(q : @ical.QuickEvent) -> String {
  match q.to_rrule() {
    None => "不重复"
    Some(r) => {
      let unit = match r.freq {
        Daily => "天"
        Weekly => "周"
        Monthly => "个月"
        Yearly => "年"
      }
      let base = if r.interval > 1 {
        "每 " + r.interval.to_string() + " " + unit
      } else {
        "每" + unit
      }
      base + "（RRULE: " + r.to_value() + "）"
    }
  }
}

///|
fn dur_label(minutes : Int32) -> String {
  if minutes <= 0 {
    return "0 分钟"
  }
  if minutes % 1440 == 0 {
    return (minutes / 1440).to_string() + " 天"
  }
  if minutes % 60 == 0 {
    return (minutes / 60).to_string() + " 小时"
  }
  if minutes > 60 {
    return (minutes / 60).to_string() +
      " 小时 " +
      (minutes % 60).to_string() +
      " 分钟"
  }
  minutes.to_string() + " 分钟"
}

///|
fn cmd_quick(args : Array[String]) -> Unit {
  let mut today = today_utc()
  let mut count = 3
  let mut show_ics = false
  let mut out_path = ""
  let parts : Array[String] = []
  let mut i = 2
  let mut bad = false
  while i < args.length() {
    let a = args[i]
    if a == "--today" && i + 1 < args.length() {
      match @ical.parse_iso_date(args[i + 1]) {
        Some(d) => today = d
        None => {
          println("--today 日期非法（应为 YYYY-MM-DD）: " + args[i + 1])
          bad = true
        }
      }
      i += 2
    } else if a == "--count" && i + 1 < args.length() {
      match to_int(args[i + 1]) {
        Some(n) if n >= 1 && n <= 20 => count = n
        _ => {
          println("--count 需要 1–20 的整数")
          bad = true
        }
      }
      i += 2
    } else if a == "--out" && i + 1 < args.length() {
      out_path = args[i + 1]
      i += 2
    } else if a == "--ics" {
      show_ics = true
      i += 1
    } else if a == "--today" || a == "--count" || a == "--out" {
      println(a + " 缺少参数")
      bad = true
      i += 1
    } else {
      parts.push(a)
      i += 1
    }
  }
  if bad {
    @env.exit(1)
    return
  }
  if parts.length() == 0 {
    println(
      "quick 需要一句话，例如：quickcal quick \"明天下午3点 开会\"",
    )
    @env.exit(1)
    return
  }
  let text = parts.join(" ")
  let q = @ical.parse_quick_add(text, today)
  let hm = if q.hour < 0 {
    "全天"
  } else {
    @ical.pad2(q.hour) + ":" + @ical.pad2(q.minute)
  }
  let ds = q.date.to_iso() + " " + weekday_cn(q.date.weekday())
  println("输入: " + text)
  println("标题: " + q.title)
  println(
    "开始: " +
    ds +
    (if q.hour < 0 { "（全天）" } else { " " + hm }) +
    "（今天=" +
    today.to_iso() +
    "）",
  )
  let fests = @ical.festivals_on(q.date)
  if fests.length() > 0 {
    println("节日: " + fests.join("、"))
  }
  if q.hour >= 0 && q.duration_minutes > 0 {
    println("时长: " + dur_label(q.duration_minutes))
  }
  if q.alarm_minutes >= 0 {
    println(
      "提醒: " +
      (if q.alarm_minutes == 0 {
        "准时"
      } else {
        "提前 " + dur_label(q.alarm_minutes)
      }),
    )
  }
  println("重复: " + quick_repeat_label(q))
  let ev = q.to_event()
  let horizon = today.add_days(366 * 5)
  let occ = ev.dates_between(today, horizon)
  println("未来 " + count.to_string() + " 次:")
  let mut k = 0
  while k < count && k < occ.length() {
    let od = occ[k]
    println(
      "  " +
      (k + 1).to_string() +
      ". " +
      od.to_iso() +
      " " +
      weekday_cn(od.weekday()) +
      (if q.hour < 0 { " 全天" } else { " " + hm }),
    )
    k += 1
  }
  let ics_text = @ical.quick_to_ics(text, today)
  if show_ics {
    println("")
    println(ics_text)
  }
  if out_path != "" {
    @fs.write_string_to_file(out_path, ics_text) catch {
      _ => {
        println("写入文件失败: " + out_path)
        @env.exit(1)
      }
    }
    println("已写入: " + out_path)
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    usage()
    return
  }
  let cmd = args[1]
  if cmd == "help" || cmd == "--help" || cmd == "-h" {
    usage()
    return
  }
  if cmd == "quick" {
    cmd_quick(args)
    return
  }
  if cmd == "version" || cmd == "--version" || cmd == "-V" {
    println("quickcal " + quickcal_version())
    return
  }
  if cmd == "festival" {
    let mut year = today_utc().year
    if args.length() >= 3 {
      match to_int(args[2]) {
        Some(y) if y >= 1901 && y <= 2099 => year = y
        _ => {
          println("年份需要 1901–2099 的整数")
          @env.exit(1)
          return
        }
      }
    }
    if args.length() > 3 {
      println("无法识别的参数: " + args[3])
      @env.exit(1)
      return
    }
    cmd_festival(year)
    return
  }
  if cmd != "agenda" && cmd != "events" && cmd != "check" {
    println("未知命令: " + cmd)
    println("")
    usage()
    @env.exit(1)
    return
  }
  if args.length() < 3 {
    println("缺少输入文件 <file.ics>")
    @env.exit(1)
    return
  }
  let path = args[2]
  if cmd == "check" {
    if args.length() > 3 {
      println("无法识别的参数: " + args[3])
      @env.exit(1)
      return
    }
    if !@fs.path_exists(path) {
      println("文件不存在: " + path)
      @env.exit(1)
      return
    }
    let text = @fs.read_file_to_string(path) catch {
      _ => {
        println("读取文件失败: " + path)
        @env.exit(1)
        ""
      }
    }
    match @ical.parse_ics(text) {
      Ok(cal) => cmd_check(cal, path)
      Err(e) => {
        println("检查失败: " + e)
        @env.exit(1)
      }
    }
    return
  }
  let mut from_s = ""
  let mut days = 7
  let mut i = 3
  let mut bad = false
  while i < args.length() {
    if args[i] == "--from" && i + 1 < args.length() {
      from_s = args[i + 1]
      i += 2
    } else if args[i] == "--days" && i + 1 < args.length() {
      match to_int(args[i + 1]) {
        Some(n) if n >= 1 && n <= 3660 => days = n
        _ => {
          println("--days 需要 1–3660 的整数")
          bad = true
        }
      }
      i += 2
    } else {
      println("无法识别的参数: " + args[i])
      bad = true
      i += 1
    }
  }
  if bad {
    @env.exit(1)
    return
  }
  let from = if from_s == "" {
    today_utc()
  } else {
    match @ical.parse_iso_date(from_s) {
      Some(d) => d
      None => {
        println("--from 日期非法（应为 YYYY-MM-DD）: " + from_s)
        @env.exit(1)
        today_utc()
      }
    }
  }
  if !@fs.path_exists(path) {
    println("文件不存在: " + path)
    @env.exit(1)
    return
  }
  let text = @fs.read_file_to_string(path) catch {
    _ => {
      println("读取文件失败: " + path)
      @env.exit(1)
      ""
    }
  }
  match @ical.parse_ics(text) {
    Ok(cal) =>
      if cmd == "events" {
        cmd_events(cal)
      } else {
        cmd_agenda(cal, from, days)
      }
    Err(e) => {
      println("解析失败: " + e)
      @env.exit(1)
    }
  }
}
