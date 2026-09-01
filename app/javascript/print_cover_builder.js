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

  async build({ title, creator, description, color = "navy", bindingType = "paperback", pageCount = 32, width, height }) {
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

    const displayTitle = String(title || "Custom Bible").toUpperCase()
    const safeInset = hardcover ? 72 : 48
    const titleLines = fitCoverTitle(displayTitle, semibold, Math.min(TRIM_WIDTH, panelWidth) - safeInset * 2)
    let titleY = coverHeight - (hardcover ? 170 : 142)
    titleLines.forEach(line => {
      page.drawText(line, { x: frontX + safeInset, y: titleY, size: 31, font: semibold, color: coverInk })
      titleY -= 35
    })
    page.drawText("A CUSTOM SCRIPTURE EDITION", { x: frontX + safeInset, y: safeInset + 22, size: 8.5, font: regular, color: coverInk })
    page.drawText(`ASSEMBLED BY ${String(creator || "ANYBIBLE READER").toUpperCase()}`, {
      x: frontX + safeInset, y: safeInset, size: 7.5, font: regular, color: coverInk
    })

    const spineTitleSize = Math.min(13, Math.max(7, spineWidth * 0.48))
    const spineTitleWidth = regular.widthOfTextAtSize(displayTitle, spineTitleSize)
    if (spineTitleWidth < TRIM_HEIGHT - 120) {
      page.drawText(displayTitle, {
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

    document.setTitle(`${title} — cover`)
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

const fitCoverTitle = (title, font, width) => {
  const words = title.split(/\s+/)
  const lines = []
  let line = ""
  words.forEach(word => {
    const candidate = line ? `${line} ${word}` : word
    if (line && font.widthOfTextAtSize(candidate, 31) > width) {
      lines.push(line)
      line = word
    } else {
      line = candidate
    }
  })
  if (line) lines.push(line)
  return lines.slice(0, 6)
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
