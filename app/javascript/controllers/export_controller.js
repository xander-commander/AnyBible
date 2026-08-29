import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["data", "status"]
  static values = { title: String }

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
        const response = await fetch(source.pdf_url)
        if (!response.ok) throw new Error(`Could not load ${source.filename}`)
        const document = await window.PDFLib.PDFDocument.load(await response.arrayBuffer(), { ignoreEncryption: false })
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

  epub() {
    const books = this.books.filter(book => book.content && book.content.trim())
    if (!books.length) return this.setStatus("Add formatted text to at least one book before exporting EPUB.", "error")

    try {
      this.setStatus(`Building EPUB from ${books.length} formatted book${books.length === 1 ? "" : "s"}…`)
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

      zip.add("OEBPS/nav.xhtml", navXhtml(this.titleValue, links.join("")))
      zip.add("OEBPS/content.opf", packageOpf(this.titleValue, manifest.join(""), spine.join("")))
      this.download(zip.bytes(), `${this.slug}.epub`, "application/epub+zip")
      this.setStatus("EPUB ready. Check your downloads.", "success")
    } catch (error) {
      console.error(error)
      this.setStatus("EPUB export failed. Please try again.", "error")
    }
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
