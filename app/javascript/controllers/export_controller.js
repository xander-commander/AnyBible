import { Controller } from "@hotwired/stimulus"
import { PRINT_FONT_URLS, PrintPdfBuilder, estimateEditionPages, formattedEditionDate } from "print_pdf_builder"
import * as PDFLib from "pdf-lib"
import fontkit from "@pdf-lib/fontkit"

export default class extends Controller {
  static targets = [
    "data", "status", "printReadiness", "printMessage", "addBookLink",
    "volumeOrganizer", "volumeGrid", "volumeList", "volumePageCount", "volumeStatus",
    "pdfButton", "epubButton", "volumePdfButton", "volumeEpubButton",
    "overlay", "overlayHeading", "overlayMessage"
  ]
  static values = {
    title: String,
    creator: String,
    minPrintPages: { type: Number, default: 24 },
    maxPrintPages: { type: Number, default: 800 }
  }

  connect() {
    this.bookData = JSON.parse(this.dataTarget.textContent)
    this.pdfDocuments = new Map()
    this.bookPageCounts = []
    this.draggedVolumeItem = null
    this.exporting = false
    this.updatePrintReadiness()
  }

  get books() {
    return this.bookData
  }

  async pdf() {
    if (!this.books.length) return this.setStatus("Add at least one book before exporting.", "error")
    if (!this.printEngineReady) return this.setStatus("The print export engine did not load. Refresh and try again.", "error")
    const unavailable = this.books.filter(book => !String(book.content || "").trim())
    if (unavailable.length) {
      return this.setStatus(`Print text is still being prepared for: ${unavailable.map(book => book.title).join(", ")}.`, "error")
    }

    const estimatedPages = estimateEditionPages(this.books)
    if (estimatedPages > this.maxPrintPagesValue) {
      this.renderVolumeOrganizer()
      return this.setStatus(`This edition is about ${estimatedPages} pages. Divide it into print-safe volumes below.`, "error")
    }

    await this.withExportLoading(this.pdfButtonTarget, "Building PDF…", "We’re typesetting your edition with its contents, gutters, and page numbers. Larger editions may take a minute.", async () => {
      try {
        this.setStatus(`Typesetting ${this.books.length} book${this.books.length === 1 ? "" : "s"} with dynamic gutters, contents, and folios…`)
        const result = await this.buildPrintPdf(this.books, this.titleValue)
        this.download(result.bytes, `${this.slug}.pdf`, "application/pdf")
        this.setStatus(`PDF ready · ${result.pageCount} pages · ${result.profile.label}.`, "success")
      } catch (error) {
        console.error(error)
        this.setStatus(error.message || "Print export failed. Please try again.", "error")
      }
    })
  }

  async updatePrintReadiness() {
    if (!this.hasPrintReadinessTarget || !this.hasPrintMessageTarget) return

    const formattedBooks = this.books.filter(book => String(book.content || "").trim())
    if (!formattedBooks.length) {
      this.showPrintReadiness("not-ready", "No printable text yet", "Add a book whose formatted scripture text is ready for print typesetting.")
      this.toggleAddBookLink(true)
      return
    }

    if (!this.printEngineReady) {
      this.showPrintReadiness("unknown", "Page count unavailable", "Refresh the page so AnyBible can check whether this edition is ready for print.")
      return
    }

    try {
      await Promise.all(this.books.map(async (book, index) => {
        let pageCount = Math.max(1, Math.ceil(String(book.content || "").length / 1800))
        if (book.pdf_url) {
          const document = await this.loadPdf(book)
          pageCount = document.getPageCount()
        }
        this.bookPageCounts[index] = pageCount
        book.source_page_count = pageCount
      }))
      const pageCount = estimateEditionPages(formattedBooks)
      const pagesMissing = Math.max(this.minPrintPagesValue - pageCount, 0)

      if (pageCount > this.maxPrintPagesValue) {
        const volumeCount = Math.ceil(pageCount / this.maxPrintPagesValue)
        this.showPrintReadiness(
          "split",
          `${volumeCount} volumes needed · about ${pageCount} pages`,
          `The print exporter will calculate each volume’s final gutter, contents, recto blanks, and continuous folios.`
        )
        this.toggleAddBookLink(false)
        this.renderVolumeOrganizer(volumeCount)
      } else if (pagesMissing > 0) {
        const pageWord = pagesMissing === 1 ? "page" : "pages"
        this.showPrintReadiness(
          "not-ready",
          `${pageCount} / ${this.minPrintPagesValue} pages`,
          `This hardcover edition needs ${pagesMissing} more ${pageWord} before it can be printed. Add another book and check again.`
        )
        this.toggleAddBookLink(true)
      } else {
        this.showPrintReadiness(
          "ready",
          `Ready for print · about ${pageCount} pages`,
          "Final pagination and the publisher-safe inside margin will be calculated during export."
        )
        this.toggleAddBookLink(false)
      }
    } catch (error) {
      console.error(error)
      this.showPrintReadiness("unknown", "Could not verify page count", "A book file may be locked, damaged, or unavailable. Replace it before sending this edition to print.")
    }
  }

  renderVolumeOrganizer(requestedVolumeCount = null) {
    if (!this.hasVolumeOrganizerTarget || !this.hasVolumeGridTarget) return

    this.volumeOrganizerTarget.hidden = false
    this.volumeGridTarget.replaceChildren()

    const estimatedPages = estimateEditionPages(this.books)
    const volumeCount = requestedVolumeCount || Math.max(2, Math.ceil(estimatedPages / this.maxPrintPagesValue))
    this.balancedVolumeBookIndexes(volumeCount).forEach((bookIndexes, index) => {
      this.volumeGridTarget.appendChild(this.volumeColumnElement(index, bookIndexes))
    })
    this.volumePdfButtonTarget.textContent = `Download ${volumeCount} PDFs`
    this.volumeEpubButtonTarget.textContent = `Download ${volumeCount} EPUBs`
    this.refreshVolumes()
  }

  balancedVolumeBookIndexes(volumeCount) {
    const groups = Array.from({ length: volumeCount }, () => [])
    let groupIndex = 0
    let runningPages = 0
    let remainingPages = this.bookPageCounts.reduce((sum, pages) => sum + (pages || 1), 0)

    this.books.forEach((book, index) => {
      const pages = this.bookPageCounts[index] || 1
      const remainingGroups = volumeCount - groupIndex
      const target = remainingPages / remainingGroups
      const remainingBooks = this.books.length - index
      if (
        groupIndex < volumeCount - 1 &&
        groups[groupIndex].length > 0 &&
        runningPages + pages > target &&
        remainingBooks >= remainingGroups
      ) {
        remainingPages -= runningPages
        groupIndex += 1
        runningPages = 0
      }
      groups[groupIndex].push(index)
      runningPages += pages
    })
    return groups
  }

  volumeColumnElement(index, bookIndexes) {
    const section = document.createElement("section")
    section.className = "volume-column"

    const header = document.createElement("header")
    const identity = document.createElement("div")
    const label = document.createElement("span")
    label.textContent = "VOLUME"
    const number = document.createElement("strong")
    number.textContent = romanNumeral(index + 1)
    identity.append(label, number)
    const pages = document.createElement("b")
    pages.dataset.exportTarget = "volumePageCount"
    pages.textContent = `0 / ${this.maxPrintPagesValue} pages`
    header.append(identity, pages)

    const list = document.createElement("div")
    list.className = "volume-list"
    list.dataset.exportTarget = "volumeList"
    list.dataset.action = "dragover->export#volumeDragOver dragleave->export#volumeDragLeave drop->export#volumeDrop"
    bookIndexes.forEach(bookIndex => list.appendChild(this.volumeBookElement(this.books[bookIndex], bookIndex)))
    section.append(header, list)
    return section
  }

  volumeBookElement(book, index) {
    const item = document.createElement("article")
    item.className = "volume-book"
    item.draggable = true
    item.dataset.bookIndex = index
    item.dataset.action = "dragstart->export#startVolumeDrag dragend->export#endVolumeDrag"
    if ((this.bookPageCounts[index] || 0) > this.maxPrintPagesValue) item.classList.add("oversize")

    const grip = document.createElement("span")
    grip.className = "volume-book-grip"
    grip.textContent = "⣿"
    grip.setAttribute("aria-hidden", "true")

    const details = document.createElement("div")
    const title = document.createElement("strong")
    title.textContent = book.title
    const version = document.createElement("small")
    version.textContent = book.version || "Custom edition"
    details.append(title, version)

    const pages = document.createElement("b")
    const pageCount = this.bookPageCounts[index] || 0
    pages.textContent = pageCount ? `${pageCount} pp` : "EPUB only"
    item.append(grip, details, pages)
    return item
  }

  startVolumeDrag(event) {
    this.draggedVolumeItem = event.currentTarget
    event.currentTarget.classList.add("is-moving")
    event.dataTransfer.effectAllowed = "move"
    event.dataTransfer.setData("text/plain", event.currentTarget.dataset.bookIndex)
  }

  volumeDragOver(event) {
    event.preventDefault()
    if (!this.draggedVolumeItem) return

    const list = event.currentTarget
    list.classList.add("is-drop-target")
    const target = event.target.closest(".volume-book")
    if (!target || target === this.draggedVolumeItem || target.parentElement !== list) {
      if (!target) list.appendChild(this.draggedVolumeItem)
      return
    }

    const box = target.getBoundingClientRect()
    list.insertBefore(this.draggedVolumeItem, event.clientY > box.top + box.height / 2 ? target.nextSibling : target)
  }

  volumeDragLeave(event) {
    if (!event.currentTarget.contains(event.relatedTarget)) event.currentTarget.classList.remove("is-drop-target")
  }

  volumeDrop(event) {
    event.preventDefault()
    event.currentTarget.classList.remove("is-drop-target")
    this.refreshVolumes()
  }

  endVolumeDrag(event) {
    event.currentTarget.classList.remove("is-moving")
    this.volumeListTargets.forEach(list => list.classList.remove("is-drop-target"))
    this.draggedVolumeItem = null
    this.refreshVolumes()
  }

  refreshVolumes() {
    const totals = this.volumeListTargets.map((list, index) => {
      const total = estimateEditionPages(this.volumeBooks(list))
      this.volumePageCountTargets[index].textContent = `about ${total} / ${this.maxPrintPagesValue} pages`
      list.closest(".volume-column").classList.toggle("over-limit", total > this.maxPrintPagesValue)
      return total
    })
    const emptyVolume = this.volumeListTargets.some(list => this.volumeBookIndexes(list).length === 0)
    const oversizeBook = this.bookPageCounts.some(count => count > this.maxPrintPagesValue)
    const overLimit = totals.some(total => total > this.maxPrintPagesValue)
    const missingPrintText = this.books.some(book => !String(book.content || "").trim())
    const valid = !emptyVolume && !oversizeBook && !overLimit && !missingPrintText

    this.volumePdfButtonTarget.disabled = !valid
    this.volumeEpubButtonTarget.disabled = !valid || this.volumeListTargets.some(list => !this.volumeBooks(list).some(book => book.content && book.content.trim()))

    if (missingPrintText) {
      this.setVolumeStatus("Every selected book needs formatted scripture text before a publisher-safe PDF can be built.", "error")
    } else if (oversizeBook) {
      this.setVolumeStatus(`One book is over ${this.maxPrintPagesValue} pages and must be divided before this edition can be printed.`, "error")
    } else if (emptyVolume) {
      this.setVolumeStatus("Keep at least one book in each volume.", "error")
    } else if (overLimit) {
      this.setVolumeStatus(`A volume is over ${this.maxPrintPagesValue} pages. Drag one or more books to the other volume.`, "error")
    } else {
      this.setVolumeStatus("Every volume fits the configured print limit. Final page counts and gutters are calculated during export.", "success")
    }
  }

  volumeBookIndexes(list) {
    return Array.from(list.querySelectorAll(".volume-book"), item => Number(item.dataset.bookIndex))
  }

  volumeBooks(list) {
    return this.volumeBookIndexes(list).map(index => this.books[index])
  }

  async pdfVolumes() {
    if (this.volumePdfButtonTarget.disabled) return

    await this.withExportLoading(this.volumePdfButtonTarget, "Building PDFs…", "We’re typesetting each volume with its own contents, gutters, and page numbers. This may take a minute.", async () => {
      try {
        this.setVolumeStatus(`Typesetting ${this.volumeListTargets.length} print volumes…`)
        for (const [index, list] of this.volumeListTargets.entries()) {
          const books = this.volumeBooks(list)
          const volumeTitle = `${this.titleValue} — Volume ${index + 1}`
          this.setVolumeStatus(`Typesetting volume ${index + 1} of ${this.volumeListTargets.length}…`)
          const result = await this.buildPrintPdf(books, volumeTitle)
          if (result.pageCount > this.maxPrintPagesValue) {
            throw new Error(`Volume ${index + 1} is ${result.pageCount} pages after reflow. Move a book to another volume and try again.`)
          }
          this.download(result.bytes, `${this.slug}-volume-${index + 1}.pdf`, "application/pdf")
        }
        this.setVolumeStatus(`${this.volumeListTargets.length} publisher-ready PDFs are ready. Check your downloads.`, "success")
      } catch (error) {
        console.error(error)
        this.setVolumeStatus(error.message || "The multi-volume print export failed. Please try again.", "error")
      }
    })
  }

  async epubVolumes() {
    if (this.volumeEpubButtonTarget.disabled) return

    await this.withExportLoading(this.volumeEpubButtonTarget, "Building EPUBs…", "We’re packaging each volume into an ebook. This may take a moment.", async () => {
      try {
        this.setVolumeStatus(`Building ${this.volumeListTargets.length} ebook volumes…`)
        this.volumeListTargets.forEach((list, index) => {
          const books = this.volumeBooks(list).filter(book => book.content && book.content.trim())
          const title = `${this.titleValue} — Volume ${index + 1}`
          this.download(this.buildEpub(books, title), `${this.slug}-volume-${index + 1}.epub`, "application/epub+zip")
        })
        this.setVolumeStatus(`${this.volumeListTargets.length} EPUBs ready. Check your downloads.`, "success")
      } catch (error) {
        console.error(error)
        this.setVolumeStatus("The multi-volume EPUB export failed. Please try again.", "error")
      }
    })
  }

  setVolumeStatus(message, type = "") {
    this.volumeStatusTarget.textContent = message
    this.volumeStatusTarget.className = `volume-status ${type}`
  }

  get printEngineReady() {
    return Boolean(PDFLib?.PDFDocument && fontkit)
  }

  async buildPrintPdf(books, title) {
    if (!this.printPdfBuilder) {
      this.printPdfBuilder = new PrintPdfBuilder({
        pdfLib: PDFLib,
        fontkit,
        ...PRINT_FONT_URLS
      })
    }
    return this.printPdfBuilder.build({
      books,
      title,
      creator: this.creatorValue,
      estimatedPages: estimateEditionPages(books)
    })
  }

  async loadPdf(source) {
    if (!this.pdfDocuments.has(source.pdf_url)) {
      this.pdfDocuments.set(source.pdf_url, this.fetchPdf(source))
    }

    return this.pdfDocuments.get(source.pdf_url)
  }

  async fetchPdf(source) {
    const response = await fetch(source.pdf_url)
    if (!response.ok) throw new Error(`Could not load ${source.filename}`)

    return PDFLib.PDFDocument.load(await response.arrayBuffer(), { ignoreEncryption: false })
  }

  showPrintReadiness(state, heading, message) {
    this.printReadinessTarget.className = `print-readiness ${state}`
    this.printReadinessTarget.querySelector("strong").textContent = heading
    this.printMessageTarget.textContent = message
  }

  toggleAddBookLink(show) {
    if (this.hasAddBookLinkTarget) this.addBookLinkTarget.hidden = !show
  }

  async epub() {
    const books = this.books.filter(book => book.content && book.content.trim())
    if (!books.length) return this.setStatus("None of the selected library books is EPUB-ready yet. Choose an EPUB-ready book or check back after the library is updated.", "error")

    await this.withExportLoading(this.epubButtonTarget, "Building EPUB…", "We’re packaging your formatted books into an ebook. This may take a moment.", async () => {
      try {
        this.setStatus(`Building EPUB from ${books.length} formatted book${books.length === 1 ? "" : "s"}…`)
        this.download(this.buildEpub(books, this.titleValue), `${this.slug}.epub`, "application/epub+zip")
        this.setStatus("EPUB ready. Check your downloads.", "success")
      } catch (error) {
        console.error(error)
        this.setStatus("EPUB export failed. Please try again.", "error")
      }
    })
  }

  async withExportLoading(button, label, message, callback) {
    if (this.exporting) return

    this.exporting = true
    const controls = [this.pdfButtonTarget, this.epubButtonTarget, this.volumePdfButtonTarget, this.volumeEpubButtonTarget]
    const disabledStates = controls.map(control => control.disabled)
    const labelTarget = button.querySelector("strong")
    const idleLabel = labelTarget ? labelTarget.textContent : button.textContent

    controls.forEach(control => { control.disabled = true })
    this.element.setAttribute("aria-busy", "true")
    button.classList.add("is-loading")
    button.setAttribute("aria-busy", "true")
    if (labelTarget) labelTarget.textContent = label
    else button.textContent = label
    this.overlayHeadingTarget.textContent = label.replace(/…$/, "")
    this.overlayMessageTarget.textContent = message
    this.overlayTarget.hidden = false
    document.body.classList.add("has-upload-overlay")

    try {
      await this.waitForLoadingPaint()
      return await callback()
    } finally {
      this.overlayTarget.hidden = true
      document.body.classList.remove("has-upload-overlay")
      if (labelTarget) labelTarget.textContent = idleLabel
      else button.textContent = idleLabel
      button.classList.remove("is-loading")
      button.removeAttribute("aria-busy")
      this.element.removeAttribute("aria-busy")
      controls.forEach((control, index) => { control.disabled = disabledStates[index] })
      this.exporting = false
    }
  }

  waitForLoadingPaint() {
    return new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))
  }

  buildEpub(books, title) {
    const zip = new StoreZip()
    zip.add("mimetype", "application/epub+zip")
    zip.add("META-INF/container.xml", containerXml)
    zip.add("OEBPS/styles.css", epubCss)

    const manifest = []
    const spine = []
    const links = []
    books.forEach((book, index) => {
      const id = `chapter-${index + 1}`
      const filename = `${id}.xhtml`
      manifest.push(`<item id="${id}" href="${filename}" media-type="application/xhtml+xml"/>`)
      spine.push(`<itemref idref="${id}"/>`)
      links.push(`<li><a href="${filename}">${escapeXml(book.title)}</a></li>`)
      zip.add(`OEBPS/${filename}`, chapterXhtml(book))
    })

    zip.add("OEBPS/nav.xhtml", navXhtml(title, links.join(""), formattedEditionDate()))
    zip.add("OEBPS/content.opf", packageOpf(title, manifest.join(""), spine.join("")))
    return zip.bytes()
  }

  get slug() {
    return this.titleValue.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "anybible-edition"
  }

  setStatus(message, type = "") {
    this.statusTarget.textContent = message
    this.statusTarget.className = `export-status ${type}`
  }

  download(bytes, filename, type) {
    const blob = new Blob([bytes], { type })
    const url = URL.createObjectURL(blob)
    const link = document.createElement("a")
    link.href = url
    link.download = filename
    document.body.appendChild(link)
    link.click()
    link.remove()
    setTimeout(() => URL.revokeObjectURL(url), 1000)
  }
}

const encoder = new TextEncoder()
const escapeXml = value => String(value || "").replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;")
const romanNumeral = value => {
  const numerals = [[1000, "M"], [900, "CM"], [500, "D"], [400, "CD"], [100, "C"], [90, "XC"], [50, "L"], [40, "XL"], [10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]
  let remaining = value
  return numerals.map(([number, numeral]) => {
    const count = Math.floor(remaining / number)
    remaining %= number
    return numeral.repeat(count)
  }).join("")
}
const verseParagraphs = block => {
  const matches = Array.from(block.matchAll(/(?:^|\s)(\d{1,3}(?:-\d{1,3})?)[ \t]+(?=[A-Z“‘'([])/g))
  if (!matches.length || block.slice(0, matches[0].index).trim()) return null

  return matches.map((match, index) => {
    const textStart = match.index + match[0].length
    const textEnd = matches[index + 1]?.index ?? block.length
    const verseText = block.slice(textStart, textEnd).replace(/\s+/g, " ").trim()
    return `<p class="verse"><span class="verse-number">${match[1]}</span><span class="verse-text">${escapeXml(verseText)}</span></p>`
  }).join("")
}
const bookContentXhtml = book => {
  const blocks = String(book.content || "").trim().split(/\n\s*\n/).filter(Boolean)
  const output = []
  let chapterBlocks = []

  const flushChapter = () => {
    if (!chapterBlocks.length) return
    const content = chapterBlocks.join(" ").replace(/\s+/g, " ").trim()
    output.push(verseParagraphs(content) || `<p>${escapeXml(content)}</p>`)
    chapterBlocks = []
  }

  blocks.forEach((block, index) => {
    const chapter = block.trim().match(/^CHAPTER\s+(\d+)$/i)
    if (chapter) {
      flushChapter()
      output.push(`<h2 class="chapter">Chapter ${chapter[1]}</h2>`)
      return
    }

    if (output.some(fragment => fragment.startsWith('<h2 class="chapter">'))) {
      chapterBlocks.push(block)
      return
    }

    const nextIsChapter = /^CHAPTER\s+\d+$/i.test(blocks[index + 1]?.trim() || "")
    if (index === 0 && nextIsChapter) return
    output.push(verseParagraphs(block) || `<p>${escapeXml(block.trim()).replaceAll("\n", "<br/>")}</p>`)
  })
  flushChapter()
  return output.join("")
}
const chapterXhtml = book => `<?xml version="1.0" encoding="UTF-8"?><html xmlns="http://www.w3.org/1999/xhtml"><head><title>${escapeXml(book.title)}</title><link rel="stylesheet" type="text/css" href="styles.css"/></head><body><article><p class="version">${escapeXml(book.version || "Custom edition")}</p><h1>${escapeXml(book.title)}</h1>${bookContentXhtml(book)}</article></body></html>`
const navXhtml = (title, links, preparedDate) => `<?xml version="1.0" encoding="UTF-8"?><html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>Contents — ${escapeXml(title)}</title><link rel="stylesheet" type="text/css" href="styles.css"/></head><body><main class="contents"><p class="imprint">AnyBible.com</p><h1>${escapeXml(title)}</h1><p class="prepared">Edition prepared ${escapeXml(preparedDate)}</p><nav epub:type="toc" role="doc-toc" aria-labelledby="contents-heading"><h2 id="contents-heading">Contents</h2><ol>${links}</ol></nav></main></body></html>`
const packageOpf = (title, manifest, spine) => `<?xml version="1.0" encoding="UTF-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="book-id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="book-id">urn:uuid:${crypto.randomUUID()}</dc:identifier><dc:title>${escapeXml(title)}</dc:title><dc:creator id="creator">AnyBible.com</dc:creator><meta refines="#creator" property="role" scheme="marc:relators">aut</meta><dc:publisher>AnyBible.com</dc:publisher><dc:language>en</dc:language><meta property="dcterms:modified">${new Date().toISOString().replace(/\.\d{3}Z$/, "Z")}</meta></metadata><manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/><item id="css" href="styles.css" media-type="text/css"/>${manifest}</manifest><spine><itemref idref="nav"/>${spine}</spine></package>`
const containerXml = `<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>`
const epubCss = `body{font-family:serif;line-height:1.55;margin:8%;color:#171713}article,.contents{max-width:36em;margin:0 auto}h1{font-size:2em;line-height:1.1;margin:0 0 1.5em}.version,.imprint{font-family:sans-serif;font-size:.75em;letter-spacing:.12em;text-transform:uppercase;color:#666}.prepared{margin:0 0 2em;color:#666;font-size:.82em}.contents h1{margin-bottom:.5em}.contents h2{margin:2em 0 1em;font-size:1.15em;text-transform:uppercase;letter-spacing:.08em}.contents ol{padding:0;list-style-position:inside;border-top:1px solid #aaa}.contents li{padding:.65em 0;border-bottom:1px solid #ccc}.contents a{color:inherit;text-decoration:none}.chapter{margin:2em 0 1em;text-align:center;font-size:1.15em;text-transform:uppercase;letter-spacing:.08em}.verse{margin:.15em 0 .15em 2.6em;text-indent:-2.6em;text-align:justify}.verse-number{display:inline-block;width:1.8em;margin-right:.8em;text-align:right;text-indent:0;font-size:.72em;font-family:sans-serif;font-weight:bold;vertical-align:.15em}.verse-text{text-indent:0}p{margin:0 0 1em}`

class StoreZip {
  constructor() { this.files = [] }
  add(name, content) {
    const data = typeof content === "string" ? encoder.encode(content) : content
    this.files.push({ name, nameBytes: encoder.encode(name), data, crc: crc32(data), offset: 0 })
  }
  bytes() {
    const parts = []
    let offset = 0
    for (const file of this.files) {
      file.offset = offset
      const header = new Uint8Array(30 + file.nameBytes.length)
      const view = new DataView(header.buffer)
      view.setUint32(0, 0x04034b50, true); view.setUint16(4, 20, true); view.setUint16(6, 0, true); view.setUint16(8, 0, true)
      view.setUint32(14, file.crc, true); view.setUint32(18, file.data.length, true); view.setUint32(22, file.data.length, true); view.setUint16(26, file.nameBytes.length, true)
      header.set(file.nameBytes, 30); parts.push(header, file.data); offset += header.length + file.data.length
    }
    const centralOffset = offset
    for (const file of this.files) {
      const header = new Uint8Array(46 + file.nameBytes.length)
      const view = new DataView(header.buffer)
      view.setUint32(0, 0x02014b50, true); view.setUint16(4, 20, true); view.setUint16(6, 20, true); view.setUint32(16, file.crc, true)
      view.setUint32(20, file.data.length, true); view.setUint32(24, file.data.length, true); view.setUint16(28, file.nameBytes.length, true); view.setUint32(42, file.offset, true)
      header.set(file.nameBytes, 46); parts.push(header); offset += header.length
    }
    const end = new Uint8Array(22)
    const endView = new DataView(end.buffer)
    endView.setUint32(0, 0x06054b50, true); endView.setUint16(8, this.files.length, true); endView.setUint16(10, this.files.length, true)
    endView.setUint32(12, offset - centralOffset, true); endView.setUint32(16, centralOffset, true); parts.push(end)
    const output = new Uint8Array(parts.reduce((sum, part) => sum + part.length, 0)); let cursor = 0
    parts.forEach(part => { output.set(part, cursor); cursor += part.length }); return output
  }
}

const crcTable = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = (c & 1) ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0 })
function crc32(bytes) { let crc = 0xffffffff; for (const byte of bytes) crc = crcTable[(crc ^ byte) & 0xff] ^ (crc >>> 8); return (crc ^ 0xffffffff) >>> 0 }
