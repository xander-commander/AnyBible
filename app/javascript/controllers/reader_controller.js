import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["panel", "nav", "selector", "progress", "previous", "next"]

  connect() {
    const hashId = window.location.hash.replace("#book-", "")
    const hashIndex = this.panelTargets.findIndex(panel => panel.dataset.bookId === hashId)
    this.activate(hashIndex >= 0 ? hashIndex : 0, false, window.location.hash.startsWith("#book-"))
  }

  open(event) {
    this.activate(Number(event.params.index))
  }

  choose(event) {
    this.activate(Number(event.currentTarget.value))
  }

  previous() {
    this.activate(this.index - 1)
  }

  next() {
    this.activate(this.index + 1)
  }

  activate(index, scroll = true, updateHash = true) {
    if (!this.panelTargets.length) return

    this.index = Math.max(0, Math.min(index, this.panelTargets.length - 1))
    this.panelTargets.forEach((panel, panelIndex) => {
      panel.hidden = panelIndex !== this.index
      panel.setAttribute("aria-hidden", panelIndex === this.index ? "false" : "true")
    })
    this.navTargets.forEach((button, buttonIndex) => {
      button.classList.toggle("active", buttonIndex === this.index)
      button.setAttribute("aria-current", buttonIndex === this.index ? "true" : "false")
    })

    if (this.hasSelectorTarget) this.selectorTarget.value = this.index
    this.progressTarget.textContent = `Book ${this.index + 1} of ${this.panelTargets.length}`
    this.previousTarget.disabled = this.index === 0
    this.nextTarget.disabled = this.index === this.panelTargets.length - 1

    const panel = this.panelTargets[this.index]
    const frame = panel.querySelector("iframe[data-pdf-url]")
    if (frame && !frame.getAttribute("src")) frame.src = frame.dataset.pdfUrl
    if (updateHash) window.history.replaceState(null, "", `#book-${panel.dataset.bookId}`)
    if (scroll) this.element.scrollIntoView({ behavior: "smooth", block: "start" })
  }
}
