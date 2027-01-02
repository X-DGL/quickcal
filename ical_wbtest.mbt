// 白盒单元测试（可访问包内私有函数）。运行：moon test

///|
fn iso_list(ds : Array[Date]) -> String {
  let parts : Array[String] = []
  for d in ds {
    parts.push(d.to_iso())
  }
  parts.join(",")
}

///|
fn opt_str(o : String?) -> String {
  match o {
    Some(x) => x
    None => "None"
  }
}

///|
fn ints_join(a : Array[Int32]) -> String {
  let parts : Array[String] = []
  for x in a {
    parts.push(x.to_string())
  }
  parts.join(",")
}

///|
fn opt_int_str(o : Int32?) -> String {
  match o {
    Some(x) => x.to_string()
    None => "None"
  }
}

///|
fn starts_with_str(s : String, p : String) -> Bool {
  let cs = s.to_array()
  let ps = p.to_array()
  if cs.length() < ps.length() {
    return false
  }
  let mut i = 0
  while i < ps.length() {
    if cs[i] != ps[i] {
      return false
    }
    i += 1
  }
  true
}

///|
fn physical_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  for part in str_split(text, '\n') {
    let cs = part.to_array()
    let n = cs.length()
    let m = if n > 0 && cs[n - 1] == '\r' { n - 1 } else { n }
    let sb = StringBuilder()
    let mut i = 0
    while i < m {
      sb.write(cs[i])
      i += 1
    }
    let line = sb.to_string()
    if line != "" {
      out.push(line)
    }
  }
  out
}

///|
fn d(iso : String) -> Date {
  match parse_iso_date(iso) {
    Some(x) => x
    None => { year: 1, month: 1, day: 1, }
  }
}

///|
test "date: 星期与基准日" {
  inspect(d("2026-12-26").weekday(), content="6")
  inspect(d("2026-12-21").weekday(), content="1")
  inspect(d("1970-01-01").weekday(), content="4")
  inspect(d("2026-12-26").to_days(), content="20813")
  inspect(d("2000-01-01").to_days(), content="10957")
}

///|
test "date: 加减天数与闰年" {
  inspect(d("2026-12-31").add_days(1).to_iso(), content="2027-01-01")
  inspect(d("2024-02-28").add_days(1).to_iso(), content="2024-02-29")
  inspect(d("2026-02-28").add_days(1).to_iso(), content="2026-03-01")
  inspect(d("2000-02-28").add_days(1).to_iso(), content="2000-02-29")
  inspect(d("1900-02-28").add_days(1).to_iso(), content="1900-03-01")
  inspect(days_in_month(2024, 2), content="29")
  inspect(days_in_month(2026, 2), content="28")
}

///|
test "date: 60 年逐日往返一致" {
  let mut cur = d("1990-01-01")
  let mut bad = 0
  for _i in 0..<21915 {
    let back = cur.to_days() |> from_days
    if back.to_iso() != cur.to_iso() {
      bad += 1
    }
    cur = cur.add_days(1)
  }
  inspect(bad, content="0")
}

///|
test "date: 解析与格式化" {
  inspect(d("2026-12-26").to_basic(), content="20261226")
  inspect(parse_iso_date("2026-02-30") is None, content="true")
  inspect(parse_iso_date("2026-13-01") is None, content="true")
  inspect(
    parse_iso_date("2026-12-26") is Some(x) && x.to_iso() == "2026-12-26",
    content="true",
  )
  inspect(
    parse_basic_date("20261226") is Some(x) && x.to_iso() == "2026-12-26",
    content="true",
  )
  inspect(parse_basic_date("20261") is None, content="true")
  inspect(parse_basic_date("20261301") is None, content="true")
  inspect({ year: 2026, month: 12, day: 26, }.is_valid(), content="true")
  inspect({ year: 2026, month: 2, day: 29, }.is_valid(), content="false")
}

///|
test "rrule: 解析字段与错误" {
  let rr = Rrule::parse("FREQ=WEEKLY;INTERVAL=2;BYDAY=FR,MO;COUNT=5")
  match rr {
    Ok(r) => {
      inspect(r.freq == Weekly, content="true")
      inspect(r.interval, content="2")
      inspect(r.count, content="5")
      inspect(ints_join(r.byday), content="1,5")
      inspect(
        r.to_value(),
        content="FREQ=WEEKLY;INTERVAL=2;COUNT=5;BYDAY=MO,FR",
      )
    }
    Err(_) => inspect("err", content="ok")
  }
  match Rrule::parse("FREQ=DAILY;UNTIL=20261231T235959Z") {
    Ok(r) =>
      inspect(r.until is Some(u) && u.to_iso() == "2026-12-31", content="true")
    Err(_) => inspect("err", content="ok")
  }
  match Rrule::parse("INTERVAL=2") {
    Ok(_) => inspect("ok", content="err")
    Err(e) => inspect(e, content="RRULE 缺少 FREQ")
  }
  match Rrule::parse("FREQ=HOURLY") {
    Ok(_) => inspect("ok", content="err")
    Err(e) => inspect(e, content="不支持的 FREQ: HOURLY")
  }
  match Rrule::parse("FREQ=DAILY;INTERVAL=0") {
    Ok(_) => inspect("ok", content="err")
    Err(e) => inspect(e, content="INTERVAL 必须为正整数: 0")
  }
  match Rrule::parse("FREQ=WEEKLY;BYDAY=XX") {
    Ok(_) => inspect("ok", content="err")
    Err(e) => inspect(e, content="不支持的 BYDAY 项: XX")
  }
  match Rrule::parse("FREQ=YEARLY;BYMONTH=3") {
    Ok(r) => inspect(r.to_value(), content="FREQ=YEARLY;BYMONTH=3")
    Err(e) => inspect(e, content="ok")
  }
}

///|
test "rrule: DAILY 展开" {
  let r1 = Rrule::parse("FREQ=DAILY;COUNT=3").unwrap()
  inspect(
    iso_list(r1.expand(d("2026-12-26"), d("2026-01-01"), d("2027-12-31"))),
    content="2026-12-26,2026-12-27,2026-12-28",
  )
  let r2 = Rrule::parse("FREQ=DAILY;INTERVAL=2").unwrap()
  inspect(
    iso_list(r2.expand(d("2026-12-26"), d("2026-12-28"), d("2027-01-02"))),
    content="2026-12-28,2026-12-30,2027-01-01",
  )
  let r3 = Rrule::parse("FREQ=DAILY;UNTIL=20261228").unwrap()
  inspect(
    iso_list(r3.expand(d("2026-12-26"), d("2026-12-01"), d("2027-12-31"))),
    content="2026-12-26,2026-12-27,2026-12-28",
  )
  // COUNT 从 DTSTART 起算：窗口截断不影响计数
  let r4 = Rrule::parse("FREQ=DAILY;COUNT=5").unwrap()
  inspect(
    iso_list(r4.expand(d("2026-12-26"), d("2026-12-28"), d("2027-12-31"))),
    content="2026-12-28,2026-12-29,2026-12-30",
  )
  // 窗口内没有发生
  inspect(
    iso_list(r1.expand(d("2026-12-26"), d("2027-06-01"), d("2027-06-30"))),
    content="",
  )
}

///|
test "rrule: WEEKLY 展开（含 BYDAY 与间隔）" {
  let r1 = Rrule::parse("FREQ=WEEKLY;BYDAY=MO,WE,FR;COUNT=5").unwrap()
  inspect(
    iso_list(r1.expand(d("2026-12-21"), d("2026-01-01"), d("2027-12-31"))),
    content="2026-12-21,2026-12-23,2026-12-25,2026-12-28,2026-12-30",
  )
  let r2 = Rrule::parse("FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE,FR").unwrap()
  inspect(
    iso_list(r2.expand(d("2026-12-21"), d("2026-12-21"), d("2027-01-15"))),
    content="2026-12-21,2026-12-23,2026-12-25,2027-01-04,2027-01-06,2027-01-08",
  )
  // 没有 BYDAY：沿用 DTSTART 的星期
  let r3 = Rrule::parse("FREQ=WEEKLY;COUNT=3").unwrap()
  inspect(
    iso_list(r3.expand(d("2026-12-26"), d("2026-01-01"), d("2027-12-31"))),
    content="2026-12-26,2027-01-02,2027-01-09",
  )
  // DTSTART 当周早于起始日的 BYDAY 不发生也不计数
  let r4 = Rrule::parse("FREQ=WEEKLY;BYDAY=MO,FR;COUNT=3").unwrap()
  inspect(
    iso_list(r4.expand(d("2026-12-26"), d("2026-12-01"), d("2027-12-31"))),
    content="2026-12-28,2027-01-01,2027-01-04",
  )
}

///|
test "rrule: MONTHLY 展开（31 号跳过小月）" {
  let r1 = Rrule::parse("FREQ=MONTHLY;COUNT=4").unwrap()
  inspect(
    iso_list(r1.expand(d("2026-01-31"), d("2026-01-01"), d("2027-12-31"))),
    content="2026-01-31,2026-03-31,2026-05-31,2026-07-31",
  )
  let r2 = Rrule::parse("FREQ=MONTHLY;BYMONTHDAY=1,15;COUNT=5").unwrap()
  inspect(
    iso_list(r2.expand(d("2026-12-26"), d("2026-01-01"), d("2027-12-31"))),
    content="2027-01-01,2027-01-15,2027-02-01,2027-02-15,2027-03-01",
  )
  let r3 = Rrule::parse("FREQ=MONTHLY;INTERVAL=2;BYMONTHDAY=10").unwrap()
  inspect(
    iso_list(r3.expand(d("2026-11-10"), d("2026-11-01"), d("2027-06-01"))),
    content="2026-11-10,2027-01-10,2027-03-10,2027-05-10",
  )
}

///|
test "rrule: YEARLY 展开（2 月 29 日只在闰年）" {
  let r1 = Rrule::parse("FREQ=YEARLY;COUNT=3").unwrap()
  inspect(
    iso_list(r1.expand(d("2024-02-29"), d("2024-01-01"), d("2040-12-31"))),
    content="2024-02-29,2028-02-29,2032-02-29",
  )
  let r2 = Rrule::parse("FREQ=YEARLY;INTERVAL=2").unwrap()
  inspect(
    iso_list(r2.expand(d("2026-10-01"), d("2026-01-01"), d("2031-12-31"))),
    content="2026-10-01,2028-10-01,2030-10-01",
  )
  let r3 = Rrule::parse("FREQ=YEARLY;UNTIL=20281231").unwrap()
  inspect(
    iso_list(r3.expand(d("2026-03-05"), d("2026-01-01"), d("2030-12-31"))),
    content="2026-03-05,2027-03-05,2028-03-05",
  )
}

///|
test "ics: 解折与折行" {
  let text = "BEGIN:VEVENT\r\nDESCRIPTION:第一行\r\n 续行内容\r\n\tTab 续行\r\nSUMMARY:标题\r\nEND:VEVENT"
  let lines = unfold_lines(text)
  inspect(lines.length(), content="4")
  inspect(lines[1], content="DESCRIPTION:第一行续行内容Tab 续行")
  let folded = fold_line(
    "DESCRIPTION:一二三四五六七八九十一二三四五六七八九十一二三四五六七八九十",
  )
  inspect(folded.contains("\r\n "), content="true")
  // 折行后每一物理行不超过 75 字节
  let cs = folded.to_array()
  let mut max_bytes = 0
  let mut cur_bytes = 0
  let mut i = 0
  while i < cs.length() {
    if cs[i] == '\r' && i + 1 < cs.length() && cs[i + 1] == '\n' {
      if cur_bytes > max_bytes {
        max_bytes = cur_bytes
      }
      cur_bytes = 0
      i += 2
    } else {
      cur_bytes += byte_len(cs[i])
      i += 1
    }
  }
  if cur_bytes > max_bytes {
    max_bytes = cur_bytes
  }
  inspect(max_bytes <= 75, content="true")
}

///|
test "ics: 文本转义与反转义" {
  let s = "周会; 带, 逗号\\反斜杠\n第二行"
  let e = escape_text(s)
  inspect(e, content="周会\\; 带\\, 逗号\\\\反斜杠\\n第二行")
  inspect(unescape_text(e), content=s)
}

///|
test "ics: 内容行解析（参数、引号、冒号）" {
  let p1 = parse_content_line("DTSTART;TZID=Asia/Shanghai:20261226T093000").unwrap()
  inspect(p1.name, content="DTSTART")
  inspect(p1.value, content="20261226T093000")
  inspect(opt_str(p1.param("TZID")), content="Asia/Shanghai")
  let p2 = parse_content_line(
    "ATTENDEE;CN=\"Doe, John; Jr\";ROLE=REQ-PARTICIPANT:mailto:john@example.com",
  ).unwrap()
  inspect(p2.name, content="ATTENDEE")
  inspect(opt_str(p2.param("CN")), content="Doe, John; Jr")
  inspect(opt_str(p2.param("ROLE")), content="REQ-PARTICIPANT")
  inspect(p2.value, content="mailto:john@example.com")
  inspect(parse_content_line("no colon here") is None, content="true")
  inspect(parse_content_line(":no name") is None, content="true")
}

///|
test "ics: 时间值解析" {
  let t1 = parse_time_value("20261226T093000Z", false).unwrap()
  inspect(t1.hour, content="9")
  inspect(t1.minute, content="30")
  inspect(t1.second, content="0")
  inspect(t1.utc, content="true")
  let t2 = parse_time_value("20261226", false).unwrap()
  inspect(t2.hour, content="-1")
  let t3 = parse_time_value("20261226T0930", false).unwrap()
  inspect(t3.minute, content="30")
  let t4 = parse_time_value("20261226T093000", true).unwrap()
  inspect(t4.hour, content="-1")
  inspect(parse_time_value("20260230", false) is Err(_), content="true")
  inspect(parse_time_value("20261226T250000", false) is Err(_), content="true")
  inspect(parse_time_value("20261226X093000", false) is Err(_), content="true")
  inspect(parse_time_value("20261226Z", false) is Err(_), content="true")
}

///|
test "ics: TRIGGER 时长" {
  inspect(opt_int_str(parse_trigger_minutes("-PT15M")), content="15")
  inspect(opt_int_str(parse_trigger_minutes("-P1D")), content="1440")
  inspect(opt_int_str(parse_trigger_minutes("-PT1H30M")), content="90")
  inspect(opt_int_str(parse_trigger_minutes("-P1W")), content="10080")
  inspect(opt_int_str(parse_trigger_minutes("PT5M")), content="0")
  inspect(opt_int_str(parse_trigger_minutes("-PT30S")), content="0")
  inspect(opt_int_str(parse_trigger_minutes("garbage")), content="None")
  inspect(opt_int_str(parse_trigger_minutes("20261226T093000Z")), content="0")
}

///|
fn sample_ics() -> String {
  let lines = [
    "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Test//CN", "BEGIN:VEVENT", "UID:ev-1@example.com",
    "DTSTART;TZID=Asia/Shanghai:20261228T093000", "DTEND;TZID=Asia/Shanghai:20261228T103000",
    "SUMMARY:项目周会\\, 带规划", "DESCRIPTION:第一行\\n第二行长文本用于测试折行与反转义\\; 带分号",
    " \t续行", "LOCATION:会议室 A", "RRULE:FREQ=WEEKLY;INTERVAL=1;BYDAY=MO",
    "BEGIN:VALARM", "ACTION:DISPLAY", "TRIGGER:-PT15M", "END:VALARM", "END:VEVENT",
    "BEGIN:VEVENT", "UID:ev-2@example.com", "DTSTART;VALUE=DATE:20261229", "SUMMARY:生日",
    "RRULE:FREQ=YEARLY", "BEGIN:VALARM", "ACTION:DISPLAY", "TRIGGER:-P1D", "END:VALARM",
    "END:VEVENT", "END:VCALENDAR",
  ]
  lines.join("\r\n")
}

///|
test "ics: 解析完整样例" {
  let cal = parse_ics(sample_ics()).unwrap()
  inspect(cal.prodid, content="-//Test//CN")
  inspect(cal.events.length(), content="2")
  let e1 = cal.events[0]
  inspect(e1.uid, content="ev-1@example.com")
  inspect(e1.summary, content="项目周会, 带规划")
  inspect(e1.location, content="会议室 A")
  inspect(
    e1.description.contains(
      "第二行长文本用于测试折行与反转义; 带分号",
    ),
    content="true",
  )
  inspect(e1.start.date.to_iso(), content="2026-12-28")
  inspect(e1.start.hour, content="9")
  inspect(e1.start.minute, content="30")
  inspect(e1.start.utc, content="false")
  inspect(e1.alarm_minutes, content="15")
  inspect(
    e1.rrule is Some(r) && r.freq == Weekly && ints_join(r.byday) == "1",
    content="true",
  )
  match e1.end {
    Some(t) => inspect(t.hour, content="10")
    None => inspect("none", content="end")
  }
  let e2 = cal.events[1]
  inspect(e2.start.hour, content="-1")
  inspect(e2.start.date.to_iso(), content="2026-12-29")
  inspect(e2.alarm_minutes, content="1440")
  inspect(e2.rrule is Some(r) && r.freq == Yearly, content="true")
  // 发生日期：周会每周一
  inspect(
    e1.dates_between(d("2026-12-01"), d("2027-01-15")).length(),
    content="3",
  )
  inspect(
    iso_list(e1.dates_between(d("2026-12-01"), d("2027-01-15"))),
    content="2026-12-28,2027-01-04,2027-01-11",
  )
  inspect(
    iso_list(e2.dates_between(d("2026-01-01"), d("2029-12-31"))),
    content="2026-12-29,2027-12-29,2028-12-29,2029-12-29",
  )
}

///|
test "ics: 错误输入给出明确错误" {
  match
    parse_ics(
      "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:无时间\r\nEND:VEVENT\r\nEND:VCALENDAR",
    ) {
    Ok(_) => inspect("ok", content="err")
    Err(e) => inspect(e, content="VEVENT 缺少 DTSTART")
  }
  match
    parse_ics(
      "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:20260230\r\nEND:VEVENT\r\nEND:VCALENDAR",
    ) {
    Ok(_) => inspect("ok", content="err")
    Err(e) => inspect(e, content="DTSTART: 时间值日期不存在: 20260230")
  }
  match
    parse_ics(
      "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:20261226\r\nSUMMARY:a\r\nRRULE:FREQ=HOURLY\r\nEND:VEVENT\r\nEND:VCALENDAR",
    ) {
    Ok(_) => inspect("ok", content="err")
    Err(e) => inspect(e, content="RRULE: 不支持的 FREQ: HOURLY")
  }
  match parse_ics("随便一段文字\r\n不是日历") {
    Ok(_) => inspect("ok", content="err")
    Err(e) =>
      inspect(
        e,
        content="缺少 BEGIN:VCALENDAR，不是有效的 iCalendar 文本",
      )
  }
  match
    parse_ics(
      "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:20261226T090000\r\nDURATION:PP\r\nEND:VEVENT\r\nEND:VCALENDAR",
    ) {
    Ok(_) => inspect("ok", content="err")
    Err(e) => inspect(e, content="DURATION: 时长格式非法: PP")
  }
}

///|
test "ics: DURATION 推导结束时间（含跨日与全天）" {
  let cal = parse_ics(
    "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:20261228T233000\r\nDURATION:PT2H\r\nSUMMARY:夜聊\r\nEND:VEVENT\r\nBEGIN:VEVENT\r\nDTSTART;VALUE=DATE:20261229\r\nDURATION:P3D\r\nSUMMARY:出差\r\nEND:VEVENT\r\nEND:VCALENDAR",
  ).unwrap()
  let e1 = cal.events[0]
  match e1.end {
    Some(t) => {
      inspect(t.date.to_iso(), content="2026-12-29")
      inspect(t.hour, content="1")
      inspect(t.minute, content="30")
    }
    None => inspect("none", content="end")
  }
  let e2 = cal.events[1]
  match e2.end {
    Some(t) => {
      inspect(t.date.to_iso(), content="2027-01-01")
      inspect(t.hour, content="-1")
    }
    None => inspect("none", content="end")
  }
  inspect(opt_int_str(parse_duration_minutes("-PT1H30M")), content="-90")
  inspect(opt_int_str(parse_duration_minutes("P1DT2H")), content="1560")
  inspect(opt_int_str(parse_duration_minutes("P")), content="None")
  inspect(opt_int_str(parse_duration_minutes("PT")), content="None")
}

///|
test "ics: 缺少 UID 时导出仍保持唯一" {
  let e : Event = {
    uid: "",
    summary: "无 UID",
    description: "",
    location: "",
    start: { date: d("2026-12-30"), hour: 8, minute: 0, second: 0, utc: false, },
    end: None,
    rrule: None,
    exdates: [],
    alarm_minutes: -1,
  }
  let cal : Calendar = { prodid: "", events: [e, e, e], }
  let back = parse_ics(cal.to_ics()).unwrap()
  inspect(back.prodid, content="-//X-DGL//quickcal//CN")
  inspect(back.events.length(), content="3")
  let u0 = back.events[0].uid
  inspect(u0 != "", content="true")
  inspect(u0 != back.events[1].uid, content="true")
  inspect(back.events[1].uid != back.events[2].uid, content="true")
}

///|
test "ics: 生成并往返（含折行、转义、重复、提醒）" {
  let ev1 : Event = {
    uid: "rt-1@x",
    summary: "周会; 带, 逗号\\斜杠",
    description: "第一行\n第二行 这是一段足够长的描述文字用来验证超过七十五个 UTF-8 字节之后会被正确折行并在解析时还原成同一段文本",
    location: "线上",
    start: {
      date: d("2026-12-28"),
      hour: 9,
      minute: 30,
      second: 0,
      utc: false,
    },
    end: Some({
      date: d("2026-12-28"),
      hour: 10,
      minute: 30,
      second: 0,
      utc: false,
    }),
    rrule: Some(
      Rrule::parse("FREQ=WEEKLY;INTERVAL=2;COUNT=5;BYDAY=MO,WE").unwrap(),
    ),
    exdates: [],
    alarm_minutes: 15,
  }
  let ev2 : Event = {
    uid: "rt-2@x",
    summary: "生日",
    description: "",
    location: "",
    start: {
      date: d("2026-12-29"),
      hour: -1,
      minute: 0,
      second: 0,
      utc: false,
    },
    end: None,
    rrule: Some(Rrule::parse("FREQ=YEARLY").unwrap()),
    exdates: [],
    alarm_minutes: 1440,
  }
  let cal : Calendar = { prodid: "-//X-DGL//ical//CN", events: [ev1, ev2], }
  let text = cal.to_ics()
  // 每行不超过 75 字节
  let lines = physical_lines(text)
  let mut too_long = 0
  for l in lines {
    let mut bytes = 0
    for c in l.to_array() {
      bytes += byte_len(c)
    }
    if bytes > 75 {
      too_long += 1
    }
  }
  inspect(too_long, content="0")
  let back = parse_ics(text).unwrap()
  inspect(back.events.length(), content="2")
  let b1 = back.events[0]
  inspect(b1.summary == ev1.summary, content="true")
  inspect(b1.description == ev1.description, content="true")
  inspect(b1.location, content="线上")
  inspect(b1.start.date.to_iso(), content="2026-12-28")
  inspect(b1.start.hour, content="9")
  inspect(b1.alarm_minutes, content="15")
  inspect(b1.rrule == ev1.rrule, content="true")
  inspect(b1.end is Some(t) && t.hour == 10 && t.minute == 30, content="true")
  let b2 = back.events[1]
  inspect(b2.start.hour, content="-1")
  inspect(b2.start.date.to_iso(), content="2026-12-29")
  inspect(b2.rrule == ev2.rrule, content="true")
  inspect(b2.alarm_minutes, content="1440")
  // 没有 DTEND 的全天日程默认结束于次日
  inspect(text.contains("DTEND;VALUE=DATE:20261230"), content="true")
  // 结构稳定：再序列化一次应与第一次完全相同（DTSTAMP 在同一秒内不变，用前缀行比较替代）
  let back_text = back.to_ics()
  let a = physical_lines(text)
  let b = physical_lines(back_text)
  inspect(a.length(), content=b.length().to_string())
  let mut diff = 0
  let mut i = 0
  while i < a.length() {
    if !(starts_with_str(a[i], "DTSTAMP") || starts_with_str(b[i], "DTSTAMP")) {
      if a[i] != b[i] {
        diff += 1
      }
    }
    i += 1
  }
  inspect(diff, content="0")
}

///|
test "ics: 单次日程日期窗口" {
  let ev : Event = {
    uid: "",
    summary: "单次",
    description: "",
    location: "",
    start: { date: d("2026-12-26"), hour: 8, minute: 0, second: 0, utc: false, },
    end: None,
    rrule: None,
    exdates: [],
    alarm_minutes: -1,
  }
  inspect(
    iso_list(ev.dates_between(d("2026-12-26"), d("2026-12-26"))),
    content="2026-12-26",
  )
  inspect(
    iso_list(ev.dates_between(d("2026-12-27"), d("2026-12-31"))),
    content="",
  )
}

///|
test "rrule: 窗口跳跃等价（COUNT / UNTIL / INTERVAL / BYDAY）" {
  // DAILY + COUNT：从中间窗口查，之前的发生仍占计数
  let r1 = Rrule::parse("FREQ=DAILY;COUNT=5").unwrap()
  inspect(
    iso_list(r1.expand(d("2026-12-20"), d("2026-12-24"), d("2026-12-31"))),
    content="2026-12-24",
  )
  let r2 = Rrule::parse("FREQ=DAILY;COUNT=3").unwrap()
  inspect(
    iso_list(r2.expand(d("2026-12-20"), d("2026-12-24"), d("2026-12-31"))),
    content="",
  )
  // DAILY + INTERVAL + UNTIL
  let r3 = Rrule::parse("FREQ=DAILY;INTERVAL=2;UNTIL=20260115").unwrap()
  inspect(
    iso_list(r3.expand(d("2026-01-01"), d("2026-01-10"), d("2026-01-20"))),
    content="2026-01-11,2026-01-13,2026-01-15",
  )
  // UNTIL 早于 from：结果为空
  let r4 = Rrule::parse("FREQ=DAILY;UNTIL=20260105").unwrap()
  inspect(
    iso_list(r4.expand(d("2026-01-01"), d("2026-01-10"), d("2026-01-20"))),
    content="",
  )
  // WEEKLY 远期窗口
  let r5 = Rrule::parse("FREQ=WEEKLY;BYDAY=MO,WE,FR").unwrap()
  inspect(
    iso_list(r5.expand(d("2010-01-04"), d("2026-12-01"), d("2026-12-31"))),
    content="2026-12-02,2026-12-04,2026-12-07,2026-12-09,2026-12-11,2026-12-14,2026-12-16,2026-12-18,2026-12-21,2026-12-23,2026-12-25,2026-12-28,2026-12-30",
  )
  // WEEKLY + COUNT：跳跃后计数正确（首周早于 DTSTART 的 MO 不计数）
  let r6 = Rrule::parse("FREQ=WEEKLY;BYDAY=MO,WE;COUNT=5").unwrap()
  inspect(
    iso_list(r6.expand(d("2026-12-02"), d("2026-12-10"), d("2026-12-20"))),
    content="2026-12-14,2026-12-16",
  )
  // WEEKLY + COUNT 在窗口前已耗尽
  let r7 = Rrule::parse("FREQ=WEEKLY;BYDAY=MO,WE;COUNT=10").unwrap()
  inspect(
    iso_list(r7.expand(d("2010-01-04"), d("2026-01-05"), d("2026-01-18"))),
    content="",
  )
  // MONTHLY + INTERVAL 跳跃
  let r8 = Rrule::parse("FREQ=MONTHLY;INTERVAL=3").unwrap()
  inspect(
    iso_list(r8.expand(d("2026-01-15"), d("2026-05-01"), d("2026-12-31"))),
    content="2026-07-15,2026-10-15",
  )
  // MONTHLY + COUNT 在窗口前已耗尽
  let r9 = Rrule::parse("FREQ=MONTHLY;COUNT=3").unwrap()
  inspect(
    iso_list(r9.expand(d("2026-01-15"), d("2026-06-01"), d("2026-12-31"))),
    content="",
  )
  // MONTHLY + UNTIL
  let r10 = Rrule::parse("FREQ=MONTHLY;BYMONTHDAY=15;UNTIL=20260430").unwrap()
  inspect(
    iso_list(r10.expand(d("2026-01-15"), d("2026-03-01"), d("2026-12-31"))),
    content="2026-03-15,2026-04-15",
  )
  // YEARLY 远期窗口 / COUNT 耗尽
  let r11 = Rrule::parse("FREQ=YEARLY").unwrap()
  inspect(
    iso_list(r11.expand(d("1990-10-01"), d("2027-01-01"), d("2027-12-31"))),
    content="2027-10-01",
  )
  let r12 = Rrule::parse("FREQ=YEARLY;COUNT=3").unwrap()
  inspect(
    iso_list(r12.expand(d("2020-10-01"), d("2026-01-01"), d("2026-12-31"))),
    content="",
  )
}

///|
test "ics: 快速路径边界（emoji 折行 / 小写输入）" {
  // 含 emoji（代理对）的长行：折行后再解折应还原
  let mut long = "SUMMARY:"
  let mut i = 0
  while i < 20 {
    long = long + "😀会议"
    i += 1
  }
  let folded = fold_line(long)
  inspect(folded.contains("\r\n "), content="true")
  let back = unfold_lines(folded)
  inspect(back.length(), content="1")
  inspect(back[0] == long, content="true")
  // 小写日历文件也能解析
  let cal = parse_ics(
    "begin:vcalendar\r\nbegin:vevent\r\nuid:low\r\ndtstart:20261226t090000z\r\nsummary:小写\r\nend:vevent\r\nend:vcalendar",
  ).unwrap()
  inspect(cal.events.length(), content="1")
  inspect(cal.events[0].summary, content="小写")
  inspect(cal.events[0].start.hour, content="9")
  inspect(cal.events[0].start.utc, content="true")
  // parse_time_value 接受小写 t / z
  let t = parse_time_value("20261201t090000z", false).unwrap()
  inspect(t.hour, content="9")
  inspect(t.utc, content="true")
  let p = parse_content_line("dtstart;value=date:20261226").unwrap()
  inspect(p.name, content="DTSTART")
  inspect(opt_str(p.param("VALUE")), content="date")
  inspect(p.value, content="20261226")
  // 反转义：反斜杠后跟 emoji 代理对要完整保留；行尾孤立反斜杠原样保留
  inspect(unescape_text("前\\😀后"), content="前😀后")
  inspect(unescape_text("尾\\"), content="尾\\")
}

///|
test "rrule: MONTHLY BYDAY（普通与带序号）" {
  // 每月第 2 个周二
  let r1 = Rrule::parse("FREQ=MONTHLY;BYDAY=2TU").unwrap()
  inspect(r1.to_value(), content="FREQ=MONTHLY;BYDAY=2TU")
  inspect(
    iso_list(r1.expand(d("2026-12-08"), d("2026-12-01"), d("2027-02-28"))),
    content="2026-12-08,2027-01-12,2027-02-09",
  )
  // 每月最后一个周五
  let r2 = Rrule::parse("FREQ=MONTHLY;BYDAY=-1FR").unwrap()
  inspect(r2.to_value(), content="FREQ=MONTHLY;BYDAY=-1FR")
  inspect(
    iso_list(r2.expand(d("2026-12-25"), d("2026-12-01"), d("2027-01-31"))),
    content="2026-12-25,2027-01-29",
  )
  // 普通 BYDAY：当月所有周一
  let r3 = Rrule::parse("FREQ=MONTHLY;BYDAY=MO").unwrap()
  inspect(
    iso_list(r3.expand(d("2026-12-07"), d("2026-12-01"), d("2026-12-31"))),
    content="2026-12-07,2026-12-14,2026-12-21,2026-12-28",
  )
  // 第 5 个周一在只有 4 个周一的月份跳过
  let r4 = Rrule::parse("FREQ=MONTHLY;BYDAY=5MO").unwrap()
  inspect(
    iso_list(r4.expand(d("2027-03-29"), d("2027-01-01"), d("2027-05-31"))),
    content="2027-03-29,2027-05-31",
  )
  // COUNT 与带序号 BYDAY 组合（计数从 DTSTART 起算）
  let r5 = Rrule::parse("FREQ=MONTHLY;BYDAY=2TU;COUNT=2").unwrap()
  inspect(
    iso_list(r5.expand(d("2026-12-08"), d("2027-01-01"), d("2027-12-31"))),
    content="2027-01-12",
  )
  // BYMONTHDAY 与 BYDAY 取交集（黑色星期五：13 号且周五）
  let r6 = Rrule::parse("FREQ=MONTHLY;BYMONTHDAY=13;BYDAY=FR").unwrap()
  inspect(
    iso_list(r6.expand(d("2026-03-13"), d("2026-03-01"), d("2026-06-30"))),
    content="2026-03-13",
  )
  // 解析：+1FR 规范化为 1FR；小写可接受；非法序号/频率受限报错
  let r7 = Rrule::parse("FREQ=MONTHLY;BYDAY=+1FR").unwrap()
  inspect(r7.to_value(), content="FREQ=MONTHLY;BYDAY=1FR")
  let r8 = Rrule::parse("FREQ=MONTHLY;BYDAY=2tu").unwrap()
  inspect(r8.to_value(), content="FREQ=MONTHLY;BYDAY=2TU")
  inspect(Rrule::parse("FREQ=MONTHLY;BYDAY=6MO") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=MONTHLY;BYDAY=0MO") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=MONTHLY;BYDAY=2XX") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=WEEKLY;BYDAY=2TU") is Err(_), content="true")
}

///|
test "rrule: 解析错误、宽容项与 to_value/expand 边界" {
  // 解析错误
  inspect(Rrule::parse("FREQ=DAILY;BAD") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=DAILY;COUNT=0") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=DAILY;INTERVAL=0") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=DAILY;UNTIL=20261301") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=MONTHLY;BYMONTHDAY=32") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=MONTHLY;BYDAY=2T") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=MONTHLY;BYDAY=6MO") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=NOPE") is Err(_), content="true")
  inspect(Rrule::parse("INTERVAL=1") is Err(_), content="true")
  // WKST 与未知关键字宽容忽略
  let r1 = Rrule::parse("FREQ=WEEKLY;WKST=SU;BYDAY=MO").unwrap()
  inspect(r1.to_value(), content="FREQ=WEEKLY;BYDAY=MO")
  let r2 = Rrule::parse("FREQ=DAILY;FOO=BAR").unwrap()
  inspect(r2.to_value(), content="FREQ=DAILY")
  // to_value：UNTIL、多值排序、星期代码覆盖
  let r3 = Rrule::parse("FREQ=WEEKLY;BYDAY=FR,MO,WE;UNTIL=20271231").unwrap()
  inspect(r3.to_value(), content="FREQ=WEEKLY;UNTIL=20271231;BYDAY=MO,WE,FR")
  let r4 = Rrule::parse("FREQ=MONTHLY;BYMONTHDAY=15,1").unwrap()
  inspect(r4.to_value(), content="FREQ=MONTHLY;BYMONTHDAY=1,15")
  let r5 = Rrule::parse("FREQ=WEEKLY;BYDAY=SU,TH,SA").unwrap()
  inspect(r5.to_value(), content="FREQ=WEEKLY;BYDAY=SU,TH,SA")
  // from > to 返回空
  inspect(
    iso_list(r3.expand(d("2026-01-01"), d("2026-01-11"), d("2026-01-01"))),
    content="",
  )
  // BYMONTHDAY 与带序号 BYDAY 取交集：2026-12-08 是当月第 2 个周二
  let r6 = Rrule::parse("FREQ=MONTHLY;BYMONTHDAY=8,9;BYDAY=2TU").unwrap()
  inspect(
    iso_list(r6.expand(d("2026-12-01"), d("2026-12-01"), d("2026-12-31"))),
    content="2026-12-08",
  )
}

///|
test "rrule: YEARLY BYMONTH 与 BYDAY/BYMONTHDAY" {
  // 每年 3 月第 2 个周日（2026-03-08、2027-03-14）
  let r1 = Rrule::parse("FREQ=YEARLY;BYMONTH=3;BYDAY=2SU").unwrap()
  inspect(r1.to_value(), content="FREQ=YEARLY;BYMONTH=3;BYDAY=2SU")
  inspect(
    iso_list(r1.expand(d("2026-03-08"), d("2026-01-01"), d("2027-12-31"))),
    content="2026-03-08,2027-03-14",
  )
  // 每年 10 月 1 日
  let r2 = Rrule::parse("FREQ=YEARLY;BYMONTH=10;BYMONTHDAY=1").unwrap()
  inspect(
    iso_list(r2.expand(d("2026-10-01"), d("2026-01-01"), d("2027-12-31"))),
    content="2026-10-01,2027-10-01",
  )
  // 多个 BYMONTH（乱序输入应排序输出）：每年 1 月 15 日与 7 月 15 日
  let r3 = Rrule::parse("FREQ=YEARLY;BYMONTH=7,1;BYMONTHDAY=15").unwrap()
  inspect(r3.to_value(), content="FREQ=YEARLY;BYMONTH=1,7;BYMONTHDAY=15")
  inspect(
    iso_list(r3.expand(d("2026-01-15"), d("2026-01-01"), d("2026-12-31"))),
    content="2026-01-15,2026-07-15",
  )
  // 无 BYMONTH 时，带序号 BYDAY 表示「年内第 N 个星期几」：第 1 个周一
  let r4 = Rrule::parse("FREQ=YEARLY;BYDAY=1MO").unwrap()
  inspect(r4.to_value(), content="FREQ=YEARLY;BYDAY=1MO")
  inspect(
    iso_list(r4.expand(d("2026-01-05"), d("2026-01-01"), d("2027-12-31"))),
    content="2026-01-05,2027-01-04",
  )
  // 年内最后一个周五：2026-12-25、2027-12-31
  let r5 = Rrule::parse("FREQ=YEARLY;BYDAY=-1FR").unwrap()
  inspect(
    iso_list(r5.expand(d("2026-01-01"), d("2026-01-01"), d("2027-12-31"))),
    content="2026-12-25,2027-12-31",
  )
  // 年内普通 BYDAY：2026 年共 52 个周一（1 月 5 日至 12 月 28 日）
  let r6 = Rrule::parse("FREQ=YEARLY;BYDAY=MO").unwrap()
  let occ6 = r6.expand(d("2026-01-05"), d("2026-01-01"), d("2026-12-31"))
  inspect(occ6.length(), content="52")
  inspect(occ6[0].to_iso(), content="2026-01-05")
  inspect(occ6[51].to_iso(), content="2026-12-28")
  // COUNT 与多月份按日期升序
  let r7 = Rrule::parse("FREQ=YEARLY;BYMONTH=10,3;BYMONTHDAY=1;COUNT=3").unwrap()
  inspect(
    iso_list(r7.expand(d("2026-03-01"), d("2026-01-01"), d("2028-12-31"))),
    content="2026-03-01,2026-10-01,2027-03-01",
  )
  // 只给 BYMONTH：沿用 DTSTART 的日号
  let r8 = Rrule::parse("FREQ=YEARLY;BYMONTH=3").unwrap()
  inspect(
    iso_list(r8.expand(d("2026-03-05"), d("2026-03-01"), d("2027-12-31"))),
    content="2026-03-05,2027-03-05",
  )
  // MONTHLY 也可用 BYMONTH 过滤月份
  let r9 = Rrule::parse("FREQ=MONTHLY;BYMONTH=3,6;BYMONTHDAY=10").unwrap()
  inspect(
    iso_list(r9.expand(d("2026-03-10"), d("2026-03-01"), d("2027-12-31"))),
    content="2026-03-10,2026-06-10,2027-03-10,2027-06-10",
  )
  // 解析错误与不支持的限制
  inspect(Rrule::parse("FREQ=YEARLY;BYMONTH=0") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=YEARLY;BYMONTH=13") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=YEARLY;BYMONTH=X") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=DAILY;BYMONTH=3") is Err(_), content="true")
  inspect(Rrule::parse("FREQ=WEEKLY;BYDAY=2TU") is Err(_), content="true")
}

///|
test "ics: EXDATE 例外日期（解析、展开过滤、序列化往返）" {
  let text = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:ex1\r\nDTSTART:20261228T090000\r\nDTEND:20261228T100000\r\nRRULE:FREQ=DAILY;COUNT=5\r\nEXDATE:20261230,20270101\r\nSUMMARY:晨会\r\nEND:VEVENT\r\nEND:VCALENDAR"
  let cal = parse_ics(text).unwrap()
  let ev = cal.events[0]
  inspect(ev.exdates.length(), content="2")
  inspect(
    iso_list(ev.dates_between(d("2026-12-28"), d("2027-01-02"))),
    content="2026-12-28,2026-12-29,2026-12-31",
  )
  // 序列化保留 EXDATE 并可回读
  let ics = cal.to_ics()
  inspect(ics.contains("EXDATE:20261230,20270101"), content="true")
  let back = parse_ics(ics).unwrap()
  inspect(back.events[0].exdates.length(), content="2")
  inspect(
    iso_list(back.events[0].dates_between(d("2026-12-28"), d("2027-01-02"))),
    content="2026-12-28,2026-12-29,2026-12-31",
  )
  // VALUE=DATE 参数与多个 EXDATE 行
  let text2 = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:ex2\r\nDTSTART;VALUE=DATE:20261228\r\nRRULE:FREQ=DAILY;COUNT=4\r\nEXDATE;VALUE=DATE:20261229\r\nEXDATE:20261231\r\nSUMMARY:值日\r\nEND:VEVENT\r\nEND:VCALENDAR"
  let ev2 = parse_ics(text2).unwrap().events[0]
  inspect(ev2.exdates.length(), content="2")
  inspect(
    iso_list(ev2.dates_between(d("2026-12-28"), d("2027-01-02"))),
    content="2026-12-28,2026-12-30",
  )
  // 非重复单次日程也可被 EXDATE 排除
  let text3 = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:ex3\r\nDTSTART;VALUE=DATE:20261228\r\nEXDATE:20261228\r\nSUMMARY:单次\r\nEND:VEVENT\r\nEND:VCALENDAR"
  let ev3 = parse_ics(text3).unwrap().events[0]
  inspect(
    ev3.dates_between(d("2026-12-01"), d("2026-12-31")).length(),
    content="0",
  )
  // 非法 EXDATE 明确报错
  let bad = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:ex4\r\nDTSTART;VALUE=DATE:20261228\r\nEXDATE:20260230\r\nEND:VEVENT\r\nEND:VCALENDAR"
  inspect(parse_ics(bad) is Err(_), content="true")
}
