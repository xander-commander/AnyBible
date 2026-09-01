import { Controller } from "@hotwired/stimulus"
import { PRINT_FONT_URLS, PrintPdfBuilder, estimateEditionPages } from "print_pdf_builder"
import { PrintCoverBuilder } from "print_cover_builder"
import * as PDFLib from "pdf-lib"
import fontkit from "@pdf-lib/fontkit"

export default class extends Controller {
  static targets = ["data", "button", "status", "binding", "color", "colorGroup", "paper", "finish", "finishGroup", "foil", "foilGroup", "foilTitle", "foilAuthor", "foilCount", "preview"]
  static values = {
    title: String,
    creator: String,
    description: String,
    dimensionsUrl: String,
    createUrl: String
  }

  connect() {
    this.books = JSON.parse(this.dataTarget.textContent)
    this.syncBindingOptions()
    this.updateFoilCounter()
  }

  async generate() {
    if (this.buttonTarget.disabled) return
    const unavailable = this.books.filter(book => !String(book.content || "").trim())
    if (unavailable.length) return this.setStatus(`Print text is not ready for: ${unavailable.map(book => book.title).join(", ")}.`, true)
    if (this.selectedBinding === "linen_wrap" && !this.foilTextIsValid) {
      return this.setStatus("The foil spine title and author must use 42 characters or fewer in total.", true)
    }

    this.buttonTarget.disabled = true
    this.element.setAttribute("aria-busy", "true")
    this.setStatus("Building the 6 × 9 interior with title pages, blanks, contents, and scripture…")
    try {
      await this.waitForLoadingPaint()
      const interior = await this.interiorBuilder.build({
        books: this.books,
        title: this.titleValue,
        creator: this.creatorValue,
        estimatedPages: estimateEditionPages(this.books),
        onProgress: progress => this.showInteriorProgress(progress)
      })
      this.setStatus("Calculating the exact spine and drawing the cover…")
      const dimensions = await this.coverDimensions(interior.pageCount)
      const cover = await this.coverBuilder.build({
        title: this.titleValue,
        creator: this.creatorValue,
        description: this.descriptionValue,
        color: this.selectedColor,
        paperType: this.selectedPaper,
        bindingType: this.selectedBinding,
        pageCount: interior.pageCount,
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
    } finally {
      this.element.removeAttribute("aria-busy")
    }
  }

  showInteriorProgress({ phase, completed, total, title }) {
    if (phase === "saving") {
      this.setStatus("Finishing the interior PDF… Keep this page open.")
    } else if (phase === "typesetting") {
      const current = Math.min(completed + 1, total)
      this.setStatus(`Typesetting book ${current} of ${total}${title ? ` · ${title}` : ""}… Keep this page open.`)
    }
  }

  waitForLoadingPaint() {
    return new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))
  }

  get interiorBuilder() {
    return this._interiorBuilder ||= new PrintPdfBuilder({
      pdfLib: PDFLib,
      fontkit,
      ...PRINT_FONT_URLS
    })
  }

  get coverBuilder() {
    return this._coverBuilder ||= new PrintCoverBuilder({
      pdfLib: PDFLib,
      fontkit,
      ...PRINT_FONT_URLS
    })
  }

  async coverDimensions(pageCount) {
    const url = new URL(this.dimensionsUrlValue, window.location.origin)
    url.searchParams.set("page_count", pageCount)
    url.searchParams.set("binding_type", this.selectedBinding)
    url.searchParams.set("cover_color", this.selectedColor)
    url.searchParams.set("paper_type", this.selectedPaper)
    url.searchParams.set("cover_finish", this.selectedFinish)
    url.searchParams.set("foil_color", this.selectedFoilColor)
    const response = await fetch(url, { headers: { Accept: "application/json" } })
    const result = await response.json()
    if (!response.ok) throw new Error(result.error || "Could not calculate the print cover size.")
    return result
  }

  async upload({ interior, cover }) {
    const form = new FormData()
    const slug = this.titleValue.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "anybible"
    form.append("page_count", interior.pageCount)
    form.append("binding_type", this.selectedBinding)
    form.append("cover_color", this.selectedColor)
    form.append("paper_type", this.selectedPaper)
    form.append("cover_finish", this.selectedFinish)
    form.append("foil_color", this.selectedFoilColor)
    form.append("foil_stamp_title", this.selectedFoilTitle)
    form.append("foil_stamp_author", this.selectedFoilAuthor)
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

  get selectedBinding() {
    return this.bindingTargets.find(input => input.checked)?.value || "paperback"
  }

  get selectedColor() {
    if (this.selectedBinding !== "linen_wrap") return "navy"
    return this.colorTargets.find(input => input.checked)?.value || "navy"
  }

  get selectedPaper() {
    return this.paperTargets.find(input => input.checked)?.value || "cream"
  }

  get selectedFinish() {
    if (this.selectedBinding === "linen_wrap") return "matte"
    return this.finishTargets.find(input => input.checked)?.value || "matte"
  }

  get selectedFoilColor() {
    if (this.selectedBinding !== "linen_wrap") return "gold"
    return this.foilTargets.find(input => input.checked)?.value || "gold"
  }

  get selectedFoilTitle() {
    return this.hasFoilTitleTarget ? this.normalizeFoilText(this.foilTitleTarget.value) : this.normalizeFoilText(this.titleValue)
  }

  get selectedFoilAuthor() {
    return this.hasFoilAuthorTarget ? this.normalizeFoilText(this.foilAuthorTarget.value) : ""
  }

  get foilTextIsValid() {
    return this.selectedFoilTitle.length + this.selectedFoilAuthor.length <= 42
  }

  previewOptions() {
    this.syncBindingOptions()
    if (this.hasPreviewTarget) {
      this.previewTarget.className = `print-cover-spread cover-color-${this.selectedColor} foil-color-${this.selectedFoilColor} binding-${this.selectedBinding}`
    }
    this.updateFoilCounter()
    this.setStatus("Regenerate the proof to apply these print options.")
  }

  foilTextChanged(event) {
    event.currentTarget.value = this.normalizeFoilText(event.currentTarget.value).slice(0, 42)
    this.updateFoilCounter()
    this.setStatus("Regenerate the proof to apply these print options.")
  }

  normalizeFoilText(value) {
    return String(value || "")
      .normalize("NFKD")
      .replace(/[\u0300-\u036f]/g, "")
      .replace(/[—–]/g, "-")
      .toUpperCase()
      .replace(/[^A-Z0-9 \[\];',.\/!`^&*()~+=:?"°-]/g, "")
      .replace(/\s+/g, " ")
      .trim()
  }

  updateFoilCounter() {
    if (!this.hasFoilCountTarget) return
    const count = this.selectedFoilTitle.length + this.selectedFoilAuthor.length
    this.foilCountTarget.textContent = `${count}/42`
    const message = count > 42 ? "Title and author must use 42 characters or fewer in total." : ""
    if (this.hasFoilTitleTarget) this.foilTitleTarget.setCustomValidity(message)
    if (this.hasFoilAuthorTarget) this.foilAuthorTarget.setCustomValidity(message)
  }

  syncBindingOptions() {
    const linenWrap = this.selectedBinding === "linen_wrap"
    const matte = this.finishTargets.find(input => input.value === "matte")
    const navy = this.colorTargets.find(input => input.value === "navy")
    const gold = this.foilTargets.find(input => input.value === "gold")

    this.colorGroupTargets.forEach(group => { group.hidden = !linenWrap })
    this.foilGroupTargets.forEach(group => { group.hidden = !linenWrap })
    this.finishGroupTargets.forEach(group => { group.hidden = linenWrap })
    this.colorTargets.forEach(input => { input.disabled = !linenWrap })
    this.foilTargets.forEach(input => { input.disabled = !linenWrap })
    if (this.hasFoilTitleTarget) this.foilTitleTarget.disabled = !linenWrap
    if (this.hasFoilAuthorTarget) this.foilAuthorTarget.disabled = !linenWrap
    this.finishTargets.forEach(input => { input.disabled = linenWrap })

    if (linenWrap && matte) matte.checked = true
    if (!linenWrap && navy) navy.checked = true
    if (!linenWrap && gold) gold.checked = true
  }

  setStatus(message, error = false) {
    this.statusTarget.textContent = message
    this.statusTarget.classList.toggle("error", error)
  }
}
