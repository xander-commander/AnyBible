import { US_TRADE_PRINT_TEMPLATE } from "us_trade_print_template"

const PAGE_WIDTH = US_TRADE_PRINT_TEMPLATE.trim.width
const PAGE_HEIGHT = US_TRADE_PRINT_TEMPLATE.trim.height
const BLEED = US_TRADE_PRINT_TEMPLATE.interior.bleed
const DOCUMENT_WIDTH = US_TRADE_PRINT_TEMPLATE.interior.documentWidthWithBleed
const DOCUMENT_HEIGHT = US_TRADE_PRINT_TEMPLATE.interior.documentHeightWithBleed
const BODY_SIZE = 10.5
const BODY_LEADING = 12.15
const VERSE_GAP = 1.5
const VERSE_SIZE = 7.5
const VERSE_GUTTER = 14
const TEXT_RIGHT_BUFFER = 9
const TOP_MARGIN = 44
const BOTTOM_MARGIN = US_TRADE_PRINT_TEMPLATE.interior.safetyMargin
const CHAPTER_SPACE_BEFORE = 12.15
const CHAPTER_SPACE_AFTER = 6
const TOC_ENTRIES_PER_PAGE = 27
const TOC_RIGHT_INSET = 18
const FIXED_FRONT_MATTER_PAGES = 2
const END_BLANK_PAGES = 2
const TYPESET_EVENTS_PER_YIELD = 24

export const PRINT_FONT_URLS = Object.freeze({
  regularFontUrl: "/fonts/gelasio/Gelasio-Regular.ttf",
  semiboldFontUrl: "/fonts/gelasio/Gelasio-Regular.ttf"
})

const MARGIN_PROFILES = [
  { maximumPages: 60, inside: 36, outside: 36, label: "0.5-inch short-volume gutter" },
  { maximumPages: 150, inside: 45, outside: 36, label: "0.625-inch short-volume gutter" },
  { maximumPages: 400, inside: 72, outside: 36, label: "1-inch medium-volume gutter" },
  { maximumPages: 600, inside: 81, outside: 36, label: "1.125-inch long-volume gutter" },
  { maximumPages: Number.POSITIVE_INFINITY, inside: 90, outside: 36, label: "1.25-inch extra-long-volume gutter" }
]

export class PrintPdfBuilder {
  constructor({ pdfLib, fontkit, regularFontUrl }) {
    this.pdfLib = pdfLib
    this.fontkit = fontkit
    this.regularFontUrl = regularFontUrl
    this.fontBytesPromise = null
  }

  async build({ books, title, estimatedPages = 0, onProgress = () => {} }) {
    const printableBooks = books.filter(book => String(book.content || "").trim())
    if (!printableBooks.length) throw new Error("No formatted scripture text is available for print typesetting.")

    let profile = marginProfileFor(estimatedPages || estimatePages(printableBooks))
    let result
    for (let attempt = 0; attempt < 3; attempt += 1) {
      result = await this.render({ books: printableBooks, title, profile, onProgress })
      const finalProfile = marginProfileFor(result.pageCount)
      if (finalProfile.inside === profile.inside) break
      profile = finalProfile
    }

    onProgress({ phase: "saving", completed: printableBooks.length, total: printableBooks.length })
    await yieldToBrowser()
    return {
      bytes: await result.document.save({ objectsPerTick: 20 }),
      pageCount: result.pageCount,
      profile,
      contents: result.contents
    }
  }

  async render({ books, title, profile, onProgress }) {
    const { PDFDocument } = this.pdfLib
    const document = await PDFDocument.create()
    document.registerFontkit(this.fontkit)

    const [regularBytes] = await this.fontBytes()
    const regular = await document.embedFont(regularBytes, { subset: true, customName: "AAAAAA+Gelasio-Regular" })
    const semibold = regular
    const displayRegular = regular
    const displaySemibold = semibold
    const imprintRegular = regular
    const imprintSemibold = semibold
    const fonts = { regular, semibold, displayRegular, displaySemibold, imprintRegular, imprintSemibold }

    document.setTitle(title)
    document.setSubject("Custom scripture edition")
    document.setCreator("")
    document.setProducer("")

    const titlePage = this.addPage(document, profile, { blank: true })
    this.drawTitlePage({ state: titlePage, title, fonts })
    const imprintPage = this.addPage(document, profile, { blank: true })
    this.drawImprintPage({ state: imprintPage, title, books, fonts })

    const tocPageCount = Math.max(1, Math.ceil(books.length / TOC_ENTRIES_PER_PAGE))
    const tocPages = Array.from({ length: tocPageCount }, () => this.addPage(document, profile, { folio: false }))
    this.ensureNextPageIsRecto(document, profile)
    const frontMatterPageCount = document.getPageCount()
    const omitOpeningVersion = books.every(book => displayVersionName(book.version_label || book.version || "") === "King James Version")

    const contents = []
    for (let bookIndex = 0; bookIndex < books.length; bookIndex += 1) {
      const book = books[bookIndex]
      const displayedBook = omitOpeningVersion
        ? { ...book, title: titleWithoutKingJamesPrefix(book.title) }
        : book
      onProgress({ phase: "typesetting", completed: bookIndex, total: books.length, title: book.title })
      await yieldToBrowser()
      this.ensureNextPageIsRecto(document, profile)
      const startPage = document.getPageCount() - frontMatterPageCount + 1
      contents.push({ title: displayedBook.title, version: book.version_label || book.version || "", page: startPage })
      await this.typesetBook({ document, book: displayedBook, fonts, profile, folioOffset: frontMatterPageCount, omitOpeningVersion })
    }

    for (let index = 0; index < END_BLANK_PAGES; index += 1) this.addPage(document, profile, { blank: true })
    if (document.getPageCount() % 2 !== 0) this.addPage(document, profile, { blank: true })

    this.drawContents({ pages: tocPages, contents, title, fonts, profile })
    this.preparePagesForFullBleed(document)
    return { document, pageCount: document.getPageCount(), contents }
  }

  preparePagesForFullBleed(document) {
    document.getPages().forEach(page => {
      page.translateContent(BLEED, BLEED)
      page.setMediaBox(0, 0, DOCUMENT_WIDTH, DOCUMENT_HEIGHT)
      page.setCropBox(0, 0, DOCUMENT_WIDTH, DOCUMENT_HEIGHT)
      page.setTrimBox(BLEED, BLEED, PAGE_WIDTH, PAGE_HEIGHT)
    })
  }

  drawTitlePage({ state, title, fonts }) {
    const center = PAGE_WIDTH / 2
    const kicker = "THE HOLY SCRIPTURES"
    state.page.drawText(kicker, {
      x: center - fonts.displaySemibold.widthOfTextAtSize(kicker, 8) / 2,
      y: PAGE_HEIGHT - 128,
      size: 8,
      font: fonts.displaySemibold
    })
    state.page.drawLine({
      start: { x: center - 28, y: PAGE_HEIGHT - 144 },
      end: { x: center + 28, y: PAGE_HEIGHT - 144 },
      thickness: 0.55,
      color: this.pdfLib.grayscale(0.28)
    })

    const editionTitle = String(title || "Custom Bible")
    const titleSize = fittingFontSize(editionTitle, fonts.displaySemibold, 25, 18, PAGE_WIDTH - 116)
    const titleLines = wrapText(editionTitle, fonts.displaySemibold, titleSize, PAGE_WIDTH - 116)
    let titleY = PAGE_HEIGHT - 202
    titleLines.forEach(line => {
      state.page.drawText(line, {
        x: center - fonts.displaySemibold.widthOfTextAtSize(line, titleSize) / 2,
        y: titleY,
        size: titleSize,
        font: fonts.displaySemibold
      })
      titleY -= titleSize * 1.18
    })

    const subtitle = "A SELECTION FROM THE HOLY SCRIPTURES"
    state.page.drawText(subtitle, {
      x: center - fonts.displayRegular.widthOfTextAtSize(subtitle, 7.5) / 2,
      y: titleY - 14,
      size: 7.5,
      font: fonts.displayRegular,
      color: this.pdfLib.grayscale(0.42)
    })

    const publisher = "ANYBIBLE"
    state.page.drawText(publisher, {
      x: center - fonts.displaySemibold.widthOfTextAtSize(publisher, 8) / 2,
      y: 72,
      size: 8,
      font: fonts.displaySemibold
    })
  }

  drawImprintPage({ state, title, books, fonts }) {
    const center = PAGE_WIDTH / 2
    const width = PAGE_WIDTH - 112
    const versions = scriptureVersions(books)
    const blocks = []
    const addBlock = (text, { font = fonts.imprintRegular, size = 9, gap = 13, after = 0 } = {}) => {
      const lines = wrapText(text, font, size, width)
      if (lines.length) blocks.push({ lines, font, size, gap, after })
    }

    addBlock(String(title || "Custom Bible"), { font: fonts.imprintSemibold, size: 10.25, gap: 14.5 })
    if (versions.length === 1) {
      addBlock(versions[0], { after: 13 })
    } else if (versions.length > 1) {
      addBlock("Scripture versions:", { font: fonts.imprintSemibold, size: 8.75, gap: 12 })
      addBlock(versions.join(" · "), { size: 8.75, gap: 12, after: 13 })
    } else {
      blocks.at(-1).after = 13
    }

    addBlock("Published by:")
    addBlock("AnyBible", { font: fonts.imprintSemibold, after: 13 })
    scriptureRightsNotices(books).forEach((notice, index, notices) => {
      addBlock(notice, { after: index === notices.length - 1 ? 13 : 4 })
    })
    addBlock("This edition was arranged and typeset by AnyBible.")
    addBlock(`First published in this edition ${new Date().getFullYear()}.`)

    const lines = blocks.flatMap(block => block.lines.map((line, index) => ({
      line,
      font: block.font,
      size: block.size,
      advance: block.gap + (index === block.lines.length - 1 ? block.after : 0)
    })))
    const baselineSpan = lines.slice(0, -1).reduce((sum, line) => sum + line.advance, 0)
    let y = PAGE_HEIGHT / 2 + baselineSpan / 2
    lines.forEach(line => {
      state.page.drawText(line.line, {
        x: center - line.font.widthOfTextAtSize(line.line, line.size) / 2,
        y,
        size: line.size,
        font: line.font
      })
      y -= line.advance
    })
  }

  async fontBytes() {
    if (!this.fontBytesPromise) {
      this.fontBytesPromise = Promise.all([
        fetchBytes(this.regularFontUrl)
      ])
    }
    return this.fontBytesPromise
  }

  addPage(document, profile, { header = "", folio = true, blank = false, folioOffset = 0 } = {}) {
    const page = document.addPage([PAGE_WIDTH, PAGE_HEIGHT])
    page.setCropBox(0, 0, PAGE_WIDTH, PAGE_HEIGHT)
    page.setTrimBox(0, 0, PAGE_WIDTH, PAGE_HEIGHT)
    const pageNumber = document.getPageCount()
    const margins = pageMargins(pageNumber, profile)
    const state = {
      page,
      pageNumber: pageNumber - folioOffset,
      margins,
      textX: margins.left + VERSE_GUTTER,
      textWidth: PAGE_WIDTH - margins.left - margins.right - VERSE_GUTTER - TEXT_RIGHT_BUFFER,
      y: PAGE_HEIGHT - TOP_MARGIN - BODY_SIZE
    }

    if (!blank) {
      state.decorations = { header, folio }
    }
    return state
  }

  decoratePage(state, fonts) {
    if (!state.decorations) return
    const { page, pageNumber, margins } = state
    const { header, folio } = state.decorations
    if (header) {
      page.drawText(header.toUpperCase(), {
        x: margins.left,
        y: PAGE_HEIGHT - 29,
        size: fittingFontSize(header.toUpperCase(), fonts.displayRegular, 7.25, 6, 112),
        font: fonts.displayRegular,
        color: this.pdfLib.grayscale(0.32)
      })
    }
    if (folio) drawOutsideFolio(page, pageNumber, fonts.displayRegular)
    state.decorations = null
  }

  ensureNextPageIsRecto(document, profile) {
    const nextPageNumber = document.getPageCount() + 1
    if (nextPageNumber % 2 === 0) this.addPage(document, profile, { blank: true })
  }

  async typesetBook({ document, book, fonts, profile, folioOffset, omitOpeningVersion = false }) {
    const events = parseBookEvents(book.content)
    if (!events.some(event => event.kind === "verse" || event.kind === "prose")) {
      throw new Error(`${book.title} does not contain typesettable scripture text.`)
    }

    let state = this.addPage(document, profile, { folio: true, folioOffset })
    this.decoratePage(state, fonts)
    this.drawOpening({ state, book, fonts, omitVersion: omitOpeningVersion })

    const finalVerseIndexes = events
      .map((event, index) => event.kind === "verse" ? index : null)
      .filter(index => index !== null)
      .slice(-3)
    const balancedEndingStart = finalVerseIndexes.length === 3 ? finalVerseIndexes[0] : null

    let firstChapter = true
    for (let index = 0; index < events.length; index += 1) {
      if (index > 0 && index % TYPESET_EVENTS_PER_YIELD === 0) await yieldToBrowser()
      const event = events[index]
      if (balancedEndingStart === index) {
        const ending = events.slice(index).filter(candidate => candidate.kind === "verse")
        const requiredHeight = ending.reduce(
          (height, verse) => height + wrapText(verse.text, fonts.regular, BODY_SIZE, state.textWidth).length * BODY_LEADING + VERSE_GAP,
          0
        )
        if (requiredHeight <= usableBodyHeight() && state.y - requiredHeight < BOTTOM_MARGIN) {
          state = this.nextScripturePage({ document, book, fonts, profile, folioOffset })
        }
      }

      if (event.kind === "chapter") {
        state = this.drawChapter({ document, state, book, fonts, profile, folioOffset, number: event.number, opening: firstChapter })
        firstChapter = false
      } else if (event.kind === "verse") {
        state = this.drawVerse({ document, state, book, fonts, profile, folioOffset, event })
      } else if (event.kind === "superscription") {
        state = this.drawCenteredText({ document, state, book, fonts, profile, folioOffset, text: event.text, size: 9.25 })
      } else if (event.kind === "prose") {
        state = await this.drawProse({ document, state, book, fonts, profile, folioOffset, text: event.text })
      }
    }
  }

  drawOpening({ state, book, fonts, omitVersion = false }) {
    const center = state.margins.left + (PAGE_WIDTH - state.margins.left - state.margins.right) / 2
    const title = String(book.title || "").toUpperCase()
    const titleSize = fittingFontSize(title, fonts.displaySemibold, 18, 12, PAGE_WIDTH - state.margins.left - state.margins.right)
    state.page.drawText(title, {
      x: center - fonts.displaySemibold.widthOfTextAtSize(title, titleSize) / 2,
      y: PAGE_HEIGHT - 61,
      size: titleSize,
      font: fonts.displaySemibold
    })
    const version = String(book.version_label || book.version || "").toUpperCase()
    if (version && !omitVersion) {
      state.page.drawText(version, {
        x: center - fonts.displayRegular.widthOfTextAtSize(version, 7.5) / 2,
        y: PAGE_HEIGHT - 84,
        size: 7.5,
        font: fonts.displayRegular,
        color: this.pdfLib.grayscale(0.52)
      })
    }
    state.y = PAGE_HEIGHT - (omitVersion ? 102 : 128)
  }

  drawChapter({ document, state, book, fonts, profile, folioOffset, number, opening }) {
    const required = 14.4 + CHAPTER_SPACE_AFTER + BODY_LEADING * 2 + (opening ? 0 : CHAPTER_SPACE_BEFORE)
    if (!opening) state.y -= CHAPTER_SPACE_BEFORE
    if (state.y - required < BOTTOM_MARGIN) state = this.nextScripturePage({ document, book, fonts, profile, folioOffset })

    const heading = `CHAPTER ${number}`
    const center = state.margins.left + (PAGE_WIDTH - state.margins.left - state.margins.right) / 2
    state.page.drawText(heading, {
      x: center - fonts.displaySemibold.widthOfTextAtSize(heading, 9) / 2,
      y: state.y,
      size: 9,
      font: fonts.displaySemibold
    })
    state.y -= 14.4 + CHAPTER_SPACE_AFTER
    return state
  }

  drawVerse({ document, state, book, fonts, profile, folioOffset, event }) {
    let lines = wrapText(event.text, fonts.regular, BODY_SIZE, state.textWidth)
    for (let index = 0; index < lines.length; index += 1) {
      if (state.y < BOTTOM_MARGIN + BODY_LEADING) {
        state = this.nextScripturePage({ document, book, fonts, profile, folioOffset })
      }
      if (index === 0) {
        const numberWidth = fonts.regular.widthOfTextAtSize(event.number, VERSE_SIZE)
        state.page.drawText(event.number, {
          x: state.textX - 3 - numberWidth,
          y: state.y + 1.8,
          size: VERSE_SIZE,
          font: fonts.regular
        })
      }
      drawTextLine({
        page: state.page,
        line: lines[index],
        x: state.textX,
        y: state.y,
        width: state.textWidth,
        font: fonts.regular,
        size: BODY_SIZE,
        justify: index < lines.length - 1
      })
      state.y -= BODY_LEADING
    }
    state.y -= VERSE_GAP
    return state
  }

  async drawProse({ document, state, book, fonts, profile, folioOffset, text }) {
    const lines = wrapText(text, fonts.regular, BODY_SIZE, state.textWidth)
    for (let index = 0; index < lines.length; index += 1) {
      if (index > 0 && index % TYPESET_EVENTS_PER_YIELD === 0) await yieldToBrowser()
      const line = lines[index]
      if (state.y < BOTTOM_MARGIN + BODY_LEADING) {
        state = this.nextScripturePage({ document, book, fonts, profile, folioOffset })
      }
      drawTextLine({
        page: state.page,
        line,
        x: state.textX,
        y: state.y,
        width: state.textWidth,
        font: fonts.regular,
        size: BODY_SIZE,
        justify: index < lines.length - 1
      })
      state.y -= BODY_LEADING
    }
    state.y -= BODY_LEADING * 0.5
    return state
  }

  drawCenteredText({ document, state, book, fonts, profile, folioOffset, text, size }) {
    const lines = wrapText(text, fonts.regular, size, state.textWidth - 24)
    if (state.y - lines.length * (size + 1.5) < BOTTOM_MARGIN) {
      state = this.nextScripturePage({ document, book, fonts, profile, folioOffset })
    }
    const center = state.textX + state.textWidth / 2
    lines.forEach(line => {
      state.page.drawText(line, {
        x: center - fonts.regular.widthOfTextAtSize(line, size) / 2,
        y: state.y,
        size,
        font: fonts.regular
      })
      state.y -= size + 1.5
    })
    state.y -= 2.5
    return state
  }

  nextScripturePage({ document, book, fonts, profile, folioOffset }) {
    const state = this.addPage(document, profile, { header: book.title, folio: true, folioOffset })
    this.decoratePage(state, fonts)
    return state
  }

  drawContents({ pages, contents, title, fonts, profile }) {
    const versions = [...new Set(contents.map(entry => String(entry.version || "").trim().toUpperCase()).filter(Boolean))]
    const sharedVersion = versions.length === 1 ? versions[0] : ""

    pages.forEach((state, pageIndex) => {
      this.decoratePage(state, fonts)
      const center = state.margins.left + (PAGE_WIDTH - state.margins.left - state.margins.right) / 2
      if (pageIndex === 0) {
        state.page.drawText("CONTENTS", {
          x: center - fonts.displaySemibold.widthOfTextAtSize("CONTENTS", 12) / 2,
          y: PAGE_HEIGHT - 78,
          size: 12,
          font: fonts.displaySemibold
        })
        if (sharedVersion) {
          const versionWidth = fonts.displayRegular.widthOfTextAtSize(sharedVersion, 7)
          state.page.drawText(sharedVersion, {
            x: center - versionWidth / 2,
            y: PAGE_HEIGHT - 96,
            size: 7,
            font: fonts.displayRegular,
            color: this.pdfLib.grayscale(0.5)
          })
        }
      } else {
        state.page.drawText("CONTENTS CONTINUED", {
          x: state.margins.left,
          y: PAGE_HEIGHT - 58,
          size: 8.5,
          font: fonts.displaySemibold
        })
        if (sharedVersion) {
          state.page.drawText(sharedVersion, {
            x: state.margins.left + fonts.displaySemibold.widthOfTextAtSize("CONTENTS CONTINUED", 8.5) + 8,
            y: PAGE_HEIGHT - 57,
            size: 6.5,
            font: fonts.displayRegular,
            color: this.pdfLib.grayscale(0.5)
          })
        }
      }

      const ruleY = pageIndex === 0 ? PAGE_HEIGHT - 112 : PAGE_HEIGHT - 70
      state.page.drawLine({
        start: { x: state.margins.left, y: ruleY },
        end: { x: PAGE_WIDTH - state.margins.right, y: ruleY },
        thickness: 0.45,
        color: this.pdfLib.grayscale(0.55)
      })

      const start = pageIndex * TOC_ENTRIES_PER_PAGE
      const pageContents = contents.slice(start, start + TOC_ENTRIES_PER_PAGE)
      let y = pageIndex === 0 ? PAGE_HEIGHT - 137 : PAGE_HEIGHT - 91
      pageContents.forEach(entry => {
        const pageText = String(entry.page)
        const pageWidth = fonts.displaySemibold.widthOfTextAtSize(pageText, 8.5)
        const version = sharedVersion ? "" : String(entry.version || "").trim().toUpperCase()
        const versionWidth = version ? fonts.displayRegular.widthOfTextAtSize(version, 6.5) : 0
        const pageNumberX = PAGE_WIDTH - state.margins.right - TOC_RIGHT_INSET - pageWidth
        const rightColumnX = pageNumberX - 18
        const titleWidth = rightColumnX - state.margins.left - versionWidth - (version ? 10 : 0)
        const displayTitle = truncateToWidth(entry.title, fonts.displayRegular, 8.75, titleWidth)
        state.page.drawText(displayTitle, { x: state.margins.left, y, size: 8.75, font: fonts.displayRegular })
        const leaderStart = state.margins.left + fonts.displayRegular.widthOfTextAtSize(displayTitle, 8.75) + 8
        const leaderEnd = (version ? rightColumnX - versionWidth - 8 : pageNumberX - 9)
        if (leaderEnd > leaderStart) {
          state.page.drawLine({
            start: { x: leaderStart, y: y + 2.2 },
            end: { x: leaderEnd, y: y + 2.2 },
            thickness: 0.3,
            color: this.pdfLib.grayscale(0.72)
          })
        }
        state.page.drawText(pageText, {
          x: pageNumberX,
          y,
          size: 8.5,
          font: fonts.displaySemibold
        })
        if (version) {
          state.page.drawText(version, {
            x: rightColumnX - versionWidth,
            y: y + 1,
            size: 6.5,
            font: fonts.displayRegular,
            color: this.pdfLib.grayscale(0.5)
          })
        }
        y -= 16.5
      })
    })
  }
}

export function formattedEditionDate(date = new Date()) {
  return new Intl.DateTimeFormat("en-US", {
    month: "long",
    day: "numeric",
    year: "numeric"
  }).format(date)
}

const displayVersionName = version => /^(?:KJV|KING JAMES VERSION)$/i.test(String(version).trim())
  ? "King James Version"
  : String(version).trim()

const titleWithoutKingJamesPrefix = title => {
  const original = String(title || "").trim()
  return original.replace(/^(?:KJV|KING JAMES VERSION)\s*(?:[-:—]\s*)?/i, "").trim() || original
}

const scriptureVersions = books => [...new Set(
  books.map(book => displayVersionName(book.version_label || book.version || "")).filter(Boolean)
)]

const scriptureRightsNotices = books => {
  const versions = scriptureVersions(books)
  if (!versions.length) return ["Scripture texts retain their respective copyrights."]

  const includesKingJames = versions.includes("King James Version")
  const includesOtherVersions = versions.some(version => version !== "King James Version")
  const notices = []
  if (includesKingJames) notices.push("King James Version text is public domain in the United States.")
  if (includesOtherVersions) {
    notices.push(includesKingJames
      ? "Other scripture texts retain their respective copyrights."
      : "Scripture texts retain their respective copyrights.")
  }
  return notices
}

export const marginProfileFor = pageCount => (
  MARGIN_PROFILES.find(profile => pageCount <= profile.maximumPages) || MARGIN_PROFILES.at(-1)
)

export const estimateEditionPages = books => {
  let profile = marginProfileFor(books.reduce((sum, book) => sum + Number(book.source_page_count || 1), 0))
  let pages = 0
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const targetTextWidth = PAGE_WIDTH - profile.inside - profile.outside - VERSE_GUTTER - TEXT_RIGHT_BUFFER
    const widthFactor = 292 / targetTextWidth
    pages = FIXED_FRONT_MATTER_PAGES + Math.max(1, Math.ceil(books.length / TOC_ENTRIES_PER_PAGE))
    if ((pages + 1) % 2 === 0) pages += 1
    books.forEach(book => {
      if ((pages + 1) % 2 === 0) pages += 1
      pages += Math.max(1, Math.ceil(Number(book.source_page_count || 1) * widthFactor))
    })
    pages += END_BLANK_PAGES
    if (pages % 2 !== 0) pages += 1
    const nextProfile = marginProfileFor(pages)
    if (nextProfile.inside === profile.inside) break
    profile = nextProfile
  }
  return pages
}

const estimatePages = books => estimateEditionPages(books.map(book => ({ ...book, source_page_count: Math.max(1, Math.ceil(String(book.content || "").length / 1800)) })))

const pageMargins = (pageNumber, profile) => pageNumber % 2 === 1
  ? { left: profile.inside, right: profile.outside }
  : { left: profile.outside, right: profile.inside }

const usableBodyHeight = () => PAGE_HEIGHT - TOP_MARGIN - BOTTOM_MARGIN

const fetchBytes = async url => {
  const response = await fetch(url)
  if (!response.ok) throw new Error(`Could not load print font: ${url}`)
  return response.arrayBuffer()
}

const yieldToBrowser = () => {
  if (typeof window !== "undefined" && window.scheduler?.yield) return window.scheduler.yield()
  return new Promise(resolve => setTimeout(resolve, 0))
}

const drawOutsideFolio = (page, pageNumber, font) => {
  const text = String(pageNumber)
  const width = font.widthOfTextAtSize(text, 8)
  page.drawText(text, {
    x: pageNumber % 2 === 1 ? PAGE_WIDTH - 34 - width : 34,
    y: US_TRADE_PRINT_TEMPLATE.interior.safetyMargin,
    size: 8,
    font
  })
}

const fittingFontSize = (text, font, initial, minimum, availableWidth) => {
  let size = initial
  while (size > minimum && font.widthOfTextAtSize(text, size) > availableWidth) size -= 0.25
  return size
}

const truncateToWidth = (text, font, size, width) => {
  if (font.widthOfTextAtSize(text, size) <= width) return text
  let output = String(text)
  while (output.length && font.widthOfTextAtSize(`${output}…`, size) > width) output = output.slice(0, -1)
  return `${output.trimEnd()}…`
}

const wrapText = (text, font, size, width) => {
  const words = String(text || "").replace(/\s+/g, " ").trim().split(" ").filter(Boolean)
  if (!words.length) return []
  const lines = []
  let line = words.shift()
  words.forEach(word => {
    const candidate = `${line} ${word}`
    if (font.widthOfTextAtSize(candidate, size) <= width) {
      line = candidate
    } else {
      lines.push(line)
      line = word
    }
  })
  lines.push(line)
  return lines
}

const drawTextLine = ({ page, line, x, y, width, font, size, justify }) => {
  const words = line.split(" ")
  if (!justify || words.length < 2) {
    page.drawText(line, { x, y, size, font })
    return
  }

  const wordsWidth = words.reduce((sum, word) => sum + font.widthOfTextAtSize(word, size), 0)
  const spacing = Math.max(font.widthOfTextAtSize(" ", size), (width - wordsWidth) / (words.length - 1))
  let cursor = x
  words.forEach((word, index) => {
    page.drawText(word, { x: cursor, y, size, font })
    cursor += font.widthOfTextAtSize(word, size)
    if (index < words.length - 1) cursor += spacing
  })
}

const parseBookEvents = content => {
  const normalized = String(content || "").replace(/\r/g, "").trim()
  const chapterMatches = Array.from(normalized.matchAll(/^CHAPTER\s+(\d+)\s*$/gim))
  if (!chapterMatches.length) return [{ kind: "chapter", number: "1" }, { kind: "prose", text: normalized }]

  const events = []
  chapterMatches.forEach((chapter, index) => {
    events.push({ kind: "chapter", number: chapter[1] })
    const start = chapter.index + chapter[0].length
    const end = chapterMatches[index + 1]?.index ?? normalized.length
    const chapterText = normalized.slice(start, end).replace(/\n+/g, " ").replace(/\s+/g, " ").trim()
    const verseMatches = Array.from(chapterText.matchAll(/(?:^|\s)(\d{1,3}(?:-\d{1,3})?)[ \t]+(?=[A-Z“‘'([])/g))
    if (!verseMatches.length) {
      if (chapterText) events.push({ kind: "prose", text: chapterText })
      return
    }

    const superscription = chapterText.slice(0, verseMatches[0].index).trim()
    if (superscription) events.push({ kind: "superscription", text: superscription })
    verseMatches.forEach((verse, verseIndex) => {
      const textStart = verse.index + verse[0].length
      const textEnd = verseMatches[verseIndex + 1]?.index ?? chapterText.length
      events.push({
        kind: "verse",
        number: verse[1],
        text: chapterText.slice(textStart, textEnd).replace(/\s+/g, " ").trim()
      })
    })
  })
  return events
}
