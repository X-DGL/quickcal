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

name = "X-DGL/ical"

version = "0.1.0"

readme = "README.md"

repository = "https://github.com/X-DGL/ical"

license = "Apache-2.0"

keywords = [ "ical", "ics", "rrule", "calendar", "rfc5545" ]

preferred_target = "wasm"

description = "Zero-dependency iCalendar (RFC 5545) parser, serializer and RRULE expander for MoonBit."

import {
  "moonbitlang/x@0.5.10",
}
