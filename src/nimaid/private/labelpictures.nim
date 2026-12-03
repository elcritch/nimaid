## Optional picture runs in diagram labels.

type LabelPictureProvider* = object
  clusterLength*: proc(text: string, start: int): int {.nimcall.}
  svgForCluster*: proc(cluster: string): string {.nimcall.}
  advanceEm*: float

var labelPictureProvider*: LabelPictureProvider
