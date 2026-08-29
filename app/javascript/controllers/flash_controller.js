import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.timer = window.setTimeout(() => this.dismiss(), 5000)
  }

  disconnect() {
    window.clearTimeout(this.timer)
  }

  dismiss() {
    window.clearTimeout(this.timer)
    this.element.classList.add("is-leaving")
    window.setTimeout(() => this.element.remove(), 220)
  }
}
