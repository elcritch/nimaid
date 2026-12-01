## Flowchart painting and raster output.
import ./[scenepainter, gfx, theme, dagre_adapter, png]

export scenepainter

type RenderedImage* = object
  width*, height*: int
  rgba*: seq[byte]   ## straight RGBA8 bytes, row-major

proc rasterizeScene*(content: Pvg_Paint, b: DiagramBounds, th: FlowTheme,
                     margin = 16.0, scale = 2.0): RenderedImage =
  let c = composeScene(content, b, th, margin, scale)
  RenderedImage(width: c.width, height: c.height, rgba: renderRgba(c.root, c.width, c.height))

proc renderToImage*(res: LayoutResult, th: FlowTheme = defaultTheme(),
                    margin = 16.0, scale = 2.0): RenderedImage =
  ## Rasterises the laid-out flowchart (call pvg_engine_init first).
  rasterizeScene(paintDiagram(res, th), diagramBounds(res), th, margin, scale)

proc renderToPngFile*(res: LayoutResult, path: string, th: FlowTheme = defaultTheme(),
                      margin = 16.0, scale = 2.0) =
  let img = renderToImage(res, th, margin, scale)
  writePng(path, img.rgba, img.width, img.height)
