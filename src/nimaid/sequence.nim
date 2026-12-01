## Sequence diagrams and raster output.
import ./[sequencescene, painter, theme]

export sequencescene

proc renderSequenceToImage*(text: string, th: FlowTheme = defaultTheme(), scale = 2.0): RenderedImage =
  let (scene, bounds) = sequenceScene(text, th)
  rasterizeScene(scene, bounds, th, 0.0, scale)
