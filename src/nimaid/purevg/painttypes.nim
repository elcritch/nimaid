## Paint types shared by the scene recorder and PureVG.

type
  Pvg_Result* = enum
    PVG_RESULT_SUCCESS = 0, PVG_RESULT_INVALID_ARGUMENT, PVG_RESULT_INSUFFICIENT_CONDITION,
    PVG_RESULT_FAILED_ALLOCATION, PVG_RESULT_MEMORY_CORRUPTION, PVG_RESULT_NOT_SUPPORTED,
    PVG_RESULT_SYSTEM_ERROR, PVG_RESULT_UNKNOWN = 255
  Pvg_Stroke_Cap* = enum PVG_STROKE_CAP_BUTT = 0, PVG_STROKE_CAP_ROUND, PVG_STROKE_CAP_SQUARE
  Pvg_Stroke_Join* = enum PVG_STROKE_JOIN_MITER = 0, PVG_STROKE_JOIN_ROUND, PVG_STROKE_JOIN_BEVEL
  GradientRamp = array[256, array[4, float32]]
  Pvg_Stop* = object
    offset*: float
    r*, g*, b*, a*: uint8
  Pvg_Gradient* = ref object
    ## linear gradient in the shape's own coordinate space (like SVG gradientUnits="userSpaceOnUse")
    x1*, y1*, x2*, y2*: float
    stops*: seq[Pvg_Stop]
    ramp: ref GradientRamp

proc pvg_linear_gradient_new*(x1, y1, x2, y2: cfloat): Pvg_Gradient =
  Pvg_Gradient(x1: x1, y1: y1, x2: x2, y2: y2)
proc pvg_gradient_add_stop*(g: Pvg_Gradient, offset: cfloat, r, gr, b, a: uint8): Pvg_Result =
  if g == nil: return PVG_RESULT_INVALID_ARGUMENT
  g.stops.add Pvg_Stop(offset: offset, r: r, g: gr, b: b, a: a); g.ramp = nil; PVG_RESULT_SUCCESS

proc gradientRamp*(g: Pvg_Gradient): ref GradientRamp =
  if g.ramp != nil: return g.ramp
  new(g.ramp)
  let n = g.stops.len
  proc col(st: Pvg_Stop): array[4, float32] = [st.r.float32 / 255, st.g.float32 / 255, st.b.float32 / 255, st.a.float32 / 255]
  for i in 0 .. 255:
    let u = i.float / 255
    if n == 0: g.ramp[][i] = [0'f32, 0, 0, 0]
    elif u <= g.stops[0].offset: g.ramp[][i] = col(g.stops[0])
    elif u >= g.stops[n - 1].offset: g.ramp[][i] = col(g.stops[n - 1])
    else:
      for k in 0 ..< n - 1:
        let a = g.stops[k]
        let b = g.stops[k + 1]
        if u >= a.offset and u <= b.offset:
          let t = if b.offset == a.offset: 0.0 else: (u - a.offset) / (b.offset - a.offset)
          let ca = col(a)
          let cb = col(b)
          for c in 0 .. 3: g.ramp[][i][c] = ca[c] + (cb[c] - ca[c]) * t.float32
          break
  g.ramp
