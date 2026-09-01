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

  async build({ title, creator, description, width, height }) {
    const coverWidth = Number(width)
    const coverHeight = Number(height)
    const spineWidth = coverWidth - TRIM_WIDTH * 2 - BLEED * 2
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
    const accent = rgb(0.72, 0.12, 0.08)
    page.drawRectangle({ x: 0, y: 0, width: coverWidth, height: coverHeight, color: paper })

    const spineX = BLEED + TRIM_WIDTH
    const frontX = spineX + spineWidth
    page.drawRectangle({ x: spineX, y: 0, width: spineWidth, height: coverHeight, color: ink })
    page.drawRectangle({ x: frontX, y: 0, width: TRIM_WIDTH + BLEED, height: coverHeight, color: accent })

    const displayTitle = String(title || "Custom Bible").toUpperCase()
    const titleLines = fitCoverTitle(displayTitle, semibold, TRIM_WIDTH - 96)
    let titleY = coverHeight - 142
    titleLines.forEach(line => {
      page.drawText(line, { x: frontX + 48, y: titleY, size: 31, font: semibold, color: paper })
      titleY -= 35
    })
    page.drawText("A CUSTOM SCRIPTURE EDITION", { x: frontX + 50, y: 74, size: 8.5, font: regular, color: paper })
    page.drawText(`ASSEMBLED BY ${String(creator || "ANYBIBLE READER").toUpperCase()}`, {
      x: frontX + 50, y: 52, size: 7.5, font: regular, color: paper
    })

    const spineTitleSize = Math.min(13, Math.max(7, spineWidth * 0.48))
    const spineTitleWidth = regular.widthOfTextAtSize(displayTitle, spineTitleSize)
    if (spineTitleWidth < TRIM_HEIGHT - 120) {
      page.drawText(displayTitle, {
        x: spineX + spineWidth / 2 - spineTitleSize / 2,
        y: BLEED + (TRIM_HEIGHT - spineTitleWidth) / 2,
        size: spineTitleSize,
        font: regular,
        color: paper,
        rotate: degrees(90)
      })
    }

    const backText = String(description || "A custom scripture collection assembled with AnyBible.com.")
    const backLines = wrapCoverText(backText, regular, 11, TRIM_WIDTH - 104).slice(0, 12)
    let backY = coverHeight - 118
    backLines.forEach(line => {
      page.drawText(line, { x: 52, y: backY, size: 11, font: regular, color: ink })
      backY -= 16
    })
    page.drawText("ANYBIBLE.COM", { x: 52, y: 52, size: 8, font: semibold, color: ink })

    document.setTitle(`${title} — cover`)
    document.setAuthor(creator)
    document.setCreator("")
    document.setProducer("")
    return { bytes: await document.save(), width: coverWidth, height: coverHeight, spineWidth }
  }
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
