import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["picker", "dropzone", "list", "row", "template", "count", "position", "number", "destroy", "source"]

  connect() {
    this.draggedRow = null
    this.refresh()
  }

  openPicker(event) {
    if (event.target.closest("input, button, textarea, summary")) return
    event.preventDefault()
    this.pickerTarget.click()
  }

  pick(event) {
    this.addFiles(event.target.files)
    event.target.value = ""
  }

  dragOver(event) {
    event.preventDefault()
    this.dropzoneTarget.classList.add("is-dragging")
  }

  dragLeave(event) {
    if (!this.dropzoneTarget.contains(event.relatedTarget)) this.dropzoneTarget.classList.remove("is-dragging")
  }

  drop(event) {
    event.preventDefault()
    this.dropzoneTarget.classList.remove("is-dragging")
    this.addFiles(event.dataTransfer.files)
  }

  addFiles(fileList) {
    const files = Array.from(fileList).filter(file => file.type === "application/pdf" || file.name.toLowerCase().endsWith(".pdf"))
    files.forEach(file => this.appendRow(file))
    this.refresh()
  }

  addBlank() {
    this.appendRow()
    this.refresh()
  }

  appendRow(file = null) {
      const key = `${Date.now()}_${Math.random().toString(36).slice(2)}`
      const wrapper = document.createElement("div")
      wrapper.innerHTML = this.templateTarget.innerHTML.replaceAll("NEW_RECORD", key).trim()
      const row = wrapper.firstElementChild
      if (file) {
      const titleInput = row.querySelector('input[name$="[title]"]')
      const sourceInput = row.querySelector('input[type="file"][name$="[source_file]"]')
      titleInput.value = file.name.replace(/\.pdf$/i, "").replaceAll(/[_-]+/g, " ").replace(/\b\w/g, char => char.toUpperCase())
      const transfer = new DataTransfer()
      transfer.items.add(file)
      sourceInput.files = transfer.files
      }
      this.listTarget.appendChild(row)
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
    if (event.target.matches("input, textarea, button")) {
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

  refresh() {
    const rows = this.rowTargets.filter(row => !row.hidden)
    rows.forEach((row, index) => {
      row.querySelector('input[name$="[position]"]').value = index
      row.querySelector(".book-number").textContent = String(index + 1).padStart(2, "0")
    })
    this.countTarget.textContent = `${rows.length} book${rows.length === 1 ? "" : "s"}`
  }
}
