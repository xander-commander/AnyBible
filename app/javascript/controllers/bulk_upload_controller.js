import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["folder", "archive", "folderButton", "archiveButton", "folderStatus", "archiveStatus", "submit"]

  connect() {
    this.update()
  }

  chooseFolder() {
    if (this.folderTarget.files.length > 0) this.archiveTarget.value = ""
    this.update()
  }

  chooseArchive() {
    if (this.archiveTarget.files.length > 0) this.folderTarget.value = ""
    this.update()
  }

  submit(event) {
    if (!this.hasSelection) {
      event.preventDefault()
      this.folderTarget.click()
      return
    }

    this.submitTarget.disabled = true
    this.submitTarget.value = "Uploading…"
    this.element.classList.add("is-uploading")
  }

  update() {
    const folderCount = this.folderTarget.files.length
    const archive = this.archiveTarget.files[0]

    this.folderStatusTarget.textContent = folderCount > 0 ? `${folderCount} PDF ${folderCount === 1 ? "file" : "files"} selected` : "No folder selected"
    this.archiveStatusTarget.textContent = archive ? archive.name : "No ZIP selected"
    this.submitTarget.disabled = !this.hasSelection
    this.submitTarget.value = folderCount > 0 ? `Upload ${folderCount} selected ${folderCount === 1 ? "book" : "books"}` : (archive ? "Upload books from ZIP" : "Select a folder or ZIP first")
    this.folderButtonTarget.textContent = folderCount > 0 ? "Change PDF folder" : "Choose PDF folder"
    this.archiveButtonTarget.textContent = archive ? "Change ZIP file" : "Choose ZIP file"

    this.folderTarget.closest(".bulk-upload-choice").classList.toggle("is-selected", folderCount > 0)
    this.archiveTarget.closest(".bulk-upload-choice").classList.toggle("is-selected", Boolean(archive))
  }

  get hasSelection() {
    return this.folderTarget.files.length > 0 || this.archiveTarget.files.length > 0
  }
}
