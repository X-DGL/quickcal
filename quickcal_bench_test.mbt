// 基准测试：moon bench --release --target wasm-gc（或 js）
// 覆盖 RRULE 远期窗口展开、ICS 大文件解析/序列化、中文口语解析。
// 黑盒测试：只使用公开 API。

///|
fn bench_date(y : Int32, m : Int32, day : Int32) -> @quickcal.Date {
  @quickcal.Date::new(y, m, day)
}

///|
fn bench_rule(value : String) -> @quickcal.Rrule {
  @quickcal.Rrule::parse(value).unwrap()
}

///|
fn bench_big_ics(n : Int32) -> String {
  let sb = StringBuilder()
  sb.write("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//bench//CN\r\n")
  let mut i = 0
  while i < n {
    sb.write("BEGIN:VEVENT\r\nUID:e")
    sb.write(i.to_string())
    sb.write(
      "@bench\r\nDTSTAMP:20261201T000000Z\r\nDTSTART:20261201T090000\r\nDTEND:20261201T100000\r\nSUMMARY:会议",
    )
    sb.write(i.to_string())
    sb.write(
      "\r\nDESCRIPTION:第一行\\n第二行\\n第三行内容稍长一点用于测试折行与反转义\r\nLOCATION:三楼会议室\r\n",
    )
    if i % 3 == 0 {
      sb.write("RRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR\r\n")
    }
    sb.write(
      "BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:提醒\r\nTRIGGER:-PT15M\r\nEND:VALARM\r\nEND:VEVENT\r\n",
    )
    i += 1
  }
  sb.write("END:VCALENDAR\r\n")
  sb.to_string()
}

///|
test "bench: RRULE 远期窗口展开" (b : @bench.T) {
  let daily = bench_rule("FREQ=DAILY")
  let d_start = bench_date(2000, 1, 1)
  let d_from = bench_date(2026, 1, 1)
  let d_to = bench_date(2026, 12, 31)
  b.bench(name="daily 2000 -> 2026 全年", () => {
    b.keep(daily.expand(d_start, d_from, d_to))
  })
  let weekly = bench_rule("FREQ=WEEKLY;BYDAY=MO,WE,FR")
  let w_start = bench_date(2010, 1, 4)
  let w_from = bench_date(2026, 12, 1)
  let w_to = bench_date(2026, 12, 31)
  b.bench(name="weekly MWF 2010 -> 2026-12", () => {
    b.keep(weekly.expand(w_start, w_from, w_to))
  })
  let monthly = bench_rule("FREQ=MONTHLY;BYMONTHDAY=15")
  let m_start = bench_date(1990, 1, 15)
  b.bench(name="monthly 15th 1990 -> 2026", () => {
    b.keep(monthly.expand(m_start, d_from, d_to))
  })
  let yearly = bench_rule("FREQ=YEARLY")
  let y_start = bench_date(1990, 10, 1)
  b.bench(name="yearly 1990 -> 2026-12", () => {
    b.keep(
      yearly.expand(y_start, bench_date(2026, 12, 26), bench_date(2027, 1, 5)),
    )
  })
  let count_daily = bench_rule("FREQ=DAILY;COUNT=100000")
  b.bench(name="daily COUNT=100000 far window", () => {
    b.keep(count_daily.expand(d_start, d_from, d_to))
  })
}

///|
test "bench: ICS 解析与序列化" (b : @bench.T) {
  let text = bench_big_ics(500)
  b.bench(name="parse 500 events", () => {
    match @quickcal.parse_ics(text) {
      Ok(cal) => b.keep(cal)
      Err(_) => ()
    }
  })
  b.bench(name="to_ics 500 events", () => {
    match @quickcal.parse_ics(text) {
      Ok(cal) => b.keep(cal.to_ics())
      Err(_) => ()
    }
  })
}

///|
test "bench: 子步骤分解" (b : @bench.T) {
  let text = bench_big_ics(500)
  b.bench(name="unfold_lines 500 events", () => {
    b.keep(@quickcal.unfold_lines(text))
  })
  let summary_line = "SUMMARY:会议123456"
  b.bench(name="parse_content_line x2000", () => {
    let mut i = 0
    while i < 2000 {
      ignore(@quickcal.parse_content_line(summary_line))
      i += 1
    }
  })
  b.bench(name="parse_time_value x2000", () => {
    let mut i = 0
    while i < 2000 {
      match @quickcal.parse_time_value("20261201T090000", false) {
        Ok(t) => b.keep(t)
        Err(_) => ()
      }
      i += 1
    }
  })
  b.bench(name="fold_line x2000", () => {
    let mut i = 0
    while i < 2000 {
      b.keep(@quickcal.fold_line(summary_line))
      i += 1
    }
  })
  b.bench(name="escape_text x2000", () => {
    let mut i = 0
    while i < 2000 {
      b.keep(@quickcal.escape_text(summary_line))
      i += 1
    }
  })
}

///|
test "bench: 中文口语解析" (b : @bench.T) {
  let today = bench_date(2026, 12, 26)
  b.bench(name="quick 1000 句", () => {
    let mut i = 0
    let mut acc = ""
    while i < 1000 {
      let q = @quickcal.parse_quick_add(
        "明天下午3点到5点 开会 提前15分钟", today,
      )
      acc = q.title
      i += 1
    }
    b.keep(acc)
  })
}
