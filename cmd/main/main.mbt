// ical CLI：读取 .ics 文件，打印全部日程或指定区间的议程。
// 用法：
//   moon run cmd/main -- agenda sample/birthday-week.ics --from 2026-12-26 --days 7
//   moon run cmd/main -- events sample/birthday-week.ics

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
  println("ical 0.1.0 —— 基于 X-DGL/ical 的命令行议程工具")
  println("")
  println("用法:")
  println("  ical agenda <file.ics> [--from YYYY-MM-DD] [--days N]")
  println(
    "      按天打印 [from, from+days) 区间内的议程；默认 from=今天(UTC)，days=7",
  )
  println("  ical events <file.ics>")
  println("      列出文件中的全部日程（含重复规则与提醒）")
  println("  ical help")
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
      let base = match r.freq {
        Daily => "每天"
        Weekly => "每周"
        Monthly => "每月"
        Yearly => "每年"
      }
      if r.interval > 1 {
        "  ↻ " + base + "·每 " + r.interval.to_string() + " 次"
      } else {
        "  ↻ " + base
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
      println(day.to_iso() + " " + weekday_cn(day.weekday()))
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
  if cmd != "agenda" && cmd != "events" {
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
