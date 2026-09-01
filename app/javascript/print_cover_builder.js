import { US_TRADE_PRINT_TEMPLATE } from "us_trade_print_template"

const { trim, paperback, casewrap, dustJacket } = US_TRADE_PRINT_TEMPLATE
const MINIMUM_SPINE_TEXT_PAGE_COUNT = 81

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
    const geometry = coverGeometry({ bindingType, coverWidth, coverHeight })
    const { backX, frontX, panelWidth, panelY, panelHeight, spineX, spineWidth, safeInset } = geometry
    if (!Number.isFinite(coverWidth) || !Number.isFinite(coverHeight) || spineWidth <= 0) {
      throw new Error("The cover dimensions are invalid.")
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
    // Carry one uninterrupted cover color through the bleed, flaps, back,
    // spine, and front so normal trimming variance cannot expose a seam.
    page.drawRectangle({ x: 0, y: 0, width: coverWidth, height: coverHeight, color: accent })

    page.drawRectangle({ x: spineX, y: 0, width: spineWidth, height: coverHeight, color: accent })
    page.drawRectangle({
      x: frontX,
      y: 0,
      width: bindingType === "linen_wrap" ? panelWidth : coverWidth - frontX,
      height: coverHeight,
      color: accent
    })

    const displayTitle = String(title || "Custom Bible")
    const titleSize = 22
    const titleLineHeight = 27
    const titleLines = fitCoverTitle(displayTitle, semibold, panelWidth - safeInset * 2, titleSize)
    const titleGlyphHeight = semibold.heightAtSize(titleSize, { descender: false })
    const titleBlockHeight = titleGlyphHeight + (titleLines.length - 1) * titleLineHeight
    // Place the visible center of the title two-thirds of the way up the front
    // panel. Source Serif's glyph box sits slightly below its nominal line box,
    // so the baseline receives a small optical lift.
    const titleCenterY = panelY + panelHeight * (2 / 3)
    let titleY = titleCenterY - titleBlockHeight / 2 + titleSize / 6 + (titleLines.length - 1) * titleLineHeight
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
    const spineTitle = displayTitle.toUpperCase()
    const availableSpineLength = panelHeight - 120
    const widthAtOnePoint = regular.widthOfTextAtSize(spineTitle, 1)
    const sizeThatFitsLength = widthAtOnePoint > 0 ? availableSpineLength / widthAtOnePoint : 34
    const sizeForSpineWidth = Math.min(34, Math.max(7, spineWidth * 0.4))
    const spineTitleSize = Math.min(sizeForSpineWidth, sizeThatFitsLength)
    const spineTitleWidth = regular.widthOfTextAtSize(spineTitle, spineTitleSize)
    const spineTitleHeight = regular.heightAtSize(spineTitleSize, { descender: false })
    const spineOpticalCorrection = spineTitleSize * (2.25 / 13)
    if (Number(pageCount) >= MINIMUM_SPINE_TEXT_PAGE_COUNT && spineTitleSize >= 7 && spineTitleWidth <= availableSpineLength) {
      page.drawText(spineTitle, {
        x: spineX + spineWidth / 2 - spineTitleHeight / 2 + spineOpticalCorrection,
        y: panelY + (panelHeight + spineTitleWidth) / 2,
        size: spineTitleSize,
        font: regular,
        color: coverInk,
        rotate: degrees(-90)
      })
    }

    document.setTitle(`${title} — ${paperType} paper cover`)
    document.setAuthor(creator)
    document.setCreator("")
    document.setProducer("")
    return { bytes: await document.save({ objectsPerTick: 20 }), width: coverWidth, height: coverHeight, spineWidth }
  }
}

const coverGeometry = ({ bindingType, coverWidth, coverHeight }) => {
  if (bindingType === "linen_wrap") {
    const spineWidth = coverWidth - dustJacket.outerBleed * 2 - dustJacket.flapSectionWidth * 2 - dustJacket.panelWidth * 2
    const spineX = dustJacket.outerBleed + dustJacket.flapSectionWidth + dustJacket.panelWidth
    return {
      backX: dustJacket.outerBleed + dustJacket.flapSectionWidth,
      frontX: spineX + spineWidth,
      panelWidth: dustJacket.panelWidth,
      panelY: dustJacket.outerBleed,
      panelHeight: dustJacket.panelHeight,
      spineX,
      spineWidth,
      safeInset: dustJacket.safetyMargin + dustJacket.foldSafetyMargin
    }
  }

  if (bindingType === "casewrap") {
    const spineWidth = coverWidth - casewrap.wrap * 2 - casewrap.panelWidth * 2
    const spineX = casewrap.wrap + casewrap.panelWidth
    return {
      backX: casewrap.wrap,
      frontX: spineX + spineWidth,
      panelWidth: casewrap.panelWidth,
      panelY: casewrap.wrap,
      panelHeight: casewrap.panelHeight,
      spineX,
      spineWidth,
      safeInset: US_TRADE_PRINT_TEMPLATE.pointsPerInch
    }
  }

  const spineWidth = coverWidth - trim.width * 2 - paperback.bleed * 2
  const spineX = paperback.bleed + trim.width
  return {
    backX: paperback.bleed,
    frontX: spineX + spineWidth,
    panelWidth: trim.width,
    panelY: paperback.bleed,
    panelHeight: Math.min(trim.height, coverHeight - paperback.bleed * 2),
    spineX,
    spineWidth,
    safeInset: US_TRADE_PRINT_TEMPLATE.interior.safetyMargin + 12
  }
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
