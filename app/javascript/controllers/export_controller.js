import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [
    "data", "status", "printReadiness", "printMessage", "addBookLink",
    "volumeOrganizer", "volumeList", "volumePageCount", "volumeStatus",
    "volumePdfButton", "volumeEpubButton"
  ]
  static values = {
    title: String,
    minPrintPages: { type: Number, default: 24 },
    maxPrintPages: { type: Number, default: 800 }
  }

  connect() {
    this.pdfDocuments = new Map()
    this.bookPageCounts = []
    this.draggedVolumeItem = null
    this.updatePrintReadiness()
  }

  get books() {
    return JSON.parse(this.dataTarget.textContent)
  }

  async pdf() {
    const sources = this.books.filter(book => book.pdf_url)
    if (!sources.length) return this.setStatus("Add at least one book before exporting.", "error")
    if (!window.PDFLib) return this.setStatus("The export engine did not load. Refresh and try again.", "error")

    try {
      this.setStatus(`Assembling ${sources.length} book${sources.length === 1 ? "" : "s"}…`)
      const merged = await window.PDFLib.PDFDocument.create()
      for (const source of sources) {
        const document = await this.loadPdf(source)
        const pages = await merged.copyPages(document, document.getPageIndices())
        pages.forEach(page => merged.addPage(page))
      }
      this.download(await merged.save(), `${this.slug}.pdf`, "application/pdf")
      this.setStatus("PDF ready. Check your downloads.", "success")
    } catch (error) {
      console.error(error)
      this.setStatus("Export failed. A book file may be locked, damaged, or unavailable.", "error")
    }
  }

  async updatePrintReadiness() {
    if (!this.hasPrintReadinessTarget || !this.hasPrintMessageTarget) return

    const sources = this.books.filter(book => book.pdf_url)
    if (!sources.length) {
      this.showPrintReadiness("not-ready", "No printable pages yet", "Add a book with a print file to prepare this edition for Lulu.")
      this.toggleAddBookLink(true)
      return
    }

    if (!window.PDFLib) {
      this.showPrintReadiness("unknown", "Page count unavailable", "Refresh the page so AnyBible can check whether this edition is ready for print.")
      return
    }

    try {
      const pageCounts = await Promise.all(this.books.map(async (book, index) => {
        if (!book.pdf_url) return 0

        const document = await this.loadPdf(book)
        this.bookPageCounts[index] = document.getPageCount()
        return document.getPageCount()
      }))
      const pageCount = pageCounts.reduce((total, count) => total + count, 0)
      const pagesMissing = Math.max(this.minPrintPagesValue - pageCount, 0)

      if (pageCount > this.maxPrintPagesValue) {
        this.showPrintReadiness(
          "split",
          `Two volumes needed · ${pageCount} pages`,
          `Lulu’s hardcover limit is ${this.maxPrintPagesValue} pages per volume. Arrange the books below, then export two files.`
        )
        this.toggleAddBookLink(false)
        this.renderVolumeOrganizer()
      } else if (pagesMissing > 0) {
        const pageWord = pagesMissing === 1 ? "page" : "pages"
        this.showPrintReadiness(
          "not-ready",
          `${pageCount} / ${this.minPrintPagesValue} pages`,
          `This hardcover edition needs ${pagesMissing} more ${pageWord} before Lulu can print it. Add another book and check again.`
        )
        this.toggleAddBookLink(true)
      } else {
        this.showPrintReadiness(
          "ready",
          `Ready for print · ${pageCount} pages`,
          `This edition meets the ${this.minPrintPagesValue}-page minimum for AnyBible’s initial Lulu hardcover format.`
        )
        this.toggleAddBookLink(false)
      }
    } catch (error) {
      console.error(error)
      this.showPrintReadiness("unknown", "Could not verify page count", "A book file may be locked, damaged, or unavailable. Replace it before sending this edition to print.")
    }
  }

  renderVolumeOrganizer() {
    if (!this.hasVolumeOrganizerTarget || this.volumeListTargets.length !== 2) return

    this.volumeOrganizerTarget.hidden = false
    this.volumeListTargets.forEach(list => list.replaceChildren())

    const splitIndex = this.bestVolumeSplitIndex()
    this.books.forEach((book, index) => {
      const volumeIndex = index < splitIndex ? 0 : 1
      this.volumeListTargets[volumeIndex].appendChild(this.volumeBookElement(book, index))
    })
    this.refreshVolumes()
  }

  bestVolumeSplitIndex() {
    const total = this.bookPageCounts.reduce((sum, pages) => sum + (pages || 0), 0)
    let running = 0
    let bestIndex = 1
    let bestDifference = Number.POSITIVE_INFINITY

    for (let index = 1; index < this.books.length; index += 1) {
      running += this.bookPageCounts[index - 1] || 0
      const difference = Math.abs(total - (running * 2))
      if (difference < bestDifference) {
        bestDifference = difference
        bestIndex = index
      }
    }

    return bestIndex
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
      const total = this.volumeBookIndexes(list).reduce((sum, bookIndex) => sum + (this.bookPageCounts[bookIndex] || 0), 0)
      this.volumePageCountTargets[index].textContent = `${total} / ${this.maxPrintPagesValue} pages`
      list.closest(".volume-column").classList.toggle("over-limit", total > this.maxPrintPagesValue)
      return total
    })
    const emptyVolume = this.volumeListTargets.some(list => this.volumeBookIndexes(list).length === 0)
    const oversizeBook = this.bookPageCounts.some(count => count > this.maxPrintPagesValue)
    const overLimit = totals.some(total => total > this.maxPrintPagesValue)
    const valid = !emptyVolume && !oversizeBook && !overLimit

    this.volumePdfButtonTarget.disabled = !valid || this.volumeListTargets.some(list => !this.volumeBooks(list).some(book => book.pdf_url))
    this.volumeEpubButtonTarget.disabled = !valid || this.volumeListTargets.some(list => !this.volumeBooks(list).some(book => book.content && book.content.trim()))

    if (oversizeBook) {
      this.setVolumeStatus(`One book is over ${this.maxPrintPagesValue} pages and must be divided before this edition can be printed.`, "error")
    } else if (emptyVolume) {
      this.setVolumeStatus("Keep at least one book in each volume.", "error")
    } else if (overLimit) {
      this.setVolumeStatus(`A volume is over ${this.maxPrintPagesValue} pages. Drag one or more books to the other volume.`, "error")
    } else {
      this.setVolumeStatus("Both volumes fit Lulu’s hardcover page limit.", "success")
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

    try {
      this.setVolumeStatus("Building both print volumes…")
      for (const [index, list] of this.volumeListTargets.entries()) {
        const merged = await window.PDFLib.PDFDocument.create()
        for (const source of this.volumeBooks(list).filter(book => book.pdf_url)) {
          const document = await this.loadPdf(source)
          const pages = await merged.copyPages(document, document.getPageIndices())
          pages.forEach(page => merged.addPage(page))
        }
        this.download(await merged.save(), `${this.slug}-volume-${index + 1}.pdf`, "application/pdf")
      }
      this.setVolumeStatus("Two PDFs ready. Check your downloads.", "success")
    } catch (error) {
      console.error(error)
      this.setVolumeStatus("The two-volume PDF export failed. Check the book files and try again.", "error")
    }
  }

  epubVolumes() {
    if (this.volumeEpubButtonTarget.disabled) return

    try {
      this.setVolumeStatus("Building both ebook volumes…")
      this.volumeListTargets.forEach((list, index) => {
        const books = this.volumeBooks(list).filter(book => book.content && book.content.trim())
        const title = `${this.titleValue} — Volume ${index + 1}`
        this.download(this.buildEpub(books, title), `${this.slug}-volume-${index + 1}.epub`, "application/epub+zip")
      })
      this.setVolumeStatus("Two EPUBs ready. Check your downloads.", "success")
    } catch (error) {
      console.error(error)
      this.setVolumeStatus("The two-volume EPUB export failed. Please try again.", "error")
    }
  }

  setVolumeStatus(message, type = "") {
    this.volumeStatusTarget.textContent = message
    this.volumeStatusTarget.className = `volume-status ${type}`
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

    return window.PDFLib.PDFDocument.load(await response.arrayBuffer(), { ignoreEncryption: false })
  }

  showPrintReadiness(state, heading, message) {
    this.printReadinessTarget.className = `print-readiness ${state}`
    this.printReadinessTarget.querySelector("strong").textContent = heading
    this.printMessageTarget.textContent = message
  }

  toggleAddBookLink(show) {
    if (this.hasAddBookLinkTarget) this.addBookLinkTarget.hidden = !show
  }

  epub() {
    const books = this.books.filter(book => book.content && book.content.trim())
    if (!books.length) return this.setStatus("None of the selected library books is EPUB-ready yet. Choose an EPUB-ready book or check back after the library is updated.", "error")

    try {
      this.setStatus(`Building EPUB from ${books.length} formatted book${books.length === 1 ? "" : "s"}…`)
      this.download(this.buildEpub(books, this.titleValue), `${this.slug}.epub`, "application/epub+zip")
      this.setStatus("EPUB ready. Check your downloads.", "success")
    } catch (error) {
      console.error(error)
      this.setStatus("EPUB export failed. Please try again.", "error")
    }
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

    zip.add("OEBPS/nav.xhtml", navXhtml(title, links.join("")))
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
const paragraphs = text => text.trim().split(/\n\s*\n/).map(paragraph => `<p>${escapeXml(paragraph).replaceAll("\n", "<br/>")}</p>`).join("")
const chapterXhtml = book => `<?xml version="1.0" encoding="UTF-8"?><html xmlns="http://www.w3.org/1999/xhtml"><head><title>${escapeXml(book.title)}</title><link rel="stylesheet" type="text/css" href="styles.css"/></head><body><article><p class="version">${escapeXml(book.version || "Custom edition")}</p><h1>${escapeXml(book.title)}</h1>${paragraphs(book.content)}</article></body></html>`
const navXhtml = (title, links) => `<?xml version="1.0" encoding="UTF-8"?><html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>${escapeXml(title)}</title></head><body><nav epub:type="toc"><h1>Contents</h1><ol>${links}</ol></nav></body></html>`
const packageOpf = (title, manifest, spine) => `<?xml version="1.0" encoding="UTF-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="book-id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="book-id">urn:uuid:${crypto.randomUUID()}</dc:identifier><dc:title>${escapeXml(title)}</dc:title><dc:language>en</dc:language><meta property="dcterms:modified">${new Date().toISOString().replace(/\.\d{3}Z$/, "Z")}</meta></metadata><manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/><item id="css" href="styles.css" media-type="text/css"/>${manifest}</manifest><spine>${spine}</spine></package>`
const containerXml = `<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>`
const epubCss = `body{font-family:serif;line-height:1.65;margin:8%;color:#171713}h1{font-size:2em;line-height:1.1;margin:0 0 1.5em}.version{font-family:sans-serif;font-size:.75em;letter-spacing:.12em;text-transform:uppercase;color:#666}p{margin:0 0 1em}`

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
