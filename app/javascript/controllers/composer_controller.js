import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["list", "row", "template", "count"]

  connect() {
    this.draggedRow = null
    this.refresh()
  }

  addLibraryBook(event) {
    const libraryId = String(event.params.libraryId)
    if (this.activeRows().some(row => row.dataset.libraryTextId === libraryId)) return

    const key = `${Date.now()}_${Math.random().toString(36).slice(2)}`
    const wrapper = document.createElement("div")
    wrapper.innerHTML = this.templateTarget.innerHTML.replaceAll("NEW_RECORD", key).trim()
    const row = wrapper.firstElementChild
    row.dataset.libraryTextId = libraryId
    row.querySelector('input[name$="[library_text_id]"]').value = libraryId
    row.querySelector('[data-composer-target="bookTitle"]').textContent = event.params.title
    row.querySelector('[data-composer-target="bookVersion"]').textContent = event.params.version

    const formats = row.querySelector('[data-composer-target="bookFormats"]')
    formats.replaceChildren()
    if (event.params.pdf) formats.appendChild(this.formatPill("PDF"))
    if (event.params.epub) formats.appendChild(this.formatPill("EPUB"))

    this.listTarget.appendChild(row)
    this.refresh()
  }

  formatPill(label) {
    const pill = document.createElement("span")
    pill.textContent = label
    return pill
  }

  remove(event) {
    const row = event.currentTarget.closest(".book-row")
    const idInput = row.querySelector('input[name$="[id]"]')
    if (idInput) {
      row.querySelector('input[name$="[_destroy]"]').value = "1"
      row.hidden = true
    } else {
      row.remove()
    }
    this.refresh()
  }

  startDrag(event) {
    if (event.target.matches("button")) {
      event.preventDefault()
      return
    }
    this.draggedRow = event.currentTarget
    event.currentTarget.classList.add("is-moving")
    event.dataTransfer.effectAllowed = "move"
  }

  rowDragOver(event) {
    event.preventDefault()
    const target = event.currentTarget
    if (!this.draggedRow || target === this.draggedRow || target.hidden) return
    const box = target.getBoundingClientRect()
    const after = event.clientY > box.top + box.height / 2
    this.listTarget.insertBefore(this.draggedRow, after ? target.nextSibling : target)
  }

  endDrag(event) {
    event.currentTarget.classList.remove("is-moving")
    this.draggedRow = null
    this.refresh()
  }

  prepareSubmit() {
    this.refresh()
  }

  activeRows() {
    return this.rowTargets.filter(row => !row.hidden)
  }

  refresh() {
    const rows = this.activeRows()
    rows.forEach((row, index) => {
      row.querySelector('input[name$="[position]"]').value = index
      row.querySelector(".book-number").textContent = String(index + 1).padStart(2, "0")
    })
    this.countTarget.textContent = `${rows.length} book${rows.length === 1 ? "" : "s"}`

    const selectedIds = new Set(rows.map(row => row.dataset.libraryTextId).filter(Boolean))
    this.element.querySelectorAll(".library-book-option").forEach(button => {
      const selected = selectedIds.has(button.dataset.libraryTextId)
      button.disabled = selected
      button.classList.toggle("is-selected", selected)
      const marker = button.querySelector(":scope > span")
      if (marker) marker.textContent = selected ? "✓" : "＋"
    })
  }
}
