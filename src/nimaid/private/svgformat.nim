## Numeric, path, and XML formatting shared by the SVG writers.
import std/[math, strformat, strutils]

from ../purevg/core import Seg

proc f*(v: float): string =
  var s = formatFloat(v, ffDecimal, 2)
  if '.' in s:
    s = s.strip(leading = false, chars = {'0'})
    s = s.strip(leading = false, chars = {'.'})
  if s == "" or s == "-0": "0" else: s

proc ff*(v: float): string =
  ## high-precision number for matrices / gradient transforms
  var s = formatFloat(v, ffDecimal, 6)
  if '.' in s:
    s = s.strip(leading = false, chars = {'0'})
    s = s.strip(leading = false, chars = {'.'})
  if s == "" or s == "-0": "0" else: s

proc num(v: float, dec: int): string =
  ## shortest decimal form, no leading zero (".5", "-.5")
  var t = formatFloat(v, ffDecimal, dec)
  if '.' in t:
    t = t.strip(leading = false, chars = {'0'}).strip(leading = false, chars = {'.'})
  if t == "" or t == "-0": return "0"
  if t.startsWith("0."): t = t[1 .. ^1]
  elif t.startsWith("-0."): t = "-" & t[2 .. ^1]
  t

proc relPath*(segs: openArray[Seg], dec: int): string =
  ## Relative-command path data. Rounding is tracked on the rounded current point, so it never drifts.
  let q = pow(10.0, dec.float)
  template rd(v: float): float = round(v * q) / q
  var cxp, cyp, sx, sy = 0.0
  var last = ' '
  var first = true
  proc put(o: var string, v: float, dec: int) =
    let t = num(v, dec)
    if o.len > 0 and o[^1] in {'0' .. '9', '.'} and t[0] != '-': o.add ' '
    o.add t
  for sg in segs:
    case sg.op
    of 'M':
      let x = rd(sg.v[0]); let y = rd(sg.v[1])
      if first: result.add "M"; result.put(x, dec); result.put(y, dec)
      else: result.add "m"; result.put(x - cxp, dec); result.put(y - cyp, dec)
      cxp = x; cyp = y; sx = x; sy = y; last = 'm'; first = false
    of 'L':
      let x = rd(sg.v[0]); let y = rd(sg.v[1])
      if y == cyp and x != cxp:
        if last != 'h': result.add "h"
        result.put(x - cxp, dec); last = 'h'
      elif x == cxp and y != cyp:
        if last != 'v': result.add "v"
        result.put(y - cyp, dec); last = 'v'
      elif x == cxp and y == cyp: continue
      else:
        if last != 'l': result.add "l"
        result.put(x - cxp, dec); result.put(y - cyp, dec); last = 'l'
      cxp = x; cyp = y
    of 'Q':
      let x1 = rd(sg.v[0]); let y1 = rd(sg.v[1]); let x = rd(sg.v[2]); let y = rd(sg.v[3])
      if last != 'q': result.add "q"
      for v in [x1 - cxp, y1 - cyp, x - cxp, y - cyp]: result.put(v, dec)
      cxp = x; cyp = y; last = 'q'
    of 'C':
      let a = rd(sg.v[0]); let b = rd(sg.v[1]); let c = rd(sg.v[2]); let d = rd(sg.v[3])
      let x = rd(sg.v[4]); let y = rd(sg.v[5])
      if last != 'c': result.add "c"
      for v in [a - cxp, b - cyp, c - cxp, d - cyp, x - cxp, y - cyp]: result.put(v, dec)
      cxp = x; cyp = y; last = 'c'
    else:
      result.add "z"; cxp = sx; cyp = sy; last = 'z'

proc f3*(v: float): string =
  ## opacities need 3 decimals so the SVG matches the exact 8-bit alpha used by the rasteriser
  var s = formatFloat(v, ffDecimal, 3)
  if '.' in s:
    s = s.strip(leading = false, chars = {'0'}).strip(leading = false, chars = {'.'})
  if s == "" or s == "-0": "0" else: s

proc esc*(s: string): string =
  s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")

proc rgbAttr*(c: array[4, uint8], name: string): string =
  result = &" {name}=\"rgb({c[0]},{c[1]},{c[2]})\""
  if c[3] != 255: result.add &" {name}-opacity=\"{f3(float(c[3]) / 255.0)}\""
