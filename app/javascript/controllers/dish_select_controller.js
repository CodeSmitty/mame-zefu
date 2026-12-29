import { Controller } from "@hotwired/stimulus"
import TomSelect from "tom-select"

export default class extends Controller {
  initialize() {
    this.beforeCache = this.beforeCache.bind(this)
  }

  connect() {
    document.addEventListener("turbo:before-cache", this.beforeCache)

    if (this.element.tomselect) {
      this.select = this.element.tomselect
      return
    }

    const recipeIcon = this.element.form.querySelector(
      "[data-dish-recipe-icon]",
    ).innerHTML
    const manualIcon = this.element.form.querySelector(
      "[data-dish-manual-icon]",
    ).innerHTML

    this.select = new TomSelect(this.element, {
      maxItems: 1,
      plugins: ["remove_button"],
      create: (input) => ({
        value: `name:${input.trim()}`,
        text: input.trim(),
      }),
      createFilter: (input) => input.trim().length > 0,
      createOnBlur: true,
      persist: false,
      render: {
        item: (data, escape) => {
          let icon = ""
          if (data.value.startsWith("recipe:")) icon = recipeIcon
          else if (data.value.startsWith("name:")) icon = manualIcon
          return `<div>${icon}<span class="dish-selection-name">${escape(data.text)}</span></div>`
        },
      },
    })
  }

  disconnect() {
    document.removeEventListener("turbo:before-cache", this.beforeCache)

    // Reordering reconnects Stimulus while the select remains in the document.
    if (
      this.element.isConnected &&
      this.element.matches('[data-controller~="dish-select"]')
    )
      return

    this.destroySelect()
  }

  beforeCache() {
    if (!this.select || this.element.tomselect !== this.select) return

    const selected = Array.from(this.element.selectedOptions, (option) => ({
      value: option.value,
      text: option.text,
    }))
    this.destroySelect()

    selected.forEach(({ value, text }) => {
      if (
        !Array.from(this.element.options).some(
          (option) => option.value === value,
        )
      )
        this.element.add(new Option(text, value))
    })
    Array.from(this.element.options).forEach((option) => {
      const isSelected = selected.some(({ value }) => value === option.value)
      option.defaultSelected = isSelected
      option.selected = isSelected
    })
    if (selected.length === 0) this.element.selectedIndex = -1
  }

  destroySelect() {
    if (this.select && this.element.tomselect === this.select) {
      this.select.destroy()
    }
    this.select = null
  }
}
