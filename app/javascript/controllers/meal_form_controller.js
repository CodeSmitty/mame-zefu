import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["dishes", "template", "announcement"]

  connect() {
    this.nextIndex = 0
    this.updateOrder()
  }

  add() {
    const index = `${Date.now()}${String(this.nextIndex++).padStart(6, "0")}`
    const html = this.templateTarget.innerHTML.replaceAll("NEW_RECORD", index)
    this.dishesTarget.insertAdjacentHTML("beforeend", html)
    this.updateOrder()
    requestAnimationFrame(() => {
      this.dishesTarget.lastElementChild
        ?.querySelector(".ts-control input")
        ?.focus()
    })
  }

  moveUp(event) {
    this.move(event, -1)
  }

  moveDown(event) {
    this.move(event, 1)
  }

  move(event, direction) {
    const row = event.currentTarget.closest('[data-meal-form-target="dish"]')
    const rows = this.activeDishes()
    const destination = rows.indexOf(row) + direction
    const neighbor = rows[destination]
    if (!neighbor) return

    if (direction < 0) {
      neighbor.before(row)
    } else {
      neighbor.after(row)
    }

    this.updateOrder()
    this.announcementTarget.textContent = `Dish moved to position ${destination + 1} of ${rows.length}.`
    requestAnimationFrame(() => {
      const up = row.querySelector('[data-action="meal-form#moveUp"]')
      const down = row.querySelector('[data-action="meal-form#moveDown"]')
      const preferred = direction < 0 ? up : down
      const alternative = direction < 0 ? down : up
      const focusTarget = preferred.disabled ? alternative : preferred
      focusTarget.focus()
    })
  }

  activeDishes() {
    return Array.from(this.dishesTarget.children).filter(
      (row) =>
        row.querySelector('[data-meal-form-target="destroy"]').value !== "1",
    )
  }

  updateOrder() {
    const rows = this.activeDishes()
    rows.forEach((row, index) => {
      row.querySelector('[data-meal-form-target="position"]').value = index
      const controls = row.querySelector(
        '[data-meal-form-target="reorderControls"]',
      )
      controls.classList.replace("hidden", "flex")
      controls.querySelector('[data-action="meal-form#moveUp"]').disabled =
        index === 0
      controls.querySelector('[data-action="meal-form#moveDown"]').disabled =
        index === rows.length - 1
    })
  }
}
