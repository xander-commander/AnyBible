const TRIM_WIDTH = 432
const TRIM_HEIGHT = 648
const BLEED = 9

export class PrintCoverBuilder {
  constructor({ pdfLib, fontkit, regularFontUrl, semiboldFontUrl }) {
    this.pdfLib = pdfLib
    this.fontkit = fontkit
    this.regularFontUrl = regularFontUrl
    this.semiboldFontUrl = semiboldFontUrl
  }

  async build({ title, creator, description, color = "navy", bindingType = "paperback", paperType = "cream", pageCount = 32, width, height }) {
    const coverWidth = Number(width)
    const coverHeight = Number(height)
    const hardcover = bindingType !== "paperback"
    const spineWidth = hardcover ? hardcoverSpineWidth(pageCount) : coverWidth - TRIM_WIDTH * 2 - BLEED * 2
    if (!Number.isFinite(coverWidth) || !Number.isFinite(coverHeight) || spineWidth <= 0) {
      throw new Error("Lulu returned invalid cover dimensions.")
    }

    const document = await this.pdfLib.PDFDocument.create()
    document.registerFontkit(this.fontkit)
    const [regularBytes, semiboldBytes] = await Promise.all([fetchBytes(this.regularFontUrl), fetchBytes(this.semiboldFontUrl)])
    const regular = await document.embedFont(regularBytes, { subset: true })
    const semibold = await document.embedFont(semiboldBytes, { subset: true })
    const page = document.addPage([coverWidth, coverHeight])
    const { rgb, degrees } = this.pdfLib
    const ink = rgb(0.075, 0.07, 0.065)
    const paper = rgb(0.94, 0.905, 0.82)
    const palette = {
      navy: [0.07, 0.14, 0.24],
      black: [0.045, 0.045, 0.045],
      gray: [0.31, 0.32, 0.32],
      red: [0.72, 0.12, 0.08],
      tan: [0.68, 0.52, 0.32],
      green: [0.08, 0.28, 0.20]
    }
    const [red, green, blue] = palette[color] || palette.navy
    const accent = rgb(red, green, blue)
    const coverInk = color === "tan" ? ink : paper
    page.drawRectangle({ x: 0, y: 0, width: coverWidth, height: coverHeight, color: paper })

    const panelWidth = (coverWidth - spineWidth) / 2
    const spineX = panelWidth
    const frontX = spineX + spineWidth
    const backX = spineX - TRIM_WIDTH
    page.drawRectangle({ x: spineX, y: 0, width: spineWidth, height: coverHeight, color: accent })
    page.drawRectangle({ x: frontX, y: 0, width: panelWidth, height: coverHeight, color: accent })

    const displayTitle = String(title || "Custom Bible")
    const safeInset = hardcover ? 72 : 48
    const titleSize = 22
    const titleLineHeight = 27
    const titleLines = fitCoverTitle(displayTitle, semibold, Math.min(TRIM_WIDTH, panelWidth) - safeInset * 2, titleSize)
    const titleBlockHeight = titleSize + (titleLines.length - 1) * titleLineHeight
    let titleY = coverHeight / 2 + titleBlockHeight / 2 - titleSize
    titleLines.forEach(line => {
      const titleWidth = semibold.widthOfTextAtSize(line, titleSize)
      page.drawText(line, {
        x: frontX + (panelWidth - titleWidth) / 2,
        y: titleY,
        size: titleSize,
        font: semibold,
        color: coverInk
      })
      titleY -= titleLineHeight
    })
    drawCenteredText(page, "A CUSTOM SCRIPTURE EDITION", regular, 8.5, frontX, panelWidth, safeInset + 22, coverInk)
    drawCenteredText(page, `ASSEMBLED BY ${String(creator || "ANYBIBLE READER").toUpperCase()}`, regular, 7.5, frontX, panelWidth, safeInset, coverInk)

    const spineTitleSize = Math.min(13, Math.max(7, spineWidth * 0.48))
    const spineTitle = displayTitle.toUpperCase()
    const spineTitleWidth = regular.widthOfTextAtSize(spineTitle, spineTitleSize)
    if (spineTitleWidth < TRIM_HEIGHT - 120) {
      page.drawText(spineTitle, {
        x: spineX + spineWidth / 2 - spineTitleSize / 2,
        y: BLEED + (TRIM_HEIGHT - spineTitleWidth) / 2,
        size: spineTitleSize,
        font: regular,
        color: coverInk,
        rotate: degrees(90)
      })
    }

    const backText = String(description || "A custom scripture collection assembled with AnyBible.com.")
    const backLines = wrapCoverText(backText, regular, 11, Math.min(TRIM_WIDTH, panelWidth) - safeInset * 2).slice(0, 12)
    let backY = coverHeight - (hardcover ? 150 : 118)
    backLines.forEach(line => {
      page.drawText(line, { x: backX + safeInset, y: backY, size: 11, font: regular, color: ink })
      backY -= 16
    })
    page.drawText("ANYBIBLE.COM", { x: backX + safeInset, y: safeInset, size: 8, font: semibold, color: ink })

    document.setTitle(`${title} — ${paperType} paper cover`)
    document.setAuthor(creator)
    document.setCreator("")
    document.setProducer("")
    return { bytes: await document.save({ objectsPerTick: 20 }), width: coverWidth, height: coverHeight, spineWidth }
  }
}

const hardcoverSpineWidth = pageCount => {
  const widths = [
    [84, .25], [140, .5], [168, .625], [194, .6875], [222, .75], [250, .8125],
    [278, .875], [306, .9375], [334, 1], [360, 1.0625], [388, 1.125],
    [416, 1.1875], [444, 1.25], [472, 1.3125], [500, 1.375], [528, 1.4375],
    [556, 1.5], [582, 1.5625], [610, 1.625], [638, 1.6875], [666, 1.75],
    [694, 1.8125], [722, 1.875], [750, 1.9375], [778, 2], [800, 2.0625]
  ]
  return (widths.find(([maximum]) => Number(pageCount) <= maximum)?.[1] || 2.125) * 72
}

const fetchBytes = async url => {
  const response = await fetch(url)
  if (!response.ok) throw new Error(`Could not load print font: ${url}`)
  return response.arrayBuffer()
}

const fitCoverTitle = (title, font, width, size) => {
  const words = title.split(/\s+/)
  const lines = []
  let line = ""
  words.forEach(word => {
    const candidate = line ? `${line} ${word}` : word
    if (line && font.widthOfTextAtSize(candidate, size) > width) {
      lines.push(line)
      line = word
    } else {
      line = candidate
    }
  })
  if (line) lines.push(line)
  return lines.slice(0, 6)
}

const drawCenteredText = (page, text, font, size, panelX, panelWidth, y, color) => {
  const textWidth = font.widthOfTextAtSize(text, size)
  page.drawText(text, { x: panelX + (panelWidth - textWidth) / 2, y, size, font, color })
}

const wrapCoverText = (text, font, size, width) => {
  const words = text.split(/\s+/)
  const lines = []
  let line = ""
  words.forEach(word => {
    const candidate = line ? `${line} ${word}` : word
    if (line && font.widthOfTextAtSize(candidate, size) > width) {
      lines.push(line)
      line = word
    } else {
      line = candidate
    }
  })
  if (line) lines.push(line)
  return lines
}
