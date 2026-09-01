import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["panel", "nav", "selector", "surface", "layout", "searchInput", "searchStatus", "previousResult", "nextResult", "themeButton", "settingStatus", "fullscreenButton", "sidebarButton"]

  connect() {
    this.fontScale = Number.parseFloat(this.savedSetting("anybible-reader-font-scale", 1)) || 1
    this.theme = this.savedSetting("anybible-reader-theme", "white")
    this.sidebarHidden = this.savedSetting("anybible-reader-sidebar-hidden", "false") === "true"
    this.searchResults = []
    this.searchIndex = -1
    this.fullscreenChange = this.updateFullscreenButton.bind(this)
    document.addEventListener("fullscreenchange", this.fullscreenChange)
    document.addEventListener("webkitfullscreenchange", this.fullscreenChange)
    this.applyAppearance()
    this.applySidebar()
    this.updateFullscreenButton()

    const hashId = window.location.hash.replace("#book-", "")
    const hashIndex = this.panelTargets.findIndex(panel => panel.dataset.bookId === hashId)
    this.activate(hashIndex >= 0 ? hashIndex : 0, false, false)
    if (hashIndex >= 0) requestAnimationFrame(() => this.scrollToBook(hashIndex, false))

    this.observer = new IntersectionObserver(entries => {
      const visible = entries.filter(entry => entry.isIntersecting).sort((a, b) => b.intersectionRatio - a.intersectionRatio)[0]
      if (!visible) return
      const index = this.panelTargets.indexOf(visible.target)
      if (index >= 0) this.activate(index, false, false)
    }, { rootMargin: "-20% 0px -65%", threshold: [0, 0.1, 0.5] })
    this.panelTargets.forEach(panel => this.observer.observe(panel))
  }

  disconnect() {
    this.observer?.disconnect()
    document.removeEventListener("fullscreenchange", this.fullscreenChange)
    document.removeEventListener("webkitfullscreenchange", this.fullscreenChange)
  }

  open(event) {
    this.scrollToBook(Number(event.params.index), false)
  }

  choose(event) {
    this.scrollToBook(Number(event.currentTarget.value), false)
  }

  activate(index, scroll = true, updateHash = true) {
    if (!this.panelTargets.length) return

    this.index = Math.max(0, Math.min(index, this.panelTargets.length - 1))
    this.navTargets.forEach((button, buttonIndex) => {
      button.classList.toggle("active", buttonIndex === this.index)
      button.setAttribute("aria-current", buttonIndex === this.index ? "true" : "false")
    })
    if (this.hasSelectorTarget) this.selectorTarget.value = this.index
    if (scroll) this.scrollToBook(this.index, true, updateHash)
  }

  scrollToBook(index, smooth = true, updateHash = true) {
    const panel = this.panelTargets[index]
    if (!panel) return

    panel.scrollIntoView({ behavior: smooth ? "smooth" : "instant", block: "start" })
    this.activate(index, false, false)
    if (updateHash) window.history.replaceState(null, "", `#book-${panel.dataset.bookId}`)
  }

  decreaseFont() {
    this.changeFont(-0.1)
  }

  increaseFont() {
    this.changeFont(0.1)
  }

  changeFont(amount) {
    this.fontScale = Math.max(0.8, Math.min(1.6, Math.round((this.fontScale + amount) * 10) / 10))
    this.saveSetting("anybible-reader-font-scale", this.fontScale)
    this.applyAppearance()
  }

  setTheme(event) {
    this.theme = event.params.theme
    this.saveSetting("anybible-reader-theme", this.theme)
    this.applyAppearance()
  }

  toggleSidebar() {
    this.sidebarHidden = !this.sidebarHidden
    this.saveSetting("anybible-reader-sidebar-hidden", this.sidebarHidden)
    this.applySidebar()
  }

  applySidebar() {
    this.layoutTarget.classList.toggle("reader-sidebar-collapsed", this.sidebarHidden)
    this.sidebarButtonTarget.setAttribute("aria-expanded", this.sidebarHidden ? "false" : "true")
    this.sidebarButtonTarget.setAttribute("aria-label", this.sidebarHidden ? "Show book sidebar" : "Hide book sidebar")
    this.sidebarButtonTarget.querySelector("b").textContent = this.sidebarHidden ? "Show books" : "Hide books"
  }

  async toggleFullscreen() {
    const nativeFullscreen = document.fullscreenElement || document.webkitFullscreenElement
    try {
      if (nativeFullscreen) {
        if (document.exitFullscreen) await document.exitFullscreen()
        else if (document.webkitExitFullscreen) document.webkitExitFullscreen()
      } else if (this.element.classList.contains("reader-focus-mode")) {
        this.element.classList.remove("reader-focus-mode")
      } else if (this.element.requestFullscreen) {
        await this.element.requestFullscreen()
      } else if (this.element.webkitRequestFullscreen) {
        this.element.webkitRequestFullscreen()
      } else {
        this.element.classList.add("reader-focus-mode")
      }
    } catch (_error) {
      this.element.classList.toggle("reader-focus-mode", !this.element.classList.contains("reader-focus-mode"))
    }
    this.updateFullscreenButton()
  }

  updateFullscreenButton() {
    if (!this.hasFullscreenButtonTarget) return

    const active = document.fullscreenElement === this.element || document.webkitFullscreenElement === this.element || this.element.classList.contains("reader-focus-mode")
    this.fullscreenButtonTarget.setAttribute("aria-pressed", active ? "true" : "false")
    this.fullscreenButtonTarget.setAttribute("aria-label", active ? "Exit full screen" : "Enter full screen")
    this.fullscreenButtonTarget.querySelector("b").textContent = active ? "Exit full screen" : "Full screen"
  }

  applyAppearance() {
    this.surfaceTarget.style.setProperty("--reader-font-scale", this.fontScale)
    this.surfaceTarget.dataset.readerTheme = this.theme
    this.themeButtonTargets.forEach(button => button.setAttribute("aria-pressed", button.dataset.readerThemeParam === this.theme ? "true" : "false"))
    const themeName = { white: "white", paper: "warm paper", dark: "dark" }[this.theme] || "white"
    this.settingStatusTarget.textContent = `${Math.round(this.fontScale * 100)}% text · ${themeName} page`
  }

  search() {
    this.clearHighlights()
    const query = this.searchInputTarget.value.trim()
    if (!query) {
      this.updateSearchStatus(`Search across all ${this.panelTargets.length} ${this.panelTargets.length === 1 ? "book" : "books"}`)
      return
    }

    const matches = []
    const needle = query.toLocaleLowerCase()
    this.surfaceTarget.querySelectorAll(".reading-text").forEach(container => {
      const walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT)
      const textNodes = []
      while (walker.nextNode()) textNodes.push(walker.currentNode)

      textNodes.forEach(node => {
        const value = node.nodeValue
        const lowerValue = value.toLocaleLowerCase()
        let start = 0
        let matchIndex = lowerValue.indexOf(needle, start)
        if (matchIndex < 0) return

        const fragment = document.createDocumentFragment()
        while (matchIndex >= 0) {
          fragment.append(value.slice(start, matchIndex))
          const mark = document.createElement("mark")
          mark.className = "reader-search-match"
          mark.textContent = value.slice(matchIndex, matchIndex + query.length)
          fragment.append(mark)
          matches.push(mark)
          start = matchIndex + query.length
          matchIndex = lowerValue.indexOf(needle, start)
        }
        fragment.append(value.slice(start))
        node.replaceWith(fragment)
      })
    })

    this.searchResults = matches
    this.searchIndex = matches.length ? 0 : -1
    this.previousResultTarget.disabled = !matches.length
    this.nextResultTarget.disabled = !matches.length
    if (matches.length) this.showSearchResult(0)
    else this.updateSearchStatus(`No results for “${query}”`)
  }

  searchKeydown(event) {
    if (event.key !== "Enter" || !this.searchResults.length) return
    event.preventDefault()
    if (event.shiftKey) this.previousResult()
    else this.nextResult()
  }

  previousResult() {
    if (!this.searchResults.length) return
    this.showSearchResult((this.searchIndex - 1 + this.searchResults.length) % this.searchResults.length)
  }

  nextResult() {
    if (!this.searchResults.length) return
    this.showSearchResult((this.searchIndex + 1) % this.searchResults.length)
  }

  showSearchResult(index) {
    this.searchResults.forEach(mark => mark.classList.remove("current"))
    this.searchIndex = index
    const mark = this.searchResults[index]
    mark.classList.add("current")
    mark.scrollIntoView({ behavior: "smooth", block: "center" })
    this.updateSearchStatus(`${index + 1} of ${this.searchResults.length} results`)
  }

  clearHighlights() {
    this.surfaceTarget.querySelectorAll("mark.reader-search-match").forEach(mark => mark.replaceWith(document.createTextNode(mark.textContent)))
    this.surfaceTarget.querySelectorAll(".reading-text").forEach(container => container.normalize())
    this.searchResults = []
    this.searchIndex = -1
    this.previousResultTarget.disabled = true
    this.nextResultTarget.disabled = true
  }

  updateSearchStatus(message) {
    this.searchStatusTarget.textContent = message
  }

  savedSetting(key, fallback) {
    try {
      return window.localStorage.getItem(key) || fallback
    } catch (_error) {
      return fallback
    }
  }

  saveSetting(key, value) {
    try {
      window.localStorage.setItem(key, value)
    } catch (_error) {
      // Reading preferences still work for this visit when storage is unavailable.
    }
  }
}
