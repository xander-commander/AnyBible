import { Controller } from "@hotwired/stimulus"
import { PrintPdfBuilder, estimateEditionPages } from "print_pdf_builder"
import { PrintCoverBuilder } from "print_cover_builder"
import * as PDFLib from "pdf-lib"
import fontkit from "@pdf-lib/fontkit"

export default class extends Controller {
  static targets = ["data", "button", "status"]
  static values = {
    title: String,
    creator: String,
    description: String,
    packageId: String,
    dimensionsUrl: String,
    createUrl: String
  }

  connect() {
    this.books = JSON.parse(this.dataTarget.textContent)
  }

  async generate() {
    if (this.buttonTarget.disabled) return
    const unavailable = this.books.filter(book => !String(book.content || "").trim())
    if (unavailable.length) return this.setStatus(`Print text is not ready for: ${unavailable.map(book => book.title).join(", ")}.`, true)

    this.buttonTarget.disabled = true
    this.setStatus("Building the 6 × 9 interior with title pages, blanks, contents, and scripture…")
    try {
      const interior = await this.interiorBuilder.build({
        books: this.books,
        title: this.titleValue,
        creator: this.creatorValue,
        estimatedPages: estimateEditionPages(this.books)
      })
      if (interior.pageCount < 24 || interior.pageCount > 800) throw new Error(`This edition is ${interior.pageCount} pages; this Lulu product accepts 24–800 pages.`)

      this.setStatus("Calculating the exact spine and drawing the cover…")
      const dimensions = await this.coverDimensions(interior.pageCount)
      const cover = await this.coverBuilder.build({
        title: this.titleValue,
        creator: this.creatorValue,
        description: this.descriptionValue,
        width: dimensions.width,
        height: dimensions.height
      })

      this.setStatus("Saving the proof files for your review…")
      const redirectUrl = await this.upload({ interior, cover })
      window.location.assign(redirectUrl)
      // The response points back to this page with an anchor. Browsers treat
      // that as an in-page jump, so reload to show the newly persisted files.
      window.location.reload()
    } catch (error) {
      console.error(error)
      this.setStatus(error.message || "The print proof could not be generated.", true)
      this.buttonTarget.disabled = false
    }
  }

  get interiorBuilder() {
    return this._interiorBuilder ||= new PrintPdfBuilder({
      pdfLib: PDFLib,
      fontkit,
      regularFontUrl: "/fonts/source-serif-4/SourceSerif4-Regular.ttf",
      semiboldFontUrl: "/fonts/source-serif-4/SourceSerif4-Semibold.ttf"
    })
  }

  get coverBuilder() {
    return this._coverBuilder ||= new PrintCoverBuilder({
      pdfLib: PDFLib,
      fontkit,
      regularFontUrl: "/fonts/source-serif-4/SourceSerif4-Regular.ttf",
      semiboldFontUrl: "/fonts/source-serif-4/SourceSerif4-Semibold.ttf"
    })
  }

  async coverDimensions(pageCount) {
    const url = new URL(this.dimensionsUrlValue, window.location.origin)
    url.searchParams.set("page_count", pageCount)
    url.searchParams.set("pod_package_id", this.packageIdValue)
    const response = await fetch(url, { headers: { Accept: "application/json" } })
    const result = await response.json()
    if (!response.ok) throw new Error(result.error || "Could not calculate the Lulu cover size.")
    return result
  }

  async upload({ interior, cover }) {
    const form = new FormData()
    const slug = this.titleValue.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "anybible"
    form.append("page_count", interior.pageCount)
    form.append("pod_package_id", this.packageIdValue)
    form.append("interior", new File([interior.bytes], `${slug}-interior.pdf`, { type: "application/pdf" }))
    form.append("cover", new File([cover.bytes], `${slug}-cover.pdf`, { type: "application/pdf" }))
    const response = await fetch(this.createUrlValue, {
      method: "POST",
      headers: { "X-CSRF-Token": document.querySelector("meta[name='csrf-token']").content, Accept: "application/json" },
      body: form
    })
    const result = await response.json()
    if (!response.ok) throw new Error(result.error || "Could not save the print proof.")
    return result.redirect_url
  }

  setStatus(message, error = false) {
    this.statusTarget.textContent = message
    this.statusTarget.classList.toggle("error", error)
  }
}
