## TrueType font registration and outlines shared by SVG and raster output.
import std/[os, tables, unicode]

import ./[core, painttypes, ttf]

const TextDpi* = 96.0 / 72.0
var fonts: Table[string, Font]
var defaultFont: Font

proc pvg_font_load_data*(name: cstring, data: cstring, size: uint32, mimetype: cstring, copy: bool): Pvg_Result =
  var s = newString(size.int)
  if size > 0: copyMem(addr s[0], data, size.int)
  let f = parseFont(s)
  if f == nil: return PVG_RESULT_NOT_SUPPORTED
  fonts[$name] = f
  if defaultFont == nil: defaultFont = f
  PVG_RESULT_SUCCESS
proc pvg_font_load*(path: cstring): Pvg_Result =
  if not fileExists($path): return PVG_RESULT_INVALID_ARGUMENT
  let s = readFile($path)
  pvg_font_load_data(cstring(splitFile($path).name), cstring(s), uint32(s.len), "ttf", true)
proc pvg_font_unload*(path: cstring): Pvg_Result =
  fonts.del(splitFile($path).name); PVG_RESULT_SUCCESS

proc registeredFont*(name: string): Font =
  fonts.getOrDefault(name, defaultFont)

type
  GlyphPlace* = object
    code*: int
    x*, y*: float            ## baseline origin in font units (y-down), alignment applied
    line*: int
  LinePlace* = object
    text*: string
    x*, y*, width*: float    ## font units; (x, y) = line start on the baseline-relative grid
    unmapped*: bool          ## line has characters the font lacks
  TextPlace* = object
    scale*: float            ## px per font unit
    ascentPx*: float
    lineAdvance*: float      ## font units
    lineCount*: int
    glyphs*: seq[GlyphPlace]
    lines*: seq[LinePlace]

proc placeGlyphs*(fontName, text: string, size, alignX, alignY: float): TextPlace =
  ## Text layout: kerning, line advance (ascent - descent + lineGap), per-line alignment.
  let f = registeredFont(fontName)
  result.lineCount = 1
  if f == nil or size <= 0: return
  let s = size * TextDpi / f.unitsPerEm.float
  result.scale = s; result.ascentPx = f.ascent.float * s; result.lineAdvance = f.lineAdvance
  var cursor, y = 0.0
  var lastGid = -1
  var cur = LinePlace()
  template endLine() =
    cur.width = cursor; cur.y = y; result.lines.add cur
  for code in codepoints(text):
    if code == 10:
      endLine(); cursor = 0; y += f.lineAdvance; cur = LinePlace(); inc result.lineCount
      continue
    if code == 13: continue
    cur.text.add $Rune(code)
    let g = f.glyph(code)
    if g.gid == 0: cur.unmapped = true; continue     # unmapped: skipped, no advance
    let kx = if lastGid >= 0: f.kernPair(lastGid, g.gid) else: 0.0
    result.glyphs.add GlyphPlace(code: code, x: cursor + kx, y: y, line: result.lines.len)
    cursor += g.advance + kx
    lastGid = g.gid
  endLine()
  let h = result.lineCount.float * f.lineAdvance
  for ln in result.lines.mitems:
    ln.x = -ln.width * alignX; ln.y -= h * alignY
  for g in result.glyphs.mitems:
    g.x += result.lines[g.line].x; g.y -= h * alignY

proc glyphSegs*(fontName: string, code: int): seq[Seg] =
  ## One glyph outline in font units (y-down); moveTo/lineTo/quadTo(Q)/close.
  let f = registeredFont(fontName)
  if f != nil: result = f.glyph(code).segs

type TextLayout* = object
  segs*: seq[Seg]          ## font units, y-down, align applied
  lines*: int
  mat*: Mat                ## font units -> paint-local px

proc layoutText*(fontName, text: string, size, alignX, alignY: float): TextLayout =
  let pl = placeGlyphs(fontName, text, size, alignX, alignY)
  result.lines = pl.lineCount
  let f = registeredFont(fontName)
  if f == nil or size <= 0: return
  result.mat = Mat(a: pl.scale, d: pl.scale, f: pl.ascentPx)
  for g in pl.glyphs:
    for sg in f.glyph(g.code).segs:
      var t = sg
      for k in 0..<npts(sg.op):
        t.v[2*k] += g.x; t.v[2*k + 1] += g.y
      result.segs.add t
