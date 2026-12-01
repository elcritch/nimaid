## SVG serialization and a Mermaid-to-SVG entry point.
import std/[strformat, strutils, tables]

import ./[scenegraph, scenes, textmetrics]
import ./purevg/[core, fonts, painttypes]
import ./private/svgformat

export scenes.Composed, scenes.buildMermaidSceneLoaded
export textmetrics.initTextMetrics, textmetrics.initTextMetricsData

type
  SvgTextMode* = enum stPaths, stText
  SvgPictureDefinition* = tuple[id: string, width, height: float]
  SvgPictureResolver* = proc(data: string, definitions: var string,
                             gradientCount: var int): SvgPictureDefinition {.closure.}

const
  PtToPx = 96.0 / 72.0   # PureVG font sizes are points
  DefaultSvgFontFamily* = "'DejaVu Sans', Verdana, 'Trebuchet MS', Arial, sans-serif"

proc transformStr(n: Node): string =
  var parts: seq[string]
  if n.hasT and (n.tx != 0 or n.ty != 0): parts.add &"translate({f(n.tx)} {f(n.ty)})"
  if n.rot != 0: parts.add &"rotate({f(n.rot)})"
  if n.hasS and n.sc != 1: parts.add &"scale({ff(n.sc)})"
  parts.join(" ")

proc transformAttr(n: Node): string =
  let t = transformStr(n)
  if t.len > 0: &" transform=\"{t}\"" else: ""

type SvgWriter = object
  defs: string
  glyphIds: Table[string, string]
  mode: SvgTextMode
  fontFamily: string
  resolvePicture: SvgPictureResolver
  nGlyph, nGrad: int

proc gradAttr(cx: var SvgWriter, g: Pvg_Gradient, name: string): string =
  inc cx.nGrad
  let id = &"lg{cx.nGrad}"
  var stops = ""
  for st in g.stops:
    stops.add &"<stop offset=\"{ff(st.offset)}\" stop-color=\"rgb({st.r},{st.g},{st.b})\""
    if st.a != 255: stops.add &" stop-opacity=\"{f3(float(st.a) / 255.0)}\""
    stops.add "/>"
  cx.defs.add &"<linearGradient id=\"{id}\" gradientUnits=\"userSpaceOnUse\" x1=\"{f(g.x1)}\" y1=\"{f(g.y1)}\" x2=\"{f(g.x2)}\" y2=\"{f(g.y2)}\">{stops}</linearGradient>\n"
  &" {name}=\"url(#{id})\""

# ---------------------------------------------------------------- text
proc glyphId(cx: var SvgWriter, font: string, code: int): string =
  let key = font & ":" & $code
  if key in cx.glyphIds: return cx.glyphIds[key]
  let d = relPath(glyphSegs(font, code), 0)
  if d.len == 0: cx.glyphIds[key] = ""; return ""
  inc cx.nGlyph
  let id = &"g{cx.nGlyph}"
  cx.defs.add &"<path id=\"{id}\" d=\"{d}\"/>\n"
  cx.glyphIds[key] = id
  id

proc emitText(cx: var SvgWriter, n: Node, o: var string, op: string) =
  if n.text.strip().len == 0: return
  let pl = placeGlyphs(n.font, n.text, cfloat(n.size).float, cfloat(n.ax).float, cfloat(n.ay).float)
  let tx = if n.hasT: n.tx else: 0.0
  let ty = if n.hasT: n.ty else: 0.0
  let sc = if n.hasS: n.sc else: 1.0
  let fill = &" fill=\"rgb({n.color[0]},{n.color[1]},{n.color[2]})\""
  case cx.mode
  of stPaths:
    if pl.glyphs.len == 0: return
    var uses = ""
    for g in pl.glyphs:
      let id = cx.glyphId(n.font, g.code)
      if id.len == 0: continue
      let xs = if g.x == 0: "" else: &" x=\"{f(g.x)}\""
      let ys = if g.y == 0: "" else: &" y=\"{f(g.y)}\""
      uses.add &"<use xlink:href=\"#{id}\"{xs}{ys}/>"
    if uses.len == 0: return
    let m = translateM(tx, ty) * rotateM(n.rot) * scaleM(sc) * Mat(a: pl.scale, d: pl.scale, f: pl.ascentPx)
    o.add &"<g aria-label=\"{esc(n.text)}\" transform=\"matrix({ff(m.a)} {ff(m.b)} {ff(m.c)} {ff(m.d)} {f(m.e)} {f(m.f)})\"{fill}{op}>{uses}</g>\n"
  of stText:
    var t = ""
    for ln in pl.lines:
      if ln.text.len == 0: continue
      let x = ln.x * pl.scale
      let y = ln.y * pl.scale + pl.ascentPx
      var a = &"<text x=\"{f(x)}\" y=\"{f(y)}\""
      if not ln.unmapped and ln.width > 0: a.add &" textLength=\"{f(ln.width * pl.scale)}\" lengthAdjust=\"spacing\""
      t.add a & &">{esc(ln.text)}</text>"
    if t.len == 0: return
    o.add &"<g xml:space=\"preserve\" font-family=\"{cx.fontFamily}\" font-size=\"{f(n.size * PtToPx)}\"{fill}{transformAttr(n)}{op}>{t}</g>\n"

# ---------------------------------------------------------------- scene
proc emit(cx: var SvgWriter, n: Node, o: var string) =
  let op = if n.opacity != 255: &" opacity=\"{f3(float(n.opacity) / 255.0)}\"" else: ""
  case n.kind
  of nkScene:
    let open = n.hasT or n.hasS or n.rot != 0 or n.opacity != 255
    if open: o.add &"<g{transformAttr(n)}{op}>\n"
    for k in n.kids: cx.emit(k, o)
    if open: o.add "</g>\n"
  of nkShape:
    if n.cmds.len == 0: return
    var segs: seq[Seg]
    for c in n.cmds: segs.add Seg(op: c.op, v: c.v)
    var a = &"<path d=\"{relPath(segs, 2)}\""
    if n.fillGrad != nil: a.add cx.gradAttr(n.fillGrad, "fill")
    elif n.hasFill: a.add rgbAttr(n.fill, "fill")
    else: a.add " fill=\"none\""
    if n.hasStroke and n.sw > 0:
      if n.strokeGrad != nil: a.add cx.gradAttr(n.strokeGrad, "stroke")
      else: a.add rgbAttr(n.stroke, "stroke")
      a.add &" stroke-width=\"{f(n.sw)}\""
      if n.join == PVG_STROKE_JOIN_ROUND: a.add " stroke-linejoin=\"round\""
      elif n.join == PVG_STROKE_JOIN_BEVEL: a.add " stroke-linejoin=\"bevel\""
      if n.cap == PVG_STROKE_CAP_ROUND: a.add " stroke-linecap=\"round\""
      elif n.cap == PVG_STROKE_CAP_SQUARE: a.add " stroke-linecap=\"square\""
      if n.dash.len > 0:
        var ds: seq[string]
        for v in n.dash: ds.add f(v)
        a.add &" stroke-dasharray=\"{ds.join(\",\")}\""
    o.add a & transformAttr(n) & op & "/>\n"
  of nkText:
    cx.emitText(n, o, op)
  of nkPicture:
    if n.svg.len == 0 or cx.resolvePicture.isNil: return
    let (id, width, height) = cx.resolvePicture(n.svg, cx.defs, cx.nGrad)
    if id.len == 0: return
    let pw = if n.pw > 0: n.pw else: width
    let ph = if n.ph > 0: n.ph else: height
    let ps = min(pw / width, ph / height)
    var parts: seq[string]
    let t = transformStr(n)
    if t.len > 0: parts.add t
    let ox = (pw - width * ps) / 2; let oy = (ph - height * ps) / 2
    if abs(ox) > 1e-6 or abs(oy) > 1e-6: parts.add &"translate({f(ox)} {f(oy)})"
    parts.add &"scale({ff(ps)})"
    o.add &"<use xlink:href=\"#{id}\" transform=\"{parts.join(\" \")}\"{op}/>\n"

proc toSvgWithResolver*(root: Node, w, h: int, fontFamily: string,
                        textMode: SvgTextMode, resolvePicture: SvgPictureResolver): string =
  ## Serialize a scene, with an optional resolver for embedded SVG pictures.
  var cx = SvgWriter(mode: textMode, fontFamily: fontFamily, resolvePicture: resolvePicture)
  var body = ""
  cx.emit(root, body)
  result = &"<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"{w}\" height=\"{h}\" viewBox=\"0 0 {w} {h}\" role=\"img\">\n"
  if cx.defs.len > 0: result.add "<defs>\n" & cx.defs & "</defs>\n"
  result.add body
  result.add "</svg>\n"

proc toSvg*(root: Node, w, h: int, bg: array[4, uint8],
            fontFamily = DefaultSvgFontFamily, textMode = stPaths): string =
  ## Serialize a scene as SVG. The scene itself contains its background.
  toSvgWithResolver(root, w, h, fontFamily, textMode, nil)

proc toSvg*(scene: Composed, textMode = stPaths): string =
  ## Serialize a composed Mermaid scene as SVG.
  toSvgWithResolver(scene.root, scene.width, scene.height, DefaultSvgFontFamily, textMode, nil)

proc renderMermaidToSvg*(text, fontPath: string, themeName = "", svgText = false): string =
  ## Render Mermaid as SVG using the supplied TrueType font.
  loadMermaidFont(fontPath)
  let scene = buildMermaidSceneLoaded(text, 1.0, themeName)
  toSvg(scene, textMode = (if svgText: stText else: stPaths))
