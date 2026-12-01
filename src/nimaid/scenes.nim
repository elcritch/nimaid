## Mermaid parsing, layout, and scene composition shared by the output backends.
import ./[
  sankey, treemap, radar, kanban, packet, journey, quadrant, timeline, xychart, pie,
  chartheme, gantt, gitgraph, mindmap, diagrams, config, sequencescene, detect,
  preprocess, theme, flowdb, flowparser, dagre_adapter, scenepainter,
  textmetrics,
]

export scenepainter.Composed

const hasEmbeddedFont* = defined(nimaidEmbedFont)
  ## true when built with -d:nimaidEmbedFont: DejaVu Sans is compiled in and used when no font path is given.
when hasEmbeddedFont:
  const embeddedFontData* = staticRead("../../fonts/DejaVuSans.ttf")
else:
  const embeddedFontData* = ""

proc parseAndLayoutFlowchart*(chartText: string): LayoutResult =
  let fm = extractFrontMatter(chartText)
  let cleaned = stripAnyComments(stripDirectives(fm.text))
  let db = newFlowDB()
  parseFlowchart(cleaned, db)
  if fm.title.len > 0: db.setDiagramTitle(fm.title)
  result = runDagreLayout(db.getData())

proc themeFor*(text: string, forced = ""): FlowTheme =
  ## CLI/API theme name wins, then front-matter / init directive; themeVariables always apply.
  let cfg = readThemeConfig(text)
  result = themeByName(if forced.len > 0: forced else: cfg.name)
  result.applyOverrides(cfg.vars)

proc buildMermaidSceneLoaded*(text: string, scale: float, themeName: string): Composed =
  ## Fonts must already be loaded (initTextMetrics / initTextMetricsData, optionally loadEmojiFont*).
  ## Detects the diagram type, lays out and paints one scene.
  var th = themeFor(text, themeName)
  th.fontFamily = loadedFontName
  case detectDiagramType(text)
  of "flowchart":
    let layoutRes = parseAndLayoutFlowchart(text)
    result = composeScene(paintDiagram(layoutRes, th), diagramBounds(layoutRes), th, 16.0, scale)
  of "sequence":
    let (scene, bounds) = sequenceScene(text, th)
    result = composeScene(scene, bounds, th, 0.0, scale)
  of "gantt", "gitgraph", "mindmap":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    let (scene, bounds) = case detectDiagramType(text)
      of "gantt": ganttScene(cleaned, th)
      of "gitgraph": gitScene(cleaned, th)
      else: mindmapScene(cleaned, th)
    result = composeScene(scene, bounds, th, 16.0, scale)
  of "state", "er", "class":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    var chart = case detectDiagramType(text)
      of "state": parseStateChart(cleaned)
      of "er": parseErChart(cleaned)
      else: parseClassChart(cleaned)
    if fm.title.len > 0: chart.title = fm.title
    let layoutRes = runDagreLayout(chart)
    result = composeScene(paintDiagram(layoutRes, th), diagramBounds(layoutRes), th, 16.0, scale)
  of "packet":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    let (scene, bounds) = packetScene(cleaned, chartVars(text, themeName), fm.title)
    result = composeScene(scene, bounds, th, 0.0, scale)
  of "kanban":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    let (scene, bounds) = kanbanScene(cleaned, chartVars(text, themeName), fm.title)
    result = composeScene(scene, bounds, th, 18.0, scale)
  of "radar":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    let (scene, bounds) = radarScene(cleaned, chartVars(text, themeName), fm.title)
    result = composeScene(scene, bounds, th, 0.0, scale)
  of "treemap":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    let (scene, bounds) = treemapScene(cleaned, chartVars(text, themeName), fm.title)
    result = composeScene(scene, bounds, th, 8.0, scale)
  of "sankey":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    let (scene, bounds) = sankeyScene(cleaned, chartVars(text, themeName), fm.title)
    result = composeScene(scene, bounds, th, 10.0, scale)
  of "journey":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    let (scene, bounds) = journeyScene(cleaned, chartVars(text, themeName), fm.title)
    result = composeScene(scene, bounds, th, 0.0, scale)
  of "quadrant":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    let (scene, bounds) = quadrantScene(cleaned, chartVars(text, themeName), fm.title)
    result = composeScene(scene, bounds, th, 0.0, scale)
  of "timeline":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    let (scene, bounds) = timelineScene(cleaned, chartVars(text, themeName), fm.title)
    result = composeScene(scene, bounds, th, 50.0, scale)
  of "xychart":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    let (scene, bounds) = xychartScene(cleaned, chartVars(text, themeName), fm.title)
    result = composeScene(scene, bounds, th, 0.0, scale)
  of "pie":
    let fm = extractFrontMatter(text)
    let cleaned = stripAnyComments(stripDirectives(fm.text))
    let (scene, bounds) = pieScene(cleaned, chartVars(text, themeName), fm.title)
    result = composeScene(scene, bounds, th, 0.0, scale)
  else:
    raise newException(ValueError, "unsupported diagram type")

proc loadMermaidFont*(fontPath: string) =
  if fontPath.len == 0 and hasEmbeddedFont:
    if not initTextMetricsData("DejaVuSans", embeddedFontData):
      raise newException(IOError, "cannot load embedded font")
  elif not initTextMetrics(fontPath):
    raise newException(IOError, "cannot load font " & fontPath)

proc backgroundOf*(text, themeName: string): array[4, uint8] =
  let b = themeFor(text, themeName).background
  [b.r, b.g, b.b, b.a]
