## Vector geometry and paint for loaded pictures.
import ./core
from ./painttypes import Ramp

type
  PicPaint* = object
    kind*: int                ## 0 none, 1 color, 2 linear, 3 radial
    rgba*: array[4, float]
    ramp*: ref Ramp
    xf*: array[6, float]
    stops*: seq[tuple[off: float, rgba: array[4, float]]]
  PicShape* = object
    segs*: seq[Seg]
    fill*, stroke*: PicPaint
    opacity*, sw*, miter*: float
    evenOdd*: bool
    dash*: seq[float]
    cap*, join*: int
  Picture* = ref object
    w*, h*: float
    shapes*: seq[PicShape]
