import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dialog", "overlay"]

  connect() {
    this.finish = this.finish.bind(this)
    window.addEventListener("pagehide", this.finish)
    window.addEventListener("pageshow", this.finish)
    this.element.addEventListener("turbo:submit-end", this.finish)
  }

  disconnect() {
    window.removeEventListener("pagehide", this.finish)
    window.removeEventListener("pageshow", this.finish)
    this.element.removeEventListener("turbo:submit-end", this.finish)
    this.finish()
  }

  open() {
    this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }

  closeOnBackdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  submit(event) {
    if (!this.hasOverlayTarget) return

    if (this.submitting) {
      event.preventDefault()
      return
    }

    this.submitting = true
    this.submitter = event.submitter
    if (this.submitter) this.submitter.disabled = true
    this.dialogTarget.close()
    this.overlayTarget.hidden = false
    this.element.setAttribute("aria-busy", "true")
    document.body.classList.add("has-version-delete-overlay")
  }

  finish() {
    this.submitting = false
    if (this.hasOverlayTarget) this.overlayTarget.hidden = true
    if (this.submitter) this.submitter.disabled = false
    this.submitter = null
    this.element.removeAttribute("aria-busy")
    document.body.classList.remove("has-version-delete-overlay")
  }
}
