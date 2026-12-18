import { Application, Controller } from "@hotwired/stimulus"

const formats = {
  compact(seconds) {
    if (seconds < 60) return `${seconds}s`
    if (seconds < 3600) return `${Math.floor(seconds / 60)}m`
    if (seconds < 86400) return `${Math.floor(seconds / 3600)}h`
    return `${Math.floor(seconds / 86400)}d`
  },
  countdown(seconds) {
    return `${Math.floor(seconds / 60)}m ${String(seconds % 60).padStart(2, "0")}s`
  }
}

class LiveDurationController extends Controller {
  static values = { seconds: Number, direction: String, format: String }

  connect() {
    // Counts from the server-computed seconds rather than comparing timestamps, so a skewed browser clock cannot show a wrong duration.
    this.connectedAt = performance.now()
    this.timer = setInterval(() => this.tick(), 1000)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  tick() {
    const elapsed = Math.floor((performance.now() - this.connectedAt) / 1000)

    if (this.directionValue === "until") {
      const remaining = this.secondsValue - elapsed
      if (remaining <= 0) {
        // The server decides what comes after a countdown, so ask it instead of guessing.
        clearInterval(this.timer)
        Turbo.visit(window.location.href, { action: "replace" })
        return
      }
      this.element.textContent = formats[this.formatValue](remaining)
    } else {
      this.element.textContent = formats[this.formatValue](this.secondsValue + elapsed)
    }
  }
}

class LightActionsController extends Controller {
  static targets = ["menu", "menuToggle", "removal"]

  confirmRemoval() {
    this.closeMenu()
    this.removalTarget.showModal()
  }

  focusMenuToggle() {
    this.menuToggleTarget.focus()
  }

  closeMenu() {
    this.menuTarget.open = false
  }

  closeMenuOnOutsideClick(event) {
    if (!this.menuTarget.contains(event.target)) this.closeMenu()
  }
}

const TOAST_DURATION_MS = 2400

class ToastController extends Controller {
  static values = { params: Array, autoHide: Boolean }

  connect() {
    // Dropping the codes from the URL keeps a reload, Back, or a countdown's refresh from showing the toast again.
    const url = new URL(window.location.href)
    this.paramsValue.forEach((param) => url.searchParams.delete(param))
    history.replaceState(history.state, "", url)

    if (this.autoHideValue) this.timer = setTimeout(() => this.dismiss(), TOAST_DURATION_MS)
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  dismiss() {
    this.element.hidden = true
  }
}

const application = Application.start()
application.register("live-duration", LiveDurationController)
application.register("light-actions", LightActionsController)
application.register("toast", ToastController)
