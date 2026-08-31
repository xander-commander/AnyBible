import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["folder", "archive", "folderButton", "archiveButton", "folderStatus", "archiveStatus", "submit", "overlay"]

  connect() {
    this.finish = this.finish.bind(this)
    window.addEventListener("pagehide", this.finish)
    window.addEventListener("pageshow", this.finish)
    this.element.addEventListener("turbo:submit-end", this.finish)
    this.update()
  }

  disconnect() {
    window.removeEventListener("pagehide", this.finish)
    window.removeEventListener("pageshow", this.finish)
    this.element.removeEventListener("turbo:submit-end", this.finish)
    this.finish()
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

    if (this.uploading) {
      event.preventDefault()
      return
    }

    this.uploading = true
    this.submitTarget.disabled = true
    this.submitTarget.value = "Uploading…"
    this.element.classList.add("is-uploading")
    this.element.setAttribute("aria-busy", "true")
    this.overlayTarget.hidden = false
    document.body.classList.add("has-upload-overlay")
  }

  finish() {
    this.uploading = false
    if (this.hasOverlayTarget) this.overlayTarget.hidden = true
    this.element.classList.remove("is-uploading")
    this.element.removeAttribute("aria-busy")
    document.body.classList.remove("has-upload-overlay")
    if (this.hasFolderTarget && this.hasArchiveTarget && this.hasSubmitTarget) this.update()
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
