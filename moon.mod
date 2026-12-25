// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/x
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/x@0.4.6",
// }

name = "X-DGL/quickcal"

version = "0.1.0"

readme = "README.md"

repository = "https://github.com/X-DGL/quickcal"

license = "Apache-2.0"

keywords = [
  "ical",
  "ics",
  "rrule",
  "calendar",
  "rfc5545",
  "chinese",
  "natural-language",
  "quick-add",
]

preferred_target = "wasm"

description = "Type one Chinese sentence, get a calendar event: Chinese quick-add parser -> RRULE -> ICS, plus an iCalendar reader in pure MoonBit."

import {
  "moonbitlang/x@0.5.10",
}
