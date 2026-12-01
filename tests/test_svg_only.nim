import std/[strutils, unittest]
import nimaid/svg

const
  Diagram = "flowchart LR\n  Start --> Done"
  FontData = staticRead("../fonts/DejaVuSans.ttf")

suite "Standalone Mermaid SVG":
  test "loaded font works for glyph outlines and SVG text":
    require initTextMetricsData("DejaVu Sans", FontData)
    let scene = buildMermaidSceneLoaded(Diagram, 1.0, "")
    let outlines = toSvg(scene)
    check scene.width > 0 and scene.height > 0
    check outlines.startsWith("<svg ")
    check "<use xlink:href=\"#" in outlines
    check "<text" notin outlines
    check outlines.endsWith("</svg>\n")
    let labels = toSvg(scene, stText)
    check "<text " in labels
    check ">Start</text>" in labels
