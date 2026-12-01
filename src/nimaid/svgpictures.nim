## Optional picture flattening for the full SVG renderer.
import std/[math, strformat, strutils, tables]

import ./[scenegraph, svg]
import ./purevg/[core, svgload]
import ./private/svgformat

# ---------------------------------------------------------------- emoji / pictures
proc paintAttr(pp: PicPaint, name, picId: string, definitions: var string,
               gradientCount: var int): string =
  case pp.kind
  of 1:
    let r = int(round(pp.rgba[0] * 255)); let g = int(round(pp.rgba[1] * 255)); let b = int(round(pp.rgba[2] * 255))
    result = &" {name}=\"rgb({r},{g},{b})\""
    if pp.rgba[3] < 0.999: result.add &" {name}-opacity=\"{f(pp.rgba[3])}\""
  of 2, 3:
    inc gradientCount
    let id = &"{picId}g{gradientCount}"
    let inv = inverse(Mat(a: pp.xf[0], b: pp.xf[1], c: pp.xf[2], d: pp.xf[3], e: pp.xf[4], f: pp.xf[5]))
    let tr = &"matrix({ff(inv.a)} {ff(inv.b)} {ff(inv.c)} {ff(inv.d)} {ff(inv.e)} {ff(inv.f)})"
    var stops = ""
    for (off, c) in pp.stops:
      stops.add &"<stop offset=\"{ff(off)}\" stop-color=\"rgb({int(round(c[0] * 255))},{int(round(c[1] * 255))},{int(round(c[2] * 255))})\""
      if c[3] < 0.999: stops.add &" stop-opacity=\"{f(c[3])}\""
      stops.add "/>"
    if pp.kind == 2:
      definitions.add &"<linearGradient id=\"{id}\" gradientUnits=\"userSpaceOnUse\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\" gradientTransform=\"{tr}\">{stops}</linearGradient>\n"
    else:
      definitions.add &"<radialGradient id=\"{id}\" gradientUnits=\"userSpaceOnUse\" cx=\"0\" cy=\"0\" r=\"1\" gradientTransform=\"{tr}\">{stops}</radialGradient>\n"
    result = &" {name}=\"url(#{id})\""
  else:
    if name == "fill": result = " fill=\"none\""

proc pictureDef(pictures: var Table[string, SvgPictureDefinition], data: string,
                definitions: var string, gradientCount: var int): SvgPictureDefinition =
  if data in pictures:
    return pictures[data]
  var pic: Picture
  try: pic = loadSvg(data) except CatchableError: pic = nil
  if pic == nil or pic.shapes.len == 0: return
  let id = "e" & $(pictures.len + 1)
  let dec = if pic.w >= 1000: 0 elif pic.w >= 100: 1 else: 2   # large-viewBox emoji need fewer decimals
  var body = &"<g id=\"{id}\">"
  for sh in pic.shapes:
    if sh.segs.len == 0: continue
    var a = &"<path d=\"{relPath(sh.segs, dec)}\"" & paintAttr(sh.fill, "fill", id, definitions, gradientCount)
    if sh.fill.kind != 0 and sh.evenOdd: a.add " fill-rule=\"evenodd\""
    if sh.stroke.kind != 0 and sh.sw > 0:
      a.add paintAttr(sh.stroke, "stroke", id, definitions, gradientCount) & &" stroke-width=\"{f(sh.sw)}\""
      if sh.join == 1: a.add " stroke-linejoin=\"round\""
      elif sh.join == 2: a.add " stroke-linejoin=\"bevel\""
      if sh.cap == 1: a.add " stroke-linecap=\"round\""
      elif sh.cap == 2: a.add " stroke-linecap=\"square\""
      if sh.dash.len > 0:
        var ds: seq[string]
        for v in sh.dash: ds.add f(v)
        a.add &" stroke-dasharray=\"{ds.join(\",\")}\""
    if sh.opacity < 0.999: a.add &" opacity=\"{f(sh.opacity)}\""
    body.add a & "/>"
  body.add "</g>\n"
  definitions.add body
  result = (id: id, width: pic.w, height: pic.h)
  pictures[data] = result

proc toSvg*(root: Node, w, h: int, bg: array[4, uint8],
            fontFamily = DefaultSvgFontFamily,
            textMode = stPaths): string =
  ## Serialize the scene and flatten embedded SVG pictures into vector shapes.
  var pictures: Table[string, SvgPictureDefinition]
  let resolve: SvgPictureResolver = proc(data: string, definitions: var string,
                                         gradientCount: var int): SvgPictureDefinition =
    pictureDef(pictures, data, definitions, gradientCount)
  svg.toSvgWithResolver(root, w, h, fontFamily, textMode, resolve)
