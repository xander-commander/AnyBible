import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { url: String }

  async copy(event) {
    await navigator.clipboard.writeText(this.urlValue)
    const button = event.currentTarget
    const original = button.textContent
    button.textContent = "Link copied ✓"
    setTimeout(() => { button.textContent = original }, 1800)
  }
}
